import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AudioQuality { high, saver }

enum PlayerSliderStyle { standard, standardWithBuffer, wavy, slim, squiggly }

class SettingsController extends ChangeNotifier {
  static const _kThemeMode = 'theme_mode';
  static const _kDynamicColor = 'dynamic_color';
  static const _kArtworkDynamicColor = 'artwork_dynamic_color';
  static const _kThemeColor = 'theme_color';
  static const _kPureBlack = 'pure_black';
  static const _kDownloadDir = 'download_dir';
  static const _kAskEveryTime = 'ask_every_time';
  static const _kAudioQuality = 'audio_quality';
  static const _kWrappedDismissedYear = 'wrapped_dismissed_year';
  static const _kPlayerSliderStyle = 'player_slider_style';
  static const _kWeatherTheme = 'weather_theme';
  static const _kDataSaver = 'data_saver';

  static bool _globalDataSaver = false;
  static bool get isDataSaverEnabled => _globalDataSaver;

  static const List<({String name, int color})> themeColors = [
    (name: 'Google Blue', color: 0xFF4285F4),
    (name: 'Crimson', color: 0xFFDB4437),
    (name: 'Emerald', color: 0xFF0F9D58),
    (name: 'Amber', color: 0xFFF4B400),
    (name: 'Violet', color: 0xFF7C4DFF),
    (name: 'Teal', color: 0xFF00897B),
    (name: 'Rose', color: 0xFFE91E63),
    (name: 'Indigo', color: 0xFF3F51B5),
  ];

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.system;
  bool _dynamicColor = true;
  bool _artworkDynamicColor = true;
  int _themeColorValue = 0xFF4285F4;
  bool _pureBlack = false;
  String? _downloadDir;
  bool _askEveryTime = false;
  AudioQuality _audioQuality = AudioQuality.high;
  int? _wrappedDismissedYear;
  PlayerSliderStyle _playerSliderStyle = PlayerSliderStyle.standard;
  bool _weatherTheme = false;
  bool _dataSaver = false;

  ThemeMode get themeMode => _themeMode;
  bool get dynamicColor => _dynamicColor;
  bool get artworkDynamicColor => _artworkDynamicColor;
  int get themeColorValue => _themeColorValue;
  bool get pureBlack => _pureBlack;
  String? get downloadDir => _downloadDir;
  bool get askEveryTime => _askEveryTime;
  AudioQuality get audioQuality => _audioQuality;
  int? get wrappedDismissedYear => _wrappedDismissedYear;
  PlayerSliderStyle get playerSliderStyle => _playerSliderStyle;
  bool get weatherTheme => _weatherTheme;
  bool get dataSaver => _dataSaver;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final modeStr = _prefs?.getString(_kThemeMode);
    _themeMode = switch (modeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _dynamicColor = _prefs?.getBool(_kDynamicColor) ?? true;
    _artworkDynamicColor = _prefs?.getBool(_kArtworkDynamicColor) ?? true;
    _themeColorValue = _prefs?.getInt(_kThemeColor) ?? 0xFF4285F4;
    _pureBlack = _prefs?.getBool(_kPureBlack) ?? false;
    _downloadDir = _prefs?.getString(_kDownloadDir);
    _askEveryTime = _prefs?.getBool(_kAskEveryTime) ?? false;
    final qualStr = _prefs?.getString(_kAudioQuality);
    _audioQuality = qualStr == 'saver' ? AudioQuality.saver : AudioQuality.high;
    _wrappedDismissedYear = _prefs?.getInt(_kWrappedDismissedYear);
    final sliderStr = _prefs?.getString(_kPlayerSliderStyle);
    _playerSliderStyle = switch (sliderStr) {
      'standardWithBuffer' => PlayerSliderStyle.standardWithBuffer,
      'wavy' => PlayerSliderStyle.wavy,
      'slim' => PlayerSliderStyle.slim,
      'squiggly' => PlayerSliderStyle.squiggly,
      _ => PlayerSliderStyle.standard,
    };
    _weatherTheme = _prefs?.getBool(_kWeatherTheme) ?? false;
    _dataSaver = _prefs?.getBool(_kDataSaver) ?? false;
    _globalDataSaver = _dataSaver;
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

  Future<void> setArtworkDynamicColor(bool value) async {
    _artworkDynamicColor = value;
    if (value) {
      _weatherTheme = false;
      await _prefs?.setBool(_kWeatherTheme, false);
    }
    notifyListeners();
    await _prefs?.setBool(_kArtworkDynamicColor, value);
  }

  Future<void> setWeatherTheme(bool value) async {
    _weatherTheme = value;
    if (value) {
      _artworkDynamicColor = false;
      await _prefs?.setBool(_kArtworkDynamicColor, false);
    }
    notifyListeners();
    await _prefs?.setBool(_kWeatherTheme, value);
  }

  Future<void> setPlayerSliderStyle(PlayerSliderStyle style) async {
    _playerSliderStyle = style;
    notifyListeners();
    await _prefs?.setString(_kPlayerSliderStyle, style.name);
  }

  Future<void> setDataSaver(bool value) async {
    _dataSaver = value;
    _globalDataSaver = value;
    try {
      PaintingBinding.instance.imageCache.clear();
    } catch (_) {}
    notifyListeners();
    await _prefs?.setBool(_kDataSaver, value);
  }

  Future<void> setThemeColor(int argb) async {
    _themeColorValue = argb;
    _dynamicColor = false;
    notifyListeners();
    await _prefs?.setInt(_kThemeColor, argb);
    await _prefs?.setBool(_kDynamicColor, false);
  }

  Future<void> setPureBlack(bool value, {bool forceDarkMode = false}) async {
    _pureBlack = value;
    if (value && (_themeMode == ThemeMode.light || forceDarkMode)) {
      _themeMode = ThemeMode.dark;
      await _prefs?.setString(_kThemeMode, 'dark');
    }
    notifyListeners();
    await _prefs?.setBool(_kPureBlack, value);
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

  Future<void> dismissWrappedForYear(int year) async {
    _wrappedDismissedYear = year;
    notifyListeners();
    await _prefs?.setInt(_kWrappedDismissedYear, year);
  }

  Future<void> restoreWrappedOnHome() async {
    _wrappedDismissedYear = null;
    notifyListeners();
    await _prefs?.remove(_kWrappedDismissedYear);
  }
}
