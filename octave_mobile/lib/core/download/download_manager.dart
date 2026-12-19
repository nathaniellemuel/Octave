import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../engine/youtube_engine.dart';
import '../models/music_models.dart';
import '../settings/settings_controller.dart';
import 'storage_helper.dart';

enum DownloadStatus { queued, downloading, done, failed, canceled }

class DownloadTask {
  DownloadTask({
    required this.song,
    required this.targetDir,
    this.status = DownloadStatus.queued,
    this.progress = 0,
    this.statusText,
    this.filePath,
    this.error,
  });

  final Song song;
  final String targetDir;
  DownloadStatus status;
  double progress;
  String? statusText;
  String? filePath;
  String? error;

  Map<String, dynamic> toJson() => {
    'song': song.toJson(),
    'targetDir': targetDir,
    'filePath': filePath,
  };

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    return DownloadTask(
      song: Song.fromJson(
        Map<String, dynamic>.from(json['song'] as Map),
      ),
      targetDir: json['targetDir'] as String? ?? '',
      status: DownloadStatus.done,
      progress: 1.0,
      filePath: json['filePath'] as String?,
    );
  }
}

class DownloadManager extends ChangeNotifier {
  DownloadManager(this._settings, {this.engine}) {
    _ytdlpChannel.setMethodCallHandler(_handleNativeCall);
  }

  static const _kCompletedKey = 'completed_downloads';
  static const _ytdlpChannel = MethodChannel('octave/ytdlp');
  static const _maxConcurrent = 2;

  final SettingsController _settings;
  final YouTubeEngine? engine;
  final List<DownloadTask> _tasks = [];
  final Queue<DownloadTask> _pending = Queue<DownloadTask>();
  final Map<String, String> _activeOutputBases = {};
  final Map<String, DateTime> _lastProgressNotify = {};
  int _activeCount = 0;

  List<DownloadTask> get tasks => List.unmodifiable(_tasks);

  List<DownloadTask> get activeTasks => _tasks
      .where(
        (t) =>
            t.status == DownloadStatus.queued ||
            t.status == DownloadStatus.downloading ||
            t.status == DownloadStatus.failed,
      )
      .toList();

  List<DownloadTask> get completedTasks =>
      _tasks.where((t) => t.status == DownloadStatus.done).toList();

  DownloadTask? taskFor(String videoId) {
    for (final t in _tasks) {
      if (t.song.videoId == videoId) return t;
    }
    return null;
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'progress') return null;
    final args = call.arguments;
    if (args is! Map) return null;

    final videoId = args['videoId'] as String? ?? '';
    final progressPct = (args['progress'] as num?)?.toDouble() ?? -1.0;
    final line = (args['line'] as String? ?? '').trim();

    final task = taskFor(videoId);
    if (task == null || task.status != DownloadStatus.downloading) return null;

    if (progressPct >= 0) {
      task.progress = (progressPct / 100.0).clamp(0.0, 1.0);
      task.statusText = 'Downloading ${progressPct.round()}%';
    } else if (line.isNotEmpty) {
      if (line.startsWith('Preparing') ||
          line.startsWith('Fetching') ||
          line.startsWith('Updating') ||
          line.startsWith('Retrying')) {
        task.statusText = line;
      }
    }

    final now = DateTime.now();
    final last = _lastProgressNotify[videoId];
    if (last == null ||
        now.difference(last) >= const Duration(milliseconds: 150) ||
        progressPct >= 100 ||
        progressPct < 0) {
      _lastProgressNotify[videoId] = now;
      notifyListeners();
    }
    return null;
  }

  Future<void> loadCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCompletedKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final restored = <DownloadTask>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final task = DownloadTask.fromJson(Map<String, dynamic>.from(item));
        final path = task.filePath;
        if (path != null && await File(path).exists()) {
          restored.add(task);
        }
      }
      _tasks
        ..removeWhere((t) => t.status == DownloadStatus.done)
        ..addAll(restored);
      notifyListeners();
      await _persistCompleted();
    } catch (e) {
      debugPrint('Failed loading completed downloads: $e');
    }
  }

  Future<void> _persistCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final done = _tasks
        .where((t) => t.status == DownloadStatus.done && t.filePath != null)
        .map((t) => t.toJson())
        .toList();
    await prefs.setString(_kCompletedKey, jsonEncode(done));
  }

  static String sanitize(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'octave_track';
    return cleaned.length > 120 ? cleaned.substring(0, 120).trim() : cleaned;
  }

  Future<String?> _exportWebViewCookies() async {
    try {
      final cookies = await CookieManager.instance().getCookies(
        url: WebUri('https://music.youtube.com'),
      );
      if (cookies.isEmpty) return null;

      final tmpDir = await getTemporaryDirectory();
      final file = File('${tmpDir.path}/octave_cookies.txt');
      final buf = StringBuffer('# Netscape HTTP Cookie File\n');
      for (final c in cookies) {
        final domain = c.domain ?? '.youtube.com';
        final includeSub = domain.startsWith('.') ? 'TRUE' : 'FALSE';
        final path = c.path ?? '/';
        final secure = (c.isSecure ?? false) ? 'TRUE' : 'FALSE';
        final expiry = c.expiresDate != null
            ? (c.expiresDate! ~/ 1000).toString()
            : '0';
        buf.writeln('$domain\t$includeSub\t$path\t$secure\t$expiry\t${c.name}\t${c.value}');
      }
      await file.writeAsString(buf.toString(), flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<DownloadTask> enqueue(Song song, {String? dirOverride}) async {
    final existing = taskFor(song.videoId);
    if (existing != null) {
      if (existing.status == DownloadStatus.downloading ||
          existing.status == DownloadStatus.queued) {
        return existing;
      }
      if (existing.status == DownloadStatus.done &&
          existing.filePath != null &&
          await File(existing.filePath!).exists()) {
        return existing;
      }
      _tasks.remove(existing);
    }

    final dir = dirOverride ??
        _settings.downloadDir ??
        await StorageHelper.defaultDir();

    final baseName = sanitize('${song.artist} - ${song.title}');
    for (final ext in const ['m4a', 'webm', 'opus', 'mp4', 'mp3']) {
      final candidate = File('$dir/$baseName.$ext');
      if (await candidate.exists()) {
        final doneTask = DownloadTask(
          song: song,
          targetDir: dir,
          status: DownloadStatus.done,
          progress: 1.0,
          filePath: candidate.path,
        );
        _tasks.insert(0, doneTask);
        notifyListeners();
        await _persistCompleted();
        return doneTask;
      }
    }

    final task = DownloadTask(
      song: song,
      targetDir: dir,
      status: DownloadStatus.queued,
      statusText: 'Queued…',
    );
    _tasks.insert(0, task);
    _pending.add(task);
    notifyListeners();
    _pumpQueue();
    return task;
  }

  void _pumpQueue() {
    while (_activeCount < _maxConcurrent && _pending.isNotEmpty) {
      final task = _pending.removeFirst();
      if (task.status == DownloadStatus.canceled) continue;
      _activeCount++;
      unawaited(_runTask(task));
    }
  }

  Future<void> _runTask(DownloadTask task) async {
    try {
      task.status = DownloadStatus.downloading;
      task.progress = 0;
      task.statusText = 'Preparing…';
      task.error = null;
      notifyListeners();

      final dir = Directory(task.targetDir);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final baseName = sanitize('${task.song.artist} - ${task.song.title}');
      final outputPathBase = '${task.targetDir}/$baseName';
      _activeOutputBases[task.song.videoId] = outputPathBase;

      final cookiesPath = await _exportWebViewCookies();
      if (task.status == DownloadStatus.canceled) return;

      final quality =
          _settings.audioQuality == AudioQuality.saver ? 'saver' : 'high';

      final finalPath = await _ytdlpChannel.invokeMethod<String>(
        'downloadAudio',
        {
          'videoId': task.song.videoId,
          'outputPathBase': outputPathBase,
          'quality': quality,
          'cookiesPath': cookiesPath,
        },
      );

      if (task.status == DownloadStatus.canceled) return;
      if (finalPath == null || finalPath.isEmpty) {
        throw Exception('Download failed: empty output file path');
      }

      task.filePath = finalPath;
      task.progress = 1.0;
      task.statusText = 'Downloaded';
      task.status = DownloadStatus.done;
      notifyListeners();
      await _persistCompleted();
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED' || task.status == DownloadStatus.canceled) {
        return;
      }
      task.status = DownloadStatus.failed;
      task.statusText = null;
      task.error = e.message ?? 'Download failed';
      notifyListeners();
    } catch (e) {
      if (task.status != DownloadStatus.canceled) {
        task.status = DownloadStatus.failed;
        task.statusText = null;
        task.error = e.toString();
        notifyListeners();
      }
    } finally {
      _activeOutputBases.remove(task.song.videoId);
      _lastProgressNotify.remove(task.song.videoId);
      _activeCount--;
      _pumpQueue();
    }
  }

  Future<void> cancel(DownloadTask task) async {
    task.status = DownloadStatus.canceled;
    final outputPathBase = _activeOutputBases.remove(task.song.videoId);
    _tasks.remove(task);
    notifyListeners();
    try {
      await _ytdlpChannel.invokeMethod('cancelDownload', {
        'videoId': task.song.videoId,
        'outputPathBase': outputPathBase,
      });
    } catch (_) {}
  }

  Future<void> deleteDownloaded(DownloadTask task) async {
    final path = task.filePath;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    _tasks.remove(task);
    notifyListeners();
    await _persistCompleted();
  }

  Future<void> deleteAllDownloads() async {
    final doneTasks =
        _tasks.where((t) => t.status == DownloadStatus.done).toList();
    for (final task in doneTasks) {
      final path = task.filePath;
      if (path != null && path.isNotEmpty) {
        final file = File(path);
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
      _tasks.remove(task);
    }
    notifyListeners();
    await _persistCompleted();
  }

  Future<void> retry(DownloadTask task) async {
    _tasks.remove(task);
    await enqueue(task.song, dirOverride: task.targetDir);
  }
}
