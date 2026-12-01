import 'package:engine_api/engine_api.dart';

/// Non-sensitive application preferences persisted in `app_settings`.
class AppSettings {
  const AppSettings({
    this.defaultOutputDir = 'Download/IceDownloader',
    this.outputTreeUri,
    this.maxConcurrentDownloads = 2,
    this.defaultVideoContainer = 'mp4',
    this.defaultAudioContainer = 'm4a',
    this.defaultPostProcessMode = PostProcessMode.remuxOnly,
    this.filenameTemplate = '%(title)s [%(id)s].%(ext)s',
    this.autoRetryNetworkErrors = true,
    this.useDynamicColor = true,
    this.themeMode = 'system',
    this.useAria2 = false,
    this.wifiOnly = false,
    this.rateLimitKbps = 0,
    this.seedColor = defaultSeedColor,
    this.notificationsEnabled = true,
    this.language = 'vi',
  });

  /// Ice Downloader brand color (from the app icon).
  static const int defaultSeedColor = 0xFF8FD3E8;

  /// Human-readable output folder shown in the UI.
  final String defaultOutputDir;

  /// SAF tree URI of a user-picked folder; null = public Download/IceDownloader.
  final String? outputTreeUri;
  final int maxConcurrentDownloads;
  final String defaultVideoContainer;
  final String defaultAudioContainer;
  final PostProcessMode defaultPostProcessMode;
  final String filenameTemplate;
  final bool autoRetryNetworkErrors;
  final bool useDynamicColor;
  final String themeMode;
  final bool useAria2;
  final bool wifiOnly;

  /// Download speed cap in KiB/s; 0 = unlimited.
  final int rateLimitKbps;

  /// Material You seed used when dynamic (wallpaper) color is off.
  final int seedColor;
  final bool notificationsEnabled;

  /// UI language code: `vi` or `en`.
  final String language;

  AppSettings copyWith({
    String? defaultOutputDir,
    String? outputTreeUri,
    bool clearOutputTree = false,
    bool? wifiOnly,
    int? rateLimitKbps,
    int? seedColor,
    bool? notificationsEnabled,
    String? language,
    int? maxConcurrentDownloads,
    String? defaultVideoContainer,
    String? defaultAudioContainer,
    PostProcessMode? defaultPostProcessMode,
    String? filenameTemplate,
    bool? autoRetryNetworkErrors,
    bool? useDynamicColor,
    String? themeMode,
    bool? useAria2,
  }) {
    return AppSettings(
      defaultOutputDir: defaultOutputDir ?? this.defaultOutputDir,
      outputTreeUri:
          clearOutputTree ? null : (outputTreeUri ?? this.outputTreeUri),
      wifiOnly: wifiOnly ?? this.wifiOnly,
      rateLimitKbps: rateLimitKbps ?? this.rateLimitKbps,
      seedColor: seedColor ?? this.seedColor,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      language: language ?? this.language,
      maxConcurrentDownloads:
          maxConcurrentDownloads ?? this.maxConcurrentDownloads,
      defaultVideoContainer:
          defaultVideoContainer ?? this.defaultVideoContainer,
      defaultAudioContainer:
          defaultAudioContainer ?? this.defaultAudioContainer,
      defaultPostProcessMode:
          defaultPostProcessMode ?? this.defaultPostProcessMode,
      filenameTemplate: filenameTemplate ?? this.filenameTemplate,
      autoRetryNetworkErrors:
          autoRetryNetworkErrors ?? this.autoRetryNetworkErrors,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      themeMode: themeMode ?? this.themeMode,
      useAria2: useAria2 ?? this.useAria2,
    );
  }
}
