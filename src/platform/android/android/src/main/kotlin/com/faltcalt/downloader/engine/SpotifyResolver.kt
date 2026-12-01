package com.faltcalt.downloader.engine

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Reads public track/album/playlist metadata from Spotify's embed page (no login, no API key).
 * Audio itself is never fetched from Spotify; [YoutubeDlBridge] matches it on YouTube Music.
 */
object SpotifyResolver {
    private val pathPattern = Regex("/(track|album|playlist)/([A-Za-z0-9]+)")
    private val nextDataPattern = Regex(
        """<script id="__NEXT_DATA__" type="application/json">(.*?)</script>""",
        RegexOption.DOT_MATCHES_ALL,
    )

    fun extract(url: String): Map<String, Any?> {
        val (type, id) = parse(url)
        val entity = fetchEntity(type, id)
        val canonical = "https://open.spotify.com/$type/$id"
        val title = entity.optString("name").ifBlank { entity.optString("title") }.ifBlank { "Spotify" }

        if (type == "track") {
            return mapOf(
                "sourceUrl" to url,
                "canonicalUrl" to canonical,
                "extractorKey" to "spotify",
                "kind" to "audio",
                "title" to title,
                "author" to artists(entity),
                "durationMs" to entity.optLong("duration").takeIf { it > 0 },
                "formats" to emptyList<Any>(),
            )
        }

        // shortcut: the embed page lists at most ~100 tracks; long playlists are truncated.
        val trackList = entity.optJSONArray("trackList")
        val entries = (0 until (trackList?.length() ?: 0)).mapNotNull { i ->
            val track = trackList!!.optJSONObject(i) ?: return@mapNotNull null
            val trackId = track.optString("uri").removePrefix("spotify:track:")
            if (trackId.isBlank() || trackId.contains(':')) return@mapNotNull null
            val trackUrl = "https://open.spotify.com/track/$trackId"
            mapOf(
                "sourceUrl" to trackUrl,
                "canonicalUrl" to trackUrl,
                "extractorKey" to "spotify",
                "kind" to "audio",
                "title" to track.optString("title"),
                "author" to track.optString("subtitle").replace(' ', ' ').ifBlank { null },
                "durationMs" to track.optLong("duration").takeIf { it > 0 },
            )
        }
        return mapOf(
            "sourceUrl" to url,
            "canonicalUrl" to canonical,
            "extractorKey" to "spotify",
            "kind" to "playlist",
            "title" to title,
            "author" to entity.optString("subtitle").ifBlank { null },
            "itemCount" to entries.size,
            "entries" to entries,
        )
    }

    /** "Artist1, Artist2 - Title" for a track URL, used as the YouTube Music search query. */
    fun searchQuery(url: String): String {
        val (type, id) = parse(url)
        if (type != "track") {
            throw BridgeEngineException("invalidUrl", "Chỉ tải được từng bài Spotify; hãy phân tích album/playlist trước.")
        }
        val entity = fetchEntity(type, id)
        val title = entity.optString("name").ifBlank { entity.optString("title") }
        if (title.isBlank()) {
            throw BridgeEngineException("contentUnavailable", "Không đọc được tên bài hát từ Spotify.")
        }
        val artist = artists(entity)
        return if (artist.isNullOrBlank()) title else "$artist - $title"
    }

    private fun parse(url: String): Pair<String, String> {
        val match = pathPattern.find(URL(url).path)
            ?: throw BridgeEngineException(
                "unsupportedSite",
                "Chỉ hỗ trợ link Spotify dạng track, album hoặc playlist.",
            )
        return match.groupValues[1] to match.groupValues[2]
    }

    private fun artists(entity: JSONObject): String? {
        val list = entity.optJSONArray("artists") ?: return null
        return (0 until list.length())
            .mapNotNull { list.optJSONObject(it)?.optString("name")?.takeIf(String::isNotBlank) }
            .joinToString(", ")
            .ifBlank { null }
    }

    private fun fetchEntity(type: String, id: String): JSONObject {
        val html = try {
            val connection = URL("https://open.spotify.com/embed/$type/$id").openConnection() as HttpURLConnection
            connection.connectTimeout = 15_000
            connection.readTimeout = 20_000
            connection.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
            try {
                if (connection.responseCode == 404) {
                    throw BridgeEngineException("contentUnavailable", "Không tìm thấy nội dung Spotify này.")
                }
                connection.inputStream.bufferedReader().use { it.readText() }
            } finally {
                connection.disconnect()
            }
        } catch (e: BridgeEngineException) {
            throw e
        } catch (e: Exception) {
            throw BridgeEngineException("networkError", "Không kết nối được tới Spotify.", e.stackTraceToString())
        }

        val json = nextDataPattern.find(html)?.groupValues?.get(1)
        val entity = json?.let {
            runCatching {
                JSONObject(it).getJSONObject("props").getJSONObject("pageProps")
                    .getJSONObject("state").getJSONObject("data").getJSONObject("entity")
            }.getOrNull()
        }
        return entity ?: throw BridgeEngineException(
            "unknown",
            "Spotify đã đổi cấu trúc trang embed; không đọc được metadata.",
            html.take(4000),
        )
    }
}
