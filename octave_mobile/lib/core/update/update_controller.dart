import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.notes,
    required this.downloadUrl,
    required this.fileSizeBytes,
    required this.htmlUrl,
  });

  final String version;
  final String tagName;
  final String notes;
  final String downloadUrl;
  final int fileSizeBytes;
  final String htmlUrl;

  String get formattedSize {
    if (fileSizeBytes <= 0) return '';
    final mb = fileSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class UpdateController extends ChangeNotifier {
  static const _channel = MethodChannel('octave/updater');
  static const _kNotifiedVersionKey = 'last_notified_update_version';
  static const _releasesApiUrl =
      'https://api.github.com/repos/nathaniellemuel/Octave/releases/latest';

  String _currentVersion = '0.5.0';
  List<String> _supportedAbis = const ['arm64-v8a'];
  AppReleaseInfo? _availableUpdate;
  String? _lastNotifiedVersion;
  bool _checking = false;
  bool _downloading = false;
  double _downloadProgress = 0;
  String? _error;

  String get currentVersion => _currentVersion;
  AppReleaseInfo? get availableUpdate => _availableUpdate;
  bool get hasUpdate => _availableUpdate != null;
  bool get checking => _checking;
  bool get downloading => _downloading;
  double get downloadProgress => _downloadProgress;
  String? get error => _error;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _lastNotifiedVersion = prefs.getString(_kNotifiedVersionKey);

    if (Platform.isAndroid) {
      try {
        final info = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
        if (info != null) {
          final ver = info['version'] as String?;
          if (ver != null && ver.isNotEmpty) {
            _currentVersion = ver;
          }
          final rawAbis = info['abis'];
          if (rawAbis is List && rawAbis.isNotEmpty) {
            _supportedAbis = rawAbis.map((e) => e.toString()).toList();
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  static List<int> _parseSemver(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]\.?'), '').split('+').first.split('-').first;
    final parts = cleaned.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
    );
  }

  static bool isNewerVersion(String latest, String current) {
    final l = _parseSemver(latest);
    final c = _parseSemver(current);
    for (var i = 0; i < 3; i++) {
      if (l[i] != c[i]) return l[i] > c[i];
    }
    return false;
  }

  bool shouldNotifyOnce() {
    final update = _availableUpdate;
    if (update == null) return false;
    return _lastNotifiedVersion != update.version;
  }

  Future<void> markNotified(String version) async {
    _lastNotifiedVersion = version;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNotifiedVersionKey, version);
  }

  Future<AppReleaseInfo?> checkForUpdates({
    bool silent = false,
    http.Client? client,
  }) async {
    if (_checking) return _availableUpdate;
    _checking = true;
    if (!silent) _error = null;
    notifyListeners();

    final httpClient = client ?? http.Client();
    final ownClient = client == null;
    try {
      final resp = await httpClient.get(
        Uri.parse(_releasesApiUrl),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'Octave-Updater',
        },
      ).timeout(const Duration(seconds: 10));

      if (resp.statusCode == 404) {
        _availableUpdate = null;
        return null;
      }
      if (resp.statusCode != 200) {
        if (!silent) _error = 'Could not check for updates (HTTP ${resp.statusCode})';
        return null;
      }

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return null;
      final tagName = (decoded['tag_name'] as String? ?? '').trim();
      final version = tagName.replaceFirst(RegExp(r'^[vV]\.?'), '');
      if (version.isEmpty || !isNewerVersion(version, _currentVersion)) {
        _availableUpdate = null;
        return null;
      }

      final rawAssets = decoded['assets'];
      String downloadUrl = '';
      int fileSize = 0;

      if (rawAssets is List) {
        final apkAssets = rawAssets
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((a) => (a['name'] as String? ?? '').toLowerCase().endsWith('.apk'))
            .toList();

        Map<String, dynamic>? picked;
        for (final abi in _supportedAbis) {
          for (final asset in apkAssets) {
            final name = (asset['name'] as String? ?? '').toLowerCase();
            if (name.contains(abi.toLowerCase())) {
              picked = asset;
              break;
            }
          }
          if (picked != null) break;
        }
        picked ??= apkAssets.isNotEmpty ? apkAssets.first : null;

        if (picked != null) {
          downloadUrl = picked['browser_download_url'] as String? ?? '';
          fileSize = (picked['size'] as num?)?.toInt() ?? 0;
        }
      }

      if (downloadUrl.isEmpty) {
        _availableUpdate = null;
        return null;
      }

      _availableUpdate = AppReleaseInfo(
        version: version,
        tagName: tagName,
        notes: (decoded['body'] as String? ?? '').trim(),
        downloadUrl: downloadUrl,
        fileSizeBytes: fileSize,
        htmlUrl: decoded['html_url'] as String? ?? '',
      );
      return _availableUpdate;
    } catch (e) {
      if (!silent) {
        _error = 'Update check failed. Please check your connection.';
      }
      return null;
    } finally {
      if (ownClient) httpClient.close();
      _checking = false;
      notifyListeners();
    }
  }

  Future<String> downloadAndInstall() async {
    final update = _availableUpdate;
    if (update == null || _downloading) return 'none';

    if (Platform.isAndroid) {
      try {
        final canInstall =
            await _channel.invokeMethod<bool>('canInstallPackages') ?? true;
        if (!canInstall) {
          await _channel.invokeMethod('requestInstallPermission');
          return 'permission_required';
        }
      } catch (_) {}
    }

    _downloading = true;
    _downloadProgress = 0;
    _error = null;
    notifyListeners();

    final client = http.Client();
    File? targetFile;
    IOSink? sink;
    try {
      final req = http.Request('GET', Uri.parse(update.downloadUrl));
      req.headers['User-Agent'] = 'Octave-Updater';
      final response =
          await client.send(req).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('Download failed (HTTP ${response.statusCode})');
      }

      final totalBytes = response.contentLength ?? update.fileSizeBytes;
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory('${tempDir.path}/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }

      targetFile = File('${updatesDir.path}/octave-${update.version}.apk');
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      sink = targetFile.openWrite();
      var received = 0;

      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 25))) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          _downloadProgress = (received / totalBytes).clamp(0.0, 1.0);
          notifyListeners();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      _downloadProgress = 1.0;
      notifyListeners();

      final status = await _channel.invokeMethod<String>('installApk', {
        'filePath': targetFile.path,
      });
      return status ?? 'launched';
    } catch (e) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (targetFile != null) {
        try {
          if (await targetFile.exists()) {
            await targetFile.delete();
          }
        } catch (_) {}
      }
      if (e is SocketException || e is TimeoutException || e is http.ClientException) {
        _error = 'Download interrupted. Check your connection and try again.';
      } else {
        final raw = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
        _error = raw.isEmpty ? 'Download failed. Please try again.' : raw;
      }
      return 'error';
    } finally {
      client.close();
      _downloading = false;
      notifyListeners();
    }
  }
}
