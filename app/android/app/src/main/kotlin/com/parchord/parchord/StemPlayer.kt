package com.parchord.parchord

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import java.io.File
import java.io.RandomAccessFile
import kotlin.math.max
import kotlin.math.min

/**
 * Plays the four stems of a split song together, mixed live, so each part
 * can be turned up, down or off while it plays. Reads the WAV files a little
 * at a time; nothing big is held in memory.
 */
class StemPlayer {
    private var files: List<RandomAccessFile> = emptyList()
    private var track: AudioTrack? = null
    private var thread: Thread? = null

    @Volatile
    private var playing = false

    /** Where playback (re)started, in frames. */
    @Volatile
    private var startFrame = 0L

    @Volatile
    private var pausedAt = 0L

    @Volatile
    var gains = FloatArray(4) { 1f }

    /** Loop between two frames, or -1 for none. */
    @Volatile
    private var loopStart = -1L

    @Volatile
    private var loopEnd = -1L

    var frames = 0L
        private set

    fun load(dir: File): Long {
        release()
        val opened = SplitEngine.STEMS.map { RandomAccessFile(File(dir, "$it.wav"), "r") }
        files = opened
        frames = opened.minOf { (it.length() - HEADER) / 4 }
        pausedAt = 0
        loopStart = -1
        loopEnd = -1
        return frames
    }

    fun position(): Long {
        if (!playing) return pausedAt
        val t = track ?: return pausedAt
        val p = startFrame + (t.playbackHeadPosition.toLong() and 0xffffffffL)
        val ls = loopStart
        val le = loopEnd
        return if (ls >= 0 && le > ls && p >= le) ls + (p - ls) % (le - ls) else min(p, frames)
    }

    val isPlaying get() = playing

    fun play() {
        if (playing || files.isEmpty()) return
        if (pausedAt >= frames) pausedAt = 0
        start(pausedAt)
    }

    fun pause() {
        if (!playing) return
        pausedAt = position()
        stopThread()
    }

    fun seek(frame: Long) {
        val f = frame.coerceIn(0, max(0, frames - 1))
        if (playing) {
            stopThread()
            start(f)
        } else {
            pausedAt = f
        }
    }

    fun setLoop(start: Long, end: Long) {
        val now = if (playing) position() else pausedAt
        if (start < 0 || end <= start) {
            loopStart = -1
            loopEnd = -1
        } else {
            loopStart = start
            loopEnd = min(end, frames)
        }
        val ls = loopStart
        val le = loopEnd
        val inside = ls < 0 || (now >= ls && now < le)
        seek(if (inside) now else ls)
    }

    fun release() {
        stopThread()
        files.forEach {
            try {
                it.close()
            } catch (_: Exception) {
            }
        }
        files = emptyList()
        frames = 0
    }

    private fun start(from: Long) {
        val rate = SplitEngine.RATE
        val minBuffer = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_FLOAT)
        val t = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                    .setSampleRate(rate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(max(minBuffer, BLOCK * 8 * 2))
            .build()
        track = t
        startFrame = from
        playing = true
        val worker = Thread({ pump(t, from) }, "parchord-stems")
        thread = worker
        t.play()
        worker.start()
    }

    private fun pump(t: AudioTrack, from: Long) {
        val raw = ByteArray(BLOCK * 4)
        val mix = FloatArray(BLOCK * 2)
        var at = from
        val readers = files
        while (playing) {
            val ls = loopStart
            val le = loopEnd
            val end = if (ls >= 0 && le > ls) le else frames
            if (at >= end) {
                if (ls >= 0 && le > ls) {
                    at = ls
                } else {
                    break
                }
            }
            val n = min(BLOCK.toLong(), end - at).toInt()
            mix.fill(0f, 0, n * 2)
            val g = gains
            for (s in readers.indices) {
                val gain = g.getOrElse(s) { 1f }
                if (gain <= 0f) continue
                val f = readers[s]
                synchronized(f) {
                    f.seek(HEADER + at * 4)
                    f.readFully(raw, 0, n * 4)
                }
                var j = 0
                for (i in 0 until n * 2) {
                    val v = ((raw[j].toInt() and 0xff) or (raw[j + 1].toInt() shl 8)).toShort()
                    mix[i] += v / 32768f * gain
                    j += 2
                }
            }
            for (i in 0 until n * 2) mix[i] = mix[i].coerceIn(-1f, 1f)
            val wrote = t.write(mix, 0, n * 2, AudioTrack.WRITE_BLOCKING)
            if (wrote < 0) break
            at += n
        }
        if (playing && at >= frames) {
            // Let the tail play out, then stop at the end.
            Thread.sleep(200)
            pausedAt = frames
            playing = false
            try {
                t.stop()
            } catch (_: IllegalStateException) {
            }
            t.release()
            if (track === t) track = null
        }
    }

    private fun stopThread() {
        playing = false
        val t = track
        try {
            t?.pause()
            t?.flush()
        } catch (_: IllegalStateException) {
        }
        thread?.join(500)
        thread = null
        try {
            t?.stop()
        } catch (_: IllegalStateException) {
        }
        t?.release()
        track = null
    }

    companion object {
        private const val HEADER = 44L
        private const val BLOCK = 2048
    }
}
