<p align="center"><img src="octave_mobile/assets/branding/octave_black_1024.png" width="150"></p>
<h1 align="center"><b>Octave</b></h1>
<h4 align="center">A clean, Material You YouTube Music player for Android.</h4>
<p align="center">
    <a href="https://github.com/nathaniellemuel/Octave/releases/latest">
        <img alt="Latest Version" src="https://img.shields.io/static/v1?label=version&message=v0.2.0&color=4285F4&style=flat">
    </a>
    <a href="https://github.com/nathaniellemuel/Octave/releases">
        <img alt="Releases" src="https://img.shields.io/github/downloads/nathaniellemuel/Octave/total.svg?color=0F9D58&style=flat">
    </a>
    <a href="LICENSE">
        <img alt="GPLv3 License" src="https://img.shields.io/badge/license-GPLv3-2B6DBE.svg?style=flat">
    </a>
    <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Material%203-2B6DBE?style=flat">
    <img alt="Minimum SDK Version" src="https://img.shields.io/badge/API-24%2B-1450A8?style=flat">
</p>
<p align="center">
    <a href="https://github.com/nathaniellemuel/Octave/releases/latest">
        <img alt="Download APK on GitHub Releases" src="https://img.shields.io/badge/Download%20APK-GitHub%20Releases-4285F4?style=for-the-badge&logo=android&logoColor=white">
    </a>
</p>

## About

Octave is a lightweight Android music client built with Flutter and Material 3. It runs YouTube Music inside a hidden WebView with a lightweight JavaScript bridge while keeping the entire interface native, fast, and distraction-free. Downloaded tracks play directly inside Octave's built-in offline player.

## Screenshots

<p align="center">
    <img src="branding/screenshots.jpg" width="100%" alt="Octave Screenshots">
</p>

## Download

Download the latest APK from [GitHub Releases](https://github.com/nathaniellemuel/Octave/releases/latest):

| APK File | Target Device |
| :--- | :--- |
| `app-arm64-v8a-release.apk` | Most modern Android phones (64-bit ARM, recommended) |
| `app-armeabi-v7a-release.apk` | Older 32-bit ARM Android devices |
| `app-x86_64-release.apk` | Android emulators and x86_64 devices |

## Features

- Native Material 3 interface with Material You dynamic color, custom theme color presets, and pure black AMOLED mode
- High refresh rate display support (90Hz / 120Hz+)
- Light, dark, and system theme support
- Ad-free YouTube Music playback with clean audio focus handling
- Background playback with lock screen and notification media controls
- Home feed with Speed dial grid, live time-of-day greeting, mood filters, Trending tracks, and new releases
- Synced lyrics via LRCLIB (with YouTube Music fallback), automatic scrolling, and tap-to-seek
- Annual Wrapped stories with animations, auto-advance, and Instagram Story sharing
- Listening history and listening statistics (top songs, top artists, listening time)
- Custom playlists with custom cover image upload, Liked Songs, and Top 100
- Real-time search suggestions, recent searches, and quick access to recently played tracks from search
- Built-in audio downloads powered by `yt-dlp` with selectable download folder and MediaStore indexing
- Native offline playback for downloaded songs inside Octave's player

## Permissions

- Network (`INTERNET`) to load YouTube Music streams, artwork, and search results
- Storage (`READ_MEDIA_AUDIO`, `MANAGE_EXTERNAL_STORAGE`, legacy storage on older Android) to save downloaded audio to your chosen folder
- Foreground Service (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK`) to keep audio playing in the background
- Notifications (`POST_NOTIFICATIONS`) to display media playback controls

## Building

1. Install Flutter (Dart SDK `^3.13.5`), JDK 17, and the Android SDK (API 36).
2. Clone the repository and fetch dependencies:

```bash
cd octave_mobile
flutter pub get
```

3. Run tests and build split release APKs:

```bash
flutter test
flutter build apk --release --split-per-abi
```

The smallest APK for modern Android devices is generated at:
`octave_mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`

## License

Octave is released under the [GNU General Public License v3.0](LICENSE).

## Author

Developed by **Nathaniel Lemuel Chandra** (2026).
