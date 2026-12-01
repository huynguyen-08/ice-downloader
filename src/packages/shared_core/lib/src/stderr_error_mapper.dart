import 'package:engine_api/engine_api.dart';

/// Maps raw stderr/exception text from engines into structured [EngineError]s
/// and redacts overly verbose or sensitive fragments before persisting logs.
class StderrErrorMapper {
  const StderrErrorMapper();

  static const int maxLogLength = 64 * 1024;

  static final RegExp _tokenLikePattern = RegExp(
    r'(cookie|authorization|bearer|token|password|secret)\s*[:=]\s*\S+',
    caseSensitive: false,
  );

  /// Redacts credential-like key/value substrings and caps log size to 64 KB.
  String redactLog(String rawLog) {
    var sanitized = rawLog.replaceAll(_tokenLikePattern, r'$1=[REDACTED]');
    if (sanitized.length > maxLogLength) {
      sanitized =
          '${sanitized.substring(0, maxLogLength)}\n...[truncated ${sanitized.length - maxLogLength} chars]';
    }
    return sanitized;
  }

  /// Maps raw [stderrText] into a canonical [EngineError].
  EngineError mapStderr(String stderrText) {
    final lower = stderrText.toLowerCase();
    final safeDetails = redactLog(stderrText);

    if (_containsAny(lower, const <String>[
      'sign in to confirm',
      'login required',
      'use --cookies',
      'private account',
      'private video',
      'this story is unavailable',
      'authentication required',
      'http error 401',
    ])) {
      return EngineError(
        code: EngineErrorCode.authRequired,
        message:
            'Nội dung này yêu cầu đăng nhập hoặc ở chế độ riêng tư. Ứng dụng chỉ hỗ trợ nội dung công khai.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'drm',
      'widevine',
      'fairplay',
      'this video is protected',
      'paywall',
      'members-only',
      'subscribers only',
    ])) {
      return EngineError(
        code: EngineErrorCode.drmProtected,
        message: 'Nội dung được bảo vệ bởi DRM hoặc giới hạn trả phí.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'http error 429',
      'too many requests',
      'rate limit',
      'rate-limit',
    ])) {
      return EngineError(
        code: EngineErrorCode.rateLimited,
        message:
            'Nền tảng nguồn đang giới hạn tốc độ (HTTP 429). Sẽ thử lại sau.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'video unavailable',
      'not available in your country',
      'has been removed',
      'http error 404',
      'http error 410',
      'geo-restricted',
    ])) {
      return EngineError(
        code: EngineErrorCode.contentUnavailable,
        message: 'Nội dung không tồn tại, đã bị xóa hoặc bị giới hạn khu vực.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'timed out',
      'timeout',
      'name or service not known',
      'unable to resolve host',
      'connection reset',
      'network is unreachable',
      'ssl',
      'handshake',
      'socketexception',
    ])) {
      return EngineError(
        code: EngineErrorCode.networkError,
        message: 'Lỗi kết nối mạng hoặc hết thời gian phản hồi.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'no space left on device',
      'permission denied',
      'read-only file system',
      'erofs',
      'enospc',
    ])) {
      return EngineError(
        code: EngineErrorCode.storageError,
        message:
            'Không thể ghi tệp đầu ra (hết dung lượng hoặc thiếu quyền lưu trữ).',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'ffmpeg',
      'postprocessing',
      'conversion failed',
      'muxing overhead',
      'error opening output',
    ])) {
      return EngineError(
        code: EngineErrorCode.postProcessFailed,
        message: 'Hậu xử lý FFmpeg (ghép luồng/chuyển mã) thất bại.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'canceled',
      'cancelled',
      'interrupted by user',
    ])) {
      return EngineError(
        code: EngineErrorCode.canceled,
        message: 'Tác vụ đã được hủy.',
        details: safeDetails,
      );
    }

    if (_containsAny(lower, const <String>[
      'not initialized',
      'no such file or directory',
      'engine missing',
      'libpython',
    ])) {
      return EngineError(
        code: EngineErrorCode.engineMissing,
        message: 'Engine trích xuất hoặc FFmpeg chưa sẵn sàng trên thiết bị.',
        details: safeDetails,
      );
    }

    return EngineError(
      code: EngineErrorCode.unknown,
      message: 'Đã xảy ra lỗi không xác định từ engine.',
      details: safeDetails,
    );
  }

  bool _containsAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle)) return true;
    }
    return false;
  }
}
