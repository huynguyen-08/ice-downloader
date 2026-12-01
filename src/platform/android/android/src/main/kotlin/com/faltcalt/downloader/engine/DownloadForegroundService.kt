package com.faltcalt.downloader.engine

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.net.Uri
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.util.concurrent.ConcurrentHashMap

/**
 * Keeps active media downloads alive in the background with a progress notification
 * and an inline Cancel action compatible with Android 8–17.
 */
class DownloadForegroundService : Service() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val activeJobs = ConcurrentHashMap<String, Job>()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_CANCEL_TASK -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID)
                if (!taskId.isNullOrBlank()) {
                    YoutubeDlBridge.cancel(taskId)
                    activeJobs.remove(taskId)?.cancel()
                    ProgressEventBus.emitError(taskId, "canceled", t("Tác vụ đã được hủy.", "Task canceled."))
                    stopSelfIfIdle()
                }
                return START_NOT_STICKY
            }

            ACTION_ENQUEUE_TASK -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: return START_NOT_STICKY
                val args = pendingPayloads.remove(taskId) ?: return START_NOT_STICKY
                english = args["lang"] == "en"
                ensureNotificationChannel() // re-applies channel names in the chosen language
                val title = (args["title"] as? String) ?: t("Đang tải media...", "Downloading media...")

                val notification = buildNotification(
                    taskId = taskId,
                    title = title,
                    statusText = t("Đang chuẩn bị...", "Preparing..."),
                    progressPercent = -1,
                )
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                    )
                } else {
                    startForeground(NOTIFICATION_ID, notification)
                }

                val job = serviceScope.launch {
                    runTask(taskId, title, args)
                }
                activeJobs[taskId] = job
            }
        }
        return START_NOT_STICKY
    }

    private fun runTask(taskId: String, title: String, args: Map<String, Any?>) {
        val notify = args["notify"] as? Boolean ?: true
        try {
            var lastNotificationUpdateMs = 0L
            val stagedFiles = YoutubeDlBridge.executeDownload(
                context = applicationContext,
                args = args,
            ) { stage, fraction, etaSeconds, line ->
                ProgressEventBus.emitProgress(
                    mapOf(
                        "eventType" to "progress",
                        "taskId" to taskId,
                        "stage" to stage,
                        "fraction" to fraction,
                        "etaSeconds" to etaSeconds,
                        "statusLine" to line,
                    ),
                )

                val now = System.currentTimeMillis()
                if (now - lastNotificationUpdateMs >= 450L) {
                    lastNotificationUpdateMs = now
                    val pct = fraction?.let { (it * 100.0).toInt().coerceIn(0, 100) } ?: -1
                    val stageLabel = when (stage) {
                        "merging" -> t("Đang ghép luồng FFmpeg...", "Merging streams (FFmpeg)...")
                        "converting" -> t("Đang chuyển mã...", "Converting...")
                        "finalizing" -> t("Đang hoàn tất...", "Finishing...")
                        else -> if (pct >= 0) t("Đang tải $pct%", "Downloading $pct%") else t("Đang tải...", "Downloading...")
                    }
                    updateNotification(taskId, title, stageLabel, pct)
                }
            }

            ProgressEventBus.emitProgress(
                mapOf(
                    "eventType" to "progress",
                    "taskId" to taskId,
                    "stage" to "finalizing",
                    "fraction" to 0.99,
                    "statusLine" to t("Đang lưu tệp...", "Saving file..."),
                ),
            )

            val totalBytes = stagedFiles.sumOf { it.length() }
            val treeUri = args["outputTreeUri"] as? String
            val exportedUris = try {
                stagedFiles.map { MediaStoreExporter.export(applicationContext, it, treeUri) }
            } finally {
                stagedFiles.firstOrNull()?.parentFile?.deleteRecursively()
            }

            ProgressEventBus.emitProgress(
                mapOf(
                    "eventType" to "progress",
                    "taskId" to taskId,
                    "stage" to "completed",
                    "fraction" to 1.0,
                    "outputFilePath" to exportedUris.first(),
                    "downloadedBytes" to totalBytes,
                    "totalBytes" to totalBytes,
                    "statusLine" to t("Hoàn tất (${exportedUris.size} tệp)", "Done (${exportedUris.size} files)"),
                ),
            )
            if (notify) {
                val label = if (exportedUris.size > 1) t("${exportedUris.size} tệp · $title", "${exportedUris.size} files · $title") else title
                postResultNotification(taskId, t("Đã tải xong", "Download complete"), label, exportedUris.first())
            }
        } catch (e: BridgeEngineException) {
            ProgressEventBus.emitError(taskId, e.errorCode, e.userMessage, e.stderr)
            if (notify && e.errorCode != "canceled") {
                postResultNotification(
                    taskId,
                    t("Tải thất bại", "Download failed"),
                    // Engine messages are Vietnamese; English users get the title + "see Details".
                    t("$title · ${e.userMessage}", "$title · Open the app for details"),
                    null,
                )
            }
        } catch (e: Exception) {
            ProgressEventBus.emitError(
                taskId,
                "unknown",
                e.message ?: "Lỗi không xác định khi tải xuống.",
                e.stackTraceToString(),
            )
            if (notify) postResultNotification(taskId, t("Tải thất bại", "Download failed"), title, null)
        } finally {
            activeJobs.remove(taskId)
            stopSelfIfIdle()
        }
    }

    /** Completion/failure notification; tapping a finished one opens the file. */
    private fun postResultNotification(taskId: String, heading: String, text: String, outputUri: String?) {
        if (!NotificationManagerCompat.from(this).areNotificationsEnabled()) return
        val tapIntent = if (outputUri != null) {
            Intent(Intent.ACTION_VIEW).apply {
                val uri = Uri.parse(outputUri)
                setDataAndType(uri, contentResolver.getType(uri) ?: "*/*")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        } else {
            packageManager.getLaunchIntentForPackage(packageName)
        }
        val pending = tapIntent?.let {
            PendingIntent.getActivity(
                this,
                taskId.hashCode(),
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
        val notification = NotificationCompat.Builder(this, RESULT_CHANNEL_ID)
            .setSmallIcon(
                if (outputUri != null) android.R.drawable.stat_sys_download_done else android.R.drawable.stat_notify_error,
            )
            .setContentTitle(heading)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()
        try {
            NotificationManagerCompat.from(this).notify(taskId.hashCode(), notification)
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS was revoked between the check and the call.
        }
    }

    private fun t(vi: String, en: String): String = if (english) en else vi

    private fun stopSelfIfIdle() {
        if (activeJobs.isEmpty()) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                t("Tải xuống media", "Media downloads"),
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = t("Hiển thị tiến độ tải xuống của Ice Downloader", "Shows Ice Downloader download progress")
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
            manager.createNotificationChannel(
                NotificationChannel(
                    RESULT_CHANNEL_ID,
                    t("Kết quả tải xuống", "Download results"),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply { description = t("Báo khi tải xong hoặc thất bại", "Tells you when a download finishes or fails") },
            )
        }
    }

    private fun updateNotification(
        taskId: String,
        title: String,
        statusText: String,
        progressPercent: Int,
    ) {
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(
            NOTIFICATION_ID,
            buildNotification(taskId, title, statusText, progressPercent),
        )
    }

    private fun buildNotification(
        taskId: String,
        title: String,
        statusText: String,
        progressPercent: Int,
    ): Notification {
        val cancelIntent = Intent(this, DownloadForegroundService::class.java).apply {
            action = ACTION_CANCEL_TASK
            putExtra(EXTRA_TASK_ID, taskId)
        }
        val cancelPendingIntent = PendingIntent.getService(
            this,
            taskId.hashCode(),
            cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(statusText)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setProgress(100, progressPercent.coerceAtLeast(0), progressPercent < 0)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, t("Hủy", "Cancel"), cancelPendingIntent)
            .build()
    }

    override fun onDestroy() {
        super.onDestroy()
        serviceScope.cancel()
    }

    companion object {
        private const val CHANNEL_ID = "faltcalt_downloads"
        private const val RESULT_CHANNEL_ID = "ice_download_results"
        private const val NOTIFICATION_ID = 4107
        private const val ACTION_ENQUEUE_TASK = "com.faltcalt.downloader.action.ENQUEUE"
        private const val ACTION_CANCEL_TASK = "com.faltcalt.downloader.action.CANCEL"
        private const val EXTRA_TASK_ID = "extra_task_id"

        private val pendingPayloads = ConcurrentHashMap<String, Map<String, Any?>>()

        /** UI language of the most recently started task (`lang` arg from Flutter). */
        @Volatile
        private var english = false

        fun enqueueDownload(context: Context, args: Map<String, Any?>) {
            val taskId = args["taskId"] as? String ?: return
            pendingPayloads[taskId] = args
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_ENQUEUE_TASK
                putExtra(EXTRA_TASK_ID, taskId)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun cancelTask(context: Context, taskId: String) {
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_CANCEL_TASK
                putExtra(EXTRA_TASK_ID, taskId)
            }
            context.startService(intent)
        }
    }
}
