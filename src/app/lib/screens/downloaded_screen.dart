import 'dart:async';

import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import 'package:shared_core/shared_core.dart';
import 'package:storage/storage.dart';

import '../state/app_controller.dart';
import '../widgets/task_actions.dart';
import '../l10n/strings.dart';

enum DownloadedSort {
  newest,
  largest,
  smallest,
  longest,
  shortest;

  String label(S s) => switch (this) {
        newest => s.sortNewest,
        largest => s.sortLargest,
        smallest => s.sortSmallest,
        longest => s.sortLongest,
        shortest => s.sortShortest,
      };
}

/// Library of finished downloads, filterable by source and format and
/// sortable by date, size and duration.
class DownloadedScreen extends StatefulWidget {
  const DownloadedScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<DownloadedScreen> createState() => _DownloadedScreenState();
}

class _DownloadedScreenState extends State<DownloadedScreen> {
  static const UrlRouter _router = UrlRouter();

  MediaSource? _source;
  String? _format;
  DownloadedSort _sort = DownloadedSort.newest;

  /// Source detected from the original link the user pasted.
  static MediaSource? sourceOf(TaskRecord task) {
    try {
      return _router.route(task.sourceUrl).source;
    } on EngineError {
      return null;
    }
  }

  static String formatOf(TaskRecord task) => task.targetContainer.toUpperCase();

  static String formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    const units = <String>['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit < 2 ? 0 : 1)} ${units[unit]}';
  }

  static String formatDuration(int? ms) {
    if (ms == null || ms <= 0) return '';
    final d = Duration(milliseconds: ms);
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  List<TaskRecord> _apply(List<TaskRecord> all) {
    final filtered = all.where((t) {
      if (_source != null && sourceOf(t) != _source) return false;
      if (_format != null && formatOf(t) != _format) return false;
      return true;
    }).toList();
    int byInt(int? a, int? b) => (a ?? -1).compareTo(b ?? -1);
    filtered.sort(switch (_sort) {
      DownloadedSort.newest => (a, b) => byInt(
          b.completedAtMs ?? b.updatedAtMs, a.completedAtMs ?? a.updatedAtMs),
      DownloadedSort.largest => (a, b) => byInt(b.totalBytes, a.totalBytes),
      DownloadedSort.smallest => (a, b) =>
          byInt(a.totalBytes ?? 1 << 62, b.totalBytes ?? 1 << 62),
      DownloadedSort.longest => (a, b) => byInt(b.durationMs, a.durationMs),
      DownloadedSort.shortest => (a, b) =>
          byInt(a.durationMs ?? 1 << 62, b.durationMs ?? 1 << 62),
    });
    return filtered;
  }

  IconData _kindIcon(TaskRecord t) => switch (t.mediaKind) {
        MediaKind.audio => Icons.music_note_rounded,
        MediaKind.image || MediaKind.gallery => Icons.photo_library_rounded,
        _ => Icons.movie_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final all = widget.controller.completedTasks;
    final sources = all.map(sourceOf).whereType<MediaSource>().toSet().toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final formats = all.map(formatOf).toSet().toList()..sort();
    final items = _apply(all);
    final totalBytes =
        items.fold<int>(0, (sum, t) => sum + (t.totalBytes ?? 0));

    return CustomScrollView(
      slivers: <Widget>[
        SliverAppBar.large(
          title: Text(s.downloadedTitle),
          actions: <Widget>[
            PopupMenuButton<DownloadedSort>(
              tooltip: s.sort,
              icon: const Icon(Icons.sort_rounded),
              initialValue: _sort,
              onSelected: (value) => setState(() => _sort = value),
              itemBuilder: (context) => DownloadedSort.values
                  .map(
                    (option) => CheckedPopupMenuItem<DownloadedSort>(
                      value: option,
                      checked: option == _sort,
                      child: Text(option.label(s)),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${s.fileCount(items.length)}${totalBytes > 0 ? ' · ${formatBytes(totalBytes)}' : ''} · ${_sort.label(s)}',
                  style: textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                _ChipRow(
                  label: s.filterSource,
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(s.all),
                      selected: _source == null,
                      onSelected: (_) => setState(() => _source = null),
                    ),
                    ...sources.map(
                      (s) => ChoiceChip(
                        label: Text(s.displayName),
                        selected: _source == s,
                        onSelected: (_) => setState(() => _source = s),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _ChipRow(
                  label: s.filterFormat,
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(s.all),
                      selected: _format == null,
                      onSelected: (_) => setState(() => _format = null),
                    ),
                    ...formats.map(
                      (f) => ChoiceChip(
                        label: Text(f),
                        selected: _format == f,
                        onSelected: (_) => setState(() => _format = f),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.download_done_rounded,
                        size: 56, color: scheme.outline),
                    const SizedBox(height: 12),
                    Text(
                      all.isEmpty ? s.nothingDownloaded : s.noMatches,
                      style: textTheme.bodyLarge,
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
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final task = items[index];
                final meta = <String>[
                  sourceOf(task)?.displayName ?? '',
                  formatOf(task),
                  formatBytes(task.totalBytes),
                  if (task.mediaKind != MediaKind.gallery)
                    formatDuration(task.durationMs),
                  if (task.options['itemCount'] is num)
                    s.imageCount(task.options['itemCount']!),
                ].where((s) => s.isNotEmpty).join(' · ');
                return Card(
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: scheme.secondaryContainer,
                      foregroundColor: scheme.onSecondaryContainer,
                      child: Icon(_kindIcon(task)),
                    ),
                    title: Text(
                      task.title ?? task.sourceUrl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(meta, maxLines: 1),
                    onTap: () =>
                        openTaskOutput(context, widget.controller, task),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton.filledTonal(
                          tooltip: s.open,
                          onPressed: () =>
                              openTaskOutput(context, widget.controller, task),
                          icon: const Icon(Icons.open_in_new_rounded),
                        ),
                        IconButton(
                          tooltip: s.removeFromList,
                          onPressed: () => unawaited(
                            widget.controller.deleteTask(task.id),
                          ),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 76,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          for (final chip in children)
            Padding(padding: const EdgeInsets.only(right: 6), child: chip),
        ],
      ),
    );
  }
}
