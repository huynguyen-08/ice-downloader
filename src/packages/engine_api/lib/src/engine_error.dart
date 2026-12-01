/// Canonical error codes mapped from engine output and platform exceptions.
enum EngineErrorCode {
  invalidUrl(retryable: false),
  unsupportedSite(retryable: false),
  authRequired(retryable: false),
  drmProtected(retryable: false),
  contentUnavailable(retryable: false),
  rateLimited(retryable: true),
  networkError(retryable: true),
  engineMissing(retryable: false),
  storageError(retryable: false),
  postProcessFailed(retryable: true),
  canceled(retryable: false),
  unknown(retryable: false);

  const EngineErrorCode({required this.retryable});

  /// Whether automated or user-assisted retry is appropriate for this error.
  final bool retryable;

  static EngineErrorCode fromName(String? value) {
    for (final code in EngineErrorCode.values) {
      if (code.name == value) return code;
    }
    return EngineErrorCode.unknown;
  }
}

/// Structured exception emitted by engines and routing/validation layers.
class EngineError implements Exception {
  const EngineError({
    required this.code,
    required this.message,
    this.details,
    this.cause,
  });

  final EngineErrorCode code;
  final String message;
  final String? details;
  final Object? cause;

  bool get isRetryable => code.retryable;

  Map<String, Object?> toJson() => <String, Object?>{
        'code': code.name,
        'message': message,
        'details': details,
      };

  factory EngineError.fromJson(Map<String, Object?> json) {
    return EngineError(
      code: EngineErrorCode.fromName(json['code'] as String?),
      message: (json['message'] as String?) ?? 'Unknown engine error',
      details: json['details'] as String?,
    );
  }

  @override
  String toString() => 'EngineError(${code.name}): $message';
}
