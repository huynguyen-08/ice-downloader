import 'dart:convert';

import 'package:engine_api/engine_api.dart';

import 'task_status.dart';

/// Persisted download task entity matching the `tasks` SQLite table.
class TaskRecord {
  const TaskRecord({
    required this.id,
    required this.sourceUrl,
    required this.engineId,
    required this.mediaKind,
    required this.targetContainer,
    required this.outputDir,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.canonicalUrl,
    this.extractorKey,
    this.title,
    this.author,
    this.durationMs,
    this.thumbnailUrl,
    this.formatId,
    this.postProcessMode = PostProcessMode.remuxOnly,
    this.options = const <String, Object?>{},
    this.outputFilePath,
    this.status = TaskStatus.queued,
    this.progressFraction = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes,
    this.retryCount = 0,
    this.maxRetries = 3,
    this.errorCode,
    this.errorMessage,
    this.startedAtMs,
    this.completedAtMs,
  });

  final String id;
  final String sourceUrl;
  final String? canonicalUrl;
  final String? extractorKey;
  final String engineId;
  final MediaKind mediaKind;
  final String? title;
  final String? author;
  final int? durationMs;
  final String? thumbnailUrl;
  final String? formatId;
  final String targetContainer;
  final PostProcessMode postProcessMode;
  final Map<String, Object?> options;
  final String outputDir;
  final String? outputFilePath;
  final TaskStatus status;
  final double progressFraction;
  final int downloadedBytes;
  final int? totalBytes;
  final int retryCount;
  final int maxRetries;
  final String? errorCode;
  final String? errorMessage;
  final int createdAtMs;
  final int updatedAtMs;
  final int? startedAtMs;
  final int? completedAtMs;

  TaskRecord copyWith({
    String? canonicalUrl,
    String? extractorKey,
    String? title,
    String? author,
    int? durationMs,
    String? thumbnailUrl,
    String? formatId,
    String? targetContainer,
    PostProcessMode? postProcessMode,
    Map<String, Object?>? options,
    String? outputDir,
    String? outputFilePath,
    TaskStatus? status,
    double? progressFraction,
    int? downloadedBytes,
    int? totalBytes,
    int? retryCount,
    String? errorCode,
    String? errorMessage,
    bool clearError = false,
    int? updatedAtMs,
    int? startedAtMs,
    int? completedAtMs,
  }) {
    return TaskRecord(
      id: id,
      sourceUrl: sourceUrl,
      canonicalUrl: canonicalUrl ?? this.canonicalUrl,
      extractorKey: extractorKey ?? this.extractorKey,
      engineId: engineId,
      mediaKind: mediaKind,
      title: title ?? this.title,
      author: author ?? this.author,
      durationMs: durationMs ?? this.durationMs,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      formatId: formatId ?? this.formatId,
      targetContainer: targetContainer ?? this.targetContainer,
      postProcessMode: postProcessMode ?? this.postProcessMode,
      options: options ?? this.options,
      outputDir: outputDir ?? this.outputDir,
      outputFilePath: outputFilePath ?? this.outputFilePath,
      status: status ?? this.status,
      progressFraction: progressFraction ?? this.progressFraction,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      retryCount: retryCount ?? this.retryCount,
      maxRetries: maxRetries,
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      startedAtMs: startedAtMs ?? this.startedAtMs,
      completedAtMs: completedAtMs ?? this.completedAtMs,
    );
  }

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'source_url': sourceUrl,
        'canonical_url': canonicalUrl,
        'extractor_key': extractorKey,
        'engine_id': engineId,
        'media_kind': mediaKind.name,
        'title': title,
        'author': author,
        'duration_ms': durationMs,
        'thumbnail_url': thumbnailUrl,
        'format_id': formatId,
        'target_container': targetContainer,
        'post_process_mode': postProcessMode.name,
        'options_json': jsonEncode(options),
        'output_dir': outputDir,
        'output_file_path': outputFilePath,
        'status': status.dbValue,
        'progress_fraction': progressFraction,
        'downloaded_bytes': downloadedBytes,
        'total_bytes': totalBytes,
        'retry_count': retryCount,
        'max_retries': maxRetries,
        'error_code': errorCode,
        'error_message': errorMessage,
        'created_at_ms': createdAtMs,
        'updated_at_ms': updatedAtMs,
        'started_at_ms': startedAtMs,
        'completed_at_ms': completedAtMs,
      };

  factory TaskRecord.fromDbMap(Map<String, Object?> map) {
    final optionsRaw = map['options_json'] as String?;
    Map<String, Object?> parsedOptions = const <String, Object?>{};
    if (optionsRaw != null && optionsRaw.isNotEmpty) {
      final decoded = jsonDecode(optionsRaw);
      if (decoded is Map<Object?, Object?>) {
        parsedOptions = decoded.cast<String, Object?>();
      }
    }

    return TaskRecord(
      id: map['id']! as String,
      sourceUrl: map['source_url']! as String,
      canonicalUrl: map['canonical_url'] as String?,
      extractorKey: map['extractor_key'] as String?,
      engineId: map['engine_id']! as String,
      mediaKind: MediaKind.fromName(map['media_kind'] as String?),
      title: map['title'] as String?,
      author: map['author'] as String?,
      durationMs: (map['duration_ms'] as num?)?.toInt(),
      thumbnailUrl: map['thumbnail_url'] as String?,
      formatId: map['format_id'] as String?,
      targetContainer: (map['target_container'] as String?) ?? 'mp4',
      postProcessMode:
          PostProcessMode.fromName(map['post_process_mode'] as String?),
      options: parsedOptions,
      outputDir: (map['output_dir'] as String?) ?? '',
      outputFilePath: map['output_file_path'] as String?,
      status: TaskStatus.fromDbValue(map['status'] as String?),
      progressFraction: (map['progress_fraction'] as num?)?.toDouble() ?? 0.0,
      downloadedBytes: (map['downloaded_bytes'] as num?)?.toInt() ?? 0,
      totalBytes: (map['total_bytes'] as num?)?.toInt(),
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
      maxRetries: (map['max_retries'] as num?)?.toInt() ?? 3,
      errorCode: map['error_code'] as String?,
      errorMessage: map['error_message'] as String?,
      createdAtMs: (map['created_at_ms'] as num?)?.toInt() ?? 0,
      updatedAtMs: (map['updated_at_ms'] as num?)?.toInt() ?? 0,
      startedAtMs: (map['started_at_ms'] as num?)?.toInt(),
      completedAtMs: (map['completed_at_ms'] as num?)?.toInt(),
    );
  }
}

/// Diagnostic event attached to a [TaskRecord].
class TaskEvent {
  const TaskEvent({
    required this.taskId,
    required this.level,
    required this.stage,
    required this.message,
    required this.createdAtMs,
    this.id,
  });

  final int? id;
  final String taskId;
  final String level;
  final String stage;
  final String message;
  final int createdAtMs;

  Map<String, Object?> toDbMap() => <String, Object?>{
        'task_id': taskId,
        'level': level,
        'stage': stage,
        'message': message,
        'created_at_ms': createdAtMs,
      };

  factory TaskEvent.fromDbMap(Map<String, Object?> map) => TaskEvent(
        id: (map['id'] as num?)?.toInt(),
        taskId: map['task_id']! as String,
        level: (map['level'] as String?) ?? 'info',
        stage: (map['stage'] as String?) ?? 'download',
        message: (map['message'] as String?) ?? '',
        createdAtMs: (map['created_at_ms'] as num?)?.toInt() ?? 0,
      );
}
