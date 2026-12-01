package com.faltcalt.downloader.engine

import android.content.Context
import android.net.ConnectivityManager
import com.yausername.aria2c.Aria2c
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.net.URI
import java.net.URLEncoder

class BridgeEngineException(
    val errorCode: String,
    val userMessage: String,
    val stderr: String? = null,
) : Exception(userMessage)

/**
 * Wraps `youtubedl-android`, `FFmpeg`, and `Aria2c` while enforcing:
 * - No Douyin support
 * - No cookies / login / `.netrc` arguments
 * - Normalized metadata and structured error mapping
 */
object YoutubeDlBridge {
    private val supportedHostSuffixes = listOf(
        "youtube.com",
        "youtu.be",
        "tiktok.com",
        "instagram.com",
        "instagr.am",
        "soundcloud.com",
        "open.spotify.com",
    )

    private val forbiddenAuthFlags = setOf(
        "--cookies",
        "--cookies-from-browser",
        "--username",
        "--password",
        "--twofactor",
        "--video-password",
        "--netrc",
        "--netrc-location",
        "--netrc-cmd",
        "-u",
        "-p",
    )

    @Volatile
    private var runtimeInitialized = false

    @Synchronized
    fun ensureInitialized(context: Context) {
        if (runtimeInitialized) return
        val appContext = context.applicationContext
        YoutubeDL.getInstance().init(appContext)
        FFmpeg.getInstance().init(appContext)
        runCatching { Aria2c.getInstance().init(appContext) }
        runtimeInitialized = true
    }

    fun capabilities(context: Context): Map<String, Any?> {
        val version = runCatching {
            ensureInitialized(context)
            YoutubeDL.getInstance().version(context.applicationContext)
        }.getOrNull()

        return mapOf(
            "engineId" to "yt-dlp",
            "version" to version,
            "supportedMediaTypes" to listOf("video", "audio"),
            "supportsRemux" to true,
            "supportsTranscode" to true,
            "supportsMultiConnection" to hasAria2Binary(context),
            "supportsSelfUpdate" to false,
        )
    }

    fun checkHealth(context: Context): Map<String, Any?> {
        return try {
            ensureInitialized(context)
            val appContext = context.applicationContext
            val nativeDir = File(appContext.applicationInfo.nativeLibraryDir)
            val version = YoutubeDL.getInstance().version(appContext)
            val ffmpegReady = File(nativeDir, "libffmpeg.so").exists()
            val qjsReady = File(nativeDir, "libqjs.so").exists()
            val aria2Ready = hasAria2Binary(appContext)

            mapOf(
                "engineId" to "yt-dlp",
                "isReady" to true,
                "engineVersion" to (version ?: "bundled"),
                "ffmpegAvailable" to ffmpegReady,
                "aria2Available" to aria2Ready,
                "quickJsAvailable" to qjsReady,
                "message" to "Runtime Android sẵn sàng.",
            )
        } catch (e: Exception) {
            mapOf(
                "engineId" to "yt-dlp",
                "isReady" to false,
                "ffmpegAvailable" to false,
                "aria2Available" to false,
                "quickJsAvailable" to false,
                "message" to (e.message ?: "Không thể khởi tạo youtubedl-android."),
            )
        }
    }

    /**
     * Updates the bundled yt-dlp like Seal does. Without [force] it runs at most once per
     * [UPDATE_INTERVAL_MS]; returns "done", "upToDate" or "skipped" plus the current version.
     */
    @Synchronized
    fun updateYtDlp(context: Context, force: Boolean): Map<String, Any?> {
        ensureInitialized(context)
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val last = prefs.getLong(PREF_LAST_UPDATE_MS, 0L)
        val status = if (!force && now - last < UPDATE_INTERVAL_MS) {
            "skipped"
        } else {
            val result = try {
                YoutubeDL.getInstance().updateYoutubeDL(appContext, YoutubeDL.UpdateChannel.STABLE)
            } catch (e: Exception) {
                throw BridgeEngineException(
                    "networkError",
                    "Không thể cập nhật yt-dlp: ${e.message ?: "lỗi mạng"}",
                    e.stackTraceToString(),
                )
            }
            prefs.edit().putLong(PREF_LAST_UPDATE_MS, now).apply()
            if (result == YoutubeDL.UpdateStatus.DONE) "done" else "upToDate"
        }
        return mapOf(
            "status" to status,
            "version" to YoutubeDL.getInstance().version(appContext),
        )
    }

    fun extract(context: Context, rawUrl: String, taskId: String): Map<String, Any?> {
        validatePublicUrl(rawUrl)
        if (isSpotify(rawUrl)) return SpotifyResolver.extract(rawUrl)
        val isTikTok = GalleryResolver.isTikTok(rawUrl)
        val isInstagram = GalleryResolver.isInstagram(rawUrl)
        val url = if (isTikTok) {
            runCatching { GalleryResolver.resolveTikTokShortLink(rawUrl) }.getOrDefault(rawUrl)
        } else {
            rawUrl
        }
        // yt-dlp has no TikTok Photo Mode support: handle image posts ourselves.
        if (isTikTok && GalleryResolver.isTikTokPhotoUrl(url)) return GalleryResolver.extractTikTokPhoto(context, url)
        ensureInitialized(context)

        val request = YoutubeDLRequest(url).apply {
            // --no-playlist only matters for "video inside playlist" URLs; pure playlist
            // URLs (YouTube /playlist, SoundCloud /sets/) still resolve as playlists.
            addOption("--no-playlist")
            addOption("--flat-playlist")
            addOption("-J")
            addOption("--no-cache-dir")
            // Instagram photo posts have no formats; keep the metadata (image URLs) anyway.
            if (isInstagram) addOption("--ignore-no-formats-error")
        }
        assertNoAuthFlags(request.buildCommand())

        val json: JSONObject = try {
            JSONObject(YoutubeDL.getInstance().execute(request, taskId).out)
        } catch (e: YoutubeDL.CanceledException) {
            throw BridgeEngineException("canceled", "Đã hủy trích xuất metadata.")
        } catch (e: YoutubeDLException) {
            // A /video/ link can still point at a photo post; try that before giving up.
            if (isTikTok) runCatching { return GalleryResolver.extractTikTokPhoto(context, url) }
            throw mapYoutubeDlException(e)
        } catch (e: JSONException) {
            throw BridgeEngineException(
                "unknown",
                "Không đọc được metadata trả về từ yt-dlp.",
                e.stackTraceToString(),
            )
        }

        val extractorKey = (json.str("extractor_key") ?: json.str("extractor") ?: "unknown").lowercase()
        val title = json.str("fulltitle") ?: json.str("title") ?: "Untitled media"
        val author = json.str("uploader") ?: json.str("channel")

        if (isInstagram) GalleryResolver.fromInstagramJson(url, json)?.let { return it }

        if (json.str("_type") == "playlist") {
            val rawEntries = json.optJSONArray("entries") ?: JSONArray()
            val entries = (0 until rawEntries.length()).mapNotNull { i ->
                val entry = rawEntries.optJSONObject(i) ?: return@mapNotNull null
                val entryUrl = entry.str("webpage_url") ?: entry.str("url") ?: return@mapNotNull null
                mapOf(
                    "sourceUrl" to entryUrl,
                    "canonicalUrl" to entryUrl,
                    "extractorKey" to extractorKey,
                    "kind" to "video",
                    // SoundCloud flat entries carry only a URL: fall back to its slug.
                    "title" to (entry.str("title") ?: entryUrl.trimEnd('/').substringAfterLast('/')),
                    "author" to (entry.str("uploader") ?: entry.str("channel")),
                    "durationMs" to entry.durationMs(),
                )
            }
            return mapOf(
                "sourceUrl" to url,
                "canonicalUrl" to (json.str("webpage_url") ?: url),
                "extractorKey" to extractorKey,
                "kind" to "playlist",
                "title" to title,
                "author" to author,
                "itemCount" to entries.size,
                "entries" to entries,
            )
        }

        val formats = buildNormalizedFormats(json.optJSONArray("formats"))
        val kind = if (formats.isNotEmpty() && formats.all { it["videoCodec"] == null }) {
            "audio"
        } else {
            "video"
        }
        // yt-dlp sees only the background music of a TikTok photo post.
        if (isTikTok && kind == "audio") {
            runCatching { return GalleryResolver.extractTikTokPhoto(context, url) }
        }

        return mapOf(
            "sourceUrl" to url,
            "canonicalUrl" to (json.str("webpage_url") ?: url),
            "extractorKey" to extractorKey,
            "kind" to kind,
            "title" to title,
            "author" to author,
            "durationMs" to json.durationMs(),
            "thumbnailUrl" to json.str("thumbnail"),
            "formats" to formats,
        )
    }

    fun executeDownload(
        context: Context,
        args: Map<String, Any?>,
        onProgress: (stage: String, fraction: Double?, etaSeconds: Long?, line: String) -> Unit,
    ): List<File> {
        val taskId = args["taskId"] as? String
            ?: throw BridgeEngineException("invalidArgs", "Thiếu taskId.")
        val url = args["url"] as? String
            ?: throw BridgeEngineException("invalidUrl", "Thiếu URL.")

        validatePublicUrl(url)
        assertNetworkAllowed(context, args["wifiOnly"] as? Boolean ?: false)
        ensureInitialized(context)

        if (args["galleryItems"] != null) {
            val galleryStaging = File(context.filesDir, "staging/$taskId").apply {
                if (exists()) deleteRecursively()
                mkdirs()
            }
            return try {
                GalleryResolver.download(context, taskId, args, galleryStaging) { stage, fraction, line ->
                    onProgress(stage, fraction, null, line)
                }
            } catch (e: Exception) {
                galleryStaging.deleteRecursively()
                throw e
            }
        }

        // Spotify audio is DRM-protected: match the track's public metadata on YouTube Music
        // (same approach as spotDL) and download the first song result instead.
        val spotifyQuery = if (isSpotify(url)) SpotifyResolver.searchQuery(url) else null
        val target = spotifyQuery?.let {
            "https://music.youtube.com/search?q=${URLEncoder.encode(it, "UTF-8")}#songs"
        } ?: url

        val formatId = (args["formatId"] as? String).takeIf { spotifyQuery == null }
        val targetContainer = (args["targetContainer"] as? String ?: "mp4").lowercase()
        val postProcessMode = args["postProcessMode"] as? String ?: "remuxOnly"
        val filenameTemplate = sanitizeTemplate(
            spotifyQuery?.let { it.replace("%", "%%") + ".%(ext)s" }
                ?: args["filenameTemplate"] as? String,
        )
        val embedMetadata = args["embedMetadata"] as? Boolean ?: true
        val embedThumbnail = args["embedThumbnail"] as? Boolean ?: false
        val downloadSubtitles = args["downloadSubtitles"] as? Boolean ?: false
        val useMultiConnection = args["useMultiConnection"] as? Boolean ?: false
        val audioOnly = spotifyQuery != null || (args["audioOnly"] as? Boolean ?: false)
        val rateLimitKbps = (args["rateLimitKbps"] as? Number)?.toInt() ?: 0

        val stagingDir = File(context.filesDir, "staging/$taskId").apply {
            if (exists()) deleteRecursively()
            mkdirs()
        }

        val request = YoutubeDLRequest(target).apply {
            if (spotifyQuery != null) addOption("--playlist-items", "1")
            addOption("--no-playlist")
            addOption("--newline")
            addOption("--no-mtime")
            addOption("-P", stagingDir.absolutePath)
            addOption("-o", filenameTemplate)

            if (audioOnly) {
                if (!formatId.isNullOrBlank()) {
                    addOption("-f", formatId)
                } else {
                    addOption("-f", "bestaudio/best")
                }
                addOption("-x")
                addOption(
                    "--audio-format",
                    targetContainer.takeIf { it in audioFormats } ?: "m4a",
                )
            } else {
                val chosenFormat = if (!formatId.isNullOrBlank()) {
                    formatId
                } else {
                    "bestvideo+bestaudio/best"
                }
                addOption("-f", chosenFormat)

                when (postProcessMode) {
                    "remuxOnly" -> addOption("--merge-output-format", targetContainer)
                    "transcode" -> {
                        addOption("--merge-output-format", targetContainer)
                        addOption("--recode-video", targetContainer)
                    }
                    else -> {
                        // Keep raw container when postProcessMode == "none".
                    }
                }
            }

            if (embedMetadata) addOption("--embed-metadata")
            if (embedThumbnail) addOption("--embed-thumbnail")
            if (downloadSubtitles) {
                addOption("--write-subs")
                addOption("--sub-langs", "en.*,vi.*")
            }
            if (rateLimitKbps > 0) addOption("--limit-rate", "${rateLimitKbps}K")
            if (useMultiConnection && hasAria2Binary(context)) {
                addOption("--downloader", "libaria2c.so")
                addOption("--external-downloader-args", "aria2c:-x 8 -s 8 -k 1M")
            }
        }

        assertNoAuthFlags(request.buildCommand())

        try {
            YoutubeDL.getInstance().execute(request, taskId) { progress, etaInSeconds, line ->
                val stage = detectStage(line)
                val fraction = if (progress >= 0f) (progress.toDouble() / 100.0).coerceIn(0.0, 1.0) else null
                onProgress(stage, fraction, if (etaInSeconds >= 0L) etaInSeconds else null, line)
            }
        } catch (e: YoutubeDL.CanceledException) {
            stagingDir.deleteRecursively()
            throw BridgeEngineException("canceled", "Tác vụ đã được hủy.")
        } catch (e: YoutubeDLException) {
            stagingDir.deleteRecursively()
            throw mapYoutubeDlException(e)
        }

        val outputFile = stagingDir.listFiles()
            ?.filter { it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl") }
            ?.maxByOrNull { it.lastModified() }
            ?: run {
                stagingDir.deleteRecursively()
                throw BridgeEngineException(
                    "storageError",
                    "Không tìm thấy tệp đầu ra sau khi tải xong.",
                )
            }

        return listOf(outputFile)
    }

    /** Honors the "Wi-Fi only" setting: refuse to start on metered (mobile) networks. */
    private fun assertNetworkAllowed(context: Context, wifiOnly: Boolean) {
        if (!wifiOnly) return
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (cm.isActiveNetworkMetered) {
            throw BridgeEngineException(
                "networkError",
                "Đang dùng mạng di động/trả phí. Bật Wi-Fi hoặc tắt \"Chỉ tải qua Wi-Fi\" trong Cài đặt.",
            )
        }
    }

    fun cancel(taskId: String) {
        runCatching { YoutubeDL.getInstance().destroyProcessById(taskId) }
        GalleryResolver.cancel(taskId)
    }

    private fun hasAria2Binary(context: Context): Boolean {
        val nativeDir = File(context.applicationInfo.nativeLibraryDir)
        return File(nativeDir, "libaria2c.so").exists()
    }

    private fun validatePublicUrl(url: String) {
        val uri = runCatching { URI(url) }.getOrNull()
            ?: throw BridgeEngineException("invalidUrl", "URL không hợp lệ.")
        val scheme = uri.scheme?.lowercase()
        if (scheme != "http" && scheme != "https") {
            throw BridgeEngineException("invalidUrl", "Chỉ hỗ trợ URL HTTP/HTTPS.")
        }
        val host = uri.host?.lowercase().orEmpty()
        if (supportedHostSuffixes.none { host == it || host.endsWith(".$it") }) {
            throw BridgeEngineException(
                "unsupportedSite",
                "Nền tảng \"$host\" chưa được hỗ trợ.",
            )
        }
    }

    private fun assertNoAuthFlags(command: List<String>) {
        for (token in command) {
            // yt-dlp flags are case-sensitive: -P (paths) must not be matched as -p (password).
            val flag = token.trim()
            if (forbiddenAuthFlags.contains(flag) ||
                forbiddenAuthFlags.any { it.startsWith("--") && flag.startsWith("$it=") }
            ) {
                throw SecurityException("Blocked forbidden authentication flag: $token")
            }
        }
    }

    private fun sanitizeTemplate(rawTemplate: String?): String {
        val template = (rawTemplate ?: "%(title).160s [%(id)s].%(ext)s").trim()
        val safe = template.replace("..", "_").replace("/", "_").replace("\\", "_")
        return if (safe.isEmpty()) "%(title).160s [%(id)s].%(ext)s" else safe
    }

    private fun detectStage(line: String): String {
        val lower = line.lowercase()
        return when {
            lower.contains("[merger]") || lower.contains("[videoremuxer]") -> "merging"
            lower.contains("[extractaudio]") || lower.contains("[videoconvertor]") -> "converting"
            lower.contains("[embedthumbnail]") || lower.contains("[metadata]") -> "finalizing"
            else -> "downloading"
        }
    }

    private fun isSpotify(url: String): Boolean =
        runCatching { URI(url).host?.lowercase() == "open.spotify.com" }.getOrDefault(false)

    private fun JSONObject.str(key: String): String? =
        if (isNull(key)) null else optString(key).takeIf { it.isNotBlank() }

    private fun JSONObject.num(key: String): Double? =
        if (isNull(key)) null else optDouble(key).takeIf { !it.isNaN() && it > 0 }

    private fun JSONObject.durationMs(): Long? = num("duration")?.let { (it * 1000).toLong() }

    private fun buildNormalizedFormats(raw: JSONArray?): List<Map<String, Any?>> {
        if (raw == null) return emptyList()
        return (0 until raw.length()).mapNotNull { i -> raw.optJSONObject(i)?.let(::normalizeFormat) }
            .sortedByDescending { (it["height"] as? Int) ?: (it["audioBitrateKbps"] as? Int) ?: 0 }
    }

    private fun normalizeFormat(fmt: JSONObject): Map<String, Any?>? {
        val formatId = fmt.str("format_id") ?: return null
        val vcodec = fmt.str("vcodec")?.takeIf { it != "none" }
        val acodec = fmt.str("acodec")?.takeIf { it != "none" }
        if (vcodec == null && acodec == null) return null

        return mapOf(
            "formatId" to formatId,
            "container" to (fmt.str("ext") ?: "mp4"),
            "label" to fmt.str("format_note"),
            "videoCodec" to vcodec,
            "audioCodec" to acodec,
            "width" to fmt.num("width")?.toInt(),
            "height" to fmt.num("height")?.toInt(),
            "fps" to fmt.num("fps"),
            "audioBitrateKbps" to fmt.num("abr")?.toInt(),
            "estimatedSizeBytes" to (fmt.num("filesize") ?: fmt.num("filesize_approx"))?.toLong(),
            "requiresMerge" to (vcodec != null && acodec == null),
        )
    }

    private fun mapYoutubeDlException(e: YoutubeDLException): BridgeEngineException {
        val stderr = e.message.orEmpty()
        val lower = stderr.lowercase()
        // Match yt-dlp's own phrases only: bare "403"/"private"/"cookies" also appear in
        // generic errors (outdated extractor, "--cookies" hints) and mislabel public content.
        val (code, userMessage) = when {
            lower.contains("private video") ||
                lower.contains("this video is private") ||
                lower.contains("private account") ||
                lower.contains("login required") ||
                lower.contains("sign in to confirm your age") ||
                lower.contains("http error 401") ->
                "authRequired" to "Nội dung yêu cầu đăng nhập hoặc riêng tư. Ứng dụng chỉ hỗ trợ nội dung công khai."

            lower.contains("drm") || lower.contains("paywall") ->
                "drmProtected" to "Nội dung có bảo vệ DRM hoặc trả phí."

            lower.contains("http error 429") || lower.contains("too many requests") ->
                "rateLimited" to "Nguồn đang giới hạn tần suất (HTTP 429)."

            lower.contains("http error 403") ->
                "unknown" to "Nguồn từ chối truy cập (HTTP 403). Thử cập nhật yt-dlp trong Cài đặt rồi tải lại."

            lower.contains("unavailable") || lower.contains("http error 404") || lower.contains("http error 410") ->
                "contentUnavailable" to "Nội dung không còn khả dụng công khai."

            lower.contains("timeout") || lower.contains("timed out") || lower.contains("unable to resolve") ->
                "networkError" to "Lỗi kết nối mạng khi tải từ nguồn."

            lower.contains("no space") || lower.contains("permission denied") ->
                "storageError" to "Thiếu dung lượng hoặc quyền ghi tệp."

            lower.contains("ffmpeg") ->
                "postProcessFailed" to "Lỗi hậu xử lý FFmpeg."

            else -> "unknown" to (
                stderr.lineSequence().firstOrNull { it.startsWith("ERROR") }?.take(180)
                    ?: stderr.lineSequence().firstOrNull { it.isNotBlank() }?.take(180)
                    ?: "Lỗi từ engine."
                )
        }
        return BridgeEngineException(code, userMessage, stderr.take(65536))
    }

    private val audioFormats = setOf("m4a", "mp3", "opus", "flac", "wav", "aac", "vorbis", "alac")
    private const val PREFS_NAME = "faltcalt_engine"
    private const val PREF_LAST_UPDATE_MS = "ytdlp_last_update_ms"
    private const val UPDATE_INTERVAL_MS = 24L * 60 * 60 * 1000
}
