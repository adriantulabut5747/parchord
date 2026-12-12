package com.parchord.parchord

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** Thrown with a short code Dart turns into words. */
class SplitException(val code: String, message: String) : Exception(message)

/** A finished split: its length, and an outline of each stem for drawing. */
class SplitResult(val seconds: Double, val peaks: Map<String, List<Int>>)

/** A song decoded to 44.1 kHz stereo, kept as 16-bit to save memory. */
class DecodedSong(val left: ShortArray, val right: ShortArray, val frames: Int)

/**
 * Splits a song into drums, bass, other and vocals with HT-Demucs, on the
 * phone, and writes each part as a 16-bit stereo WAV file.
 *
 * The model takes 7.8 s at a time. Chunks overlap by a quarter and are
 * cross-faded, the same way as tools/splitter/check_model.py, which CI runs
 * against the model's own reference code on real music.
 */
class SplitEngine(private val modelPath: String) {
    @Volatile
    var cancelled = false

    /** [onProgress] gets 0 to 1. */
    fun split(input: String, outDir: File, onProgress: (Double, String) -> Unit): SplitResult {
        if (!File(modelPath).exists()) throw SplitException("no_model", "The splitter model isn't downloaded")
        onProgress(0.0, "reading")
        val song = decode(input) { p -> onProgress(p * DECODE_SHARE, "reading") }
        if (song.frames < RATE) throw SplitException("too_short", "The song is shorter than a second")
        checkCancelled()

        // Whole-song level, so quiet and loud songs look alike to the model.
        var sum = 0.0
        var sumSq = 0.0
        for (i in 0 until song.frames) {
            val m = (song.left[i] + song.right[i]) / 65536.0
            sum += m
            sumSq += m * m
        }
        val mean = if (NORMALISE) (sum / song.frames).toFloat() else 0f
        val std = if (NORMALISE) {
            val variance = sumSq / song.frames - (sum / song.frames) * (sum / song.frames)
            (sqrt(max(variance, 0.0)) + 1e-8).toFloat()
        } else {
            1f
        }

        outDir.mkdirs()
        val writers = STEMS.map { WavWriter(File(outDir, "$it.wav"), song.frames) }
        val env = OrtEnvironment.getEnvironment()
        val options = OrtSession.SessionOptions().apply {
            setIntraOpNumThreads(min(4, max(1, Runtime.getRuntime().availableProcessors())))
            setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
            // Less speed, much less peak memory on phones.
            setMemoryPatternOptimization(false)
            setCPUArenaAllocator(false)
        }
        try {
            env.createSession(modelPath, options).use { session ->
                run(session, env, song, mean, std, writers) { p ->
                    onProgress(DECODE_SHARE + p * (1 - DECODE_SHARE), "splitting")
                }
            }
            writers.forEach { it.close() }
        } catch (e: Throwable) {
            writers.forEach { it.abort() }
            outDir.deleteRecursively()
            throw when (e) {
                is SplitException -> e
                is OutOfMemoryError -> SplitException("memory", "The phone ran out of memory")
                else -> SplitException("model", e.message ?: e.toString())
            }
        } finally {
            options.close()
        }
        return SplitResult(
            song.frames / RATE.toDouble(),
            STEMS.indices.associate { STEMS[it] to writers[it].peaks() },
        )
    }

    private fun run(
        session: OrtSession,
        env: OrtEnvironment,
        song: DecodedSong,
        mean: Float,
        std: Float,
        writers: List<WavWriter>,
        onProgress: (Double) -> Unit,
    ) {
        val n = song.frames
        val window = window()
        val chunks = max(1, (n + STRIDE - 1) / STRIDE)
        // acc holds the cross-faded output for the samples from `start` on.
        val acc = Array(4) { Array(2) { FloatArray(SEG) } }
        val weight = FloatArray(SEG)
        val input = ByteBuffer.allocateDirect(2 * SEG * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        val shape = longArrayOf(1, 2, SEG.toLong())
        val inv = 1f / (32768f * std)

        for (k in 0 until chunks) {
            checkCancelled()
            val start = k * STRIDE
            val length = min(SEG, n - start)
            input.clear()
            for (c in 0 until 2) {
                val src = if (c == 0) song.left else song.right
                for (i in 0 until SEG) {
                    input.put(if (i < length) src[start + i] * inv - mean / std else 0f)
                }
            }
            input.rewind()
            OnnxTensor.createTensor(env, input, shape).use { tensor ->
                session.run(mapOf("mix" to tensor)).use { result ->
                    val out = (result.get(0) as OnnxTensor).floatBuffer
                    for (s in 0 until 4) {
                        for (c in 0 until 2) {
                            val base = (s * 2 + c) * SEG
                            val a = acc[s][c]
                            for (i in 0 until length) a[i] += out.get(base + i) * window[i]
                        }
                    }
                }
            }
            for (i in 0 until length) weight[i] += window[i]

            // Samples before the next chunk's start get no more overlap.
            val last = k == chunks - 1
            val ready = if (last) length else min(STRIDE, length)
            for (s in 0 until 4) {
                writers[s].write(acc[s][0], acc[s][1], weight, ready, std, mean)
            }
            // Slide the tail forward to line up with the next chunk.
            val keep = SEG - STRIDE
            for (s in 0 until 4) {
                for (c in 0 until 2) {
                    val a = acc[s][c]
                    System.arraycopy(a, STRIDE, a, 0, keep)
                    a.fill(0f, keep, SEG)
                }
            }
            System.arraycopy(weight, STRIDE, weight, 0, keep)
            weight.fill(0f, keep, SEG)
            onProgress((k + 1).toDouble() / chunks)
        }
    }

    private fun checkCancelled() {
        if (cancelled) throw SplitException("cancelled", "Stopped")
    }

    /** Decodes any audio file Android can read to 44.1 kHz stereo. */
    private fun decode(path: String, onProgress: (Double) -> Unit): DecodedSong {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
        } catch (e: Exception) {
            extractor.release()
            throw SplitException("unreadable", "This file can't be read")
        }
        var track = -1
        for (i in 0 until extractor.trackCount) {
            val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("audio/")) {
                track = i
                break
            }
        }
        if (track < 0) {
            extractor.release()
            throw SplitException("unreadable", "This file has no sound in it")
        }
        extractor.selectTrack(track)
        val format = extractor.getTrackFormat(track)
        val mime = format.getString(MediaFormat.KEY_MIME)!!
        val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) format.getLong(MediaFormat.KEY_DURATION) else 0L
        if (durationUs > MAX_SECONDS * 1_000_000L) {
            extractor.release()
            throw SplitException("too_long", "Songs up to ${MAX_SECONDS / 60} minutes can be split")
        }

        val codec = try {
            MediaCodec.createDecoderByType(mime).apply { configure(format, null, null, 0) }
        } catch (e: Exception) {
            extractor.release()
            throw SplitException("unreadable", "This phone can't decode $mime")
        }
        val maxFrames = MAX_SECONDS * RATE
        val guess = if (durationUs > 0) min(maxFrames, (durationUs * RATE / 1_000_000L).toInt() + RATE) else 60 * RATE
        val out = StereoBuilder(guess, maxFrames)
        var rate = if (format.containsKey(MediaFormat.KEY_SAMPLE_RATE)) format.getInteger(MediaFormat.KEY_SAMPLE_RATE) else RATE
        var channels = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 2
        var floatPcm = false
        var resampler = Resampler(rate, RATE)
        val info = MediaCodec.BufferInfo()
        var inputDone = false
        var outputDone = false
        codec.start()
        try {
            while (!outputDone) {
                checkCancelled()
                if (!inputDone) {
                    val inIndex = codec.dequeueInputBuffer(10_000)
                    if (inIndex >= 0) {
                        val buf = codec.getInputBuffer(inIndex)!!
                        val size = extractor.readSampleData(buf, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                            val t = extractor.sampleTime
                            if (durationUs > 0 && t >= 0) onProgress(min(1.0, t / durationUs.toDouble()))
                        }
                    }
                }
                val outIndex = codec.dequeueOutputBuffer(info, 10_000)
                when {
                    outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val f = codec.outputFormat
                        rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        floatPcm = f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                            f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                        resampler = Resampler(rate, RATE)
                    }
                    outIndex >= 0 -> {
                        val buf = codec.getOutputBuffer(outIndex)!!.order(ByteOrder.LITTLE_ENDIAN)
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        val bytesPerSample = if (floatPcm) 4 else 2
                        val frames = info.size / (bytesPerSample * max(1, channels))
                        for (f in 0 until frames) {
                            var l = 0f
                            var r = 0f
                            for (c in 0 until channels) {
                                val v = if (floatPcm) buf.getFloat() else buf.getShort() / 32768f
                                if (c == 0) l = v
                                if (c == 1) r = v
                            }
                            if (channels == 1) r = l
                            resampler.push(l, r, out)
                        }
                        codec.releaseOutputBuffer(outIndex, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                        if (out.full) throw SplitException("too_long", "Songs up to ${MAX_SECONDS / 60} minutes can be split")
                    }
                }
            }
        } finally {
            try {
                codec.stop()
            } catch (_: IllegalStateException) {
            }
            codec.release()
            extractor.release()
        }
        return out.build()
    }

    private class StereoBuilder(initial: Int, private val maxFrames: Int) {
        var left = ShortArray(initial)
        var right = ShortArray(initial)
        var frames = 0
        val full get() = frames >= maxFrames

        fun add(l: Float, r: Float) {
            if (frames >= maxFrames) return
            if (frames == left.size) {
                val size = min(maxFrames, left.size * 3 / 2 + RATE)
                left = left.copyOf(size)
                right = right.copyOf(size)
            }
            left[frames] = toShort(l)
            right[frames] = toShort(r)
            frames++
        }

        fun build() = DecodedSong(left, right, frames)

        private fun toShort(v: Float): Short = (v.coerceIn(-1f, 1f) * 32767f).toInt().toShort()
    }

    /** Linear resampling, frame by frame, for songs not at 44.1 kHz. */
    private class Resampler(private val from: Int, private val to: Int) {
        private val step = from.toDouble() / to
        private var pos = 0.0
        private var prevL = 0f
        private var prevR = 0f
        private var have = false

        fun push(l: Float, r: Float, out: StereoBuilder) {
            if (from == to) {
                out.add(l, r)
                return
            }
            if (!have) {
                prevL = l
                prevR = r
                have = true
                return
            }
            // Output samples between the previous input frame (0) and this one (1).
            while (pos < 1.0) {
                val t = pos.toFloat()
                out.add(prevL + (l - prevL) * t, prevR + (r - prevR) * t)
                pos += step
            }
            pos -= 1.0
            prevL = l
            prevR = r
        }
    }

    /**
     * One stem as 16-bit stereo WAV, written as the chunks finish. It also
     * keeps the loudest sample in each of [PEAKS] slices of the song, so the
     * app can draw the stem without reading the file.
     */
    private class WavWriter(private val file: File, private val totalFrames: Int) {
        private val stream = BufferedOutputStream(FileOutputStream(file), 1 shl 16)
        private var frames = 0L
        private val bytes = ByteArray(STRIDE * 4)
        private val peak = IntArray(PEAKS)

        /** Loudest sample per slice, 0 to 1000. */
        fun peaks(): List<Int> = peak.map { it * 1000 / 32767 }

        init {
            stream.write(ByteArray(44))
        }

        fun write(l: FloatArray, r: FloatArray, weight: FloatArray, count: Int, std: Float, mean: Float) {
            var j = 0
            for (i in 0 until count) {
                val w = if (weight[i] > 1e-8f) weight[i] else 1f
                val a = ((l[i] / w * std + mean).coerceIn(-1f, 1f) * 32767f).toInt()
                val b = ((r[i] / w * std + mean).coerceIn(-1f, 1f) * 32767f).toInt()
                bytes[j++] = a.toByte()
                bytes[j++] = (a shr 8).toByte()
                bytes[j++] = b.toByte()
                bytes[j++] = (b shr 8).toByte()
                val slice = min(PEAKS - 1, ((frames + i) * PEAKS / max(1, totalFrames)).toInt())
                val loud = max(abs(a), abs(b))
                if (loud > peak[slice]) peak[slice] = loud
            }
            stream.write(bytes, 0, j)
            frames += count
        }

        fun close() {
            stream.close()
            val dataBytes = frames * 4
            RandomAccessFile(file, "rw").use { f ->
                val h = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
                h.put("RIFF".toByteArray()).putInt((36 + dataBytes).toInt())
                h.put("WAVE".toByteArray()).put("fmt ".toByteArray())
                h.putInt(16).putShort(1).putShort(2).putInt(RATE).putInt(RATE * 4).putShort(4).putShort(16)
                h.put("data".toByteArray()).putInt(dataBytes.toInt())
                f.seek(0)
                f.write(h.array())
            }
        }

        fun abort() {
            try {
                stream.close()
            } catch (_: Exception) {
            }
            file.delete()
        }
    }

    companion object {
        const val RATE = 44100
        const val SEG = 343980 // 7.8 s, fixed by the model
        const val STRIDE = SEG - SEG / 4
        const val MAX_SECONDS = 600
        const val DECODE_SHARE = 0.06
        const val PEAKS = 240
        val STEMS = listOf("drums", "bass", "other", "vocals")

        /**
         * Whole-song normalisation before the model. Scoring on MUSDB18
         * excerpts (tools/splitter/musdb_check.py) gave the same median SDR
         * with and without it, so it stays off, like the reference code.
         */
        const val NORMALISE = false

        /** Rises over the first quarter, flat, falls over the last quarter. */
        fun window(): FloatArray {
            val overlap = SEG / 4
            return FloatArray(SEG) { i ->
                when {
                    i < overlap -> i / (overlap - 1f)
                    i >= SEG - overlap -> (SEG - 1 - i) / (overlap - 1f)
                    else -> 1f
                }
            }
        }
    }
}
