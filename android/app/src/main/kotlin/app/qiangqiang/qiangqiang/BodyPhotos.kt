package app.qiangqiang.qiangqiang

import android.app.Activity
import android.content.Intent
import android.graphics.BitmapFactory
import android.media.ExifInterface
import android.net.Uri
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ExecutorService

// Only read documents explicitly selected by the user. Keep unfinished copies
// outside the album until the user confirms the date.
class BodyPhotos(private val app: Activity, private val worker: ExecutorService) {
    private companion object {
        const val PICK = 7132
        const val MAX_BYTES = 64 * 1024 * 1024
    }
    private var pending: MethodChannel.Result? = null
    private val staging get() = File(app.cacheDir, "photo-import")

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "qiangqiang/photos")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "directory" -> result.success(File(app.filesDir, "body-photos").absolutePath)
                    "pick" -> {
                        if (pending != null) {
                            result.error("busy", "Picker active", null)
                            return@setMethodCallHandler
                        }
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("image/*")
                            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                        pending = result
                        try {
                            app.startActivityForResult(intent, PICK)
                        } catch (_: Exception) {
                            pending = null
                            result.error("picker", "Picker unavailable", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        worker.execute { staging.listFiles()?.forEach { it.delete() } }
    }

    fun onResult(code: Int, status: Int, data: Intent?): Boolean {
        if (code != PICK) return false
        val reply = pending ?: return true
        pending = null
        if (status != Activity.RESULT_OK || data == null) {
            reply.success(null)
            return true
        }
        val uris = mutableSetOf<Uri>()
        data.data?.let { uris.add(it) }
        data.clipData?.let { items ->
            for (i in 0 until items.itemCount) items.getItemAt(i).uri?.let { uris.add(it) }
        }
        if (uris.isEmpty() || uris.size > 30) {
            reply.error("count", "Choose 1-30 photos", null)
            return true
        }
        worker.execute {
            val files = mutableListOf<File>()
            try {
                check(staging.isDirectory || staging.mkdirs())
                for (uri in uris) files.add(copy(uri))
                app.runOnUiThread { reply.success(files.map { it.absolutePath }) }
            } catch (_: Exception) {
                files.forEach { it.delete() }
                app.runOnUiThread { reply.error("io", "Photo import failed", null) }
            }
        }
        return true
    }

    private fun copy(uri: Uri): File {
        require(uri.scheme == "content")
        val tmp = File.createTempFile("photo", ".tmp", staging)
        try {
            checkNotNull(app.contentResolver.openInputStream(uri)).use { input ->
                tmp.outputStream().buffered().use { output ->
                    val buffer = ByteArray(65536)
                    var total = 0
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        total += n
                        require(total <= MAX_BYTES)
                        output.write(buffer, 0, n)
                    }
                }
            }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(tmp.path, bounds)
            require(bounds.outWidth > 0 && bounds.outHeight > 0)
            val exif = runCatching { ExifInterface(tmp.path) }.getOrNull()
            val rotated = exif?.getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) in 5..8
            val width = if (rotated) bounds.outHeight else bounds.outWidth
            val height = if (rotated) bounds.outWidth else bounds.outHeight
            val capture = captureTime(uri, exif)
            val name = "${capture}_${System.currentTimeMillis()}_${width}x${height}_${UUID.randomUUID()}.img"
            val ready = File(staging, name)
            check(tmp.renameTo(ready))
            return ready
        } finally {
            tmp.delete()
        }
    }

    private fun captureTime(uri: Uri, exif: ExifInterface?): Long {
        val date = exif?.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
            ?: exif?.getAttribute(ExifInterface.TAG_DATETIME)
        if (date != null) {
            val time = runCatching {
                SimpleDateFormat("yyyy:MM:dd HH:mm:ss", Locale.US).apply {
                    isLenient = false
                }.parse(date)?.time
            }.getOrNull()
            if (time != null && time > 0) return time
        }
        val taken = runCatching {
            app.contentResolver.query(uri, arrayOf(MediaStore.Images.Media.DATE_TAKEN), null, null, null)
                ?.use { if (it.moveToFirst()) it.getLong(0) else null }
        }.getOrNull()
        return taken?.takeIf { it > 0 } ?: System.currentTimeMillis()
    }
}
