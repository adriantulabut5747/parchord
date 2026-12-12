package com.parchord.parchord

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter app and gives it the microphone.
 *
 * Channels:
 * - parchord/mic (methods): permission, requestPermission, openSettings
 * - parchord/mic/samples (events): FloatArray chunks of mono samples, -1 to 1
 * - parchord/speaker (methods, lib/audio/speaker.dart): play, loop, stopLoop
 */
class MainActivity : FlutterActivity() {
    private val mic = MicStreamer()
    private val speaker = Speaker()
    private var pendingPermission: MethodChannel.Result? = null
    private var splitter: SplitterChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        splitter = SplitterChannel(this, messenger)
        EventChannel(messenger, "parchord/mic/samples").setStreamHandler(mic)
        MethodChannel(messenger, "parchord/mic").setMethodCallHandler { call, result ->
            when (call.method) {
                "permission" -> result.success(permissionState())
                "requestPermission" -> requestMic(result)
                "openSettings" -> {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Small files the app keeps on the phone, like the practice log.
        MethodChannel(messenger, "parchord/store").setMethodCallHandler { call, result ->
            val name = call.argument<String>("name") ?: ""
            if (!Regex("^[a-z0-9_-]{1,40}\\.(json|wav)$").matches(name)) {
                result.error("bad_name", "Store names are short .json or .wav names.", null)
                return@setMethodCallHandler
            }
            val file = java.io.File(filesDir, name)
            try {
                when (call.method) {
                    "read" -> result.success(if (file.exists()) file.readText() else null)
                    "readBytes" -> result.success(if (file.exists()) file.readBytes() else null)
                    "writeBytes" -> {
                        val tmp = java.io.File(filesDir, "$name.tmp")
                        tmp.writeBytes(call.argument<ByteArray>("bytes") ?: ByteArray(0))
                        if (!tmp.renameTo(file)) {
                            file.delete()
                            tmp.renameTo(file)
                        }
                        result.success(null)
                    }
                    "delete" -> {
                        file.delete()
                        result.success(null)
                    }
                    "write" -> {
                        // Write beside it, then swap, so a crash never leaves half a file.
                        val tmp = java.io.File(filesDir, "$name.tmp")
                        tmp.writeText(call.argument<String>("text") ?: "")
                        if (!tmp.renameTo(file)) {
                            file.delete()
                            tmp.renameTo(file)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("store", e.message, null)
            }
        }
        MethodChannel(messenger, "parchord/speaker").setMethodCallHandler { call, result ->
            val samples = call.argument<FloatArray>("samples")
            val rate = call.argument<Int>("sampleRate") ?: 44100
            try {
                when (call.method) {
                    "play" -> speaker.play(samples!!, rate)
                    "loop" -> speaker.loop(samples!!, rate)
                    "stopLoop" -> speaker.stopLoop()
                    "replaceLoop" -> speaker.replaceLoop(samples!!, rate)
                    "loopPosition" -> {
                        result.success(speaker.loopPosition())
                        return@setMethodCallHandler
                    }
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                result.success(null)
            } catch (e: Exception) {
                result.error("speaker", e.message, null)
            }
        }
    }

    private fun hasMic(): Boolean =
        checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun askedBefore(): Boolean =
        getSharedPreferences(PREFS, MODE_PRIVATE).getBoolean(KEY_ASKED, false)

    /** "granted", "notGranted", or "blocked" when Android won't show the dialog again. */
    private fun permissionState(): String = when {
        hasMic() -> "granted"
        askedBefore() && !shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO) -> "blocked"
        else -> "notGranted"
    }

    private fun requestMic(result: MethodChannel.Result) {
        if (hasMic()) {
            result.success("granted")
            return
        }
        if (pendingPermission != null) {
            result.error("busy", "A permission request is already showing", null)
            return
        }
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_MIC)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_MIC) return
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putBoolean(KEY_ASKED, true).apply()
        pendingPermission?.success(permissionState())
        pendingPermission = null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (splitter?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onPause() {
        speaker.stopLoop()
        splitter?.pausePlayer()
        super.onPause()
    }

    override fun onDestroy() {
        mic.stop()
        speaker.release()
        splitter?.dispose()
        splitter = null
        super.onDestroy()
    }

    private companion object {
        const val REQUEST_MIC = 4410
        const val PREFS = "parchord_mic"
        const val KEY_ASKED = "asked"
    }
}

/** Reads the microphone on a background thread and sends chunks to Dart. */
private class MicStreamer : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var running = false
    private var worker: Thread? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        val sampleRate = ((arguments as? Map<*, *>)?.get("sampleRate") as? Int) ?: 44100
        start(sampleRate, events)
    }

    override fun onCancel(arguments: Any?) = stop()

    fun stop() {
        running = false
        worker?.join(500)
        worker = null
    }

    @SuppressLint("MissingPermission") // Dart checks the permission before listening.
    private fun start(sampleRate: Int, events: EventChannel.EventSink) {
        val minBuffer = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBuffer <= 0) {
            events.error("unsupported", "This phone can't record at $sampleRate Hz", null)
            return
        }

        val record = try {
            AudioRecord(
                // Voice recognition skips most of the phone's noise suppression and
                // automatic gain, which would otherwise bend the guitar's tone.
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minBuffer, CHUNK * 2 * 4),
            )
        } catch (e: SecurityException) {
            events.error("permission", "Microphone permission is missing", null)
            return
        } catch (e: IllegalArgumentException) {
            events.error("unsupported", e.message, null)
            return
        }

        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            events.error("unavailable", "The microphone is busy or unavailable", null)
            return
        }

        running = true
        val thread = Thread({
            val shorts = ShortArray(CHUNK)
            try {
                record.startRecording()
                while (running) {
                    val read = record.read(shorts, 0, CHUNK)
                    if (read > 0) {
                        val floats = FloatArray(read) { shorts[it] / 32768f }
                        main.post { if (running) events.success(floats) }
                    } else if (read < 0) {
                        main.post { events.error("read", "Microphone read failed ($read)", null) }
                        break
                    }
                }
            } catch (e: IllegalStateException) {
                main.post { events.error("unavailable", e.message, null) }
            } finally {
                try {
                    record.stop()
                } catch (_: IllegalStateException) {
                }
                record.release()
            }
        }, "parchord-mic")
        worker = thread
        thread.start()
    }

    companion object {
        const val CHUNK = 1024
    }
}

/**
 * Plays sounds the app makes in Dart. Each one-shot gets its own static
 * AudioTrack so strums can overlap; the loop is one static track with loop
 * points, which keeps metronome beats sample-exact.
 */
private class Speaker {
    private val main = Handler(Looper.getMainLooper())
    private val playing = ArrayDeque<AudioTrack>()
    private var looping: AudioTrack? = null
    private var loopFrames = 0

    private fun track(samples: FloatArray, rate: Int): AudioTrack {
        val track = AudioTrack.Builder()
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
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(samples.size * 4)
            .build()
        track.write(samples, 0, samples.size, AudioTrack.WRITE_BLOCKING)
        return track
    }

    fun play(samples: FloatArray, rate: Int) {
        if (samples.isEmpty()) return
        // Keep a handful at once; the oldest is the quietest by now.
        while (playing.size >= 6) playing.removeFirst().let { stopAndRelease(it) }
        val t = track(samples, rate)
        playing.addLast(t)
        t.play()
        val ms = samples.size * 1000L / rate + 250
        main.postDelayed({
            if (playing.remove(t)) stopAndRelease(t)
        }, ms)
    }

    fun loop(samples: FloatArray, rate: Int) {
        stopLoop()
        if (samples.isEmpty()) return
        val t = track(samples, rate)
        t.setLoopPoints(0, samples.size, -1)
        t.play()
        looping = t
        loopFrames = samples.size
    }

    /// Swaps in a new loop of the same length without losing its place, so
    /// a looper can add a layer while it plays. Any other length starts over.
    fun replaceLoop(samples: FloatArray, rate: Int) {
        val old = looping
        if (old == null || samples.isEmpty() || loopFrames != samples.size) {
            loop(samples, rate)
            return
        }
        val t = track(samples, rate)
        t.setLoopPoints(0, samples.size, -1)
        val at = old.playbackHeadPosition % samples.size
        t.setPlaybackHeadPosition(at)
        t.play()
        looping = t
        stopAndRelease(old)
    }

    /// Where the loop is, in frames from its start, or -1 when none plays.
    fun loopPosition(): Int {
        val t = looping ?: return -1
        return if (loopFrames <= 0) -1 else t.playbackHeadPosition % loopFrames
    }

    fun stopLoop() {
        looping?.let { stopAndRelease(it) }
        looping = null
    }

    fun release() {
        stopLoop()
        while (playing.isNotEmpty()) stopAndRelease(playing.removeFirst())
    }

    private fun stopAndRelease(t: AudioTrack) {
        try {
            t.stop()
        } catch (_: IllegalStateException) {
        }
        t.release()
    }
}
