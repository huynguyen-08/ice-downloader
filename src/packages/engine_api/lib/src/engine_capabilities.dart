import 'media_info.dart';

/// Capability flags exposed by a platform engine implementation.
class EngineCapabilities {
  const EngineCapabilities({
    required this.engineId,
    this.version,
    this.supportedMediaTypes = const <MediaKind>{
      MediaKind.video,
      MediaKind.audio,
    },
    this.supportsRemux = false,
    this.supportsTranscode = false,
    this.supportsMultiConnection = false,
    this.supportsSelfUpdate = false,
  });

  final String engineId;
  final String? version;
  final Set<MediaKind> supportedMediaTypes;
  final bool supportsRemux;
  final bool supportsTranscode;
  final bool supportsMultiConnection;
  final bool supportsSelfUpdate;

  factory EngineCapabilities.fromJson(Map<String, Object?> json) {
    final rawKinds =
        json['supportedMediaTypes'] as List<Object?>? ?? const <Object?>[];
    return EngineCapabilities(
      engineId: (json['engineId'] as String?) ?? 'yt-dlp',
      version: json['version'] as String?,
      supportedMediaTypes:
          rawKinds.whereType<String>().map(MediaKind.fromName).toSet(),
      supportsRemux: (json['supportsRemux'] as bool?) ?? false,
      supportsTranscode: (json['supportsTranscode'] as bool?) ?? false,
      supportsMultiConnection:
          (json['supportsMultiConnection'] as bool?) ?? false,
      supportsSelfUpdate: (json['supportsSelfUpdate'] as bool?) ?? false,
    );
  }
}

/// Runtime availability snapshot for an engine and its dependencies.
class EngineHealth {
  const EngineHealth({
    required this.engineId,
    required this.isReady,
    this.engineVersion,
    this.ffmpegAvailable = false,
    this.aria2Available = false,
    this.quickJsAvailable = false,
    this.message,
  });

  final String engineId;
  final bool isReady;
  final String? engineVersion;
  final bool ffmpegAvailable;
  final bool aria2Available;
  final bool quickJsAvailable;
  final String? message;

  factory EngineHealth.fromJson(Map<String, Object?> json) {
    return EngineHealth(
      engineId: (json['engineId'] as String?) ?? 'yt-dlp',
      isReady: (json['isReady'] as bool?) ?? false,
      engineVersion: json['engineVersion'] as String?,
      ffmpegAvailable: (json['ffmpegAvailable'] as bool?) ?? false,
      aria2Available: (json['aria2Available'] as bool?) ?? false,
      quickJsAvailable: (json['quickJsAvailable'] as bool?) ?? false,
      message: json['message'] as String?,
    );
  }
}
