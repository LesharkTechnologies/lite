package ke.co.ispilo.lite

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private var pendingPickResult: MethodChannel.Result? = null

    private val pickApkLauncher = registerForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri ->
        val result = pendingPickResult
        pendingPickResult = null
        if (uri == null) {
            result?.success(null)
            return@registerForActivityResult
        }
        try {
            val directory = File(cacheDir, "updates").apply { mkdirs() }
            val target = File(directory, "release-${System.currentTimeMillis()}.apk")
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            } ?: throw IllegalStateException("The selected file could not be read")
            result?.success(target.absolutePath)
        } catch (error: Exception) {
            result?.error(
                "pick_failed",
                error.message ?: "Could not read the selected file",
                null,
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ke.co.ispilo.lite/security",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecureScreen" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ke.co.ispilo.lite/app_update",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getVersion" -> {
                    try {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            info.versionCode.toLong()
                        }
                        result.success(
                            mapOf(
                                "versionName" to (info.versionName ?: ""),
                                "versionCode" to code,
                            ),
                        )
                    } catch (error: Exception) {
                        result.error("version_failed", error.message, null)
                    }
                }
                "getCacheDir" -> result.success(cacheDir.absolutePath)
                "pickApk" -> {
                    if (pendingPickResult != null) {
                        result.error("picker_busy", "A file picker is already open", null)
                    } else {
                        pendingPickResult = result
                        try {
                            pickApkLauncher.launch(
                                arrayOf(
                                    "application/vnd.android.package-archive",
                                    "application/octet-stream",
                                ),
                            )
                        } catch (error: Exception) {
                            pendingPickResult = null
                            result.error("picker_failed", error.message, null)
                        }
                    }
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("invalid_path", "Update file path is required", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val root = File(cacheDir, "updates").canonicalFile
                        val file = File(path).canonicalFile
                        if (!file.path.startsWith(root.path + File.separator)) {
                            result.error("invalid_path", "Update file is outside app storage", null)
                            return@setMethodCallHandler
                        }
                        val uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            file,
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(intent)
                        result.success(null)
                    } catch (error: ActivityNotFoundException) {
                        result.error(
                            "installer_missing",
                            "This device has no package installer available",
                            null,
                        )
                    } catch (error: Exception) {
                        result.error(
                            "install_failed",
                            error.message ?: "Could not open the installer",
                            null,
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ke.co.ispilo.lite/external_url",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openUrl" -> {
                    val rawUrl = call.argument<String>("url")?.trim()
                    if (rawUrl.isNullOrEmpty() ||
                        (!rawUrl.startsWith("https://") && !rawUrl.startsWith("http://"))
                    ) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
