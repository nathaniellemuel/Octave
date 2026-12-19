import 'dart:io';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../download/download_manager.dart';

class StorageBreakdown {
  const StorageBreakdown({
    required this.downloadsBytes,
    required this.songCacheBytes,
    required this.imageCacheBytes,
    required this.appCacheBytes,
    required this.deviceTotalBytes,
    required this.deviceAvailableBytes,
  });

  final int downloadsBytes;
  final int songCacheBytes;
  final int imageCacheBytes;
  final int appCacheBytes;
  final int deviceTotalBytes;
  final int deviceAvailableBytes;

  int get totalUsedBytes =>
      downloadsBytes + songCacheBytes + imageCacheBytes + appCacheBytes;
}

class StorageManager {
  static const _powerChannel = MethodChannel('octave/power');

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    if (unitIndex == 0) return '$bytes B';
    return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unitIndex]}';
  }

  static Future<int> _dirSize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return total;
  }

  static Future<void> _deleteDirContents(Directory dir) async {
    if (!await dir.exists()) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }

  static Future<StorageBreakdown> computeBreakdown(
    DownloadManager downloads,
  ) async {
    var downloadsBytes = 0;
    for (final task in downloads.completedTasks) {
      final path = task.filePath;
      if (path != null && path.isNotEmpty) {
        try {
          final file = File(path);
          if (await file.exists()) {
            downloadsBytes += await file.length();
          }
        } catch (_) {}
      }
    }

    var songCacheBytes = 0;
    var imageCacheBytes = 0;
    var appCacheBytes = 0;

    try {
      final tempDir = await getTemporaryDirectory();
      final supportDir = await getApplicationSupportDirectory();

      if (await tempDir.exists()) {
        await for (final entity in tempDir.list(followLinks: false)) {
          final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
          final size = entity is Directory
              ? await _dirSize(entity)
              : (entity is File ? await entity.length() : 0);

          final lower = name.toLowerCase();
          if (lower.contains('cachedimage') ||
              lower.contains('image_cache') ||
              lower.contains('picasso') ||
              lower.contains('glide')) {
            imageCacheBytes += size;
          } else if (lower.contains('exoplayer') ||
              lower.contains('just_audio') ||
              lower.contains('audio') ||
              lower.contains('song')) {
            songCacheBytes += size;
          } else {
            appCacheBytes += size;
          }
        }
      }

      final memImageBytes = PaintingBinding.instance.imageCache.currentSizeBytes;
      imageCacheBytes += memImageBytes;

      final webCache = Directory('${supportDir.path}/cache');
      if (await webCache.exists()) {
        appCacheBytes += await _dirSize(webCache);
      }
    } catch (_) {}

    var deviceTotal = 0;
    var deviceAvailable = 0;
    if (Platform.isAndroid) {
      try {
        final overview =
            await _powerChannel.invokeMapMethod<String, dynamic>(
          'getStorageOverview',
        );
        deviceTotal = (overview?['totalBytes'] as num?)?.toInt() ?? 0;
        deviceAvailable = (overview?['availableBytes'] as num?)?.toInt() ?? 0;
      } catch (_) {}
    }

    return StorageBreakdown(
      downloadsBytes: downloadsBytes,
      songCacheBytes: songCacheBytes,
      imageCacheBytes: imageCacheBytes,
      appCacheBytes: appCacheBytes,
      deviceTotalBytes: deviceTotal,
      deviceAvailableBytes: deviceAvailable,
    );
  }

  static Future<void> clearSongCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return;
      await for (final entity in tempDir.list(followLinks: false)) {
        final name = (entity.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '')
            .toLowerCase();
        if (name.contains('exoplayer') ||
            name.contains('just_audio') ||
            name.contains('audio') ||
            name.contains('song')) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  static Future<void> clearImageCache() async {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return;
      await for (final entity in tempDir.list(followLinks: false)) {
        final name = (entity.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '')
            .toLowerCase();
        if (name.contains('cachedimage') ||
            name.contains('image_cache') ||
            name.contains('picasso') ||
            name.contains('glide')) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  static Future<void> clearAppCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        await for (final entity in tempDir.list(followLinks: false)) {
          final name = (entity.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '')
              .toLowerCase();
          final isImage = name.contains('cachedimage') ||
              name.contains('image_cache') ||
              name.contains('picasso') ||
              name.contains('glide');
          final isSong = name.contains('exoplayer') ||
              name.contains('just_audio') ||
              name.contains('audio') ||
              name.contains('song');
          if (!isImage && !isSong) {
            try {
              await entity.delete(recursive: true);
            } catch (_) {}
          }
        }
      }
      final supportDir = await getApplicationSupportDirectory();
      final webCache = Directory('${supportDir.path}/cache');
      await _deleteDirContents(webCache);
    } catch (_) {}
  }
}
