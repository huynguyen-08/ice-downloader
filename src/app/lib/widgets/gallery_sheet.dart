import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import '../l10n/strings.dart';

/// Result of [GallerySheet].
class GallerySelection {
  const GallerySelection({required this.items, required this.mode});

  final List<GalleryItem> items;

  /// `images` or `slideshow`.
  final String mode;
}

/// Preview grid for image posts (TikTok Photo Mode, Instagram photos/carousels)
/// with per-picture selection, "select all" and the download mode.
class GallerySheet extends StatefulWidget {
  const GallerySheet({super.key, required this.post});

  final MediaInfo post;

  @override
  State<GallerySheet> createState() => _GallerySheetState();
}

class _GallerySheetState extends State<GallerySheet> {
  late final List<GalleryItem> _items = widget.post.galleryItems;
  late final Set<int> _selected = Set<int>.of(
    List<int>.generate(_items.length, (i) => i),
  );
  String _mode = 'images';

  bool get _canSlideshow =>
      widget.post.audioUrl != null && _items.any((i) => !i.isVideo);

  Map<String, String>? get _headers => widget.post.referer == null
      ? null
      : <String, String>{'Referer': widget.post.referer!};

  void _toggleAll(bool selectAll) {
    setState(() {
      _selected.clear();
      if (selectAll) {
        _selected.addAll(List<int>.generate(_items.length, (i) => i));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final allSelected = _selected.length == _items.length;
    final slideshow = _mode == 'slideshow';

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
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
                    s.galleryHeader(
                        widget.post.extractorKey.toUpperCase(), _items.length),
                    style: textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.post.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (widget.post.author != null)
                    Text(
                      '@${widget.post.author}',
                      style: textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  if (_canSlideshow) ...<Widget>[
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: <ButtonSegment<String>>[
                        ButtonSegment<String>(
                          value: 'images',
                          icon: const Icon(Icons.photo_library_rounded),
                          label: Text(s.imagesOnly),
                        ),
                        ButtonSegment<String>(
                          value: 'slideshow',
                          icon: const Icon(Icons.movie_creation_rounded),
                          label: Text(s.imagesWithMusic),
                        ),
                      ],
                      selected: <String>{_mode},
                      onSelectionChanged: (s) =>
                          setState(() => _mode = s.first),
                    ),
                    if (slideshow)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          s.slideshowHint,
                          style: textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      s.selectAll(_selected.length, _items.length),
                    ),
                    value: allSelected,
                    onChanged: (v) => _toggleAll(v ?? false),
                  ),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 3 / 4,
                ),
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final item = _items[index];
                  final selected = _selected.contains(index);
                  return Semantics(
                    label: s.imageLabel(index + 1, item.isVideo),
                    selected: selected,
                    button: true,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        selected
                            ? _selected.remove(index)
                            : _selected.add(index);
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: EdgeInsets.all(selected ? 4 : 0),
                        decoration: BoxDecoration(
                          color: selected
                              ? scheme.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              Image.network(
                                item.previewUrl,
                                headers: _headers,
                                fit: BoxFit.cover,
                                loadingBuilder: (context, child, progress) =>
                                    progress == null
                                        ? child
                                        : ColoredBox(
                                            color:
                                                scheme.surfaceContainerHighest,
                                          ),
                                errorBuilder: (context, _, __) => ColoredBox(
                                  color: scheme.surfaceContainerHighest,
                                  child:
                                      const Icon(Icons.broken_image_outlined),
                                ),
                              ),
                              if (item.isVideo)
                                const Center(
                                  child: Icon(
                                    Icons.play_circle_fill_rounded,
                                    size: 36,
                                    color: Colors.white,
                                  ),
                                ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Icon(
                                  selected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color:
                                      selected ? scheme.primary : Colors.white,
                                  shadows: const <Shadow>[
                                    Shadow(
                                        blurRadius: 6, color: Colors.black54),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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
                            .map((i) => _items[i])
                            // A slideshow is built from pictures only.
                            .where((i) => !slideshow || !i.isVideo)
                            .toList();
                        Navigator.of(context).pop(
                          GallerySelection(items: picked, mode: _mode),
                        );
                      },
                icon: Icon(
                  slideshow
                      ? Icons.movie_creation_rounded
                      : Icons.download_rounded,
                ),
                label: Text(
                  slideshow
                      ? s.makeVideoFrom(_selected.length)
                      : s.downloadItems(_selected.length),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
