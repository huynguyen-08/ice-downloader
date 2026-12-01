package com.faltcalt.downloader.engine

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Flutter plugin bridging FaltCalt Downloader's Dart `MediaEngine` contract
 * to `youtubedl-android`, `FFmpeg`, Foreground Service, and MediaStore.
 */
class FaltCaltEnginePlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.NewIntentListener,
    PluginRegistry.RequestPermissionsResultListener,
    PluginRegistry.ActivityResultListener {

    private lateinit var applicationContext: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var progressChannel: EventChannel
    private lateinit var shareIntentChannel: EventChannel

    private var activity: Activity? = null
    private var initialSharedText: String? = null
    private var shareSink: EventChannel.EventSink? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingDirectoryResult: MethodChannel.Result? = null

    private val pluginScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext

        methodChannel = MethodChannel(binding.binaryMessenger, "com.faltcalt.downloader/engine")
        methodChannel.setMethodCallHandler(this)

        progressChannel = EventChannel(binding.binaryMessenger, "com.faltcalt.downloader/progress")
        progressChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                ProgressEventBus.attach(events)
            }

            override fun onCancel(arguments: Any?) {
                ProgressEventBus.attach(null)
            }
        })

        shareIntentChannel = EventChannel(binding.binaryMessenger, "com.faltcalt.downloader/share_intent")
        shareIntentChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                shareSink = events
            }

            override fun onCancel(arguments: Any?) {
                shareSink = null
            }
        })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        progressChannel.setStreamHandler(null)
        shareIntentChannel.setStreamHandler(null)
        ProgressEventBus.attach(null)
        pluginScope.cancel()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "capabilities" -> {
                pluginScope.launch {
                    val caps = withContext(Dispatchers.IO) {
                        YoutubeDlBridge.capabilities(applicationContext)
                    }
                    result.success(caps)
                }
            }

            "checkHealth" -> {
                pluginScope.launch {
                    val health = withContext(Dispatchers.IO) {
                        YoutubeDlBridge.checkHealth(applicationContext)
                    }
                    result.success(health)
                }
            }

            "updateYtDlp" -> {
                val force = call.argument<Boolean>("force") ?: false
                pluginScope.launch {
                    try {
                        val status = withContext(Dispatchers.IO) {
                            YoutubeDlBridge.updateYtDlp(applicationContext, force)
                        }
                        result.success(status)
                    } catch (e: BridgeEngineException) {
                        result.error(
                            e.errorCode,
                            e.userMessage,
                            mapOf("errorCode" to e.errorCode, "stderr" to e.stderr),
                        )
                    } catch (e: Exception) {
                        result.error(
                            "unknown",
                            e.message ?: "Không thể cập nhật yt-dlp.",
                            mapOf("errorCode" to "unknown", "stderr" to e.stackTraceToString()),
                        )
                    }
                }
            }

            "extract" -> {
                val url = call.argument<String>("url")
                val taskId = call.argument<String>("taskId") ?: "extract_${System.currentTimeMillis()}"
                if (url.isNullOrBlank()) {
                    result.error(
                        "invalidUrl",
                        "URL không hợp lệ.",
                        mapOf("errorCode" to "invalidUrl"),
                    )
                    return
                }
                pluginScope.launch {
                    try {
                        val info = withContext(Dispatchers.IO) {
                            YoutubeDlBridge.extract(applicationContext, url, taskId)
                        }
                        result.success(info)
                    } catch (e: BridgeEngineException) {
                        result.error(
                            e.errorCode,
                            e.userMessage,
                            mapOf("errorCode" to e.errorCode, "stderr" to e.stderr),
                        )
                    } catch (e: Exception) {
                        result.error(
                            "unknown",
                            e.message ?: "Lỗi không xác định khi trích xuất metadata.",
                            mapOf("errorCode" to "unknown", "stderr" to e.stackTraceToString()),
                        )
                    }
                }
            }

            "startDownload" -> {
                @Suppress("UNCHECKED_CAST")
                val args = call.arguments as? Map<String, Any?>
                if (args == null) {
                    result.error("invalidArgs", "Thiếu tham số tải xuống.", null)
                    return
                }
                DownloadForegroundService.enqueueDownload(applicationContext, args)
                result.success(null)
            }

            "cancel" -> {
                val taskId = call.argument<String>("taskId")
                if (!taskId.isNullOrBlank()) {
                    DownloadForegroundService.cancelTask(applicationContext, taskId)
                }
                result.success(null)
            }

            "openFile" -> {
                val target = call.argument<String>("uri")
                if (target.isNullOrBlank()) {
                    result.error("invalidArgs", "Thiếu đường dẫn tệp.", null)
                    return
                }
                val uri = Uri.parse(target)
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, applicationContext.contentResolver.getType(uri) ?: "*/*")
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                try {
                    applicationContext.startActivity(Intent.createChooser(intent, "Mở bằng").apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    })
                    result.success(true)
                } catch (e: Exception) {
                    result.error(
                        "openFailed",
                        "Không mở được tệp (có thể đã bị xóa hoặc không có ứng dụng phù hợp).",
                        mapOf("errorCode" to "storageError", "stderr" to e.stackTraceToString()),
                    )
                }
            }

            "notificationsEnabled" -> {
                result.success(NotificationManagerCompat.from(applicationContext).areNotificationsEnabled())
            }

            "requestNotificationPermission" -> {
                val current = activity
                if (Build.VERSION.SDK_INT < 33 || current == null ||
                    ContextCompat.checkSelfPermission(current, Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    result.success(NotificationManagerCompat.from(applicationContext).areNotificationsEnabled())
                    return
                }
                pendingPermissionResult?.success(false)
                pendingPermissionResult = result
                ActivityCompat.requestPermissions(
                    current,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQUEST_NOTIFICATIONS,
                )
            }

            "pickDirectory" -> {
                val current = activity
                if (current == null) {
                    result.error("noActivity", "Ứng dụng chưa sẵn sàng để mở trình chọn thư mục.", null)
                    return
                }
                pendingDirectoryResult?.success(null)
                pendingDirectoryResult = result
                current.startActivityForResult(
                    Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                    ),
                    REQUEST_DIRECTORY,
                )
            }

            "getInitialSharedText" -> {
                val pending = initialSharedText
                initialSharedText = null
                result.success(pending)
            }

            else -> result.notImplemented()
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        attachListeners(binding)
        extractSharedText(binding.activity.intent)?.let { text ->
            initialSharedText = text
        }
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        attachListeners(binding)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        activity = null
    }

    private fun attachListeners(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addOnNewIntentListener(this)
        binding.addRequestPermissionsResultListener(this)
        binding.addActivityResultListener(this)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_NOTIFICATIONS) return false
        pendingPermissionResult?.success(
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED,
        )
        pendingPermissionResult = null
        return true
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_DIRECTORY) return false
        val pending = pendingDirectoryResult ?: return true
        pendingDirectoryResult = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            pending.success(null)
            return true
        }
        applicationContext.contentResolver.takePersistableUriPermission(
            tree,
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        )
        // "primary:Download/Ice" -> "Download/Ice" for display.
        val label = DocumentsContract.getTreeDocumentId(tree).substringAfter(':').ifBlank { "Bộ nhớ trong" }
        pending.success(mapOf("uri" to tree.toString(), "label" to label))
        return true
    }

    companion object {
        private const val REQUEST_NOTIFICATIONS = 4108
        private const val REQUEST_DIRECTORY = 4109
    }

    override fun onNewIntent(intent: Intent): Boolean {
        val shared = extractSharedText(intent) ?: return false
        activity?.setIntent(intent)
        val sink = shareSink
        if (sink != null) {
            sink.success(shared)
        } else {
            initialSharedText = shared
        }
        return true
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            return intent.getStringExtra(Intent.EXTRA_TEXT)
        }
        if (intent.action == Intent.ACTION_VIEW) {
            return intent.dataString
        }
        return null
    }
}
