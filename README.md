# ❄️ Ice Downloader

A Material You media downloader for Android, built with Flutter and yt-dlp.
Public content only: no login, no cookies.

## Features
- **YouTube, TikTok, Instagram, SoundCloud, Spotify**: videos, audio and playlists
- **Photo posts**: TikTok slides and Instagram carousels, with a preview to pick images; or turn TikTok slides + music into an MP4
- **Spotify**: tracks, albums and playlists, with the audio matched on YouTube Music
- Choose the format and quality, then download 1–5 items at once with notifications
- Library tab: filter by source and format, sort by size or duration
- Pick your download folder, Wi-Fi only, speed limit
- yt-dlp updates itself (like Seal)
- 🇻🇳 Tiếng Việt / 🇬🇧 English, Material You colors

## Build
Requires Flutter ≥ 3.27, the Android SDK and JDK 17.

```bash
cd src/app
flutter build apk --release --split-per-abi
```

## Credits
[yt-dlp](https://github.com/yt-dlp/yt-dlp) ·
[youtubedl-android](https://github.com/yausername/youtubedl-android) ·
[Seal](https://github.com/JunkFood02/Seal) ·
[FFmpeg](https://ffmpeg.org)

## License
GPL-3.0. Download only content you have the right to save.
