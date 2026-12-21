package app.qiangqiang.qiangqiang

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.ByteArrayInputStream
import java.security.Signature
import java.security.cert.CertificateFactory
import java.util.concurrent.ExecutorService

internal class Updates(private val app: Activity, private val worker: ExecutorService) {
    private val prefs = app.getSharedPreferences("updates", Context.MODE_PRIVATE)
    private val dir = File(app.cacheDir, "updates")
    private val installed = File(app.applicationInfo.sourceDir)
    private val apk = File(dir, "ready/update.apk")

    // Pin the release metadata to the signing identity of this installed build.
    @Suppress("DEPRECATION")
    private fun verify(payload: ByteArray, signature: ByteArray): Boolean {
        val info = app.packageManager.getPackageInfo(app.packageName, PackageManager.GET_SIGNATURES)
        val bytes = checkNotNull(info.signatures).single().toByteArray()
        val cert = CertificateFactory.getInstance("X.509").generateCertificate(ByteArrayInputStream(bytes))
        return Signature.getInstance("SHA256withRSA").run {
            initVerify(cert)
            update(payload)
            verify(signature)
        }
    }

    private fun wifi(): Boolean {
        val cm = app.getSystemService(ConnectivityManager::class.java)
        val network = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
        return network.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
            network.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    }

    private fun install(): Boolean {
        val pm = app.packageManager
        if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
            app.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${app.packageName}")))
            return false
        }
        val uri = FileProvider.getUriForFile(app, "${app.packageName}.updates", apk)
        app.startActivity(Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        return true
    }

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "qiangqiang/updates")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "read" -> result.success(mapOf(
                            "automatic" to prefs.getBoolean("automatic", true),
                            "wifiOnly" to prefs.getBoolean("wifiOnly", false),
                            "lastAttempt" to prefs.getString("lastAttempt", null),
                            "skipped" to prefs.getString("skipped", null),
                            "dir" to dir.absolutePath, "installed" to installed.absolutePath
                        ))
                        "automatic", "wifiOnly" -> {
                            prefs.edit().putBoolean(call.method, call.arguments as Boolean).apply()
                            result.success(null)
                        }
                        "lastAttempt", "skipped" -> {
                            prefs.edit().putString(call.method, call.arguments as String).apply()
                            result.success(null)
                        }
                        "wifi" -> result.success(wifi())
                        "verify" -> result.success(verify(checkNotNull(call.argument("payload")),checkNotNull(call.argument("signature"))))
                        "install" -> result.success(install())
                        "merge" -> {
                            val size = (call.arguments as Number).toLong()
                            worker.execute {
                                try {
                                    Bsdiff.apply(installed, File(dir,"patch.bin"), File(dir,"incoming.apk"), size)
                                    app.runOnUiThread { result.success(null) }
                                } catch (_: Exception) {
                                    app.runOnUiThread { result.error("merge","Patch failed",null) }
                                }
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("update","Update operation failed",null)
                }
            }
    }
}
