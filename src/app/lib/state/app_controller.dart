import 'dart:async';

import 'package:engine_api/engine_api.dart';
import 'package:faltcalt_android_engine/faltcalt_android_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_core/shared_core.dart';
import 'package:storage/storage.dart';

import '../l10n/strings.dart';

/// Central application state coordinator connecting Flutter UI,
/// `shared_core`, `storage`, and the Android `MediaEngine`.
class AppController extends ChangeNotifier {
  AppController({
    required TaskRepository repository,
    required MediaEngine engine,
    ShareIntentBridge? shareIntentBridge,
    UrlRouter urlRouter = const UrlRouter(),
  })  : _repository = repository,
        _engine = engine,
        _shareIntentBridge = shareIntentBridge,
        _urlRouter = urlRouter {
    _orchestrator = DownloadOrchestrator(
      engines: <String, MediaEngine>{_engine.id: _engine},
      urlRouter: _urlRouter,
    );
  }

  final TaskRepository _repository;
  final MediaEngine _engine;
  final ShareIntentBridge? _shareIntentBridge;
  final UrlRouter _urlRouter;
  late final DownloadOrchestrator _orchestrator;

  StreamSubscription<OrchestratorEvent>? _orchestratorSub;
  StreamSubscription<String>? _shareSub;

  AppSettings _settings = const AppSettings();
  List<TaskRecord> _tasks = <TaskRecord>[];
  EngineHealth _engineHealth = const EngineHealth(
    engineId: 'yt-dlp',
    isReady: false,
    message: 'Checking Android runtime...',
  );

  bool _isExtracting = false;
  bool _isUpdatingEngine = false;
  bool _notificationsGranted = false;
  String? _pendingSharedUrl;
  final Map<String, int> _lastPersistedProgressMs = <String, int>{};

  AppSettings get settings => _settings;
  S get _s => S.forCode(_settings.language);
  List<TaskRecord> get tasks => List<TaskRecord>.unmodifiable(_tasks);
  EngineHealth get engineHealth => _engineHealth;
  bool get isExtracting => _isExtracting;
  bool get isUpdatingEngine => _isUpdatingEngine;
  bool get notificationsGranted => _notificationsGranted;
  List<TaskRecord> get completedTasks => _tasks
      .where((t) => t.status == TaskStatus.completed)
      .toList(growable: false);
  String? get pendingSharedUrl => _pendingSharedUrl;

  int get activeTasksCount => _tasks.where((t) => t.status.isActive).length;

  Future<void> initialize() async {
    await _repository.initialize();
    await _repository.recoverInterruptedTasks();
    _settings = await _repository.loadSettings();
    _orchestrator.maxConcurrentDownloads = _settings.maxConcurrentDownloads;
    _tasks = await _repository.listTasks();

    _orchestratorSub = _orchestrator.events.listen(_handleOrchestratorEvent);
    await refreshEngineHealth();
    // Like Seal: keep yt-dlp fresh in the background (native side throttles to once/24h).
    unawaited(updateYtDlp().then((_) {}, onError: (Object _) {}));

    final bridge = _shareIntentBridge;
    if (bridge != null) {
      final initialShared = await bridge.consumeInitialSharedText();
      if (initialShared != null) {
        _pendingSharedUrl = _urlRouter.extractUrlFromText(initialShared);
      }
      _shareSub = bridge.sharedTextStream().listen((rawText) {
        final extracted = _urlRouter.extractUrlFromText(rawText);
        if (extracted != null) {
          _pendingSharedUrl = extracted;
          notifyListeners();
        }
      });
    }

    notifyListeners();
  }

  String? consumePendingSharedUrl() {
    final url = _pendingSharedUrl;
    _pendingSharedUrl = null;
    return url;
  }

  Future<void> refreshEngineHealth() async {
    _engineHealth = await _engine.checkHealth();
    notifyListeners();
  }

  /// Validates and previews routing for live input feedback in the UI.
  RouteDecision? previewRoute(String rawInput) {
    if (rawInput.trim().isEmpty) return null;
    try {
      return _urlRouter.route(rawInput);
    } on EngineError {
      return null;
    }
  }

  /// Returns the routing error when [rawInput] is non-empty but invalid/unsupported.
  EngineError? validateInputError(String rawInput) {
    if (rawInput.trim().isEmpty) return null;
    try {
      _urlRouter.route(rawInput);
      return null;
    } on EngineError catch (e) {
      return e;
    }
  }

  Future<MediaInfo> extractMetadata(
    String rawInput, {
    CancelToken? cancelToken,
  }) async {
    final decision = _urlRouter.route(rawInput);
    if (decision.primaryEngineId != _engine.id &&
        decision.fallbackEngineId != _engine.id) {
      throw EngineError(
        code: EngineErrorCode.unsupportedSite,
        message: _s.sourceNotEnabled(decision.source.displayName),
      );
    }

    _isExtracting = true;
    notifyListeners();
    try {
      return await _engine.extract(
        decision.normalizedUri,
        cancelToken: cancelToken,
      );
    } finally {
      _isExtracting = false;
      notifyListeners();
    }
  }

  /// Updates yt-dlp; returns a user-facing status line. Throws [EngineError] on failure.
  Future<String> updateYtDlp({bool force = false}) async {
    final engine = _engine;
    if (engine is! AndroidMediaEngine || _isUpdatingEngine) {
      return _s.ytDlpUpdateResult('busy', '');
    }
    _isUpdatingEngine = true;
    notifyListeners();
    try {
      final result = await engine.updateYtDlp(force: force);
      final version = result['version'] as String? ?? '';
      await refreshEngineHealth();
      return _s.ytDlpUpdateResult(result['status'] as String? ?? '', version);
    } finally {
      _isUpdatingEngine = false;
      notifyListeners();
    }
  }

  /// Enqueues one task per selected playlist entry (best quality each).
  Future<int> enqueuePlaylist({
    required List<MediaInfo> entries,
    required bool audioOnly,
    required String targetContainer,
  }) async {
    for (final entry in entries) {
      await enqueueDownload(
        mediaInfo: entry,
        targetContainer: targetContainer,
        postProcessMode: _settings.defaultPostProcessMode,
        audioOnly: audioOnly || entry.kind == MediaKind.audio,
      );
    }
    return entries.length;
  }

  /// Enqueues one task that downloads the chosen pictures of an image post.
  /// [mode] is `images` (each picture as a file) or `slideshow` (one MP4 with music).
  Future<TaskRecord> enqueueGallery({
    required MediaInfo post,
    required List<GalleryItem> items,
    required String mode,
  }) {
    final slideshow = mode == 'slideshow';
    final allVideos = items.every((i) => i.isVideo);
    return enqueueDownload(
      mediaInfo: post,
      targetContainer: slideshow || allVideos ? 'mp4' : 'jpg',
      postProcessMode: PostProcessMode.none,
      kindOverride: slideshow ? MediaKind.video : MediaKind.gallery,
      galleryOptions: <String, Object?>{
        'galleryItems': items.map((i) => i.toJson()).toList(),
        'galleryMode': mode,
        'audioUrl': post.audioUrl,
        'referer': post.referer,
        'itemCount': items.length,
      },
    );
  }

  /// Opens the saved file of a completed task.
  Future<void> openOutput(TaskRecord task) async {
    final uri = task.outputFilePath;
    final engine = _engine;
    if (uri == null || engine is! AndroidMediaEngine) {
      throw EngineError(
        code: EngineErrorCode.storageError,
        message: _s.savedFileMissing,
      );
    }
    await engine.openFile(uri);
  }

  /// Requests POST_NOTIFICATIONS (Android 13+) when notifications are enabled in settings.
  Future<void> ensureNotificationPermission() async {
    final engine = _engine;
    if (engine is! AndroidMediaEngine || !_settings.notificationsEnabled)
      return;
    _notificationsGranted = await engine.requestNotificationPermission();
    notifyListeners();
  }

  Future<void> refreshNotificationStatus() async {
    final engine = _engine;
    if (engine is! AndroidMediaEngine) return;
    _notificationsGranted = await engine.notificationsEnabled();
    notifyListeners();
  }

  /// Lets the user pick a download folder (SAF). Returns false when dismissed.
  Future<bool> pickOutputDirectory() async {
    final engine = _engine;
    if (engine is! AndroidMediaEngine) return false;
    final picked = await engine.pickDirectory();
    if (picked == null) return false;
    await updateSettings(_settings.copyWith(
      outputTreeUri: picked['uri'] as String?,
      defaultOutputDir: picked['label'] as String? ?? _s.pickedFolder,
    ));
    return true;
  }

  Future<void> resetOutputDirectory() => updateSettings(_settings.copyWith(
        clearOutputTree: true,
        defaultOutputDir: const AppSettings().defaultOutputDir,
      ));

  /// Options every download needs from the current settings.
  Map<String, Object?> _settingsExtras() => <String, Object?>{
        'outputTreeUri': _settings.outputTreeUri,
        'wifiOnly': _settings.wifiOnly,
        'rateLimitKbps': _settings.rateLimitKbps,
        'notify': _settings.notificationsEnabled,
        'lang': _settings.language,
      };

  /// Full, copyable error report (message + raw yt-dlp output) for a failed task.
  Future<String> errorReport(TaskRecord task) async {
    final events = await _repository.listEvents(task.id);
    final lastError = events.lastWhere(
      (e) => e.level == 'error',
      orElse: () => TaskEvent(
        taskId: task.id,
        level: 'error',
        stage: 'download',
        message: buildErrorReport(
          error: EngineError(
            code: EngineErrorCode.fromName(task.errorCode),
            message: task.errorMessage ?? _s.noErrorInfo,
          ),
          url: task.canonicalUrl ?? task.sourceUrl,
        ),
        createdAtMs: task.updatedAtMs,
      ),
    );
    return lastError.message;
  }

  String buildErrorReport({required EngineError error, required String url}) {
    return <String>[
      _s.reportTitle,
      '${_s.reportTime}: ${DateTime.now().toIso8601String()}',
      'URL: $url',
      'Engine: ${_engineHealth.engineId} ${_engineHealth.engineVersion ?? ''}'
          .trim(),
      '${_s.reportCode}: ${error.code.name}',
      '${_s.reportMessage}: ${error.message}',
      '',
      '--- Output ---',
      (error.details == null || error.details!.trim().isEmpty)
          ? _s.reportNoOutput
          : error.details!.trim(),
    ].join('\n');
  }

  Future<TaskRecord> enqueueDownload({
    required MediaInfo mediaInfo,
    required String targetContainer,
    required PostProcessMode postProcessMode,
    String? formatId,
    bool audioOnly = false,
    bool embedMetadata = true,
    bool embedThumbnail = false,
    bool downloadSubtitles = false,
    MediaKind? kindOverride,
    Map<String, Object?> galleryOptions = const <String, Object?>{},
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final taskId = 'task_${now}_${_tasks.length}';

    final record = TaskRecord(
      id: taskId,
      sourceUrl: mediaInfo.sourceUrl,
      canonicalUrl: mediaInfo.canonicalUrl,
      extractorKey: mediaInfo.extractorKey,
      engineId: _engine.id,
      mediaKind: kindOverride ?? (audioOnly ? MediaKind.audio : mediaInfo.kind),
      title: mediaInfo.title,
      author: mediaInfo.author,
      durationMs: mediaInfo.duration?.inMilliseconds,
      thumbnailUrl: mediaInfo.thumbnailUrl,
      formatId: formatId,
      targetContainer: targetContainer,
      postProcessMode: postProcessMode,
      options: <String, Object?>{
        'embedMetadata': embedMetadata,
        'embedThumbnail': embedThumbnail,
        'downloadSubtitles': downloadSubtitles,
        'audioOnly': audioOnly,
        ...galleryOptions,
      },
      outputDir: _settings.defaultOutputDir,
      status: TaskStatus.queued,
      createdAtMs: now,
      updatedAtMs: now,
    );

    await _repository.upsertTask(record);
    _tasks = <TaskRecord>[record, ..._tasks];
    notifyListeners();

    final request = DownloadRequest(
      taskId: taskId,
      url: Uri.parse(mediaInfo.canonicalUrl.isNotEmpty
          ? mediaInfo.canonicalUrl
          : mediaInfo.sourceUrl),
      engineId: _engine.id,
      formatId: formatId,
      title: mediaInfo.title,
      targetContainer: targetContainer,
      postProcessMode: postProcessMode,
      outputDirectory: _settings.defaultOutputDir,
      filenameTemplate: _settings.filenameTemplate,
      embedMetadata: embedMetadata,
      embedThumbnail: embedThumbnail,
      downloadSubtitles: downloadSubtitles,
      useMultiConnection: _settings.useAria2,
      audioOnly: audioOnly,
      extras: <String, Object?>{..._settingsExtras(), ...galleryOptions},
    );

    _orchestrator.enqueue(
      request,
      maxRetries: _settings.autoRetryNetworkErrors ? 3 : 0,
    );
    return record;
  }

  Future<void> cancelTask(String taskId) async {
    await _orchestrator.cancel(taskId);
  }

  Future<void> retryTask(TaskRecord task) async {
    if (task.status != TaskStatus.failed &&
        task.status != TaskStatus.canceled) {
      return;
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final resetTask = task.copyWith(
      status: TaskStatus.queued,
      progressFraction: 0.0,
      clearError: true,
      updatedAtMs: now,
    );
    await _repository.upsertTask(resetTask);
    _replaceTaskInMemory(resetTask);
    notifyListeners();

    final request = DownloadRequest(
      taskId: task.id,
      url: Uri.parse(task.canonicalUrl ?? task.sourceUrl),
      engineId: task.engineId,
      formatId: task.formatId,
      title: task.title,
      targetContainer: task.targetContainer,
      postProcessMode: task.postProcessMode,
      outputDirectory: task.outputDir,
      filenameTemplate: _settings.filenameTemplate,
      embedMetadata: (task.options['embedMetadata'] as bool?) ?? true,
      embedThumbnail: (task.options['embedThumbnail'] as bool?) ?? false,
      downloadSubtitles: (task.options['downloadSubtitles'] as bool?) ?? false,
      useMultiConnection: _settings.useAria2,
      audioOnly: (task.options['audioOnly'] as bool?) ?? false,
      extras: <String, Object?>{
        ..._settingsExtras(),
        for (final key in const <String>[
          'galleryItems',
          'galleryMode',
          'audioUrl',
          'referer',
        ])
          if (task.options[key] != null) key: task.options[key],
      },
    );

    _orchestrator.enqueue(
      request,
      maxRetries: _settings.autoRetryNetworkErrors ? 3 : 0,
    );
  }

  Future<void> deleteTask(String taskId) async {
    await _repository.deleteTask(taskId);
    _tasks = _tasks.where((t) => t.id != taskId).toList();
    notifyListeners();
  }

  Future<void> clearCompletedHistory() async {
    await _repository.clearCompletedHistory();
    _tasks = _tasks.where((t) => t.status != TaskStatus.completed).toList();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings updated) async {
    _settings = updated;
    _orchestrator.maxConcurrentDownloads = updated.maxConcurrentDownloads;
    await _repository.saveSettings(updated);
    notifyListeners();
  }

  void _handleOrchestratorEvent(OrchestratorEvent event) {
    final index = _tasks.indexWhere((t) => t.id == event.taskId);
    if (index < 0) return;

    final current = _tasks[index];
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    final nextStatus = switch (event.state) {
      OrchestratorTaskState.queued => TaskStatus.queued,
      OrchestratorTaskState.downloading => TaskStatus.downloading,
      OrchestratorTaskState.postProcessing => TaskStatus.postProcessing,
      OrchestratorTaskState.completed => TaskStatus.completed,
      OrchestratorTaskState.failed => TaskStatus.failed,
      OrchestratorTaskState.canceled => TaskStatus.canceled,
    };

    if (!current.status.canTransitionTo(nextStatus)) {
      return;
    }

    final progress = event.progress;
    final updated = current.copyWith(
      status: nextStatus,
      progressFraction: nextStatus == TaskStatus.completed
          ? 1.0
          : (progress?.fraction ?? current.progressFraction),
      downloadedBytes: progress?.downloadedBytes ?? current.downloadedBytes,
      totalBytes: progress?.totalBytes ?? current.totalBytes,
      outputFilePath: progress?.outputFilePath ?? current.outputFilePath,
      retryCount: event.retryAttempt,
      errorCode: event.error?.code.name,
      errorMessage: event.error?.message,
      clearError: event.error == null && nextStatus != TaskStatus.failed,
      updatedAtMs: now,
      startedAtMs: current.startedAtMs ??
          (nextStatus == TaskStatus.downloading ? now : null),
      completedAtMs: nextStatus == TaskStatus.completed ? now : null,
    );

    _replaceTaskInMemory(updated);
    notifyListeners();

    final failure = event.error;
    if (nextStatus == TaskStatus.failed && failure != null) {
      unawaited(_repository.appendEvent(TaskEvent(
        taskId: updated.id,
        level: 'error',
        stage: 'download',
        message: buildErrorReport(
          error: failure,
          url: updated.canonicalUrl ?? updated.sourceUrl,
        ),
        createdAtMs: now,
      )));
    }

    final statusChanged = current.status != updated.status;
    final lastPersist = _lastPersistedProgressMs[updated.id] ?? 0;
    if (statusChanged || now - lastPersist >= 1000) {
      _lastPersistedProgressMs[updated.id] = now;
      unawaited(_repository.upsertTask(updated));
    }
  }

  void _replaceTaskInMemory(TaskRecord updated) {
    _tasks =
        _tasks.map((item) => item.id == updated.id ? updated : item).toList();
  }

  @override
  void dispose() {
    unawaited(_orchestratorSub?.cancel());
    unawaited(_shareSub?.cancel());
    unawaited(_orchestrator.dispose());
    unawaited(_repository.close());
    super.dispose();
  }
}
