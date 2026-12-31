package app.qiangqiang.qiangqiang

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

// Use the Android document picker, so no broad storage permission is required.
class MainActivity : FlutterActivity() {
    private companion object {
        const val PICK_READ = 7130
        const val PICK_WRITE = 7131
        const val LIMIT = 16 * 1024 * 1024
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val photos = BodyPhotos(this, worker)
    private var pending: MethodChannel.Result? = null
    private var output: String? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        Updates(this, worker).register(engine)
        photos.register(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "qiangqiang/backup")
            .setMethodCallHandler { call, result ->
                if (pending != null) {
                    result.error("busy", "Picker active", null)
                    return@setMethodCallHandler
                }
                val writing = when (call.method) {
                    "export" -> true
                    "import" -> false
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                val intent = Intent(if (writing) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                intent.type = if (writing) "application/json" else "*/*"
                if (writing) {
                    output = call.argument<String>("text")
                    if (output.orEmpty().toByteArray().size > LIMIT) {
                        output = null
                        result.error("size", "Backup too large", null)
                        return@setMethodCallHandler
                    }
                    intent.putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                }
                pending = result
                try {
                    startActivityForResult(intent, if (writing) PICK_WRITE else PICK_READ)
                } catch (_: Exception) {
                    output = null
                    pending = null
                    result.error("picker", "Picker unavailable", null)
                }
            }
    }

    @Deprecated("Document picker callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (photos.onResult(requestCode, resultCode, data)) return
        if (requestCode != PICK_READ && requestCode != PICK_WRITE) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val reply = pending ?: return
        val text = output
        pending = null
        output = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            reply.success(null)
            return
        }
        worker.execute {
            try {
                val value: Any = if (requestCode == PICK_WRITE) {
                    checkNotNull(contentResolver.openOutputStream(uri, "wt")).use {
                        it.write(checkNotNull(text).toByteArray())
                    }
                    true
                } else {
                    checkNotNull(contentResolver.openInputStream(uri)).use { stream ->
                        val bytes = ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        while (true) {
                            val count = stream.read(buffer)
                            if (count < 0) break
                            if (bytes.size() + count > LIMIT) {
                                runOnUiThread { reply.error("size", "File too large", null) }
                                return@execute
                            }
                            bytes.write(buffer, 0, count)
                        }
                        bytes.toString("UTF-8")
                    }
                }
                runOnUiThread { reply.success(value) }
            } catch (_: Exception) {
                runOnUiThread { reply.error("io", "Cannot access document", null) }
            }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
