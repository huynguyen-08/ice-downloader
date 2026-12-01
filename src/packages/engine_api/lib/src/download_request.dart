/// Post-processing strategy applied after raw streams finish downloading.
enum PostProcessMode {
  none,
  remuxOnly,
  transcode;

  static PostProcessMode fromName(String? value) {
    for (final mode in PostProcessMode.values) {
      if (mode.name == value) return mode;
    }
    return PostProcessMode.remuxOnly;
  }
}

/// Request payload dispatched to a [MediaEngine] for downloading.
class DownloadRequest {
  const DownloadRequest({
    required this.taskId,
    required this.url,
    required this.engineId,
    required this.targetContainer,
    required this.outputDirectory,
    this.formatId,
    this.title,
    this.postProcessMode = PostProcessMode.remuxOnly,
    this.filenameTemplate = '%(title)s [%(id)s].%(ext)s',
    this.embedMetadata = true,
    this.embedThumbnail = false,
    this.downloadSubtitles = false,
    this.useMultiConnection = false,
    this.audioOnly = false,
    this.extras = const <String, Object?>{},
  });

  final String taskId;
  final Uri url;
  final String engineId;
  final String? formatId;
  final String? title;
  final String targetContainer;
  final PostProcessMode postProcessMode;
  final String outputDirectory;
  final String filenameTemplate;
  final bool embedMetadata;
  final bool embedThumbnail;
  final bool downloadSubtitles;
  final bool useMultiConnection;
  final bool audioOnly;

  /// Platform-specific options passed through as-is (gallery selection,
  /// output folder, network limits, notifications).
  final Map<String, Object?> extras;

  Map<String, Object?> toJson() => <String, Object?>{
        'taskId': taskId,
        'url': url.toString(),
        'engineId': engineId,
        'formatId': formatId,
        'title': title,
        'targetContainer': targetContainer,
        'postProcessMode': postProcessMode.name,
        'outputDirectory': outputDirectory,
        'filenameTemplate': filenameTemplate,
        'embedMetadata': embedMetadata,
        'embedThumbnail': embedThumbnail,
        'downloadSubtitles': downloadSubtitles,
        'useMultiConnection': useMultiConnection,
        'audioOnly': audioOnly,
        ...extras,
      };
}
