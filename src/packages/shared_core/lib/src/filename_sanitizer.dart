import 'package:path/path.dart' as p;

/// Sanitizes output filenames and enforces containment inside the output directory.
class FilenameSanitizer {
  const FilenameSanitizer();

  static final RegExp _forbiddenChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
  static final RegExp _multiWhitespace = RegExp(r'\s+');
  static const Set<String> _windowsReservedNames = <String>{
    'CON',
    'PRN',
    'AUX',
    'NUL',
    'COM1',
    'COM2',
    'COM3',
    'COM4',
    'COM5',
    'COM6',
    'COM7',
    'COM8',
    'COM9',
    'LPT1',
    'LPT2',
    'LPT3',
    'LPT4',
    'LPT5',
    'LPT6',
    'LPT7',
    'LPT8',
    'LPT9',
  };

  /// Cleans an untrusted title/filename component into a safe cross-platform name.
  String sanitizeComponent(
    String rawName, {
    String fallback = 'media_download',
    int maxLength = 200,
  }) {
    var cleaned = rawName
        .replaceAll('..', '_')
        .replaceAll(_forbiddenChars, '_')
        .replaceAll(_multiWhitespace, ' ')
        .trim();

    while (cleaned.endsWith('.') || cleaned.endsWith(' ')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    while (cleaned.startsWith('.')) {
      cleaned = cleaned.substring(1);
    }

    if (cleaned.isEmpty) {
      cleaned = fallback;
    }

    if (_windowsReservedNames.contains(cleaned.toUpperCase())) {
      cleaned = '_$cleaned';
    }

    if (cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trimRight();
    }

    return cleaned;
  }

  /// Resolves [fileName] inside [outputDirectory] and throws [ArgumentError]
  /// if the normalized result would escape [outputDirectory].
  String resolveSafeOutputPath({
    required String outputDirectory,
    required String baseName,
    required String extension,
  }) {
    final safeBase = sanitizeComponent(baseName);
    final safeExt = sanitizeComponent(
      extension.replaceAll('.', ''),
      fallback: 'mp4',
      maxLength: 16,
    );
    final normalizedDir = p.normalize(outputDirectory);
    final candidate = p.normalize(p.join(normalizedDir, '$safeBase.$safeExt'));

    if (!p.isWithin(normalizedDir, candidate)) {
      throw ArgumentError(
        'Resolved path "$candidate" escapes output directory "$normalizedDir".',
      );
    }
    return candidate;
  }
}
