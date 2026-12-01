import 'dart:async';

import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_core/shared_core.dart';

import '../state/app_controller.dart';
import '../widgets/engine_health_banner.dart';
import '../widgets/error_details_dialog.dart';
import '../widgets/format_picker_sheet.dart';
import '../l10n/strings.dart';
import '../widgets/gallery_sheet.dart';
import '../widgets/language_button.dart';
import '../widgets/playlist_sheet.dart';

/// Primary Material You Android 17 screen for URL input and metadata extraction.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onDownloadStarted,
  });

  final AppController controller;
  final VoidCallback onDownloadStarted;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _urlController = TextEditingController();
  CancelToken? _activeCancelToken;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleControllerUpdates);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumeShareIntentIfAny();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerUpdates);
    _activeCancelToken?.cancel();
    _urlController.dispose();
    super.dispose();
  }

  void _handleControllerUpdates() {
    _consumeShareIntentIfAny();
  }

  void _consumeShareIntentIfAny() {
    final shared = widget.controller.consumePendingSharedUrl();
    if (shared != null && mounted) {
      _urlController.text = shared;
      setState(() {});
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).clipboardEmpty)),
      );
      return;
    }
    _urlController.text = text;
    setState(() {});
  }

  Future<void> _analyzeAndPrompt() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) return;

    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    try {
      final info = await widget.controller.extractMetadata(
        raw,
        cancelToken: cancelToken,
      );
      if (!mounted) return;

      if (info.kind == MediaKind.playlist) {
        await _promptPlaylist(info);
        return;
      }
      if (info.kind == MediaKind.gallery) {
        await _promptGallery(info);
        return;
      }

      final selection = await showModalBottomSheet<DownloadSelection>(
        context: context,
        isScrollControlled: true,
        builder: (context) => FormatPickerSheet(
          mediaInfo: info,
          defaultSettings: widget.controller.settings,
        ),
      );
      if (selection == null || !mounted) return;

      await widget.controller.enqueueDownload(
        mediaInfo: info,
        targetContainer: selection.targetContainer,
        postProcessMode: selection.postProcessMode,
        formatId: selection.formatId,
        audioOnly: selection.audioOnly,
        embedMetadata: selection.embedMetadata,
        embedThumbnail: selection.embedThumbnail,
        downloadSubtitles: selection.downloadSubtitles,
      );

      if (!mounted) return;
      _urlController.clear();
      setState(() {});
      widget.onDownloadStarted();
    } on EngineError catch (e) {
      if (!mounted) return;
      final report = widget.controller.buildErrorReport(error: e, url: raw);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(S.of(context).errorOf(e)),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: S.of(context).details,
            onPressed: () => showErrorDetailsDialog(context, report: report),
          ),
        ),
      );
    } finally {
      _activeCancelToken = null;
    }
  }

  Future<void> _promptGallery(MediaInfo post) async {
    if (post.galleryItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).noImagesInPost)),
      );
      return;
    }
    final selection = await showModalBottomSheet<GallerySelection>(
      context: context,
      isScrollControlled: true,
      builder: (context) => GallerySheet(post: post),
    );
    if (selection == null || selection.items.isEmpty || !mounted) return;

    await widget.controller.enqueueGallery(
      post: post,
      items: selection.items,
      mode: selection.mode,
    );
    if (!mounted) return;
    _urlController.clear();
    setState(() {});
    widget.onDownloadStarted();
  }

  Future<void> _promptPlaylist(MediaInfo playlist) async {
    if (playlist.entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).emptyPlaylist)),
      );
      return;
    }
    final selection = await showModalBottomSheet<PlaylistSelection>(
      context: context,
      isScrollControlled: true,
      builder: (context) => PlaylistSheet(
        playlist: playlist,
        defaultSettings: widget.controller.settings,
      ),
    );
    if (selection == null || !mounted) return;

    final count = await widget.controller.enqueuePlaylist(
      entries: selection.entries,
      audioOnly: selection.audioOnly,
      targetContainer: selection.targetContainer,
    );
    if (!mounted) return;
    _urlController.clear();
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(S.of(context).addedToQueue(count))),
    );
    widget.onDownloadStarted();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final rawText = _urlController.text;
    final routePreview = widget.controller.previewRoute(rawText);
    final validationError = widget.controller.validateInputError(rawText);
    final isExtracting = widget.controller.isExtracting;
    final s = S.of(context);

    return CustomScrollView(
      slivers: <Widget>[
        SliverAppBar.large(
          title: Text(s.appName),
          actions: <Widget>[
            LanguageButton(controller: widget.controller),
            const SizedBox(width: 4),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          sliver: SliverList.list(
            children: <Widget>[
              EngineHealthBanner(
                health: widget.controller.engineHealth,
                onRefresh: () {
                  unawaited(widget.controller.refreshEngineHealth());
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      s.pasteLinkTitle,
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.pasteLinkHint,
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _urlController,
                      onChanged: (_) => setState(() {}),
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _analyzeAndPrompt(),
                      decoration: InputDecoration(
                        hintText: s.urlHint,
                        prefixIcon: const Icon(Icons.link_rounded),
                        suffixIcon: rawText.isEmpty
                            ? IconButton(
                                tooltip: s.pasteFromClipboard,
                                onPressed: _pasteFromClipboard,
                                icon: const Icon(Icons.content_paste_rounded),
                              )
                            : IconButton(
                                tooltip: s.clear,
                                onPressed: () {
                                  _urlController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    if (routePreview != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              '${routePreview.source.displayName} · ${routePreview.primaryEngineId}',
                              style: textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (validationError != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          s.errorOf(validationError),
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: isExtracting ||
                                    rawText.trim().isEmpty ||
                                    validationError != null
                                ? null
                                : _analyzeAndPrompt,
                            icon: isExtracting
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: scheme.onPrimary,
                                    ),
                                  )
                                : const Icon(Icons.auto_awesome_rounded),
                            label: Text(
                              isExtracting ? s.analyzing : s.analyze,
                            ),
                          ),
                        ),
                        if (isExtracting) ...<Widget>[
                          const SizedBox(width: 10),
                          IconButton.filledTonal(
                            tooltip: s.cancelAnalyze,
                            onPressed: () => _activeCancelToken?.cancel(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      s.supportedSources,
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: MediaSource.values
                          .map(
                            (source) => Chip(
                              avatar: Icon(
                                Icons.check_circle_outline_rounded,
                                size: 16,
                                color: scheme.primary,
                              ),
                              label: Text(source.displayName),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
