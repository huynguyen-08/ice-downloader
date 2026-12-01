package com.faltcalt.downloader.engine

import android.content.Context
import android.graphics.BitmapFactory
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * Image posts (TikTok Photo Mode, Instagram photo/carousel posts) that yt-dlp cannot
 * download as video: extraction into a "gallery" plus image/slideshow downloading.
 */
object GalleryResolver {
    private const val BROWSER_UA =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
    private const val SLIDE_SECONDS = 3
    private val tiktokPostPattern = Regex("""/(?:@([\w.-]*)/)?(?:photo|video)/(\d+)""")
    private val rehydrationPattern = Regex(
        """<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">(.*?)</script>""",
        RegexOption.DOT_MATCHES_ALL,
    )
    private val canceled = ConcurrentHashMap.newKeySet<String>()
    private val processes = ConcurrentHashMap<String, Process>()

    // ---------------------------------------------------------------- TikTok

    fun isTikTok(url: String): Boolean = host(url).let { it == "tiktok.com" || it.endsWith(".tiktok.com") }

    /** Expands vt./vm./www.tiktok.com/t/ share links to the canonical post URL. */
    fun resolveTikTokShortLink(url: String): String {
        val h = host(url)
        val isShort = h == "vt.tiktok.com" || h == "vm.tiktok.com" || URI(url).path.startsWith("/t/")
        if (!isShort) return url
        var current = url
        repeat(5) {
            val connection = (URL(current).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = 15_000
                readTimeout = 15_000
                // TikTok answers this crawler UA with a plain redirect instead of a JS page.
                setRequestProperty("User-Agent", "facebookexternalhit/1.1")
            }
            val location = try {
                connection.responseCode
                connection.getHeaderField("Location")
            } finally {
                connection.disconnect()
            }
            if (location.isNullOrBlank()) return current
            current = URL(URL(current), location).toString().substringBefore('?')
            if (tiktokPostPattern.containsMatchIn(current)) return current
        }
        return current
    }

    fun isTikTokPhotoUrl(url: String): Boolean = URI(url).path.contains("/photo/")

    fun extractTikTokPhoto(context: Context, url: String): Map<String, Any?> {
        val match = tiktokPostPattern.find(URI(url).path)
            ?: throw BridgeEngineException("invalidUrl", "Không nhận ra ID bài đăng TikTok.")
        val user = match.groupValues[1]
        val postId = match.groupValues[2]
        // Only the /video/ form of the page carries "webapp.video-detail", even for photo posts.
        val item = fetchTikTokItem(context, "https://www.tiktok.com/@$user/video/$postId")
        val imagePost = item.optJSONObject("imagePost")
            ?: throw BridgeEngineException("contentUnavailable", "Bài đăng TikTok này không phải dạng ảnh.")
        val images = imagePost.optJSONArray("images")
        val items = (0 until (images?.length() ?: 0)).mapNotNull { i ->
            val img = images!!.optJSONObject(i) ?: return@mapNotNull null
            val urls = img.optJSONObject("imageURL")?.optJSONArray("urlList") ?: return@mapNotNull null
            val best = urls.optString(0).takeIf { it.isNotBlank() } ?: return@mapNotNull null
            mapOf(
                "type" to "image",
                "url" to best,
                "previewUrl" to (urls.optString(urls.length() - 1).ifBlank { best }),
                "width" to img.optInt("imageWidth").takeIf { it > 0 },
                "height" to img.optInt("imageHeight").takeIf { it > 0 },
                "index" to i + 1,
            )
        }
        if (items.isEmpty()) {
            throw BridgeEngineException("contentUnavailable", "Không tìm thấy ảnh nào trong bài đăng TikTok.")
        }
        val music = item.optJSONObject("music")
        val author = item.optJSONObject("author")?.optString("uniqueId")?.ifBlank { null } ?: user.ifBlank { null }
        return mapOf(
            "sourceUrl" to url,
            "canonicalUrl" to "https://www.tiktok.com/@${author ?: user}/photo/$postId",
            "extractorKey" to "tiktok",
            "kind" to "gallery",
            "title" to item.optString("desc").ifBlank { "TikTok photo #$postId" },
            "author" to author,
            "durationMs" to (items.size * SLIDE_SECONDS * 1000L),
            "thumbnailUrl" to items.first()["previewUrl"],
            "audioUrl" to music?.optString("playUrl")?.ifBlank { null },
            "referer" to "https://www.tiktok.com/",
            "galleryItems" to items,
        )
    }

    private fun fetchTikTokItem(context: Context, pageUrl: String): JSONObject {
        var cookies = ""
        var lastHtml = ""
        // Fast path: plain requests (carrying the cookies TikTok sets) usually get the post.
        repeat(2) { attempt ->
            val connection = (URL(pageUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 15_000
                readTimeout = 25_000
                setRequestProperty("User-Agent", BROWSER_UA)
                setRequestProperty("Accept-Language", "en-US,en;q=0.9")
                if (cookies.isNotEmpty()) setRequestProperty("Cookie", cookies)
            }
            val html = try {
                if (connection.responseCode == 404) {
                    throw BridgeEngineException("contentUnavailable", "Bài đăng TikTok không tồn tại.")
                }
                val setCookies = connection.headerFields["Set-Cookie"].orEmpty()
                    .map { it.substringBefore(';') }
                if (setCookies.isNotEmpty()) cookies = setCookies.joinToString("; ")
                connection.inputStream.bufferedReader().use { it.readText() }
            } catch (e: BridgeEngineException) {
                throw e
            } catch (e: Exception) {
                throw BridgeEngineException("networkError", "Không kết nối được tới TikTok.", e.stackTraceToString())
            } finally {
                connection.disconnect()
            }
            lastHtml = html
            rehydrationPattern.find(html)?.groupValues?.get(1)?.let { itemFrom(it) }?.let { return it }
            if (attempt == 0) Thread.sleep(1_200L)
        }

        // TikTok served its browser check: open the page in a real (off-screen) WebView instead.
        TikTokWebViewFetcher.fetchRehydrationJson(context, pageUrl)
            ?.let { itemFrom(it) }
            ?.let { return it }

        throw BridgeEngineException(
            "rateLimited",
            "TikTok không trả dữ liệu bài đăng (kể cả qua WebView). Thử lại sau ít phút.",
            lastHtml.take(4000),
        )
    }

    /** Extracts itemStruct from rehydration JSON; null if the post data is absent. */
    private fun itemFrom(rehydrationJson: String): JSONObject? {
        val detail = runCatching {
            JSONObject(rehydrationJson).getJSONObject("__DEFAULT_SCOPE__").optJSONObject("webapp.video-detail")
        }.getOrNull() ?: return null
        val status = detail.optInt("statusCode", 0)
        if (status != 0) {
            throw BridgeEngineException(
                "contentUnavailable",
                "TikTok báo bài đăng không khả dụng (${detail.optString("statusMsg").ifBlank { "mã $status" }}).",
            )
        }
        return detail.optJSONObject("itemInfo")?.optJSONObject("itemStruct")
    }

    // ------------------------------------------------------------- Instagram

    fun isInstagram(url: String): Boolean = host(url).let {
        it == "instagram.com" || it.endsWith(".instagram.com") || it == "instagr.am"
    }

    /**
     * Converts yt-dlp's Instagram JSON (fetched with --ignore-no-formats-error) into a gallery
     * when the post holds images; returns null for plain video posts.
     */
    fun fromInstagramJson(url: String, json: JSONObject): Map<String, Any?>? {
        val isCarousel = json.optString("_type") == "playlist"
        val entries = if (isCarousel) {
            val arr = json.optJSONArray("entries")
            (0 until (arr?.length() ?: 0)).mapNotNull { arr!!.optJSONObject(it) }
        } else {
            listOf(json)
        }
        val items = entries.mapIndexedNotNull { i, entry ->
            val preview = bestThumbnail(entry) ?: return@mapIndexedNotNull null
            val hasVideo = (entry.optJSONArray("formats")?.length() ?: 0) > 0
            mapOf(
                "type" to if (hasVideo) "video" else "image",
                "url" to if (hasVideo) url else preview,
                "previewUrl" to preview,
                "index" to i + 1,
            )
        }
        if (items.isEmpty()) return null
        if (!isCarousel && items.single()["type"] == "video") return null
        val owner = json.optString("channel").ifBlank { null }
        return mapOf(
            "sourceUrl" to url,
            "canonicalUrl" to (json.optString("webpage_url").ifBlank { url }),
            "extractorKey" to "instagram",
            "kind" to "gallery",
            "title" to (json.optString("description").lineSequence().firstOrNull()?.take(120)
                ?.ifBlank { null } ?: "Instagram post${owner?.let { " @$it" } ?: ""}"),
            "author" to owner,
            "thumbnailUrl" to items.first()["previewUrl"],
            "referer" to "https://www.instagram.com/",
            "galleryItems" to items,
        )
    }

    private fun bestThumbnail(entry: JSONObject): String? {
        entry.optString("thumbnail").takeIf { it.startsWith("http") }?.let { return it }
        val thumbs = entry.optJSONArray("thumbnails") ?: return null
        // yt-dlp orders Instagram candidates smallest -> largest.
        return thumbs.optJSONObject(thumbs.length() - 1)?.optString("url")?.takeIf { it.startsWith("http") }
    }

    // -------------------------------------------------------------- Download

    fun cancel(taskId: String) {
        canceled.add(taskId)
        processes.remove(taskId)?.destroy()
    }

    /**
     * Downloads the selected gallery items. mode "images" returns every file; mode "slideshow"
     * joins the images with the post's background music into one MP4 via the bundled FFmpeg.
     */
    fun download(
        context: Context,
        taskId: String,
        args: Map<String, Any?>,
        stagingDir: File,
        onProgress: (stage: String, fraction: Double?, line: String) -> Unit,
    ): List<File> {
        canceled.remove(taskId)
        @Suppress("UNCHECKED_CAST")
        val items = (args["galleryItems"] as? List<Map<String, Any?>>).orEmpty()
        if (items.isEmpty()) throw BridgeEngineException("invalidArgs", "Chưa chọn ảnh nào để tải.")
        val mode = args["galleryMode"] as? String ?: "images"
        val referer = args["referer"] as? String
        val baseName = safeBaseName(args["title"] as? String)
        val postUrl = args["url"] as? String

        val files = items.mapIndexed { i, item ->
            checkCanceled(taskId)
            onProgress("downloading", i.toDouble() / items.size, "Đang tải mục ${i + 1}/${items.size}")
            val number = "%02d".format(i + 1)
            if (item["type"] == "video" && mode != "slideshow") {
                downloadCarouselVideo(taskId, postUrl ?: item["url"] as String, item["index"], stagingDir, "${baseName}_$number")
            } else {
                httpDownload(item["url"] as String, referer, stagingDir, "${baseName}_$number", taskId)
            }
        }

        if (mode != "slideshow") return files

        checkCanceled(taskId)
        onProgress("downloading", 0.95, "Đang tải nhạc nền...")
        val audio = (args["audioUrl"] as? String)?.let {
            httpDownload(it, referer, stagingDir, "${baseName}_audio", taskId)
        }
        onProgress("converting", null, "Đang ghép ảnh${if (audio != null) " + nhạc" else ""} thành video...")
        val video = File(stagingDir, "$baseName.mp4")
        runFfmpeg(context, taskId, slideshowCommand(files, audio, video))
        files.forEach { it.delete() }
        audio?.delete()
        return listOf(video)
    }

    private fun downloadCarouselVideo(
        taskId: String,
        postUrl: String,
        index: Any?,
        stagingDir: File,
        name: String,
    ): File {
        val request = YoutubeDLRequest(postUrl).apply {
            (index as? Number)?.let { addOption("--playlist-items", it.toInt().toString()) }
            addOption("-P", stagingDir.absolutePath)
            addOption("-o", "${name.replace("%", "%%")}.%(ext)s")
            addOption("-f", "bestvideo+bestaudio/best")
            addOption("--merge-output-format", "mp4")
        }
        try {
            YoutubeDL.getInstance().execute(request, taskId)
        } catch (e: YoutubeDL.CanceledException) {
            throw BridgeEngineException("canceled", "Tác vụ đã được hủy.")
        } catch (e: YoutubeDLException) {
            throw BridgeEngineException("unknown", "Không tải được video trong bài đăng.", e.message)
        }
        return stagingDir.listFiles()?.firstOrNull { it.name.startsWith(name) && !it.name.endsWith(".part") }
            ?: throw BridgeEngineException("storageError", "Không tìm thấy video sau khi tải.")
    }

    private fun httpDownload(url: String, referer: String?, dir: File, name: String, taskId: String): File {
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 20_000
            readTimeout = 30_000
            setRequestProperty("User-Agent", BROWSER_UA)
            referer?.let { setRequestProperty("Referer", it) }
        }
        try {
            val code = connection.responseCode
            if (code !in 200..299) {
                throw BridgeEngineException(
                    if (code == 403) "contentUnavailable" else "networkError",
                    "Máy chủ trả về HTTP $code khi tải tệp (link ảnh có thể đã hết hạn, hãy phân tích lại).",
                    "GET $url -> HTTP $code",
                )
            }
            val ext = extensionFor(connection.contentType, url)
            val file = File(dir, "$name.$ext")
            connection.inputStream.use { input ->
                file.outputStream().use { out ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        checkCanceled(taskId)
                        val read = input.read(buffer)
                        if (read < 0) break
                        out.write(buffer, 0, read)
                    }
                }
            }
            return file
        } catch (e: BridgeEngineException) {
            throw e
        } catch (e: Exception) {
            throw BridgeEngineException("networkError", "Lỗi mạng khi tải tệp.", e.stackTraceToString())
        } finally {
            connection.disconnect()
        }
    }

    private fun slideshowCommand(images: List<File>, audio: File?, output: File): List<String> {
        // Every slide is fitted (letterboxed) into the first image's size, capped at 1080px wide.
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(images.first().absolutePath, bounds)
        val srcW = bounds.outWidth.takeIf { it > 0 } ?: 1080
        val srcH = bounds.outHeight.takeIf { it > 0 } ?: 1920
        val width = (minOf(1080, srcW) / 2) * 2
        val height = ((width.toLong() * srcH / srcW).toInt() / 2) * 2
        val fit = "scale=$width:$height:force_original_aspect_ratio=decrease," +
            "pad=$width:$height:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=30,format=yuv420p"

        val cmd = mutableListOf("-hide_banner", "-y")
        images.forEach { cmd += listOf("-loop", "1", "-t", "$SLIDE_SECONDS", "-i", it.absolutePath) }
        if (audio != null) cmd += listOf("-stream_loop", "-1", "-i", audio.absolutePath)
        val graph = images.indices.joinToString(";") { "[$it:v]$fit[v$it]" } +
            ";" + images.indices.joinToString("") { "[v$it]" } + "concat=n=${images.size}:v=1:a=0[v]"
        cmd += listOf("-filter_complex", graph, "-map", "[v]")
        if (audio != null) cmd += listOf("-map", "${images.size}:a", "-c:a", "aac", "-b:a", "160k", "-shortest")
        cmd += listOf("-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-movflags", "+faststart", output.absolutePath)
        return cmd
    }

    private fun runFfmpeg(context: Context, taskId: String, args: List<String>) {
        val nativeDir = File(context.applicationInfo.nativeLibraryDir)
        // Same layout youtubedl-android uses when it unpacks its bundled runtimes.
        val packages = File(context.noBackupFilesDir, "youtubedl-android/packages")
        val process = ProcessBuilder(listOf(File(nativeDir, "libffmpeg.so").absolutePath) + args)
            .redirectErrorStream(true)
            .apply {
                environment()["LD_LIBRARY_PATH"] = listOf("python", "ffmpeg", "aria2c")
                    .joinToString(":") { File(packages, "$it/usr/lib").absolutePath }
            }
            .start()
        processes[taskId] = process
        val log = StringBuilder()
        try {
            process.inputStream.bufferedReader().forEachLine { line ->
                log.appendLine(line)
                if (log.length > 32_000) log.delete(0, log.length - 16_000)
            }
            if (!process.waitFor(30, TimeUnit.MINUTES)) process.destroy()
        } finally {
            processes.remove(taskId)
        }
        checkCanceled(taskId)
        if (process.exitValue() != 0) {
            throw BridgeEngineException("postProcessFailed", "FFmpeg không ghép được video slideshow.", log.toString())
        }
    }

    private fun checkCanceled(taskId: String) {
        if (canceled.contains(taskId)) throw BridgeEngineException("canceled", "Tác vụ đã được hủy.")
    }

    private fun extensionFor(contentType: String?, url: String): String {
        val type = contentType.orEmpty().lowercase()
        return when {
            "jpeg" in type || "jpg" in type -> "jpg"
            "png" in type -> "png"
            "webp" in type -> "webp"
            "heic" in type -> "heic"
            "mp4" in type || "m4a" in type -> "m4a"
            "mpeg" in type -> "mp3"
            else -> url.substringBefore('?').substringAfterLast('.', "jpg").take(4).lowercase()
        }
    }

    private fun safeBaseName(title: String?): String =
        (title ?: "gallery").replace(Regex("""[\\/:*?"<>|\n\r\t#%]"""), "_").trim().take(60).ifBlank { "gallery" }

    private fun host(url: String): String = runCatching { URI(url).host?.lowercase().orEmpty() }.getOrDefault("")
}
