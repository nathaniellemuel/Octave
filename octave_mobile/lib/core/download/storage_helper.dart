import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class StorageException implements Exception {
  const StorageException(this.message);
  final String message;

  @override
  String toString() => message;
}

class StorageHelper {
  static Future<String> defaultDir() async {
    if (Platform.isAndroid) {
      const target = '/storage/emulated/0/Music/Octave';
      try {
        final dir = Directory(target);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        return target;
      } catch (_) {
        final ext = await getExternalStorageDirectory();
        if (ext != null) {
          final fallback = Directory('${ext.path}/Octave');
          if (!await fallback.exists()) {
            await fallback.create(recursive: true);
          }
          return fallback.path;
        }
      }
    }
    final downloads = await getDownloadsDirectory();
    if (downloads != null) {
      final dir = Directory('${downloads.path}/Octave');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir.path;
    }
    final docs = await getApplicationDocumentsDirectory();
    return docs.path;
  }

  static Future<String?> pickDir() async {
    // ignore: deprecated_member_use
    return FilePicker.getDirectoryPath(
      dialogTitle: 'Choose download folder',
    );
  }

  static Future<bool> _tryWriteTest(String dirPath) async {
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File('$dirPath/.octave_write_test');
      await probe.writeAsString('ok', flush: true);
      if (await probe.exists()) {
        await probe.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> ensureWritable(
    String dirPath, {
    BuildContext? context,
  }) async {
    if (await _tryWriteTest(dirPath)) return;

    if (Platform.isAndroid) {
      if (context != null && context.mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Storage permission needed'),
            content: const Text(
              'Octave needs storage access to save downloaded music into the selected folder.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Grant'),
              ),
            ],
          ),
        );
        if (proceed != true) {
          throw const StorageException('Storage permission was not granted.');
        }
      }

      final manageStatus = await Permission.manageExternalStorage.request();
      if (!manageStatus.isGranted) {
        await Permission.storage.request();
      }

      if (await _tryWriteTest(dirPath)) return;
    }

    throw const StorageException(
      'Please choose a writable folder such as Music or Downloads',
    );
  }
}
