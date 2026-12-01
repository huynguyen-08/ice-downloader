package com.faltcalt.downloader.engine

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Dispatches engine progress and error events to Flutter on the main thread.
 */
object ProgressEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var sink: EventChannel.EventSink? = null

    fun attach(eventSink: EventChannel.EventSink?) {
        sink = eventSink
    }

    fun emitProgress(payload: Map<String, Any?>) {
        mainHandler.post {
            sink?.success(payload)
        }
    }

    fun emitError(taskId: String, errorCode: String, message: String, stderr: String? = null) {
        mainHandler.post {
            sink?.success(
                mapOf(
                    "eventType" to "error",
                    "taskId" to taskId,
                    "error" to mapOf(
                        "code" to errorCode,
                        "message" to message,
                        "details" to stderr,
                    ),
                ),
            )
        }
    }
}
