import 'package:engine_api/engine_api.dart';
import 'package:shared_core/shared_core.dart';
import 'package:test/test.dart';

void main() {
  const router = UrlRouter();

  group('UrlRouter', () {
    test('routes YouTube, TikTok, Instagram, SoundCloud, and Spotify', () {
      final yt = router.route('https://youtu.be/dQw4w9WgXcQ?si=tracking123');
      expect(yt.source, MediaSource.youtube);
      expect(yt.primaryEngineId, 'yt-dlp');
      expect(yt.normalizedUri.queryParameters.containsKey('si'), isFalse);

      final tt = router.route('https://vt.tiktok.com/ZS12345/');
      expect(tt.source, MediaSource.tiktok);
      expect(tt.primaryEngineId, 'yt-dlp');

      final igReel = router.route('https://www.instagram.com/reel/Cx123/?igsh=abc');
      expect(igReel.source, MediaSource.instagram);
      expect(igReel.primaryEngineId, 'yt-dlp');

      final igPost = router.route('https://www.instagram.com/p/Cx123/');
      expect(igPost.source, MediaSource.instagram);
      expect(igPost.primaryEngineId, 'gallery-dl');

      final sc = router.route('https://soundcloud.com/artist/track');
      expect(sc.source, MediaSource.soundcloud);
      expect(sc.primaryEngineId, 'yt-dlp');

      final sp = router.route('https://open.spotify.com/track/123');
      expect(sp.source, MediaSource.spotify);
      expect(sp.primaryEngineId, 'yt-dlp');
    });

    test('explicitly rejects Douyin URLs', () {
      for (final url in const <String>[
        'https://www.douyin.com/video/123456',
        'https://v.douyin.com/iRNB/',
        'https://iesdouyin.com/share/video/123',
      ]) {
        expect(
          () => router.route(url),
          throwsA(
            isA<EngineError>().having(
              (e) => e.code,
              'code',
              EngineErrorCode.unsupportedSite,
            ),
          ),
        );
      }
    });

    test('rejects Instagram Stories as authRequired (public-only policy)', () {
      expect(
        () => router.route('https://www.instagram.com/stories/user/12345/'),
        throwsA(
          isA<EngineError>().having(
            (e) => e.code,
            'code',
            EngineErrorCode.authRequired,
          ),
        ),
      );
    });

    test('rejects invalid URLs and non-HTTP schemes (NEG-01)', () {
      for (final invalid in const <String>[
        '',
        'not a url',
        'file:///etc/passwd',
        'javascript:alert(1)',
      ]) {
        expect(
          () => router.route(invalid),
          throwsA(
            isA<EngineError>().having(
              (e) => e.code,
              'code',
              EngineErrorCode.invalidUrl,
            ),
          ),
        );
      }
    });

    test('extracts URL from shared text snippet', () {
      final decision = router.route(
        'Check out this video https://www.youtube.com/watch?v=abc123&utm_source=share!',
      );
      expect(decision.source, MediaSource.youtube);
      expect(decision.normalizedUri.queryParameters['v'], 'abc123');
    });
  });
}
