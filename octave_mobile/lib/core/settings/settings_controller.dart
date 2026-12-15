import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AudioQuality { high, saver }

class SettingsController extends ChangeNotifier {
  static const _kThemeMode = 'theme_mode';
  static const _kDynamicColor = 'dynamic_color';
  static const _kDownloadDir = 'download_dir';
  static const _kAskEveryTime = 'ask_every_time';
  static const _kAudioQuality = 'audio_quality';

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.system;
  bool _dynamicColor = true;
  String? _downloadDir;
  bool _askEveryTime = false;
  AudioQuality _audioQuality = AudioQuality.high;

  ThemeMode get themeMode => _themeMode;
  bool get dynamicColor => _dynamicColor;
  String? get downloadDir => _downloadDir;
  bool get askEveryTime => _askEveryTime;
  AudioQuality get audioQuality => _audioQuality;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final modeStr = _prefs?.getString(_kThemeMode);
    _themeMode = switch (modeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _dynamicColor = _prefs?.getBool(_kDynamicColor) ?? true;
    _downloadDir = _prefs?.getString(_kDownloadDir);
    _askEveryTime = _prefs?.getBool(_kAskEveryTime) ?? false;
    final qualStr = _prefs?.getString(_kAudioQuality);
    _audioQuality = qualStr == 'saver' ? AudioQuality.saver : AudioQuality.high;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final str = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs?.setString(_kThemeMode, str);
  }

  Future<void> setDynamicColor(bool value) async {
    _dynamicColor = value;
    notifyListeners();
    await _prefs?.setBool(_kDynamicColor, value);
  }

  Future<void> setDownloadDir(String? dir) async {
    _downloadDir = dir;
    notifyListeners();
    if (dir == null || dir.isEmpty) {
      await _prefs?.remove(_kDownloadDir);
    } else {
      await _prefs?.setString(_kDownloadDir, dir);
    }
  }

  Future<void> setAskEveryTime(bool value) async {
    _askEveryTime = value;
    notifyListeners();
    await _prefs?.setBool(_kAskEveryTime, value);
  }

  Future<void> setAudioQuality(AudioQuality quality) async {
    _audioQuality = quality;
    notifyListeners();
    await _prefs?.setString(
      _kAudioQuality,
      quality == AudioQuality.saver ? 'saver' : 'high',
    );
  }
}
