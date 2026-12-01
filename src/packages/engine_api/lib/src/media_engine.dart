import 'cancel_token.dart';
import 'download_progress.dart';
import 'download_request.dart';
import 'engine_capabilities.dart';
import 'media_info.dart';

/// Platform-agnostic contract implemented by Android and Desktop adapters.
abstract class MediaEngine {
  /// Unique engine identifier (e.g. `yt-dlp`, `gallery-dl`, `spotdl`).
  String get id;

  /// Returns current capabilities supported on the host platform.
  Future<EngineCapabilities> capabilities();

  /// Checks whether the engine runtime and dependencies are ready.
  Future<EngineHealth> checkHealth();

  /// Returns true if this engine can handle [url] without network calls.
  bool canHandle(Uri url);

  /// Extracts normalized metadata and available formats without downloading.
  Future<MediaInfo> extract(
    Uri url, {
    CancelToken? cancelToken,
  });

  /// Starts downloading [request] and streams normalized progress updates.
  Stream<DownloadProgress> download(DownloadRequest request);

  /// Cancels an active download and cleans up temporary files.
  Future<void> cancel(String taskId);
}
