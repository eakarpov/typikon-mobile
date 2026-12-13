package su.typikon.typikon

import android.content.ActivityNotFoundException;
import android.content.ContentValues;
import android.content.Context;
import android.os.Build;
import android.os.Environment;
import android.provider.MediaStore;
import android.util.Base64;
import android.widget.Toast;
import android.content.Intent;
import android.net.Uri;
import android.view.WindowManager
import androidx.annotation.NonNull

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.URL
import javax.net.ssl.HttpsURLConnection

class MainActivity: FlutterActivity() {
    private val CHANNEL = "su.typikon.typikon/utils"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler {
                call, result ->
            if (call.method == "getAppVersion") {
                try {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    result.success(info.versionName)
                } catch (error: Exception) {
                    result.error("UNAVAILABLE", "Cannot read app version.", null)
                }
            } else if (call.method == "diagnoseHttps") {
                // Public endpoint only, using normal certificate/hostname checks.
                Thread {
                    var connection: HttpsURLConnection? = null
                    val report = try {
                        connection = URL("https://www.typikon.info/api/health")
                            .openConnection() as HttpsURLConnection
                        connection.connectTimeout = 8000
                        connection.readTimeout = 8000
                        connection.useCaches = false
                        connection.setRequestProperty("Cache-Control", "no-cache")
                        val status = connection.responseCode
                        mapOf<String, Any>(
                            "status" to status,
                            "cipher" to connection.cipherSuite,
                        )
                    } catch (error: Exception) {
                        mapOf<String, Any>("error" to
                            generateSequence<Throwable>(error) { it.cause }
                                .take(4).joinToString(" <- ") {
                                    "${it.javaClass.simpleName}: ${it.message}"
                                })
                    } finally {
                        connection?.disconnect()
                    }
                    runOnUiThread { result.success(report) }
                }.start()
            } else if (call.method == "printPersonalBook") {
                val html = call.arguments as? String
                if (html == null || html.length > 16 * 1024 * 1024) {
                    result.error("INVALID", "Invalid print document", null)
                } else {
                    val webView = android.webkit.WebView(this)
                    webView.settings.javaScriptEnabled = false
                    webView.settings.blockNetworkLoads = true
                    webView.settings.allowFileAccess = false
                    var started = false
                    webView.webViewClient = object : android.webkit.WebViewClient() {
                        override fun onPageFinished(view: android.webkit.WebView, url: String) {
                            if (started) return
                            started = true
                            val adapter = view.createPrintDocumentAdapter("Помянник")
                            val managed = object : android.print.PrintDocumentAdapter() {
                                override fun onStart() = adapter.onStart()
                                override fun onLayout(old: android.print.PrintAttributes?, next: android.print.PrintAttributes, signal: android.os.CancellationSignal, callback: LayoutResultCallback, extras: android.os.Bundle?) = adapter.onLayout(old, next, signal, callback, extras)
                                override fun onWrite(pages: Array<android.print.PageRange>, destination: android.os.ParcelFileDescriptor, signal: android.os.CancellationSignal, callback: WriteResultCallback) = adapter.onWrite(pages, destination, signal, callback)
                                override fun onFinish() { adapter.onFinish(); view.destroy() }
                            }
                            try {
                                (getSystemService(Context.PRINT_SERVICE) as android.print.PrintManager).print("Личный помянник", managed, null)
                                result.success(true)
                            } catch (error: Exception) {
                                view.destroy()
                                result.error("PRINT", "Не удалось открыть печать", null)
                            }
                        }
                    }
                    webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
                }
            } else if (call.method == "persistConfessionStorage") {
                // The secure storage plugin writes with apply(). A commit on
                // each of the same files waits for the pending disk writes.
                Thread {
                    val files = listOf(
                        "confession_private",
                        "FlutterSecureKeyStorage:confession_private",
                        "FlutterSecureStorageConfiguration:confession_private"
                    )
                    val saved = try {
                        files.map { name ->
                            applicationContext.getSharedPreferences(name, Context.MODE_PRIVATE)
                                .edit().commit()
                        }.all { it }
                    } catch (_: Exception) {
                        false
                    }
                    runOnUiThread {
                        if (saved) result.success(null)
                        else result.error("WRITE_FAILED", "Could not persist private storage.", null)
                    }
                }.start()
            } else if (call.method == "setKeepScreenOn") {
                if (call.arguments == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            } else if (call.method == "openFile") {
                val list = call.arguments as List<String>?
                if (list != null && !list.isEmpty()) {
                    val batteryLevel = openFile(list.get(0) as String?, list.get(1) as String?)
                    result.success(true)
                } else {
                    result.error("UNAVAILABLE", "Cannot call this.", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
    fun openFile(contentUriString: String?, mimeType: String?) {
        val contentUri: Uri = Uri.parse(contentUriString)

        val intent: Intent = Intent(Intent.ACTION_VIEW)
        intent.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        intent.addCategory("android.intent.category.DEFAULT")
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.setDataAndType(contentUri, mimeType)
        try {
            this.context.startActivity(intent)
        } catch (e: ActivityNotFoundException) {
            Toast.makeText(this.context, "Нечем открыть файл.", Toast.LENGTH_LONG).show()
        }
    }
}
