/// Pipeline stage reported by an engine during a download task.
enum ProgressStage {
  extracting,
  downloading,
  merging,
  converting,
  finalizing,
  completed;

  static ProgressStage fromName(String? value) {
    for (final stage in ProgressStage.values) {
      if (stage.name == value) return stage;
    }
    return ProgressStage.downloading;
  }
}

/// Normalized progress event emitted on [MediaEngine.download].
class DownloadProgress {
  const DownloadProgress({
    required this.taskId,
    required this.stage,
    this.fraction,
    this.downloadedBytes,
    this.totalBytes,
    this.speedBytesPerSec,
    this.eta,
    this.outputFilePath,
    this.statusLine,
  });

  final String taskId;
  final ProgressStage stage;
  final double? fraction;
  final int? downloadedBytes;
  final int? totalBytes;
  final int? speedBytesPerSec;
  final Duration? eta;
  final String? outputFilePath;
  final String? statusLine;

  factory DownloadProgress.fromJson(Map<String, Object?> json) {
    final etaSec = (json['etaSeconds'] as num?)?.toInt();
    return DownloadProgress(
      taskId: (json['taskId'] as String?) ?? '',
      stage: ProgressStage.fromName(json['stage'] as String?),
      fraction: (json['fraction'] as num?)?.toDouble(),
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt(),
      totalBytes: (json['totalBytes'] as num?)?.toInt(),
      speedBytesPerSec: (json['speedBytesPerSec'] as num?)?.toInt(),
      eta: etaSec != null && etaSec >= 0 ? Duration(seconds: etaSec) : null,
      outputFilePath: json['outputFilePath'] as String?,
      statusLine: json['statusLine'] as String?,
    );
  }
}
