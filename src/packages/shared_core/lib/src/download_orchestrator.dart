import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:engine_api/engine_api.dart';

import 'stderr_error_mapper.dart';
import 'url_router.dart';

/// Lifecycle states emitted by [DownloadOrchestrator] for a queued download.
enum OrchestratorTaskState {
  queued,
  downloading,
  postProcessing,
  completed,
  failed,
  canceled,
}

/// Snapshot of a task managed by [DownloadOrchestrator].
class OrchestratorEvent {
  const OrchestratorEvent({
    required this.taskId,
    required this.state,
    this.progress,
    this.error,
    this.retryAttempt = 0,
  });

  final String taskId;
  final OrchestratorTaskState state;
  final DownloadProgress? progress;
  final EngineError? error;
  final int retryAttempt;
}

class _QueuedItem {
  _QueuedItem({
    required this.request,
    required this.maxRetries,
  });

  final DownloadRequest request;
  final int maxRetries;
  int retryAttempt = 0;
  bool canceled = false;
  StreamSubscription<DownloadProgress>? subscription;
}

/// Coordinates engine lookup, concurrency limits, and retry/backoff policies.
class DownloadOrchestrator {
  DownloadOrchestrator({
    required Map<String, MediaEngine> engines,
    UrlRouter urlRouter = const UrlRouter(),
    StderrErrorMapper errorMapper = const StderrErrorMapper(),
    int maxConcurrentDownloads = 2,
    Duration baseRetryDelay = const Duration(seconds: 2),
  })  : _engines = Map<String, MediaEngine>.unmodifiable(engines),
        _urlRouter = urlRouter,
        _errorMapper = errorMapper,
        _maxConcurrentDownloads = maxConcurrentDownloads.clamp(1, 4),
        _baseRetryDelay = baseRetryDelay;

  final Map<String, MediaEngine> _engines;
  final UrlRouter _urlRouter;
  final StderrErrorMapper _errorMapper;
  int _maxConcurrentDownloads;
  final Duration _baseRetryDelay;

  final Queue<_QueuedItem> _pendingQueue = Queue<_QueuedItem>();
  final Map<String, _QueuedItem> _activeItems = <String, _QueuedItem>{};
  final Map<String, _QueuedItem> _allItems = <String, _QueuedItem>{};
  final StreamController<OrchestratorEvent> _eventsController =
      StreamController<OrchestratorEvent>.broadcast();

  Stream<OrchestratorEvent> get events => _eventsController.stream;

  int get maxConcurrentDownloads => _maxConcurrentDownloads;

  set maxConcurrentDownloads(int value) {
    _maxConcurrentDownloads = value.clamp(1, 4);
    _pumpQueue();
  }

  /// Resolves [rawUrl], picks the matching [MediaEngine], and extracts metadata.
  Future<MediaInfo> inspectUrl(
    String rawUrl, {
    CancelToken? cancelToken,
  }) async {
    final decision = _urlRouter.route(rawUrl);
    final engine = _engines[decision.primaryEngineId];
    if (engine == null) {
      throw EngineError(
        code: EngineErrorCode.engineMissing,
        message:
            'Engine "${decision.primaryEngineId}" chưa khả dụng trên nền tảng này.',
      );
    }
    return engine.extract(decision.normalizedUri, cancelToken: cancelToken);
  }

  /// Enqueues [request] and begins execution when a concurrency slot is free.
  void enqueue(
    DownloadRequest request, {
    int maxRetries = 3,
  }) {
    final item = _QueuedItem(request: request, maxRetries: maxRetries);
    _allItems[request.taskId] = item;
    _pendingQueue.addLast(item);
    _emit(
      OrchestratorEvent(
        taskId: request.taskId,
        state: OrchestratorTaskState.queued,
      ),
    );
    _pumpQueue();
  }

  /// Cancels a queued or active download and cleans up via its engine.
  Future<void> cancel(String taskId) async {
    final item = _allItems[taskId];
    if (item == null) return;
    item.canceled = true;
    _pendingQueue.remove(item);
    await item.subscription?.cancel();

    if (_activeItems.remove(taskId) != null) {
      final engine = _engines[item.request.engineId];
      if (engine != null) {
        await engine.cancel(taskId);
      }
    }

    _allItems.remove(taskId);
    _emit(
      OrchestratorEvent(
        taskId: taskId,
        state: OrchestratorTaskState.canceled,
      ),
    );
    _pumpQueue();
  }

  void _pumpQueue() {
    while (_activeItems.length < _maxConcurrentDownloads &&
        _pendingQueue.isNotEmpty) {
      final next = _pendingQueue.removeFirst();
      if (next.canceled) continue;
      _startItem(next);
    }
  }

  void _startItem(_QueuedItem item) {
    final taskId = item.request.taskId;
    final engine = _engines[item.request.engineId];
    if (engine == null) {
      _allItems.remove(taskId);
      _emit(
        OrchestratorEvent(
          taskId: taskId,
          state: OrchestratorTaskState.failed,
          error: EngineError(
            code: EngineErrorCode.engineMissing,
            message: 'Không tìm thấy engine "${item.request.engineId}".',
          ),
        ),
      );
      _pumpQueue();
      return;
    }

    _activeItems[taskId] = item;
    var terminalEmitted = false;

    item.subscription = engine.download(item.request).listen(
      (progress) {
        if (item.canceled) return;
        final mappedState = switch (progress.stage) {
          ProgressStage.merging ||
          ProgressStage.converting ||
          ProgressStage.finalizing =>
            OrchestratorTaskState.postProcessing,
          ProgressStage.completed => OrchestratorTaskState.completed,
          _ => OrchestratorTaskState.downloading,
        };

        if (mappedState == OrchestratorTaskState.completed) {
          terminalEmitted = true;
          _activeItems.remove(taskId);
          _allItems.remove(taskId);
        }

        _emit(
          OrchestratorEvent(
            taskId: taskId,
            state: mappedState,
            progress: progress,
            retryAttempt: item.retryAttempt,
          ),
        );

        if (terminalEmitted) {
          _pumpQueue();
        }
      },
      onError: (Object error, StackTrace _) {
        if (item.canceled || terminalEmitted) return;
        _activeItems.remove(taskId);
        final mapped = error is EngineError
            ? error
            : _errorMapper.mapStderr(error.toString());

        if (mapped.isRetryable && item.retryAttempt < item.maxRetries) {
          item.retryAttempt += 1;
          final multiplier = pow(2, item.retryAttempt - 1).toInt();
          final delay = _baseRetryDelay * multiplier;
          _emit(
            OrchestratorEvent(
              taskId: taskId,
              state: OrchestratorTaskState.queued,
              error: mapped,
              retryAttempt: item.retryAttempt,
            ),
          );
          Timer(delay, () {
            if (!item.canceled) {
              _pendingQueue.addFirst(item);
              _pumpQueue();
            }
          });
        } else {
          terminalEmitted = true;
          _allItems.remove(taskId);
          _emit(
            OrchestratorEvent(
              taskId: taskId,
              state: OrchestratorTaskState.failed,
              error: mapped,
              retryAttempt: item.retryAttempt,
            ),
          );
        }
        _pumpQueue();
      },
      onDone: () {
        if (item.canceled || terminalEmitted) return;
        _activeItems.remove(taskId);
        _allItems.remove(taskId);
        _pumpQueue();
      },
    );
  }

  void _emit(OrchestratorEvent event) {
    if (!_eventsController.isClosed) {
      _eventsController.add(event);
    }
  }

  Future<void> dispose() async {
    for (final item in List<_QueuedItem>.of(_allItems.values)) {
      await item.subscription?.cancel();
    }
    _pendingQueue.clear();
    _activeItems.clear();
    _allItems.clear();
    await _eventsController.close();
  }
}
