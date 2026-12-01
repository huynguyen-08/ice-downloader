import 'package:engine_api/engine_api.dart';
import 'package:faltcalt_downloader/app.dart';
import 'package:faltcalt_downloader/state/app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

class _TestEngine implements MediaEngine {
  @override
  String get id => 'yt-dlp';

  @override
  bool canHandle(Uri url) => true;

  @override
  Future<EngineCapabilities> capabilities() async =>
      const EngineCapabilities(engineId: 'yt-dlp');

  @override
  Future<EngineHealth> checkHealth() async => const EngineHealth(
        engineId: 'yt-dlp',
        isReady: true,
        engineVersion: '2026.10.26',
        ffmpegAvailable: true,
        quickJsAvailable: true,
      );

  @override
  Future<MediaInfo> extract(Uri url, {CancelToken? cancelToken}) async =>
      MediaInfo(
        sourceUrl: url.toString(),
        canonicalUrl: url.toString(),
        extractorKey: 'youtube',
        kind: MediaKind.video,
        title: 'Test Video',
      );

  @override
  Stream<DownloadProgress> download(DownloadRequest request) =>
      const Stream<DownloadProgress>.empty();

  @override
  Future<void> cancel(String taskId) async {}
}

void main() {
  testWidgets('renders Material You tabs and rejects Douyin URLs in UI',
      (tester) async {
    final controller = AppController(
      repository: InMemoryTaskRepository(),
      engine: _TestEngine(),
    );
    await controller.initialize();

    await tester.pumpWidget(FaltCaltApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Ice Downloader'), findsAtLeastNWidgets(1));
    expect(find.text('Tải xuống'), findsOneWidget);
    expect(find.text('Hàng đợi'), findsOneWidget);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.textContaining('Douyin'), findsNothing);

    await tester.enterText(
      find.byType(TextField),
      'https://v.douyin.com/iRNB/',
    );
    await tester.pump();

    expect(
      find.text('Nền tảng "v.douyin.com" chưa được hỗ trợ.'),
      findsOneWidget,
    );
  });

  testWidgets('language switch turns the UI into English', (tester) async {
    final controller = AppController(
      repository: InMemoryTaskRepository(),
      engine: _TestEngine(),
    );
    await controller.initialize();
    await tester.pumpWidget(FaltCaltApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Công khai'), findsNothing);
    await tester.tap(find.text('🇻🇳'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('🇬🇧  English'));
    await tester.pumpAndSettle();

    expect(controller.settings.language, 'en');
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Paste a media link'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'https://v.douyin.com/iRNB/');
    await tester.pump();
    expect(find.text('This site or link type is not supported.'), findsOneWidget);
  });
}
