import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum WeatherRefreshStatus {
  updated,
  permissionDenied,
  locationUnavailable,
  networkError,
}

enum WeatherAmbience {
  none,
  sunny,
  clearNight,
  cloudy,
  lightRain,
  heavyRain,
  thunderstorm,
  snowy,
}

class WeatherThemeInfo {
  const WeatherThemeInfo({
    required this.code,
    required this.isDay,
    required this.label,
    required this.seedColor,
    required this.updatedAt,
  });

  final int code;
  final bool isDay;
  final String label;
  final Color seedColor;
  final DateTime updatedAt;

  WeatherAmbience get ambience {
    if (code == 0 || code == 1) {
      return isDay ? WeatherAmbience.sunny : WeatherAmbience.clearNight;
    }
    if (code == 2 || code == 3 || code == 45 || code == 48) {
      return WeatherAmbience.cloudy;
    }
    if ((code >= 51 && code <= 57) || code == 61 || code == 66 || code == 80) {
      return WeatherAmbience.lightRain;
    }
    if (code == 63 || code == 65 || code == 67 || code == 81 || code == 82) {
      return WeatherAmbience.heavyRain;
    }
    if (code >= 95 && code <= 99) {
      return WeatherAmbience.thunderstorm;
    }
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
      return WeatherAmbience.snowy;
    }
    return WeatherAmbience.none;
  }

  bool get isRaining =>
      ambience == WeatherAmbience.lightRain ||
      ambience == WeatherAmbience.heavyRain ||
      ambience == WeatherAmbience.thunderstorm;
}

class WeatherThemeController extends ChangeNotifier {
  static const _powerChannel = MethodChannel('octave/power');
  static const _kCodeKey = 'weather_theme_code';
  static const _kIsDayKey = 'weather_theme_is_day';
  static const _kUpdatedKey = 'weather_theme_updated_ms';

  WeatherThemeInfo? _info;
  bool _loading = false;

  WeatherThemeInfo? get info => _info;
  bool get loading => _loading;
  Color? get activeSeedColor => _info?.seedColor;

  static int resolveEffectiveWmoCode({
    required int rawCode,
    double? precipitationMm,
    int? cloudCover,
  }) {
    final isLightPrecipCode =
        (rawCode >= 51 && rawCode <= 57) || rawCode == 61 || rawCode == 80;
    if (isLightPrecipCode &&
        precipitationMm != null &&
        precipitationMm <= 0.05) {
      final clouds = cloudCover ?? 0;
      if (clouds >= 70) return 3;
      if (clouds >= 30) return 2;
      return 0;
    }
    final isRainCode =
        (rawCode >= 51 && rawCode <= 67) || (rawCode >= 80 && rawCode <= 82);
    if (isRainCode && precipitationMm != null && precipitationMm >= 2.5) {
      return 65;
    }
    return rawCode;
  }

  static ({String label, Color color}) mapWmoCode(
    int code, {
    required bool isDay,
  }) {
    if (code == 0 || code == 1) {
      return isDay
          ? (label: 'Sunny', color: const Color(0xFFF59E0B))
          : (label: 'Clear night', color: const Color(0xFF3F51B5));
    }
    if (code == 2) {
      return (label: 'Partly cloudy', color: const Color(0xFF5C85B8));
    }
    if (code == 3) {
      return (label: 'Overcast', color: const Color(0xFF607D8B));
    }
    if (code == 45 || code == 48) {
      return (label: 'Foggy', color: const Color(0xFF78909C));
    }
    if (code >= 51 && code <= 57) {
      return (label: 'Drizzle', color: const Color(0xFF29B6F6));
    }
    if (code == 65 || code == 67 || code == 82) {
      return (label: 'Heavy rain', color: const Color(0xFF1565C0));
    }
    if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82)) {
      return (label: 'Rainy', color: const Color(0xFF1E88E5));
    }
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
      return (label: 'Snowy', color: const Color(0xFF4FC3F7));
    }
    if (code >= 95 && code <= 99) {
      return (label: 'Thunderstorm', color: const Color(0xFF7C4DFF));
    }
    return (label: 'Mild', color: const Color(0xFF4285F4));
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getInt(_kCodeKey);
    if (code == null) return;
    final isDay = prefs.getBool(_kIsDayKey) ?? true;
    final updatedMs = prefs.getInt(_kUpdatedKey) ?? 0;
    final mapped = mapWmoCode(code, isDay: isDay);
    _info = WeatherThemeInfo(
      code: code,
      isDay: isDay,
      label: mapped.label,
      seedColor: mapped.color,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
    );
    notifyListeners();
  }

  Future<void> refreshIfStale() async {
    final current = _info;
    if (current != null &&
        DateTime.now().difference(current.updatedAt) <
            const Duration(minutes: 30)) {
      return;
    }
    await refresh(requestPermission: false);
  }

  Future<WeatherRefreshStatus> refresh({
    bool requestPermission = false,
    bool forceFresh = false,
    http.Client? client,
  }) async {
    if (_loading) return WeatherRefreshStatus.updated;
    _loading = true;
    notifyListeners();

    final httpClient = client ?? http.Client();
    final ownClient = client == null;
    try {
      if (Platform.isAndroid) {
        var status = await Permission.locationWhenInUse.status;
        if (!status.isGranted) {
          if (!requestPermission) {
            return WeatherRefreshStatus.permissionDenied;
          }
          status = await Permission.locationWhenInUse.request();
          if (!status.isGranted) {
            return WeatherRefreshStatus.permissionDenied;
          }
        }
      }

      final loc = await _powerChannel.invokeMapMethod<String, dynamic>(
        'getLastLocation',
        {'forceFresh': forceFresh},
      );
      final lat = (loc?['lat'] as num?)?.toDouble();
      final lon = (loc?['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        return WeatherRefreshStatus.locationUnavailable;
      }

      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=${lat.toStringAsFixed(3)}'
        '&longitude=${lon.toStringAsFixed(3)}'
        '&current=weather_code,is_day,precipitation,rain,showers,cloud_cover',
      );
      final resp =
          await httpClient.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        return WeatherRefreshStatus.networkError;
      }

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return WeatherRefreshStatus.networkError;
      final current = decoded['current'];
      if (current is! Map) return WeatherRefreshStatus.networkError;

      final rawCode = (current['weather_code'] as num?)?.toInt() ?? 0;
      final isDay = ((current['is_day'] as num?)?.toInt() ?? 1) == 1;
      final precipField = (current['precipitation'] as num?)?.toDouble();
      final rainField = (current['rain'] as num?)?.toDouble();
      final showersField = (current['showers'] as num?)?.toDouble();
      final double? precip = precipField ??
          (rainField != null || showersField != null
              ? (rainField ?? 0.0) + (showersField ?? 0.0)
              : null);
      final cloudCover = (current['cloud_cover'] as num?)?.toInt();

      final code = resolveEffectiveWmoCode(
        rawCode: rawCode,
        precipitationMm: precip,
        cloudCover: cloudCover,
      );
      final mapped = mapWmoCode(code, isDay: isDay);
      final now = DateTime.now();

      _info = WeatherThemeInfo(
        code: code,
        isDay: isDay,
        label: mapped.label,
        seedColor: mapped.color,
        updatedAt: now,
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCodeKey, code);
      await prefs.setBool(_kIsDayKey, isDay);
      await prefs.setInt(_kUpdatedKey, now.millisecondsSinceEpoch);

      return WeatherRefreshStatus.updated;
    } catch (_) {
      return WeatherRefreshStatus.networkError;
    } finally {
      if (ownClient) httpClient.close();
      _loading = false;
      notifyListeners();
    }
  }
}
