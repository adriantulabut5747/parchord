package com.parchord.parchord

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

/**
 * The splitter's side of the app (lib/splitter/splitter_engine.dart).
 *
 * Channels:
 * - parchord/splitter (methods): model, songs, splitting and the stem player
 * - parchord/splitter/events (events): download and split progress
 */
class SplitterChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val models = ModelStore(activity)
    private val player = StemPlayer()
    private var sink: EventChannel.EventSink? = null
    private var pendingPick: MethodChannel.Result? = null
    private val splitsDir get() = File(activity.filesDir, "splits")

    init {
        EventChannel(messenger, "parchord/splitter/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
                SplitService.listener = { events.success(it) }
            }

            override fun onCancel(arguments: Any?) {
                sink = null
                SplitService.listener = null
            }
        })
        MethodChannel(messenger, "parchord/splitter").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "modelStatus" -> result.success(models.status())
                    "downloadModel" -> {
                        models.download { sink?.success(it) }
                        result.success(null)
                    }
                    "cancelDownload" -> {
                        models.cancel()
                        result.success(null)
                    }
                    "deleteModel" -> {
                        models.delete()
                        result.success(null)
                    }
                    "pickSong" -> pickSong(result)
                    "startSplit" -> result.success(
                        startSplit(call.argument<String>("path")!!, call.argument<String>("title") ?: "Your song"),
                    )
                    "cancelSplit" -> {
                        SplitService.cancel()
                        result.success(null)
                    }
                    "splitStatus" -> result.success(
                        mapOf("running" to SplitService.running, "last" to SplitService.last),
                    )
                    "clearSplitStatus" -> {
                        SplitService.clearLast()
                        result.success(null)
                    }
                    "listSplits" -> result.success(listSplits())
                    "deleteSplit" -> {
                        val dir = splitDir(call.argument<String>("id")!!)
                        player.release()
                        dir.deleteRecursively()
                        result.success(null)
                    }
                    "playerLoad" -> result.success(player.load(splitDir(call.argument<String>("id")!!)))
                    "playerPlay" -> {
                        player.play()
                        result.success(null)
                    }
                    "playerPause" -> {
                        player.pause()
                        result.success(null)
                    }
                    "playerSeek" -> {
                        player.seek((call.argument<Number>("frame") ?: 0).toLong())
                        result.success(null)
                    }
                    "playerLoop" -> {
                        player.setLoop(
                            (call.argument<Number>("start") ?: -1).toLong(),
                            (call.argument<Number>("end") ?: -1).toLong(),
                        )
                        result.success(null)
                    }
                    "playerGains" -> {
                        val g = call.argument<List<Number>>("gains") ?: emptyList()
                        player.gains = FloatArray(4) { g.getOrNull(it)?.toFloat() ?: 1f }
                        result.success(null)
                    }
                    "playerState" -> result.success(
                        mapOf("position" to player.position(), "playing" to player.isPlaying, "frames" to player.frames),
                    )
                    "playerRelease" -> {
                        player.release()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("splitter", e.message, null)
            }
        }
    }

    /** Only ids the app made: letters, digits and dashes. */
    private fun splitDir(id: String): File {
        require(Regex("^[a-z0-9-]{1,40}$").matches(id)) { "Bad id" }
        return File(splitsDir, id)
    }

    private fun listSplits(): List<Map<String, Any?>> {
        val dirs = splitsDir.listFiles() ?: return emptyList()
        return dirs.mapNotNull { dir ->
            val meta = File(dir, "meta.json")
            if (!meta.exists()) return@mapNotNull null
            try {
                val j = org.json.JSONObject(meta.readText())
                mapOf(
                    "id" to j.getString("id"),
                    "title" to j.optString("title", "Song"),
                    "seconds" to j.optDouble("seconds", 0.0),
                    "created" to j.optLong("created", 0L),
                    "bytes" to (dir.listFiles()?.sumOf { it.length() } ?: 0L),
                    "peaks" to peaks(j.optJSONObject("peaks")),
                )
            } catch (_: Exception) {
                null
            }
        }.sortedByDescending { it["created"] as Long }
    }

    private fun peaks(o: org.json.JSONObject?): Map<String, List<Int>>? {
        if (o == null) return null
        return SplitEngine.STEMS.associateWith { stem ->
            val a = o.optJSONArray(stem) ?: return null
            List(a.length()) { a.optInt(it) }
        }
    }

    private fun startSplit(path: String, title: String): String? {
        if (SplitService.running) return null
        askForNotifications()
        val id = UUID.randomUUID().toString().take(13).lowercase()
        SplitService.clearLast()
        val intent = Intent(activity, SplitService::class.java)
            .putExtra(SplitService.EXTRA_INPUT, path)
            .putExtra(SplitService.EXTRA_ID, id)
            .putExtra(SplitService.EXTRA_TITLE, title)
        if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(intent) else activity.startService(intent)
        return id
    }

    /** The progress notification needs this on Android 13 and up; splitting works without it. */
    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT < 33) return
        if (activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        val prefs = activity.getSharedPreferences("parchord_splitter", Activity.MODE_PRIVATE)
        if (prefs.getBoolean("askedNotifications", false)) return
        prefs.edit().putBoolean("askedNotifications", true).apply()
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    private fun pickSong(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "Already picking a song", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("audio/*")
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_PICK)
        } catch (e: Exception) {
            pendingPick = null
            result.error("no_picker", "This phone has no file picker", null)
        }
    }

    /** Called from MainActivity. Returns true when it was the song picker. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        Thread({
            try {
                val picked = copyIn(uri)
                activity.runOnUiThread { result.success(picked) }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("copy", e.message, null) }
            }
        }, "parchord-pick").start()
        return true
    }

    /** Copies the picked song into the app, so the splitter can read it later. */
    private fun copyIn(uri: Uri): Map<String, Any?> {
        var name = "Song"
        var size = -1L
        activity.contentResolver.query(uri, null, null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val s = c.getColumnIndex(OpenableColumns.SIZE)
                if (n >= 0) name = c.getString(n) ?: name
                if (s >= 0 && !c.isNull(s)) size = c.getLong(s)
            }
        }
        if (size > MAX_INPUT_BYTES) throw Exception("That file is too big to split")
        val ext = name.substringAfterLast('.', "").lowercase().filter { it.isLetterOrDigit() }.take(5)
        val dir = File(activity.cacheDir, "split-input").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val file = File(dir, if (ext.isEmpty()) "song" else "song.$ext")
        activity.contentResolver.openInputStream(uri)?.use { input ->
            file.outputStream().use { input.copyTo(it) }
        } ?: throw Exception("That file can't be opened")
        val title = name.substringBeforeLast('.').ifBlank { "Song" }.take(80)
        return mapOf("path" to file.path, "title" to title, "bytes" to file.length())
    }

    /** Stems stop when the app leaves the screen, like the tuner's tones. */
    fun pausePlayer() {
        if (player.isPlaying) {
            player.pause()
            sink?.success(mapOf("type" to "playerPaused"))
        }
    }

    fun dispose() {
        player.release()
        models.cancel()
        SplitService.listener = null
    }

    companion object {
        const val REQUEST_PICK = 4412
        const val REQUEST_NOTIFICATIONS = 4413
        const val MAX_INPUT_BYTES = 300L * 1024 * 1024
    }
}
