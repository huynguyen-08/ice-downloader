package com.faltcalt.downloader.engine

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Exports finished staging files either into a user-picked folder (SAF tree URI) or into
 * public `Download/IceDownloader` (MediaStore on Android 10+). Returns a content URI that
 * the "Open" button and the completion notification can launch.
 */
object MediaStoreExporter {
    const val DEFAULT_FOLDER = "IceDownloader"

    fun export(context: Context, stagedFile: File, treeUri: String?): String {
        val mimeType = guessMimeType(stagedFile.name)
        return when {
            !treeUri.isNullOrBlank() -> exportToTree(context, stagedFile, mimeType, Uri.parse(treeUri))
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> exportViaMediaStoreQ(context, stagedFile, mimeType)
            else -> exportLegacyDownloads(context, stagedFile)
        }
    }

    private fun exportToTree(context: Context, stagedFile: File, mimeType: String, tree: Uri): String {
        val resolver = context.contentResolver
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val target = try {
            DocumentsContract.createDocument(resolver, parent, mimeType, stagedFile.name)
        } catch (e: Exception) {
            null
        } ?: throw BridgeEngineException(
            "storageError",
            "Không ghi được vào thư mục đã chọn (quyền truy cập có thể đã bị thu hồi). Hãy chọn lại nơi lưu.",
        )
        try {
            resolver.openOutputStream(target)?.use { out ->
                stagedFile.inputStream().use { it.copyTo(out) }
            } ?: throw BridgeEngineException("storageError", "Không mở được tệp đích để ghi.")
        } catch (e: Exception) {
            runCatching { DocumentsContract.deleteDocument(resolver, target) }
            if (e is BridgeEngineException) throw e
            throw BridgeEngineException("storageError", "Lỗi ghi tệp: ${e.message}")
        }
        return target.toString()
    }

    private fun exportViaMediaStoreQ(context: Context, stagedFile: File, mimeType: String): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, stagedFile.name)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$DEFAULT_FOLDER")
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values)
            ?: throw BridgeEngineException("storageError", "Không thể tạo mục MediaStore trong Download/.")

        try {
            resolver.openOutputStream(uri)?.use { out ->
                stagedFile.inputStream().use { it.copyTo(out) }
            } ?: throw BridgeEngineException("storageError", "Không thể mở luồng ghi MediaStore.")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri.toString()
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            if (e is BridgeEngineException) throw e
            throw BridgeEngineException("storageError", "Lỗi xuất tệp vào MediaStore: ${e.message}")
        }
    }

    @Suppress("DEPRECATION")
    private fun exportLegacyDownloads(context: Context, stagedFile: File): String {
        val downloadsDir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            DEFAULT_FOLDER,
        )
        if (!downloadsDir.exists()) downloadsDir.mkdirs()
        val destination = File(downloadsDir, stagedFile.name)
        stagedFile.copyTo(destination, overwrite = true)
        // The scan hands back a content:// URI that other apps may open (file:// is blocked).
        var scanned: Uri? = null
        val latch = CountDownLatch(1)
        MediaScannerConnection.scanFile(context, arrayOf(destination.absolutePath), null) { _, uri ->
            scanned = uri
            latch.countDown()
        }
        latch.await(5, TimeUnit.SECONDS)
        return scanned?.toString() ?: destination.absolutePath
    }

    fun guessMimeType(fileName: String): String {
        return when (fileName.substringAfterLast('.', "").lowercase()) {
            "mp4" -> "video/mp4"
            "mkv" -> "video/x-matroska"
            "webm" -> "video/webm"
            "m4a" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "opus" -> "audio/opus"
            "flac" -> "audio/flac"
            "wav" -> "audio/wav"
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "webp" -> "image/webp"
            "heic" -> "image/heic"
            else -> "application/octet-stream"
        }
    }
}
