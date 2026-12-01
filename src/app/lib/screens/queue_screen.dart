import 'dart:async';

import 'package:flutter/material.dart';
import 'package:storage/storage.dart';

import '../state/app_controller.dart';
import '../widgets/download_task_card.dart';
import '../widgets/error_details_dialog.dart';
import '../widgets/task_actions.dart';
import '../l10n/strings.dart';

enum QueueFilter { all, active, completed, failed }

/// Displays active, queued, completed, and failed download tasks.
class QueueScreen extends StatefulWidget {
  const QueueScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  QueueFilter _filter = QueueFilter.all;

  List<TaskRecord> _applyFilter(List<TaskRecord> tasks) {
    return switch (_filter) {
      QueueFilter.all => tasks,
      QueueFilter.active => tasks.where((t) => t.status.isActive).toList(),
      QueueFilter.completed =>
        tasks.where((t) => t.status == TaskStatus.completed).toList(),
      QueueFilter.failed => tasks
          .where((t) =>
              t.status == TaskStatus.failed || t.status == TaskStatus.canceled)
          .toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final tasks = _applyFilter(widget.controller.tasks);

    return CustomScrollView(
      slivers: <Widget>[
        SliverAppBar.large(
          title: Text(s.queueTitle),
          actions: <Widget>[
            if (widget.controller.tasks
                .any((t) => t.status == TaskStatus.completed))
              IconButton(
                tooltip: s.clearFinished,
                onPressed: () {
                  unawaited(widget.controller.clearCompletedHistory());
                },
                icon: const Icon(Icons.cleaning_services_rounded),
              ),
          ],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  FilterChip(
                    label: Text(s.all),
                    selected: _filter == QueueFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = QueueFilter.all),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(s.filterActive),
                    selected: _filter == QueueFilter.active,
                    onSelected: (_) =>
                        setState(() => _filter = QueueFilter.active),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(s.filterCompleted),
                    selected: _filter == QueueFilter.completed,
                    onSelected: (_) =>
                        setState(() => _filter = QueueFilter.completed),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(s.filterFailed),
                    selected: _filter == QueueFilter.failed,
                    onSelected: (_) =>
                        setState(() => _filter = QueueFilter.failed),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (tasks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Icon(
                        Icons.inbox_rounded,
                        size: 34,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.queueEmpty,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.queueEmptyHint,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            sliver: SliverList.separated(
              itemCount: tasks.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return DownloadTaskCard(
                  task: task,
                  onCancel: () {
                    unawaited(widget.controller.cancelTask(task.id));
                  },
                  onRetry: () {
                    unawaited(widget.controller.retryTask(task));
                  },
                  onDelete: () {
                    unawaited(widget.controller.deleteTask(task.id));
                  },
                  onOpen: () =>
                      openTaskOutput(context, widget.controller, task),
                  onShowError: () async {
                    final report = await widget.controller.errorReport(task);
                    if (!context.mounted) return;
                    await showErrorDetailsDialog(context, report: report);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}
