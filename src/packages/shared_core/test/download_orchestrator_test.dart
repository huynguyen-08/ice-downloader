import 'dart:async';

import 'package:engine_api/engine_api.dart';
import 'package:shared_core/shared_core.dart';
import 'package:test/test.dart';

class _FakeEngine implements MediaEngine {
  _FakeEngine(this.handler);

  final Stream<DownloadProgress> Function(DownloadRequest request, int callCount)
      handler;
  int calls = 0;
  final List<String> canceledIds = <String>[];

  @override
  String get id => 'yt-dlp';

  @override
  bool canHandle(Uri url) => true;

  @override
  Future<EngineCapabilities> capabilities() async =>
      const EngineCapabilities(engineId: 'yt-dlp');

  @override
  Future<EngineHealth> checkHealth() async =>
      const EngineHealth(engineId: 'yt-dlp', isReady: true);

  @override
  Future<MediaInfo> extract(Uri url, {CancelToken? cancelToken}) async =>
      MediaInfo(
        sourceUrl: url.toString(),
        canonicalUrl: url.toString(),
        extractorKey: 'youtube',
        kind: MediaKind.video,
        title: 'Demo',
      );

  @override
  Stream<DownloadProgress> download(DownloadRequest request) {
    calls += 1;
    return handler(request, calls);
  }

  @override
  Future<void> cancel(String taskId) async {
    canceledIds.add(taskId);
  }
}

void main() {
  group('DownloadOrchestrator', () {
    test('retries retryable networkError and succeeds', () async {
      final engine = _FakeEngine((req, count) async* {
        if (count == 1) {
          throw const EngineError(
            code: EngineErrorCode.networkError,
            message: 'Connection reset',
          );
        }
        yield DownloadProgress(
          taskId: req.taskId,
          stage: ProgressStage.completed,
          fraction: 1.0,
          outputFilePath: '/tmp/out.mp4',
        );
      });

      final orchestrator = DownloadOrchestrator(
        engines: <String, MediaEngine>{'yt-dlp': engine},
        baseRetryDelay: const Duration(milliseconds: 10),
      );

      final events = <OrchestratorEvent>[];
      final sub = orchestrator.events.listen(events.add);

      orchestrator.enqueue(
        DownloadRequest(
          taskId: 't1',
          url: Uri.parse('https://youtu.be/abc'),
          engineId: 'yt-dlp',
          targetContainer: 'mp4',
          outputDirectory: '/tmp',
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(engine.calls, 2);
      expect(
        events.any((e) => e.state == OrchestratorTaskState.completed),
        isTrue,
      );

      await sub.cancel();
      await orchestrator.dispose();
    });

    test('does not retry non-retryable authRequired errors', () async {
      final engine = _FakeEngine((req, count) async* {
        throw const EngineError(
          code: EngineErrorCode.authRequired,
          message: 'Private video',
        );
      });

      final orchestrator = DownloadOrchestrator(
        engines: <String, MediaEngine>{'yt-dlp': engine},
        baseRetryDelay: const Duration(milliseconds: 10),
      );

      final events = <OrchestratorEvent>[];
      final sub = orchestrator.events.listen(events.add);

      orchestrator.enqueue(
        DownloadRequest(
          taskId: 't2',
          url: Uri.parse('https://youtu.be/private'),
          engineId: 'yt-dlp',
          targetContainer: 'mp4',
          outputDirectory: '/tmp',
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(engine.calls, 1);
      expect(events.last.state, OrchestratorTaskState.failed);
      expect(events.last.error?.code, EngineErrorCode.authRequired);

      await sub.cancel();
      await orchestrator.dispose();
    });
  });
}
