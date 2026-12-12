package com.parchord.parchord

import android.content.Context
import android.os.Handler
import android.os.Looper
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Downloads the splitter model once, inside the app, and checks it.
 *
 * The file is HT-Demucs (MIT) in ONNX with fp16 weights. A broken download
 * picks up where it stopped. The checksum makes sure the file is exactly the
 * one CI checked (.github/workflows/splitter-model.yml).
 */
class ModelStore(context: Context) {
    private val dir = File(context.filesDir, "models")
    val file = File(dir, "htdemucs.onnx")
    private val part = File(dir, "htdemucs.onnx.part")
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var worker: Thread? = null

    @Volatile
    private var stop = false

    val ready get() = file.exists() && file.length() == SIZE
    val downloading get() = worker?.isAlive == true

    fun status(): Map<String, Any?> = mapOf(
        "ready" to ready,
        "downloading" to downloading,
        "received" to if (ready) SIZE else (if (part.exists()) part.length() else 0L),
        "total" to SIZE,
    )

    /** Events go to [emit] on the main thread. */
    fun download(emit: (Map<String, Any?>) -> Unit) {
        if (ready || downloading) return
        stop = false
        val thread = Thread({
            try {
                fetch(emit)
                post(emit, mapOf("type" to "modelReady"))
            } catch (e: StoppedException) {
                post(emit, mapOf("type" to "modelStopped"))
            } catch (e: Exception) {
                post(emit, mapOf("type" to "modelError", "message" to (e.message ?: e.toString())))
            }
        }, "parchord-model")
        worker = thread
        thread.start()
    }

    fun cancel() {
        stop = true
    }

    fun delete() {
        cancel()
        worker?.join(2000)
        file.delete()
        part.delete()
    }

    private class StoppedException : Exception()

    private fun fetch(emit: (Map<String, Any?>) -> Unit) {
        dir.mkdirs()
        var have = if (part.exists()) part.length() else 0L
        if (have > SIZE) {
            part.delete()
            have = 0
        }
        if (have < SIZE) {
            val conn = (URL(URL_STRING).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 20_000
                readTimeout = 30_000
                if (have > 0) setRequestProperty("Range", "bytes=$have-")
            }
            try {
                val code = conn.responseCode
                val append = code == HttpURLConnection.HTTP_PARTIAL && have > 0
                if (code != HttpURLConnection.HTTP_OK && code != HttpURLConnection.HTTP_PARTIAL) {
                    throw Exception("The download server answered $code")
                }
                if (!append) have = 0
                conn.inputStream.use { input ->
                    FileOutputStream(part, append).use { out ->
                        val buf = ByteArray(1 shl 16)
                        var lastSent = 0L
                        while (true) {
                            if (stop) throw StoppedException()
                            val n = input.read(buf)
                            if (n < 0) break
                            out.write(buf, 0, n)
                            have += n
                            val now = System.currentTimeMillis()
                            if (now - lastSent > 250) {
                                lastSent = now
                                post(emit, mapOf("type" to "model", "received" to have, "total" to SIZE))
                            }
                        }
                    }
                }
            } finally {
                conn.disconnect()
            }
        }
        if (part.length() != SIZE) {
            throw Exception("The download stopped early. Try again to pick up where it left off.")
        }
        post(emit, mapOf("type" to "modelChecking"))
        if (sha256(part) != SHA256) {
            part.delete()
            throw Exception("The downloaded file didn't match. Try again.")
        }
        if (!part.renameTo(file)) throw Exception("Couldn't save the model")
    }

    private fun sha256(f: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { input ->
            val buf = ByteArray(1 shl 16)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun post(emit: (Map<String, Any?>) -> Unit, event: Map<String, Any?>) {
        main.post { emit(event) }
    }

    companion object {
        const val URL_STRING =
            "https://huggingface.co/StemSplitio/htdemucs-onnx/resolve/main/htdemucs_fp16weights.onnx"
        const val SIZE = 165612636L
        const val SHA256 = "d05c269d0178d2a72ad484b10b11dd370193fc923201c3b27a99f848745db70a"
    }
}
