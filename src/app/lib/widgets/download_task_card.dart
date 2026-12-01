import 'package:flutter/material.dart';
import 'package:storage/storage.dart';
import '../l10n/strings.dart';

/// Material You expressive card presenting a persisted [TaskRecord].
class DownloadTaskCard extends StatelessWidget {
  const DownloadTaskCard({
    super.key,
    required this.task,
    required this.onCancel,
    required this.onRetry,
    required this.onDelete,
    required this.onShowError,
    required this.onOpen,
  });

  final TaskRecord task;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onDelete;
  final VoidCallback onShowError;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final pct = (task.progressFraction.clamp(0.0, 1.0) * 100).round();

    final (Color badgeBg, Color badgeFg, String statusLabel) =
        switch (task.status) {
      TaskStatus.queued => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
          s.statusQueued,
        ),
      TaskStatus.extracting => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          s.statusExtracting,
        ),
      TaskStatus.downloading => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          s.statusDownloading(pct),
        ),
      TaskStatus.postProcessing => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          s.statusPostProcessing,
        ),
      TaskStatus.paused => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
          s.statusPaused,
        ),
      TaskStatus.completed => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          s.statusCompleted,
        ),
      TaskStatus.failed => (
          scheme.errorContainer,
          scheme.onErrorContainer,
          s.statusFailed,
        ),
      TaskStatus.canceled => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
          s.statusCanceled,
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusLabel,
                    style: textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  task.targetContainer.toUpperCase(),
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (task.status.isActive)
                  IconButton.filledTonal(
                    tooltip: s.cancelTask,
                    onPressed: onCancel,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                else ...<Widget>[
                  if (task.status == TaskStatus.failed ||
                      task.status == TaskStatus.canceled)
                    IconButton.filledTonal(
                      tooltip: s.retry,
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  IconButton(
                    tooltip: s.removeFromList,
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              task.title ?? task.sourceUrl,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (task.author != null && task.author!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                task.author!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (task.status == TaskStatus.downloading ||
                task.status == TaskStatus.postProcessing) ...<Widget>[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: task.status == TaskStatus.postProcessing
                      ? null
                      : task.progressFraction.clamp(0.0, 1.0),
                ),
              ),
            ],
            if (task.status == TaskStatus.completed &&
                task.outputFilePath != null) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      s.savedTo(task.outputDir),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.secondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onOpen,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(s.open),
                  ),
                ],
              ),
            ],
            if (task.status == TaskStatus.failed) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      s.errorText(task.errorCode, task.errorMessage),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onShowError,
                    icon: const Icon(Icons.info_outline_rounded, size: 18),
                    label: Text(s.details),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
