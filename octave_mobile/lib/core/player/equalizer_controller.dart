import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EqBand {
  const EqBand({
    required this.index,
    required this.centerFreqHz,
    required this.minLevelMb,
    required this.maxLevelMb,
    required this.levelMb,
  });

  final int index;
  final int centerFreqHz;
  final int minLevelMb;
  final int maxLevelMb;
  final int levelMb;

  String get freqLabel {
    if (centerFreqHz >= 1000) {
      final khz = centerFreqHz / 1000.0;
      return khz == khz.roundToDouble()
          ? '${khz.round()}kHz'
          : '${khz.toStringAsFixed(1)}kHz';
    }
    return '${centerFreqHz}Hz';
  }

  EqBand copyWith({int? levelMb}) => EqBand(
        index: index,
        centerFreqHz: centerFreqHz,
        minLevelMb: minLevelMb,
        maxLevelMb: maxLevelMb,
        levelMb: levelMb ?? this.levelMb,
      );
}

class EqualizerController extends ChangeNotifier {
  static const _channel = MethodChannel('octave/equalizer');
  static const _kEnabledKey = 'eq_enabled_v1';
  static const _kPresetKey = 'eq_preset_v1';
  static const _kBandsKey = 'eq_bands_v1';
  static const _kBassKey = 'eq_bass_v1';

  static const Map<String, List<int>> presets = {
    'Flat': [0, 0, 0, 0, 0],
    'Bass Boost': [450, 100, 0, 200, 250],
    'Pop': [-50, 150, 350, 250, 100],
    'Rock': [400, 150, -100, 250, 400],
    'Jazz': [300, 150, -50, 200, 300],
    'Vocal': [-150, 50, 400, 350, 150],
    'Electronic': [450, 150, 0, 250, 450],
  };

  static const List<EqBand> _defaultBands = [
    EqBand(index: 0, centerFreqHz: 60, minLevelMb: -1500, maxLevelMb: 1500, levelMb: 0),
    EqBand(index: 1, centerFreqHz: 230, minLevelMb: -1500, maxLevelMb: 1500, levelMb: 0),
    EqBand(index: 2, centerFreqHz: 910, minLevelMb: -1500, maxLevelMb: 1500, levelMb: 0),
    EqBand(index: 3, centerFreqHz: 3600, minLevelMb: -1500, maxLevelMb: 1500, levelMb: 0),
    EqBand(index: 4, centerFreqHz: 14000, minLevelMb: -1500, maxLevelMb: 1500, levelMb: 0),
  ];

  bool _supported = true;
  bool _enabled = false;
  String _preset = 'Flat';
  List<EqBand> _bands = List<EqBand>.from(_defaultBands);
  int _bassBoost = 0;

  bool get supported => _supported;
  bool get enabled => _enabled;
  String get preset => _preset;
  List<EqBand> get bands => List.unmodifiable(_bands);
  int get bassBoost => _bassBoost;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_kEnabledKey) ?? false;
    _preset = prefs.getString(_kPresetKey) ?? 'Flat';
    _bassBoost = (prefs.getInt(_kBassKey) ?? 0).clamp(0, 1000);

    List<int>? savedLevels;
    final rawBands = prefs.getString(_kBandsKey);
    if (rawBands != null && rawBands.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBands);
        if (decoded is List) {
          savedLevels = decoded.map((e) => (e as num).toInt()).toList();
        }
      } catch (_) {}
    }

    if (Platform.isAndroid) {
      try {
        final info = await _channel.invokeMapMethod<String, dynamic>('init');
        if (info != null) {
          _supported = info['supported'] == true;
          final rawList = info['bands'];
          if (_supported && rawList is List && rawList.isNotEmpty) {
            _bands = rawList.map((item) {
              final m = Map<String, dynamic>.from(item as Map);
              return EqBand(
                index: (m['index'] as num).toInt(),
                centerFreqHz: (m['centerFreqHz'] as num).toInt(),
                minLevelMb: (m['minLevelMb'] as num).toInt(),
                maxLevelMb: (m['maxLevelMb'] as num).toInt(),
                levelMb: (m['levelMb'] as num).toInt(),
              );
            }).toList();
          }
        }
      } catch (_) {
        _supported = false;
      }
    }

    if (savedLevels != null) {
      for (var i = 0; i < _bands.length && i < savedLevels.length; i++) {
        final clamped = savedLevels[i].clamp(
          _bands[i].minLevelMb,
          _bands[i].maxLevelMb,
        );
        _bands[i] = _bands[i].copyWith(levelMb: clamped);
      }
    }

    await _syncAllToNative();
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    if (Platform.isAndroid && _supported) {
      try {
        await _channel.invokeMethod('setEnabled', {'enabled': value});
      } catch (_) {}
    }
    await _persist();
  }

  List<int> effectiveBandLevels() {
    final eff = _bands.map((b) => b.levelMb).toList();
    if (_bassBoost > 0 && eff.length >= 5) {
      final t = _bassBoost / 1000.0;
      eff[0] += (t * 420).round();
      eff[1] -= (t * 200).round();
      eff[2] += (t * 40).round();
      eff[3] += (t * 240).round();
      eff[4] += (t * 280).round();
    } else if (_bassBoost > 0 && eff.isNotEmpty) {
      eff[0] += ((_bassBoost / 1000.0) * 420).round();
    }

    if (eff.isNotEmpty) {
      final peak = eff.reduce(math.max);
      if (peak > 500) {
        final shift = peak - 500;
        for (var i = 0; i < eff.length; i++) {
          eff[i] -= shift;
        }
      }
      for (var i = 0; i < eff.length; i++) {
        eff[i] = eff[i].clamp(_bands[i].minLevelMb, _bands[i].maxLevelMb);
      }
    }
    return eff;
  }

  Future<void> _syncBandsToNative() async {
    if (!Platform.isAndroid || !_supported) return;
    final levels = effectiveBandLevels();
    for (var i = 0; i < _bands.length && i < levels.length; i++) {
      try {
        await _channel.invokeMethod('setBandLevel', {
          'band': _bands[i].index,
          'levelMb': levels[i],
        });
      } catch (_) {}
    }
  }

  Future<void> setBandLevel(int bandIndex, int levelMb) async {
    if (bandIndex < 0 || bandIndex >= _bands.length) return;
    final b = _bands[bandIndex];
    final clamped = levelMb.clamp(b.minLevelMb, b.maxLevelMb);
    _bands[bandIndex] = b.copyWith(levelMb: clamped);
    _preset = 'Custom';
    notifyListeners();
    await _syncBandsToNative();
    await _persist();
  }

  Future<void> setBassBoost(int strength) async {
    _bassBoost = strength.clamp(0, 1000);
    notifyListeners();
    if (Platform.isAndroid && _supported) {
      try {
        await _channel.invokeMethod('setBassBoost', {'strength': _bassBoost});
      } catch (_) {}
      await _syncBandsToNative();
    }
    await _persist();
  }

  Future<void> applyPreset(String presetName) async {
    final curve = presets[presetName];
    if (curve == null) return;
    _preset = presetName;
    if (!_enabled) _enabled = true;

    for (var i = 0; i < _bands.length; i++) {
      final mappedIdx =
          ((i / (_bands.length == 1 ? 1 : _bands.length - 1)) * (curve.length - 1))
              .round()
              .clamp(0, curve.length - 1);
      final target = curve[mappedIdx].clamp(
        _bands[i].minLevelMb,
        _bands[i].maxLevelMb,
      );
      _bands[i] = _bands[i].copyWith(levelMb: target);
    }

    _bassBoost = switch (presetName) {
      'Bass Boost' => 300,
      'Electronic' => 200,
      _ => 0,
    };

    notifyListeners();
    await _syncAllToNative();
    await _persist();
  }

  Future<void> reset() async {
    _preset = 'Flat';
    _bassBoost = 0;
    for (var i = 0; i < _bands.length; i++) {
      _bands[i] = _bands[i].copyWith(levelMb: 0);
    }
    notifyListeners();
    await _syncAllToNative();
    await _persist();
  }

  Future<bool> openSystemEqualizer() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('openSystemEqualizer') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _syncAllToNative() async {
    if (!Platform.isAndroid || !_supported) return;
    try {
      await _channel.invokeMethod('setEnabled', {'enabled': _enabled});
      await _syncBandsToNative();
      await _channel.invokeMethod('setBassBoost', {'strength': _bassBoost});
    } catch (_) {}
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, _enabled);
    await prefs.setString(_kPresetKey, _preset);
    await prefs.setInt(_kBassKey, _bassBoost);
    await prefs.setString(
      _kBandsKey,
      jsonEncode(_bands.map((b) => b.levelMb).toList()),
    );
  }
}
