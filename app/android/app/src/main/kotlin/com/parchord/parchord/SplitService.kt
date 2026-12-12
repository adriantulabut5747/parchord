package com.parchord.parchord

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import java.io.File

/**
 * Runs one split in the foreground, with a notification, so it keeps going
 * when the screen locks or the user switches apps. Splits can take minutes.
 */
class SplitService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var wake: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val input = intent?.getStringExtra(EXTRA_INPUT)
        val id = intent?.getStringExtra(EXTRA_ID)
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Your song"
        if (input == null || id == null || running) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        createChannel()
        val notification = notification(title, 0, indeterminate = true)
        if (Build.VERSION.SDK_INT >= 35) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING)
        } else if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        wake = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "parchord:split")
            .apply { acquire(30 * 60 * 1000L) }

        val engine = SplitEngine(ModelStore(this).file.path)
        current = engine
        running = true
        val outDir = File(File(filesDir, "splits"), id)
        val manager = getSystemService(NotificationManager::class.java)
        Thread({
            var lastPercent = -1
            try {
                val result = engine.split(input, outDir) { p, stage ->
                    val percent = (p * 100).toInt()
                    if (percent != lastPercent) {
                        lastPercent = percent
                        manager.notify(NOTIFICATION_ID, notification(title, percent, indeterminate = false))
                        emit(mapOf("type" to "progress", "id" to id, "progress" to p, "stage" to stage))
                    }
                }
                File(outDir, "meta.json").writeText(
                    org.json.JSONObject()
                        .put("id", id)
                        .put("title", title)
                        .put("seconds", result.seconds)
                        .put("created", System.currentTimeMillis())
                        .put(
                            "peaks",
                            org.json.JSONObject().apply {
                                result.peaks.forEach { (stem, p) -> put(stem, org.json.JSONArray(p)) }
                            },
                        )
                        .toString(),
                )
                emit(mapOf("type" to "done", "id" to id, "seconds" to result.seconds))
            } catch (e: SplitException) {
                emit(mapOf("type" to "error", "id" to id, "code" to e.code, "message" to e.message))
            } catch (e: Throwable) {
                outDir.deleteRecursively()
                emit(mapOf("type" to "error", "id" to id, "code" to "unknown", "message" to e.toString()))
            } finally {
                File(input).delete()
                main.post { finish() }
            }
        }, "parchord-split").start()
        return START_NOT_STICKY
    }

    private fun finish() {
        running = false
        current = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun emit(event: Map<String, Any?>) {
        main.post {
            last = event
            listener?.invoke(event)
        }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Splitting songs", NotificationManager.IMPORTANCE_LOW),
            )
        }
    }

    private fun notification(title: String, percent: Int, indeterminate: Boolean): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("Splitting $title")
            .setContentText(if (indeterminate) "Getting ready" else "$percent%")
            .setProgress(100, percent, indeterminate)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .build()
    }

    companion object {
        const val EXTRA_INPUT = "input"
        const val EXTRA_ID = "id"
        const val EXTRA_TITLE = "title"
        private const val CHANNEL = "splitter"
        private const val NOTIFICATION_ID = 4411

        @Volatile
        var running = false
            private set

        @Volatile
        private var current: SplitEngine? = null

        /** The latest event, so the app can catch up after it reopens. */
        @Volatile
        var last: Map<String, Any?>? = null
            private set

        /** Set by MainActivity while Flutter listens. Main thread only. */
        var listener: ((Map<String, Any?>) -> Unit)? = null

        fun cancel() {
            current?.cancelled = true
        }

        fun clearLast() {
            last = null
        }
    }
}
