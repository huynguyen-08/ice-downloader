/// Enforces FaltCalt Downloader's strict public-content / no-authentication policy.
class NoAuthGuardrail {
  const NoAuthGuardrail();

  static const Set<String> _forbiddenFlags = <String>{
    '--cookies',
    '--cookies-from-browser',
    '--username',
    '--password',
    '--twofactor',
    '--video-password',
    '--netrc',
    '--netrc-location',
    '--netrc-cmd',
    '-u',
    '-p',
  };

  /// Returns true if [args] contains any forbidden authentication/cookie flag.
  bool containsAuthArguments(List<String> args) {
    for (final arg in args) {
      // yt-dlp flags are case-sensitive: -P (paths) is not -p (password).
      final lower = arg.trim();
      if (_forbiddenFlags.contains(lower)) return true;
      for (final flag in _forbiddenFlags) {
        if (flag.startsWith('--') && lower.startsWith('$flag=')) {
          return true;
        }
      }
    }
    return false;
  }

  /// Strips any forbidden authentication flags and their values from [args].
  List<String> stripAuthArguments(List<String> args) {
    final sanitized = <String>[];
    var skipNextValue = false;

    for (final arg in args) {
      if (skipNextValue) {
        skipNextValue = false;
        continue;
      }

      final lower = arg.trim();
      if (_forbiddenFlags.contains(lower)) {
        // Standalone boolean flags like --netrc do not take a positional value.
        if (lower != '--netrc') {
          skipNextValue = true;
        }
        continue;
      }

      var hasInlineValue = false;
      for (final flag in _forbiddenFlags) {
        if (flag.startsWith('--') && lower.startsWith('$flag=')) {
          hasInlineValue = true;
          break;
        }
      }
      if (hasInlineValue) continue;

      sanitized.add(arg);
    }

    return sanitized;
  }
}
