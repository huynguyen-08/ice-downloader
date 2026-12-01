import 'package:engine_api/engine_api.dart';

/// Recognized public media sources supported by FaltCalt Downloader.
enum MediaSource {
  youtube(displayName: 'YouTube', key: 'youtube'),
  tiktok(displayName: 'TikTok', key: 'tiktok'),
  instagram(displayName: 'Instagram', key: 'instagram'),
  soundcloud(displayName: 'SoundCloud', key: 'soundcloud'),
  spotify(displayName: 'Spotify', key: 'spotify');

  const MediaSource({required this.displayName, required this.key});

  final String displayName;
  final String key;
}

/// Output of routing and validating a raw user URL or shared text snippet.
class RouteDecision {
  const RouteDecision({
    required this.normalizedUri,
    required this.source,
    required this.primaryEngineId,
    this.fallbackEngineId,
    this.note,
  });

  final Uri normalizedUri;
  final MediaSource source;
  final String primaryEngineId;
  final String? fallbackEngineId;
  final String? note;
}

/// Validates, normalizes, and routes URLs across the 5 supported sources.
class UrlRouter {
  const UrlRouter();

  static final RegExp _urlInTextPattern = RegExp(
    r'https?://[^\s<>"\]\)]+',
    caseSensitive: false,
  );

  /// Extracts the first HTTP/HTTPS URL from arbitrary text (e.g. Android Share Intent).
  String? extractUrlFromText(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;
    final match = _urlInTextPattern.firstMatch(trimmed);
    if (match != null) {
      return match.group(0);
    }
    return trimmed;
  }

  /// Validates [rawInput] and determines the target [MediaSource] and engine ID.
  /// Throws [EngineError] when invalid, unsupported (including Douyin), or auth-gated.
  RouteDecision route(String rawInput) {
    final candidate = extractUrlFromText(rawInput);
    if (candidate == null || candidate.isEmpty) {
      throw const EngineError(
        code: EngineErrorCode.invalidUrl,
        message: 'Vui lòng nhập đường dẫn URL hợp lệ.',
      );
    }

    final uri = Uri.tryParse(candidate);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const EngineError(
        code: EngineErrorCode.invalidUrl,
        message: 'Đường dẫn URL không đúng định dạng.',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw EngineError(
        code: EngineErrorCode.invalidUrl,
        message: 'Chỉ hỗ trợ liên kết HTTP/HTTPS (nhận được "$scheme").',
      );
    }

    final host = uri.host.toLowerCase();
    final normalized = _normalizeUri(uri);

    if (_isYouTubeHost(host)) {
      return RouteDecision(
        normalizedUri: normalized,
        source: MediaSource.youtube,
        primaryEngineId: 'yt-dlp',
      );
    }

    if (_isTikTokHost(host)) {
      return RouteDecision(
        normalizedUri: normalized,
        source: MediaSource.tiktok,
        primaryEngineId: 'yt-dlp',
        fallbackEngineId: 'gallery-dl',
        note: 'Bài đăng Photo Mode có thể cần gallery-dl ở giai đoạn mở rộng.',
      );
    }

    if (_isInstagramHost(host)) {
      final path = normalized.path.toLowerCase();
      if (path.startsWith('/stories/')) {
        throw const EngineError(
          code: EngineErrorCode.authRequired,
          message:
              'Instagram Stories yêu cầu đăng nhập. Ứng dụng chỉ hỗ trợ nội dung công khai không cần tài khoản.',
        );
      }
      final isReel = path.contains('/reel/') ||
          path.contains('/reels/') ||
          path.contains('/tv/');
      return RouteDecision(
        normalizedUri: normalized,
        source: MediaSource.instagram,
        primaryEngineId: isReel ? 'yt-dlp' : 'gallery-dl',
        fallbackEngineId: isReel ? 'gallery-dl' : 'yt-dlp',
      );
    }

    if (_isSoundCloudHost(host)) {
      return RouteDecision(
        normalizedUri: normalized,
        source: MediaSource.soundcloud,
        primaryEngineId: 'yt-dlp',
      );
    }

    if (_isSpotifyHost(host)) {
      return RouteDecision(
        normalizedUri: normalized,
        source: MediaSource.spotify,
        // Android resolves Spotify metadata and matches audio on YouTube Music via yt-dlp.
        primaryEngineId: 'yt-dlp',
        note:
            'Spotify: lấy metadata công khai rồi tải audio khớp từ YouTube Music.',
      );
    }

    throw EngineError(
      code: EngineErrorCode.unsupportedSite,
      message: 'Nền tảng "$host" chưa được hỗ trợ.',
    );
  }

  Uri _normalizeUri(Uri uri) {
    final cleanedHost = uri.host.toLowerCase();
    // Strip common tracking query parameters while keeping essential video IDs.
    final filteredQuery = Map<String, String>.from(uri.queryParameters)
      ..removeWhere(
        (key, _) => const <String>{
          'si',
          'igsh',
          'igshid',
          'utm_source',
          'utm_medium',
          'utm_campaign',
          'utm_term',
          'utm_content',
          'fbclid',
        }.contains(key.toLowerCase()),
      );

    return Uri(
      scheme: uri.scheme.toLowerCase(),
      userInfo: uri.userInfo,
      host: cleanedHost,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
      queryParameters: filteredQuery.isEmpty ? null : filteredQuery,
    );
  }

  bool _isHostMatch(String host, Set<String> exactHosts) {
    if (exactHosts.contains(host)) return true;
    for (final candidate in exactHosts) {
      if (host.endsWith('.$candidate')) return true;
    }
    return false;
  }

  bool _isYouTubeHost(String host) => _isHostMatch(host, const <String>{
        'youtube.com',
        'youtu.be',
        'music.youtube.com',
        'm.youtube.com',
      });

  bool _isTikTokHost(String host) => _isHostMatch(host, const <String>{
        'tiktok.com',
        'vt.tiktok.com',
        'vm.tiktok.com',
        'm.tiktok.com',
      });

  bool _isInstagramHost(String host) =>
      _isHostMatch(host, const <String>{'instagram.com', 'instagr.am'});

  bool _isSoundCloudHost(String host) =>
      _isHostMatch(host, const <String>{'soundcloud.com', 'on.soundcloud.com'});

  bool _isSpotifyHost(String host) =>
      _isHostMatch(host, const <String>{'open.spotify.com'});
}
