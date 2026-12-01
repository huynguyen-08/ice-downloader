import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import 'package:storage/storage.dart';
import '../l10n/strings.dart';

/// Result of [PlaylistSheet]: which entries to download and as what.
class PlaylistSelection {
  const PlaylistSelection({
    required this.entries,
    required this.audioOnly,
    required this.targetContainer,
  });

  final List<MediaInfo> entries;
  final bool audioOnly;
  final String targetContainer;
}

/// Bottom sheet listing playlist/album/set entries with per-item checkboxes.
class PlaylistSheet extends StatefulWidget {
  const PlaylistSheet({
    super.key,
    required this.playlist,
    required this.defaultSettings,
  });

  final MediaInfo playlist;
  final AppSettings defaultSettings;

  @override
  State<PlaylistSheet> createState() => _PlaylistSheetState();
}

class _PlaylistSheetState extends State<PlaylistSheet> {
  late final Set<int> _selected =
      Set<int>.of(List<int>.generate(widget.playlist.entries.length, (i) => i));
  late final bool _audioOnlySource = const <String>{'soundcloud', 'spotify'}
      .any(widget.playlist.extractorKey.contains);
  late bool _audioOnly = _audioOnlySource;
  late String _targetContainer = _defaultContainer;

  String get _defaultContainer => _audioOnly
      ? widget.defaultSettings.defaultAudioContainer
      : widget.defaultSettings.defaultVideoContainer;

  String _formatDuration(Duration? d) {
    if (d == null) return '';
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final entries = widget.playlist.entries;
    final allSelected = _selected.length == entries.length;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scrollController) => SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    s.playlistHeader(widget.playlist.extractorKey.toUpperCase(),
                        entries.length),
                    style: textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.playlist.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (!_audioOnlySource) ...<Widget>[
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: <ButtonSegment<bool>>[
                        ButtonSegment<bool>(
                          value: false,
                          icon: const Icon(Icons.videocam_rounded),
                          label: Text(s.video),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          icon: const Icon(Icons.music_note_rounded),
                          label: Text(s.audioOnly),
                        ),
                      ],
                      selected: <bool>{_audioOnly},
                      onSelectionChanged: (selection) => setState(() {
                        _audioOnly = selection.first;
                        _targetContainer = _defaultContainer;
                      }),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: (_audioOnly
                            ? const <String>['m4a', 'mp3', 'opus']
                            : const <String>['mp4', 'mkv', 'webm'])
                        .map(
                          (c) => ChoiceChip(
                            label: Text(c.toUpperCase()),
                            selected: _targetContainer == c,
                            onSelected: (_) =>
                                setState(() => _targetContainer = c),
                          ),
                        )
                        .toList(),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.selectAll(_selected.length, entries.length)),
                    value: allSelected,
                    onChanged: (value) => setState(() {
                      _selected.clear();
                      if (value ?? false) {
                        _selected.addAll(
                            List<int>.generate(entries.length, (i) => i));
                      }
                    }),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  final subtitle = <String>[
                    if (entry.author != null) entry.author!,
                    _formatDuration(entry.duration),
                  ].where((s) => s.isNotEmpty).join(' · ');
                  return CheckboxListTile(
                    dense: true,
                    value: _selected.contains(index),
                    onChanged: (value) => setState(() {
                      if (value ?? false) {
                        _selected.add(index);
                      } else {
                        _selected.remove(index);
                      }
                    }),
                    title: Text(
                      '${index + 1}. ${entry.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle:
                        subtitle.isEmpty ? null : Text(subtitle, maxLines: 1),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton.icon(
                onPressed: _selected.isEmpty
                    ? null
                    : () {
                        final picked = (_selected.toList()..sort())
                            .map((i) => entries[i])
                            .toList();
                        Navigator.of(context).pop(
                          PlaylistSelection(
                            entries: picked,
                            audioOnly: _audioOnly,
                            targetContainer: _targetContainer,
                          ),
                        );
                      },
                icon: const Icon(Icons.download_rounded),
                label: Text(s.downloadItems(_selected.length)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
