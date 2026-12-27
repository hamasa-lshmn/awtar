package com.hamasalshmn.awtar

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Two things behind one channel, `awtar/decode`:
 *
 * pickAudio()                -> opens the system document picker, copies the chosen file into the
 *                               app's cache, returns its path (or null if the user cancels)
 * decodePcm(path, targetRate)-> mono float PCM decoded by Android's own MediaCodec
 * describe(path)             -> mime, sample rate, channels, duration
 *
 * No third-party picker plugin: this is the platform's own ACTION_OPEN_DOCUMENT, so there is no
 * extra dependency and no storage permission to ask for.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "awtar/decode"

    // The player's own choices (which key or maqam a song is read in) live in one small JSON file
    // in the app's private directory. No database, no plugin, no permission.
    private val stateChannelName = "awtar/state"

    // A picture the app painted itself, saved where the player can find it. No share plugin and no
    // storage permission: MediaStore from Android 10, the app's own pictures folder before that.
    private val exportChannelName = "awtar/export"
    private val pickRequest = 4711
    private var pendingPick: MethodChannel.Result? = null

    // Separate executors so a long audio decode never stalls state reads/writes or exports.
    private val decodeWorker = Executors.newSingleThreadExecutor()
    private val stateWorker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    companion object {
        private const val MAX_PICKED_FILES = 10
        private const val MAX_PICKED_BYTES = 150L * 1024 * 1024 // 150 MB
    }

    override fun onDestroy() {
        decodeWorker.shutdownNow()
        stateWorker.shutdownNow()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickAudio" -> openPicker(result, "audio/*")
                    "pickFile" -> openPicker(result, "*/*")
                    "decodePcm" -> {
                        val path = call.argument<String>("path")
                        val rate = call.argument<Int>("targetRate") ?: 22050
                        if (path == null) {
                            result.error("no_path", "no file path given", null)
                            return@setMethodCallHandler
                        }
                        decodeWorker.execute {
                            try {
                                val pcm = AudioDecoder.decodeToMono(path, rate)
                                main.post { result.success(pcm) }
                            } catch (oom: OutOfMemoryError) {
                                main.post {
                                    result.error("out_of_memory", "file is too large for device memory", null)
                                }
                            } catch (t: Throwable) {
                                main.post { result.error("decode_failed", t.message ?: "decode failed", null) }
                            }
                        }
                    }
                    "describe" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("no_path", "no file path given", null)
                            return@setMethodCallHandler
                        }
                        decodeWorker.execute {
                            try {
                                val info = AudioDecoder.describe(path)
                                main.post { result.success(info) }
                            } catch (t: Throwable) {
                                main.post { result.error("describe_failed", t.message ?: "describe failed", null) }
                            }
                        }
                    }
                    "openSettings" -> {
                        // the tuner's refusal sentence offers this: the only way back once the
                        // microphone has been denied for good
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            intent.data = Uri.parse("package:$packageName")
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("no_settings", e.message ?: "cannot open settings", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, stateChannelName)
            .setMethodCallHandler { call, result ->
                val key = call.argument<String>("key")
                if (key == null) {
                    result.error("no_key", "no key given", null)
                    return@setMethodCallHandler
                }
                stateWorker.execute {
                    try {
                        val file = File(filesDir, "awtar-state.json")
                        val json = readStateJson(file)
                        when (call.method) {
                            "load" -> main.post {
                                result.success(if (json.has(key)) json.getString(key) else null)
                            }
                            "save" -> {
                                json.put(key, call.argument<String>("value") ?: "")
                                writeStateAtomically(file, json.toString())
                                main.post { result.success(true) }
                            }
                            "remove" -> {
                                json.remove(key)
                                writeStateAtomically(file, json.toString())
                                main.post { result.success(true) }
                            }
                            else -> main.post { result.notImplemented() }
                        }
                    } catch (t: Throwable) {
                        main.post { result.error("state_failed", t.message ?: "state failed", null) }
                    }
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, exportChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveFile") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name") ?: "awtar.png"
                val mime = call.argument<String>("mime") ?: "image/png"
                if (bytes == null) {
                    result.error("no_bytes", "no image bytes given", null)
                    return@setMethodCallHandler
                }
                stateWorker.execute {
                    try {
                        val saved = saveFile(bytes, name, mime)
                        main.post { result.success(saved) }
                    } catch (oom: OutOfMemoryError) {
                        main.post {
                            result.error("out_of_memory", "file is too large to save", null)
                        }
                    } catch (t: Throwable) {
                        main.post { result.error("export_failed", t.message ?: "could not save the file", null) }
                    }
                }
            }
    }

    private fun readStateJson(file: File): JSONObject {
        if (!file.exists() || file.length() == 0L) return JSONObject()
        return try {
            JSONObject(file.readText())
        } catch (_: Exception) {
            // Recover cleanly if a previous crash left corrupt JSON on disk.
            try {
                file.delete()
            } catch (_: Exception) {
            }
            JSONObject()
        }
    }

    private fun writeStateAtomically(target: File, content: String) {
        val tmp = File(target.parentFile, "${target.name}.tmp")
        tmp.writeText(content)
        if (!tmp.renameTo(target)) {
            target.writeText(content)
            tmp.delete()
        }
    }

    private fun openPicker(result: MethodChannel.Result, mime: String) {
        if (pendingPick != null) {
            result.error("busy", "a picker is already open", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            if (mime == "audio/*") {
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("audio/*", "application/ogg", "application/octet-stream"))
            } else {
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                    "application/vnd.recordare.musicxml+xml",
                    "application/xml", "text/xml", "audio/midi", "audio/x-midi",
                    "application/octet-stream", "*/*"))
            }
        }
        try {
            startActivityForResult(intent, pickRequest)
        } catch (e: Exception) {
            pendingPick = null
            result.error("no_picker", e.message ?: "no document picker", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pickRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick
        pendingPick = null
        val uri: Uri? = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result?.success(null)
            return
        }
        decodeWorker.execute {
            try {
                // The picked name can be anything: Arabic, spaces, dots in the middle. Keep the
                // original extension at the END of a name we build ourselves, so anything that
                // sniffs the format from the path still works.
                val original = displayName(uri) ?: "picked-audio"
                val ext = original.substringAfterLast('.', "").lowercase().filter { it.isLetterOrDigit() }
                val base = original.substringBeforeLast('.', original)
                    .replace(Regex("[^\\p{L}\\p{N}]+"), "_")
                    .take(40)
                    .ifBlank { "audio" }
                val safeExt = if (ext.isNotEmpty() && ext.length <= 5) ext else "bin"
                // named by the file, not by the moment it was picked: the chord corrections and the key
                // override are stored against the path, so the same file opened again has to land on the
                // same name or the player's fixes are lost every time he reopens it.
                val length = try {
                    contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1L
                } catch (_: Exception) {
                    -1L
                }
                val out: File
                if (length >= 0L) {
                    out = File(cacheDir, "picked-$length-$base.$safeExt")
                    contentResolver.openInputStream(uri)?.use { input ->
                        out.outputStream().use { output -> input.copyTo(output) }
                    } ?: throw IllegalStateException("cannot open the chosen file")
                } else {
                    // When the provider does not report a byte length, hash the content while copying
                    // so distinct files never collide and reopening the same file maps deterministically.
                    val tmp = File.createTempFile("picked-tmp-", ".$safeExt", cacheDir)
                    val digest = MessageDigest.getInstance("SHA-256")
                    try {
                        contentResolver.openInputStream(uri)?.use { input ->
                            tmp.outputStream().use { output ->
                                val buf = ByteArray(16 * 1024)
                                while (true) {
                                    val n = input.read(buf)
                                    if (n <= 0) break
                                    digest.update(buf, 0, n)
                                    output.write(buf, 0, n)
                                }
                            }
                        } ?: throw IllegalStateException("cannot open the chosen file")
                        val hash = digest.digest().take(6).joinToString("") { "%02x".format(it) }
                        val target = File(cacheDir, "picked-h$hash-$base.$safeExt")
                        if (target.exists()) target.delete()
                        if (!tmp.renameTo(target)) {
                            tmp.copyTo(target, overwrite = true)
                            tmp.delete()
                        }
                        out = target
                    } catch (t: Throwable) {
                        tmp.delete()
                        throw t
                    }
                }
                out.setLastModified(System.currentTimeMillis())
                evictPickedCache(out)
                main.post {
                    result?.success(mapOf(
                        "path" to out.absolutePath,
                        "name" to original,
                        "extension" to safeExt,
                    ))
                }
            } catch (oom: OutOfMemoryError) {
                main.post { result?.error("out_of_memory", "file is too large to read", null) }
            } catch (t: Throwable) {
                main.post { result?.error("copy_failed", t.message ?: "could not read the file", null) }
            }
        }
    }

    private fun evictPickedCache(keep: File) {
        val picked = cacheDir.listFiles { f ->
            f.isFile && f.name.startsWith("picked-") && f.absolutePath != keep.absolutePath
        }?.sortedByDescending { it.lastModified() } ?: return
        var keptCount = 1 // counting `keep`
        var keptBytes = keep.length()
        for (file in picked) {
            val size = file.length()
            if (keptCount >= MAX_PICKED_FILES || keptBytes + size > MAX_PICKED_BYTES) {
                file.delete()
            } else {
                keptCount++
                keptBytes += size
            }
        }
    }

    /** Writes the file where the player will find it, and says where it went. */
    private fun saveFile(bytes: ByteArray, name: String, mime: String): Map<String, Any?> {
        val safeName = File(name).name.ifBlank { "awtar" }
        val document = mime == "application/pdf"
        val folder = if (document) "Download/Awtar" else "Pictures/Awtar"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val collection = if (document) {
                MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(collection, values)
                ?: throw IllegalStateException("could not create the file")
            try {
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IllegalStateException("could not write the file")
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
            } catch (t: Throwable) {
                try {
                    contentResolver.delete(uri, null, null)
                } catch (_: Exception) {
                }
                throw t
            }
            return mapOf("uri" to uri.toString(), "name" to safeName, "folder" to folder)
        }
        val base = getExternalFilesDir(
            if (document) Environment.DIRECTORY_DOWNLOADS else Environment.DIRECTORY_PICTURES
        ) ?: filesDir
        val dir = File(base, "Awtar")
        if (!dir.exists()) dir.mkdirs()
        val out = File(dir, safeName)
        out.writeBytes(bytes)
        return mapOf("uri" to out.absolutePath, "name" to safeName, "folder" to "Android/data/.../${dir.name}")
    }

    private fun displayName(uri: Uri): String? {
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (index >= 0 && cursor.moveToFirst()) return cursor.getString(index)
        }
        return uri.lastPathSegment
    }
}
