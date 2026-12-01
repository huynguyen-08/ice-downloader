import 'dart:async';

import 'package:engine_api/engine_api.dart';
import 'package:flutter/services.dart';
import 'package:shared_core/shared_core.dart';

/// [MediaEngine] implementation communicating with Kotlin `youtubedl-android`
/// via `MethodChannel` and `EventChannel`.
class AndroidMediaEngine implements MediaEngine {
  AndroidMediaEngine({
    MethodChannel? methodChannel,
    EventChannel? progressChannel,
    UrlRouter urlRouter = const UrlRouter(),
    StderrErrorMapper errorMapper = const StderrErrorMapper(),
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.faltcalt.downloader/engine'),
        _progressChannel = progressChannel ??
            const EventChannel('com.faltcalt.downloader/progress'),
        _urlRouter = urlRouter,
        _errorMapper = errorMapper;

  final MethodChannel _methodChannel;
  final EventChannel _progressChannel;
  final UrlRouter _urlRouter;
  final StderrErrorMapper _errorMapper;

  Stream<Map<String, Object?>>? _rawProgressBroadcast;

  @override
  String get id => 'yt-dlp';

  Stream<Map<String, Object?>> get _progressEvents {
    _rawProgressBroadcast ??= _progressChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) =>
            (event as Map<Object?, Object?>).cast<String, Object?>());
    return _rawProgressBroadcast!;
  }

  @override
  Future<EngineCapabilities> capabilities() async {
    try {
      final result =
          await _methodChannel.invokeMapMethod<String, Object?>('capabilities');
      if (result != null) {
        return EngineCapabilities.fromJson(result);
      }
    } on PlatformException {
      // Fallback to static Android capabilities if native channel is not attached yet.
    } on MissingPluginException {
      // Allows unit/widget tests on host VM without Android runtime.
    }
    return const EngineCapabilities(
      engineId: 'yt-dlp',
      supportedMediaTypes: <MediaKind>{
        MediaKind.video,
        MediaKind.audio,
      },
      supportsRemux: true,
      supportsTranscode: true,
      supportsMultiConnection: true,
      supportsSelfUpdate: false,
    );
  }

  @override
  Future<EngineHealth> checkHealth() async {
    try {
      final result =
          await _methodChannel.invokeMapMethod<String, Object?>('checkHealth');
      if (result != null) {
        return EngineHealth.fromJson(result);
      }
    } on PlatformException catch (e) {
      return EngineHealth(
        engineId: id,
        isReady: false,
        message: e.message ?? 'Không thể kiểm tra runtime Android.',
      );
    } on MissingPluginException {
      return const EngineHealth(
        engineId: 'yt-dlp',
        isReady: false,
        message: 'Android native engine chưa được gắn vào phiên chạy này.',
      );
    }
    return const EngineHealth(engineId: 'yt-dlp', isReady: false);
  }

  /// Updates the bundled yt-dlp (Seal-style). Without [force] the native side
  /// skips if it already checked within the last 24h. Returns `status` + `version`.
  Future<Map<String, Object?>> updateYtDlp({bool force = false}) async {
    try {
      final result = await _methodChannel.invokeMapMethod<String, Object?>(
        'updateYtDlp',
        <String, Object?>{'force': force},
      );
      return result ?? const <String, Object?>{'status': 'skipped'};
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    } on MissingPluginException {
      return const <String, Object?>{'status': 'skipped'};
    }
  }

  /// Opens a finished download (content URI) in another app.
  Future<void> openFile(String uri) async {
    try {
      await _methodChannel
          .invokeMethod<bool>('openFile', <String, Object?>{'uri': uri});
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  /// Asks for POST_NOTIFICATIONS on Android 13+; returns whether notifications may be shown.
  Future<bool> requestNotificationPermission() async {
    try {
      return await _methodChannel
              .invokeMethod<bool>('requestNotificationPermission') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> notificationsEnabled() async {
    try {
      return await _methodChannel.invokeMethod<bool>('notificationsEnabled') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// System folder picker (SAF). Returns `{uri, label}` or null when dismissed.
  Future<Map<String, Object?>?> pickDirectory() async {
    try {
      return await _methodChannel
          .invokeMapMethod<String, Object?>('pickDirectory');
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  @override
  bool canHandle(Uri url) {
    try {
      final decision = _urlRouter.route(url.toString());
      return decision.primaryEngineId == id || decision.fallbackEngineId == id;
    } on EngineError {
      return false;
    }
  }

  @override
  Future<MediaInfo> extract(
    Uri url, {
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCanceled ?? false) {
      throw const EngineError(
        code: EngineErrorCode.canceled,
        message: 'Đã hủy phân tích URL.',
      );
    }

    // Re-validate routing and public-only boundaries before crossing the channel.
    _urlRouter.route(url.toString());

    final extractTaskId = 'extract_${DateTime.now().microsecondsSinceEpoch}';
    cancelToken?.addListener(() {
      unawaited(cancel(extractTaskId));
    });

    try {
      final raw = await _methodChannel.invokeMapMethod<String, Object?>(
        'extract',
        <String, Object?>{
          'taskId': extractTaskId,
          'url': url.toString(),
        },
      );
      if (raw == null) {
        throw const EngineError(
          code: EngineErrorCode.unknown,
          message: 'Không nhận được metadata từ Android engine.',
        );
      }
      return MediaInfo.fromJson(raw);
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  @override
  Stream<DownloadProgress> download(DownloadRequest request) {
    final controller = StreamController<DownloadProgress>();
    StreamSubscription<Map<String, Object?>>? subscription;

    controller.onListen = () {
      subscription = _progressEvents
          .where((event) => event['taskId'] == request.taskId)
          .listen(
        (event) {
          final eventType = event['eventType'] as String? ?? 'progress';
          if (eventType == 'error') {
            final errMap = event['error'];
            if (errMap is Map<Object?, Object?>) {
              controller.addError(
                EngineError.fromJson(errMap.cast<String, Object?>()),
              );
            } else {
              controller.addError(
                _errorMapper.mapStderr((event['message'] as String?) ?? ''),
              );
            }
            unawaited(controller.close());
            return;
          }

          final progress = DownloadProgress.fromJson(event);
          controller.add(progress);
          if (progress.stage == ProgressStage.completed) {
            unawaited(controller.close());
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          controller.addError(error, stackTrace);
        },
      );

      _methodChannel
          .invokeMethod<void>('startDownload', request.toJson())
          .catchError((Object error) {
        if (error is PlatformException) {
          controller.addError(_mapPlatformException(error));
        } else {
          controller.addError(error);
        }
        unawaited(controller.close());
      });
    };

    controller.onCancel = () async {
      await subscription?.cancel();
    };

    return controller.stream;
  }

  @override
  Future<void> cancel(String taskId) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'cancel',
        <String, Object?>{'taskId': taskId},
      );
    } on PlatformException {
      // Ignore cancellation errors if process has already exited.
    } on MissingPluginException {
      // Ignore in non-Android test environments.
    }
  }

  EngineError _mapPlatformException(PlatformException error) {
    final details = error.details;
    if (details is Map<Object?, Object?>) {
      final codeStr = details['errorCode'] as String?;
      if (codeStr != null) {
        return EngineError(
          code: EngineErrorCode.fromName(codeStr),
          message: error.message ?? 'Lỗi từ Android engine.',
          details: details['stderr'] as String?,
        );
      }
    }
    return _errorMapper.mapStderr(error.message ?? error.code);
  }
}
