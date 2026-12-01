import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import 'package:storage/storage.dart';
import '../l10n/strings.dart';

/// Selected download configuration returned by [FormatPickerSheet].
class DownloadSelection {
  const DownloadSelection({
    required this.targetContainer,
    required this.postProcessMode,
    required this.audioOnly,
    this.formatId,
    this.embedMetadata = true,
    this.embedThumbnail = false,
    this.downloadSubtitles = false,
  });

  final String? formatId;
  final String targetContainer;
  final PostProcessMode postProcessMode;
  final bool audioOnly;
  final bool embedMetadata;
  final bool embedThumbnail;
  final bool downloadSubtitles;
}

/// Expressive Material 3 bottom sheet for picking video/audio quality and options.
class FormatPickerSheet extends StatefulWidget {
  const FormatPickerSheet({
    super.key,
    required this.mediaInfo,
    required this.defaultSettings,
  });

  final MediaInfo mediaInfo;
  final AppSettings defaultSettings;

  @override
  State<FormatPickerSheet> createState() => _FormatPickerSheetState();
}

class _FormatPickerSheetState extends State<FormatPickerSheet> {
  late bool _audioOnly;
  late String _targetContainer;
  late PostProcessMode _postProcessMode;
  String? _selectedFormatId;
  bool _embedMetadata = true;
  bool _embedThumbnail = false;
  bool _downloadSubtitles = false;

  @override
  void initState() {
    super.initState();
    _audioOnly = widget.mediaInfo.kind == MediaKind.audio;
    _targetContainer = _audioOnly
        ? widget.defaultSettings.defaultAudioContainer
        : widget.defaultSettings.defaultVideoContainer;
    _postProcessMode = widget.defaultSettings.defaultPostProcessMode;
  }

  List<MediaFormat> get _filteredFormats {
    final formats = widget.mediaInfo.formats;
    if (_audioOnly) {
      return formats.where((f) => f.isAudioOnly || f.hasAudio).take(8).toList();
    }
    return formats.where((f) => f.hasVideo).take(10).toList();
  }

  String _formatDuration(Duration? duration) {
    if (duration == null) return '';
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String _formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) {
      return ' · ${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return ' · ${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final formats = _filteredFormats;
    final durationLabel = _formatDuration(widget.mediaInfo.duration);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(24),
              ),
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
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          widget.mediaInfo.extractorKey.toUpperCase(),
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      if (durationLabel.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 8),
                        Text(
                          durationLabel,
                          style: textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.mediaInfo.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.mediaInfo.author != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      widget.mediaInfo.author!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Audio-only sources (SoundCloud, Spotify) have no video stream to offer.
            if (widget.mediaInfo.kind != MediaKind.audio) ...<Widget>[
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
                onSelectionChanged: (selection) {
                  setState(() {
                    _audioOnly = selection.first;
                    _selectedFormatId = null;
                    _targetContainer = _audioOnly
                        ? widget.defaultSettings.defaultAudioContainer
                        : widget.defaultSettings.defaultVideoContainer;
                  });
                },
              ),
              const SizedBox(height: 16),
            ],
            Text(
              s.targetFormat,
              style:
                  textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: (_audioOnly
                      ? const <String>['m4a', 'mp3', 'opus']
                      : const <String>['mp4', 'mkv', 'webm'])
                  .map(
                    (container) => ChoiceChip(
                      label: Text(container.toUpperCase()),
                      selected: _targetContainer == container,
                      onSelected: (_) {
                        setState(() => _targetContainer = container);
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
            Text(
              s.streamQuality,
              style:
                  textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: Text(s.autoBest),
                  selected: _selectedFormatId == null,
                  onSelected: (_) => setState(() => _selectedFormatId = null),
                ),
                ...formats.map(
                  (fmt) => ChoiceChip(
                    label: Text(
                      '${fmt.displayResolution} (${fmt.container})${_formatBytes(fmt.estimatedSizeBytes)}',
                    ),
                    selected: _selectedFormatId == fmt.formatId,
                    onSelected: (_) =>
                        setState(() => _selectedFormatId = fmt.formatId),
                  ),
                ),
              ],
            ),
            if (!_audioOnly) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                s.ffmpegPostProcess,
                style:
                    textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<PostProcessMode>(
                segments: <ButtonSegment<PostProcessMode>>[
                  ButtonSegment<PostProcessMode>(
                    value: PostProcessMode.remuxOnly,
                    label: Text(s.remuxFast),
                  ),
                  ButtonSegment<PostProcessMode>(
                    value: PostProcessMode.transcode,
                    label: Text(s.transcode),
                  ),
                  ButtonSegment<PostProcessMode>(
                    value: PostProcessMode.none,
                    label: Text(s.keepOriginal),
                  ),
                ],
                selected: <PostProcessMode>{_postProcessMode},
                onSelectionChanged: (selection) {
                  setState(() => _postProcessMode = selection.first);
                },
              ),
            ],
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(s.embedMetadata),
              value: _embedMetadata,
              onChanged: (value) => setState(() => _embedMetadata = value),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(s.embedThumbnail),
              value: _embedThumbnail,
              onChanged: (value) => setState(() => _embedThumbnail = value),
            ),
            if (!_audioOnly)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(s.downloadSubtitles),
                value: _downloadSubtitles,
                onChanged: (value) =>
                    setState(() => _downloadSubtitles = value),
              ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop(
                  DownloadSelection(
                    formatId: _selectedFormatId,
                    targetContainer: _targetContainer,
                    postProcessMode: _postProcessMode,
                    audioOnly: _audioOnly,
                    embedMetadata: _embedMetadata,
                    embedThumbnail: _embedThumbnail,
                    downloadSubtitles: _downloadSubtitles,
                  ),
                );
              },
              icon: const Icon(Icons.download_rounded),
              label: Text(s.downloadNow),
            ),
          ],
        ),
      ),
    );
  }
}
