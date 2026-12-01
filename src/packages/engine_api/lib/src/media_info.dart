/// Kind of media item resolved by an extractor.
enum MediaKind {
  video,
  audio,
  image,
  gallery,
  playlist;

  static MediaKind fromName(String? value) {
    for (final kind in MediaKind.values) {
      if (kind.name == value) return kind;
    }
    return MediaKind.video;
  }
}

/// Downloadable format/stream option returned by an engine.
class MediaFormat {
  const MediaFormat({
    required this.formatId,
    required this.container,
    this.label,
    this.videoCodec,
    this.audioCodec,
    this.width,
    this.height,
    this.fps,
    this.audioBitrateKbps,
    this.estimatedSizeBytes,
    this.requiresMerge = false,
  });

  final String formatId;
  final String container;
  final String? label;
  final String? videoCodec;
  final String? audioCodec;
  final int? width;
  final int? height;
  final double? fps;
  final int? audioBitrateKbps;
  final int? estimatedSizeBytes;
  final bool requiresMerge;

  bool get hasVideo =>
      videoCodec != null && videoCodec!.isNotEmpty && videoCodec != 'none';

  bool get hasAudio =>
      audioCodec != null && audioCodec!.isNotEmpty && audioCodec != 'none';

  bool get isAudioOnly => !hasVideo && hasAudio;

  String get displayResolution {
    if (height != null && height! > 0) {
      final fpsSuffix = fps != null && fps! > 30 ? '${fps!.round()}' : '';
      return '${height}p$fpsSuffix';
    }
    if (audioBitrateKbps != null && audioBitrateKbps! > 0) {
      return '$audioBitrateKbps kbps';
    }
    return label ?? formatId;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'formatId': formatId,
        'container': container,
        'label': label,
        'videoCodec': videoCodec,
        'audioCodec': audioCodec,
        'width': width,
        'height': height,
        'fps': fps,
        'audioBitrateKbps': audioBitrateKbps,
        'estimatedSizeBytes': estimatedSizeBytes,
        'requiresMerge': requiresMerge,
      };

  factory MediaFormat.fromJson(Map<String, Object?> json) {
    return MediaFormat(
      formatId: (json['formatId'] as String?) ?? '',
      container: (json['container'] as String?) ?? 'mp4',
      label: json['label'] as String?,
      videoCodec: json['videoCodec'] as String?,
      audioCodec: json['audioCodec'] as String?,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      fps: (json['fps'] as num?)?.toDouble(),
      audioBitrateKbps: (json['audioBitrateKbps'] as num?)?.toInt(),
      estimatedSizeBytes: (json['estimatedSizeBytes'] as num?)?.toInt(),
      requiresMerge: (json['requiresMerge'] as bool?) ?? false,
    );
  }
}

/// One picture (or clip) of an image post: TikTok Photo Mode, Instagram carousel.
class GalleryItem {
  const GalleryItem({
    required this.type,
    required this.url,
    required this.previewUrl,
    this.index,
    this.width,
    this.height,
  });

  /// `image` or `video`.
  final String type;

  /// Direct image URL, or the post URL for a video item.
  final String url;
  final String previewUrl;

  /// 1-based position inside the post.
  final int? index;
  final int? width;
  final int? height;

  bool get isVideo => type == 'video';

  Map<String, Object?> toJson() => <String, Object?>{
        'type': type,
        'url': url,
        'previewUrl': previewUrl,
        'index': index,
        'width': width,
        'height': height,
      };

  factory GalleryItem.fromJson(Map<String, Object?> json) => GalleryItem(
        type: (json['type'] as String?) ?? 'image',
        url: (json['url'] as String?) ?? '',
        previewUrl:
            (json['previewUrl'] as String?) ?? (json['url'] as String?) ?? '',
        index: (json['index'] as num?)?.toInt(),
        width: (json['width'] as num?)?.toInt(),
        height: (json['height'] as num?)?.toInt(),
      );
}

/// Normalized metadata extracted for a public media URL.
class MediaInfo {
  const MediaInfo({
    required this.sourceUrl,
    required this.canonicalUrl,
    required this.extractorKey,
    required this.kind,
    required this.title,
    this.author,
    this.duration,
    this.thumbnailUrl,
    this.itemCount,
    this.formats = const <MediaFormat>[],
    this.entries = const <MediaInfo>[],
    this.galleryItems = const <GalleryItem>[],
    this.audioUrl,
    this.referer,
  });

  final String sourceUrl;
  final String canonicalUrl;
  final String extractorKey;
  final MediaKind kind;
  final String title;
  final String? author;
  final Duration? duration;
  final String? thumbnailUrl;
  final int? itemCount;
  final List<MediaFormat> formats;

  /// Items of a [MediaKind.playlist] (flat: title/URL only, no formats).
  final List<MediaInfo> entries;

  /// Pictures of a [MediaKind.gallery] post.
  final List<GalleryItem> galleryItems;

  /// Background music of a TikTok photo post (used for the slideshow video).
  final String? audioUrl;

  /// Referer header required by some image CDNs.
  final String? referer;

  Map<String, Object?> toJson() => <String, Object?>{
        'sourceUrl': sourceUrl,
        'canonicalUrl': canonicalUrl,
        'extractorKey': extractorKey,
        'kind': kind.name,
        'title': title,
        'author': author,
        'durationMs': duration?.inMilliseconds,
        'thumbnailUrl': thumbnailUrl,
        'itemCount': itemCount,
        'formats': formats.map((f) => f.toJson()).toList(),
        'entries': entries.map((e) => e.toJson()).toList(),
        'galleryItems': galleryItems.map((e) => e.toJson()).toList(),
        'audioUrl': audioUrl,
        'referer': referer,
      };

  factory MediaInfo.fromJson(Map<String, Object?> json) {
    final rawFormats = json['formats'] as List<Object?>? ?? const <Object?>[];
    final rawEntries = json['entries'] as List<Object?>? ?? const <Object?>[];
    final rawGallery =
        json['galleryItems'] as List<Object?>? ?? const <Object?>[];
    final durationMs = (json['durationMs'] as num?)?.toInt();
    return MediaInfo(
      sourceUrl: (json['sourceUrl'] as String?) ?? '',
      canonicalUrl: (json['canonicalUrl'] as String?) ?? '',
      extractorKey: (json['extractorKey'] as String?) ?? '',
      kind: MediaKind.fromName(json['kind'] as String?),
      title: (json['title'] as String?) ?? 'Untitled media',
      author: json['author'] as String?,
      duration: durationMs != null ? Duration(milliseconds: durationMs) : null,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      itemCount: (json['itemCount'] as num?)?.toInt(),
      formats: rawFormats
          .whereType<Map<Object?, Object?>>()
          .map((item) => MediaFormat.fromJson(item.cast<String, Object?>()))
          .toList(),
      entries: rawEntries
          .whereType<Map<Object?, Object?>>()
          .map((item) => MediaInfo.fromJson(item.cast<String, Object?>()))
          .toList(),
      galleryItems: rawGallery
          .whereType<Map<Object?, Object?>>()
          .map((item) => GalleryItem.fromJson(item.cast<String, Object?>()))
          .toList(),
      audioUrl: json['audioUrl'] as String?,
      referer: json['referer'] as String?,
    );
  }
}
