import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/download/storage_helper.dart';
import '../../core/models/music_models.dart';
import '../../core/settings/settings_controller.dart';

Future<void> triggerSongDownload(
  BuildContext context,
  Song song, {
  VoidCallback? onViewDownloads,
}) async {
  await triggerBatchDownload(
    context,
    [song],
    onViewDownloads: onViewDownloads,
  );
}

Future<void> triggerBatchDownload(
  BuildContext context,
  List<Song> songs, {
  VoidCallback? onViewDownloads,
}) async {
  if (songs.isEmpty) return;
  final settings = context.read<SettingsController>();
  final manager = context.read<DownloadManager>();

  String? chosenDir = settings.downloadDir;

  if (settings.askEveryTime || chosenDir == null) {
    final initialDir = chosenDir ?? await StorageHelper.defaultDir();
    if (!context.mounted) return;
    final selection = await _showFolderSheet(
      context,
      initialDir: initialDir,
      rememberInitial: !settings.askEveryTime,
    );
    if (selection == null) return;
    chosenDir = selection.dir;
    if (selection.remember) {
      await settings.setDownloadDir(chosenDir);
      await settings.setAskEveryTime(false);
    }
  }

  if (!context.mounted) return;
  try {
    await StorageHelper.ensureWritable(chosenDir, context: context);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e.toString())),
    );
    return;
  }

  for (final song in songs) {
    await manager.enqueue(song, dirOverride: chosenDir);
  }

  if (!context.mounted) return;
  final msg = songs.length == 1
      ? 'Downloading "${songs.first.title}"'
      : 'Downloading ${songs.length} songs';

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(msg),
      action: onViewDownloads != null
          ? SnackBarAction(
              label: 'View',
              onPressed: onViewDownloads,
            )
          : null,
    ),
  );
}

class _FolderChoice {
  const _FolderChoice(this.dir, this.remember);
  final String dir;
  final bool remember;
}

Future<_FolderChoice?> _showFolderSheet(
  BuildContext context, {
  required String initialDir,
  required bool rememberInitial,
}) {
  return showModalBottomSheet<_FolderChoice>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      String currentDir = initialDir;
      bool remember = rememberInitial;
      return StatefulBuilder(
        builder: (ctx, setState) {
          final theme = Theme.of(ctx);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Download location',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.folder_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Save to:',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currentDir,
                                style: theme.textTheme.bodyMedium,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: remember,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Remember my choice'),
                    onChanged: (v) => setState(() => remember = v ?? true),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await StorageHelper.pickDir();
                            if (picked != null && picked.isNotEmpty) {
                              setState(() => currentDir = picked);
                            }
                          },
                          icon: const Icon(Icons.drive_folder_upload_outlined),
                          label: const Text('Choose folder…'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => Navigator.of(ctx).pop(
                            _FolderChoice(currentDir, remember),
                          ),
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Use this folder'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
