import 'package:engine_api/engine_api.dart';
import 'package:flutter/widgets.dart';

/// UI languages offered by the language switch.
enum AppLanguage {
  vi('vi', '🇻🇳', 'Tiếng Việt'),
  en('en', '🇬🇧', 'English');

  const AppLanguage(this.code, this.flag, this.nativeName);

  final String code;
  final String flag;
  final String nativeName;

  static AppLanguage fromCode(String? code) =>
      values.firstWhere((l) => l.code == code, orElse: () => AppLanguage.vi);
}

/// All user-facing app text in Vietnamese and English.
class S {
  const S._(this.lang);

  final AppLanguage lang;

  static const S vi = S._(AppLanguage.vi);
  static const S en = S._(AppLanguage.en);

  static S forCode(String? code) =>
      AppLanguage.fromCode(code) == AppLanguage.en ? en : vi;

  /// Current strings from the nearest [L10nScope] (Vietnamese if none).
  static S of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<L10nScope>()?.strings ?? vi;

  bool get _en => lang == AppLanguage.en;
  String _t(String vi, String en) => _en ? en : vi;

  // ---------------------------------------------------------------- general
  String get appName => 'Ice Downloader';
  String get details => _t('Chi tiết', 'Details');
  String get open => _t('Mở', 'Open');
  String get close => _t('Đóng', 'Close');
  String get all => _t('Tất cả', 'All');
  String get retry => _t('Thử lại', 'Retry');
  String get removeFromList => _t('Xóa khỏi danh sách', 'Remove from list');
  String get video => 'Video';
  String get audioOnly => _t('Chỉ âm thanh', 'Audio only');
  String get language => _t('Ngôn ngữ', 'Language');
  String selectAll(int selected, int total) =>
      _t('Chọn tất cả ($selected/$total)', 'Select all ($selected/$total)');
  String downloadItems(int n) => _t('Tải $n mục', 'Download $n items');

  // -------------------------------------------------------------------- tabs
  String get tabDownload => _t('Tải xuống', 'Download');
  String get tabQueue => _t('Hàng đợi', 'Queue');
  String get tabDownloaded => _t('Đã tải', 'Library');
  String get tabSettings => _t('Cài đặt', 'Settings');

  // -------------------------------------------------------------------- home
  String get clipboardEmpty =>
      _t('Clipboard hiện đang trống.', 'The clipboard is empty.');
  String get noImagesInPost => _t('Không tìm thấy ảnh nào trong bài đăng.',
      'No images found in this post.');
  String get emptyPlaylist => _t(
      'Playlist trống hoặc không đọc được danh sách.',
      'The playlist is empty or could not be read.');
  String addedToQueue(int n) =>
      _t('Đã thêm $n mục vào hàng đợi.', 'Added $n items to the queue.');
  String get pasteLinkTitle => _t('Dán liên kết media', 'Paste a media link');
  String get pasteLinkHint => _t(
      'Hỗ trợ YouTube, TikTok, Instagram, SoundCloud, Spotify (video, ảnh, bài hát và playlist công khai, không đăng nhập).',
      'Supports YouTube, TikTok, Instagram, SoundCloud, Spotify (public videos, photos, songs and playlists, no login).');
  String get urlHint => _t('https://youtu.be/... hoặc link TikTok',
      'https://youtu.be/... or a TikTok link');
  String get pasteFromClipboard =>
      _t('Dán từ clipboard', 'Paste from clipboard');
  String get clear => _t('Xóa', 'Clear');
  String get analyzing => _t('Đang phân tích...', 'Analyzing...');
  String get analyze =>
      _t('Phân tích & Chọn định dạng', 'Analyze & choose format');
  String get cancelAnalyze => _t('Hủy phân tích', 'Cancel analysis');
  String get supportedSources => _t('Nguồn hỗ trợ', 'Supported sources');

  // ------------------------------------------------------------ engine banner
  String engineReady(String version) => _t(
      'Android Engine sẵn sàng ($version)', 'Android engine ready ($version)');
  String get engineNotReady => _t('Engine chưa sẵn sàng', 'Engine not ready');
  String get yes => _t('Có', 'Yes');
  String get no => _t('Không', 'No');
  String get engineNeedsDevice => _t(
      'Cần build trên thiết bị Android với youtubedl-android.',
      'Needs an Android device build with youtubedl-android.');
  String get recheck => _t('Kiểm tra lại', 'Check again');

  // ------------------------------------------------------------------- queue
  String get queueTitle => _t('Hàng đợi tải xuống', 'Download queue');
  String get clearFinished => _t('Xóa lịch sử đã xong', 'Clear finished');
  String get filterActive => _t('Đang xử lý', 'In progress');
  String get filterCompleted => _t('Hoàn tất', 'Completed');
  String get filterFailed => _t('Lỗi / Đã hủy', 'Failed / Canceled');
  String get queueEmpty => _t('Chưa có tác vụ nào', 'No tasks yet');
  String get queueEmptyHint => _t(
      'Dán liên kết ở tab Tải xuống hoặc chia sẻ trực tiếp từ ứng dụng khác.',
      'Paste a link in the Download tab or share it from another app.');

  // -------------------------------------------------------------- task card
  String get statusQueued => _t('Đang chờ', 'Queued');
  String get statusExtracting => _t('Phân tích', 'Analyzing');
  String statusDownloading(int pct) =>
      _t('Đang tải $pct%', 'Downloading $pct%');
  String get statusPostProcessing =>
      _t('Hậu xử lý FFmpeg', 'FFmpeg processing');
  String get statusPaused => _t('Tạm dừng', 'Paused');
  String get statusCompleted => _t('Hoàn tất', 'Completed');
  String get statusFailed => _t('Thất bại', 'Failed');
  String get statusCanceled => _t('Đã hủy', 'Canceled');
  String get cancelTask => _t('Hủy tác vụ', 'Cancel task');
  String savedTo(String dir) => _t('Đã lưu: $dir', 'Saved to: $dir');
  String get downloadFailed => _t('Tải xuống thất bại.', 'Download failed.');

  // ------------------------------------------------------------ format sheet
  String get targetFormat => _t('Định dạng đích', 'Output format');
  String get streamQuality => _t('Chất lượng luồng', 'Stream quality');
  String get autoBest => _t('Tự động tốt nhất', 'Best (auto)');
  String get ffmpegPostProcess =>
      _t('Hậu xử lý FFmpeg', 'FFmpeg post-processing');
  String get remuxFast => _t('Remux (Nhanh)', 'Remux (fast)');
  String get transcode => _t('Chuyển mã', 'Transcode');
  String get keepOriginal => _t('Giữ gốc', 'Keep original');
  String get embedMetadata =>
      _t('Nhúng metadata (tác giả, tiêu đề)', 'Embed metadata (author, title)');
  String get embedThumbnail =>
      _t('Nhúng ảnh bìa (thumbnail)', 'Embed cover (thumbnail)');
  String get downloadSubtitles =>
      _t('Tải phụ đề (nếu có)', 'Download subtitles (if any)');
  String get downloadNow => _t('Tải xuống ngay', 'Download now');

  // ----------------------------------------------------------- playlist sheet
  String playlistHeader(String source, int n) =>
      _t('PLAYLIST · $source · $n mục', 'PLAYLIST · $source · $n items');

  // ------------------------------------------------------------ gallery sheet
  String galleryHeader(String source, int n) =>
      _t('$source · BÀI ĐĂNG ẢNH · $n mục', '$source · PHOTO POST · $n items');
  String get imagesOnly => _t('Chỉ tải ảnh', 'Images only');
  String get imagesWithMusic => _t('Ảnh + nhạc nền', 'Images + music');
  String get slideshowHint => _t(
      'Ghép các ảnh đã chọn (3 giây/ảnh) với nhạc nền thành 1 video MP4.',
      'Joins the selected images (3 s each) with the background music into one MP4.');
  String imageLabel(int n, bool isVideo) => _t(
      'Ảnh $n${isVideo ? ' (video)' : ''}',
      'Image $n${isVideo ? ' (video)' : ''}');
  String makeVideoFrom(int n) =>
      _t('Tạo video từ $n ảnh', 'Make a video from $n images');

  // ------------------------------------------------------------ error dialog
  String get errorDetailsTitle => _t('Chi tiết lỗi', 'Error details');
  String get copiedOutput =>
      _t('Đã sao chép output lỗi.', 'Error output copied.');
  String get copyOutput => _t('Sao chép output', 'Copy output');

  // -------------------------------------------------------------- downloaded
  String get downloadedTitle => _t('Đã tải xuống', 'Downloaded');
  String get sort => _t('Sắp xếp', 'Sort');
  String get sortNewest => _t('Mới nhất', 'Newest');
  String get sortLargest => _t('Dung lượng lớn nhất', 'Largest size');
  String get sortSmallest => _t('Dung lượng nhỏ nhất', 'Smallest size');
  String get sortLongest => _t('Thời lượng dài nhất', 'Longest duration');
  String get sortShortest => _t('Thời lượng ngắn nhất', 'Shortest duration');
  String fileCount(int n) => _t('$n tệp', '$n files');
  String get filterSource => _t('Nguồn', 'Source');
  String get filterFormat => _t('Định dạng', 'Format');
  String get nothingDownloaded =>
      _t('Chưa có tệp nào được tải xong.', 'Nothing downloaded yet.');
  String get noMatches =>
      _t('Không có tệp khớp bộ lọc.', 'No files match the filters.');
  String imageCount(Object n) => _t('$n ảnh', '$n images');

  // ---------------------------------------------------------------- settings
  String get appearance =>
      _t('Giao diện Material You', 'Material You appearance');
  String get dynamicColor => _t('Màu động theo hình nền (Dynamic Color)',
      'Wallpaper colors (Dynamic Color)');
  String get dynamicColorHint => _t(
      'Tự động đồng bộ bảng màu Material You từ hệ thống',
      'Use the system Material You palette');
  String get colorPresets => _t('Mẫu màu', 'Color presets');
  String get colorPresetsDynamicHint => _t(
      'Mẫu màu (chọn để dùng thay màu hình nền)',
      'Color presets (pick one to use instead of wallpaper colors)');
  String colorLabel(String name) => _t('Màu $name', '$name color');
  String get themeSystem => _t('Hệ thống', 'System');
  String get themeLight => _t('Sáng', 'Light');
  String get themeDark => _t('Tối', 'Dark');
  String get formatsAndQueue => _t('Định dạng & Hàng đợi', 'Formats & queue');
  String concurrentDownloads(int n) =>
      _t('Số tác vụ tải đồng thời: $n', 'Simultaneous downloads: $n');
  String get concurrentHint => _t(
      '1 = tiết kiệm pin · 5 = nhanh nhất (tốn pin và dễ bị giới hạn tốc độ)',
      '1 = saves battery · 5 = fastest (uses more battery, more likely to be rate-limited)');
  String get defaultPostProcess =>
      _t('Chế độ hậu xử lý FFmpeg mặc định', 'Default FFmpeg post-processing');
  String get original => _t('Gốc', 'Original');
  String get autoRetry => _t('Tự thử lại khi lỗi mạng / HTTP 429',
      'Auto-retry on network errors / HTTP 429');
  String get aria2 =>
      _t('Tăng tốc đa kết nối (aria2)', 'Multi-connection boost (aria2)');
  String get aria2Hint => _t(
      'Chỉ kích hoạt khi thư viện aria2c khả dụng trên thiết bị',
      'Only active when aria2c is available on the device');
  String get storageAndNetwork => _t('Nơi lưu & Mạng', 'Storage & network');
  String get downloadFolder => _t('Thư mục tải xuống', 'Download folder');
  String get chooseFolder => _t('Chọn thư mục', 'Choose folder');
  String get resetDefault => _t('Về mặc định', 'Reset to default');
  String get wifiOnly => _t('Chỉ tải qua Wi-Fi', 'Wi-Fi only');
  String get wifiOnlyHint => _t(
      'Không bắt đầu tải khi đang dùng dữ liệu di động hoặc mạng trả phí',
      "Don't start downloads on mobile data or metered networks");
  String speedLimit(String value) =>
      _t('Giới hạn tốc độ mỗi tác vụ: $value', 'Speed limit per task: $value');
  String get unlimited => _t('Không giới hạn', 'Unlimited');
  String get notifications => _t('Thông báo', 'Notifications');
  String get notifyOnFinish => _t('Báo khi tải xong hoặc thất bại',
      'Notify when a download finishes or fails');
  String get notificationsGranted =>
      _t('Đã cấp quyền thông báo', 'Notification permission granted');
  String get notificationsDenied => _t('Chưa có quyền thông báo của Android',
      'Android notification permission not granted');
  String get grantNotifications =>
      _t('Cấp quyền thông báo', 'Allow notifications');
  String get downloadEngine => _t('Engine tải xuống', 'Download engine');
  String get engineUpdateHint => _t(
      'Tự kiểm tra bản mới mỗi ngày khi mở app (giống Seal). Cập nhật khi tải lỗi hàng loạt.',
      'Checks for a new version daily on launch (like Seal). Update if many downloads fail.');
  String get updating => _t('Đang cập nhật...', 'Updating...');
  String get updateYtDlpNow => _t('Cập nhật yt-dlp ngay', 'Update yt-dlp now');
  String ytDlpUpdateResult(String status, String version) => switch (status) {
        'done' =>
          _t('Đã cập nhật yt-dlp lên $version.', 'yt-dlp updated to $version.'),
        'upToDate' => _t('yt-dlp đã là bản mới nhất ($version).',
            'yt-dlp is already up to date ($version).'),
        'busy' => updating,
        _ =>
          _t('Đã kiểm tra gần đây ($version).', 'Checked recently ($version).'),
      };
  String get privacy =>
      _t('Quyền riêng tư & Phạm vi hỗ trợ', 'Privacy & scope');
  String get noLogin =>
      _t('Không đăng nhập · Không cookie', 'No login · No cookies');
  String get privacyHint => _t(
      'Ice Downloader chỉ xử lý nội dung công khai từ YouTube, TikTok, Instagram, SoundCloud và Spotify (khớp audio qua YouTube Music).',
      'Ice Downloader only handles public content from YouTube, TikTok, Instagram, SoundCloud and Spotify (audio matched via YouTube Music).');
  String get clearCompletedHistory =>
      _t('Xóa lịch sử đã hoàn tất', 'Clear completed history');
  String get pickedFolder => _t('Thư mục đã chọn', 'Selected folder');
  String get checkingRuntime =>
      _t('Đang kiểm tra runtime Android...', 'Checking Android runtime...');

  /// Color preset display names, keyed by the preset's id.
  String colorName(String id) => switch (id) {
        'ice' => _t('Băng (Ice)', 'Ice'),
        'ocean' => _t('Đại dương', 'Ocean'),
        'mint' => _t('Bạc hà', 'Mint'),
        'lavender' => _t('Oải hương', 'Lavender'),
        'sakura' => _t('Hoa anh đào', 'Sakura'),
        'sunset' => _t('Hoàng hôn', 'Sunset'),
        'ruby' => _t('Đỏ ruby', 'Ruby'),
        _ => _t('Than chì', 'Graphite'),
      };

  // ------------------------------------------------------------ error report
  String get reportTitle =>
      _t('Ice Downloader - chi tiết lỗi', 'Ice Downloader - error details');
  String get reportTime => _t('Thời gian', 'Time');
  String get reportCode => _t('Mã lỗi', 'Error code');
  String get reportMessage => _t('Thông báo', 'Message');
  String get reportNoOutput =>
      _t('(engine không trả về output)', '(the engine returned no output)');
  String get noErrorInfo =>
      _t('Không có thông tin lỗi.', 'No error information.');
  String get savedFileMissing =>
      _t('Không tìm thấy tệp đã lưu.', 'Saved file not found.');
  String sourceNotEnabled(String source) => _t(
      '$source chưa được bật trên Android.',
      '$source is not enabled on Android.');

  /// Error text for the UI. Vietnamese keeps the engine's specific message;
  /// English falls back to a per-code message (the original stays in Details).
  String errorText(String? code, String? original) {
    if (!_en) return original ?? downloadFailed;
    return switch (EngineErrorCode.fromName(code)) {
      EngineErrorCode.invalidUrl => 'The link is not valid.',
      EngineErrorCode.unsupportedSite =>
        'This site or link type is not supported.',
      EngineErrorCode.authRequired =>
        'This content needs a login or is private. Only public content is supported.',
      EngineErrorCode.drmProtected =>
        'This content is DRM-protected or paywalled.',
      EngineErrorCode.contentUnavailable =>
        'The content is unavailable, removed or region-locked.',
      EngineErrorCode.rateLimited =>
        'The source is limiting requests. Try again in a few minutes.',
      EngineErrorCode.networkError => 'Network error or connection timed out.',
      EngineErrorCode.engineMissing =>
        'The download engine is not ready on this device.',
      EngineErrorCode.storageError =>
        'Could not save the file (storage full or no folder access).',
      EngineErrorCode.postProcessFailed => 'FFmpeg post-processing failed.',
      EngineErrorCode.canceled => 'The task was canceled.',
      EngineErrorCode.unknown =>
        'Something went wrong. Open Details for the engine output.',
    };
  }

  String errorOf(EngineError e) => errorText(e.code.name, e.message);
}

/// Provides [S] to the widget tree (wraps the app's Navigator so sheets/dialogs see it).
class L10nScope extends InheritedWidget {
  const L10nScope({super.key, required this.strings, required super.child});

  final S strings;

  @override
  bool updateShouldNotify(L10nScope oldWidget) =>
      oldWidget.strings.lang != strings.lang;
}
