import 'package:engine_api/engine_api.dart';
import 'package:shared_core/shared_core.dart';
import 'package:test/test.dart';

void main() {
  const guardrail = NoAuthGuardrail();
  const sanitizer = FilenameSanitizer();
  const mapper = StderrErrorMapper();

  group('NoAuthGuardrail', () {
    test('detects and strips cookie and credential arguments', () {
      final rawArgs = <String>[
        '--no-playlist',
        '--cookies',
        '/tmp/cookies.txt',
        '--cookies-from-browser=chrome',
        '--username',
        'alice',
        '--password=secret',
        '--netrc',
        'https://youtu.be/abc',
      ];
      expect(guardrail.containsAuthArguments(rawArgs), isTrue);

      final cleaned = guardrail.stripAuthArguments(rawArgs);
      expect(cleaned, <String>['--no-playlist', 'https://youtu.be/abc']);
      expect(guardrail.containsAuthArguments(cleaned), isFalse);
    });

    test('does not treat -P (output path) as -p (password)', () {
      expect(guardrail.containsAuthArguments(<String>['-P', '/data/x']), isFalse);
      expect(guardrail.containsAuthArguments(<String>['-p', 'secret']), isTrue);
    });
  });

  group('FilenameSanitizer', () {
    test('blocks path traversal and cleans reserved/forbidden names', () {
      final safe = sanitizer.sanitizeComponent('../../etc/passwd<script>:CON');
      expect(safe.contains('..'), isFalse);
      expect(safe.contains('/'), isFalse);
      expect(safe.contains(':'), isFalse);

      expect(sanitizer.sanitizeComponent('CON'), '_CON');

      final path = sanitizer.resolveSafeOutputPath(
        outputDirectory: '/storage/emulated/0/Download',
        baseName: '../evil*title?',
        extension: 'mp4',
      );
      expect(path.startsWith('/storage/emulated/0/Download/'), isTrue);
      expect(path.endsWith('.mp4'), isTrue);
    });
  });

  group('StderrErrorMapper', () {
    test('maps standard yt-dlp stderr errors to EngineErrorCode', () {
      expect(
        mapper.mapStderr('ERROR: Sign in to confirm you are not a bot').code,
        EngineErrorCode.authRequired,
      );
      expect(
        mapper.mapStderr('ERROR: This video is DRM protected').code,
        EngineErrorCode.drmProtected,
      );
      expect(
        mapper.mapStderr('HTTP Error 429: Too Many Requests').code,
        EngineErrorCode.rateLimited,
      );
      expect(
        mapper.mapStderr('ERROR: Unable to resolve host').code,
        EngineErrorCode.networkError,
      );
      expect(
        mapper.mapStderr('No space left on device').code,
        EngineErrorCode.storageError,
      );
      expect(
        mapper.mapStderr('FFmpeg postprocessing failed').code,
        EngineErrorCode.postProcessFailed,
      );
    });

    test('redacts credential-like tokens from logs', () {
      final redacted = mapper.redactLog('Header Cookie=secret123 failed');
      expect(redacted.contains('secret123'), isFalse);
      expect(redacted.contains('[REDACTED]'), isTrue);
    });
  });

  group('MediaInfo gallery', () {
    test('parses TikTok photo payload from the native bridge', () {
      final info = MediaInfo.fromJson(<String, Object?>{
        'sourceUrl': 'https://vt.tiktok.com/abc/',
        'canonicalUrl': 'https://www.tiktok.com/@u/photo/1',
        'extractorKey': 'tiktok',
        'kind': 'gallery',
        'title': 'Slides',
        'audioUrl': 'https://cdn/music.m4a',
        'referer': 'https://www.tiktok.com/',
        'galleryItems': <Object?>[
          <Object?, Object?>{'type': 'image', 'url': 'https://cdn/1.jpg', 'index': 1},
          <Object?, Object?>{
            'type': 'video',
            'url': 'https://www.instagram.com/p/x/',
            'previewUrl': 'https://cdn/2.jpg',
            'index': 2,
          },
        ],
      });
      expect(info.kind, MediaKind.gallery);
      expect(info.galleryItems, hasLength(2));
      expect(info.galleryItems.first.previewUrl, 'https://cdn/1.jpg');
      expect(info.galleryItems.last.isVideo, isTrue);
      expect(info.audioUrl, isNotNull);
      final roundTrip = MediaInfo.fromJson(info.toJson());
      expect(roundTrip.galleryItems.last.index, 2);
    });
  });
}
