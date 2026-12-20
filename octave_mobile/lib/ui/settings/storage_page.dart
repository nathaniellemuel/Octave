import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/settings/storage_manager.dart';
import '../widgets/expressive_refresh_indicator.dart';

class StoragePage extends StatefulWidget {
  const StoragePage({super.key});

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  StorageBreakdown? _breakdown;
  bool _loading = true;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final downloads = context.read<DownloadManager>();
    final data = await StorageManager.computeBreakdown(downloads);
    if (!mounted) return;
    setState(() {
      _breakdown = data;
      _loading = false;
    });
  }

  Future<void> _confirmAndClear({
    required String title,
    required String message,
    required Future<void> Function() action,
    required String doneMessage,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearing = true);
    await action();
    await _refresh();
    if (!mounted) return;
    setState(() => _clearing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(doneMessage)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final data = _breakdown;
    final totalUsed = data?.totalUsedBytes ?? 0;
    final deviceTotal = data?.deviceTotalBytes ?? 0;
    final deviceAvailable = data?.deviceAvailableBytes ?? 0;
    final denominator = totalUsed > 0 ? totalUsed.toDouble() : 1.0;

    final usedLabel = StorageManager.formatBytes(totalUsed);
    final usedParts = usedLabel.split(' ');
    final usedNumber = usedParts.first;
    final usedUnit = usedParts.length > 1 ? usedParts[1] : 'B';

    return Scaffold(
      appBar: AppBar(title: const Text('Storage')),
      body: _loading && data == null
          ? const Center(child: CircularProgressIndicator())
          : ExpressiveRefreshIndicator(
              onRefresh: _refresh,
              child: Builder(
                builder: (scrollCtx) => ListView(
                  physics: ExpressiveRefreshIndicator.physicsOf(scrollCtx),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        usedNumber,
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          letterSpacing: -1.5,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$usedUnit used',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      if (deviceTotal > 0)
                        Text(
                          '${StorageManager.formatBytes(deviceAvailable)} free',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _RoundedStorageBar(
                    fraction: deviceTotal > 0
                        ? (totalUsed / deviceTotal).clamp(0.03, 1.0)
                        : (totalUsed > 0 ? 0.12 : 0.0),
                    height: 36,
                    borderRadius: 12,
                    activeColor: cs.primary,
                    trackColor: cs.primaryContainer.withValues(alpha: 0.45),
                  ),
                  const SizedBox(height: 20),
                  _StorageCategoryCard(
                    icon: Icons.download_rounded,
                    title: 'Downloads',
                    bytes: data?.downloadsBytes ?? 0,
                    fraction: (data?.downloadsBytes ?? 0) / denominator,
                    enabled: !_clearing && (data?.downloadsBytes ?? 0) > 0,
                    onDelete: () => _confirmAndClear(
                      title: 'Delete all downloads?',
                      message:
                          'All downloaded songs saved by Octave will be removed from this device.',
                      action: () =>
                          context.read<DownloadManager>().deleteAllDownloads(),
                      doneMessage: 'Downloads cleared',
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StorageCategoryCard(
                    icon: Icons.music_note_rounded,
                    title: 'Song cache',
                    bytes: data?.songCacheBytes ?? 0,
                    fraction: (data?.songCacheBytes ?? 0) / denominator,
                    enabled: !_clearing && (data?.songCacheBytes ?? 0) > 0,
                    onDelete: () => _confirmAndClear(
                      title: 'Clear song cache?',
                      message:
                          'Temporary buffered audio files will be deleted. Downloaded songs stay safe.',
                      action: StorageManager.clearSongCache,
                      doneMessage: 'Song cache cleared',
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StorageCategoryCard(
                    icon: Icons.image_outlined,
                    title: 'Image cache',
                    bytes: data?.imageCacheBytes ?? 0,
                    fraction: (data?.imageCacheBytes ?? 0) / denominator,
                    enabled: !_clearing && (data?.imageCacheBytes ?? 0) > 0,
                    onDelete: () => _confirmAndClear(
                      title: 'Clear image cache?',
                      message:
                          'Cached album covers and thumbnails will be cleared and reloaded when needed.',
                      action: StorageManager.clearImageCache,
                      doneMessage: 'Image cache cleared',
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StorageCategoryCard(
                    icon: Icons.cleaning_services_outlined,
                    title: 'App cache',
                    bytes: data?.appCacheBytes ?? 0,
                    fraction: (data?.appCacheBytes ?? 0) / denominator,
                    enabled: !_clearing && (data?.appCacheBytes ?? 0) > 0,
                    onDelete: () => _confirmAndClear(
                      title: 'Clear app cache?',
                      message:
                          'Temporary update APKs, shared card renders, and web cache files will be removed.',
                      action: StorageManager.clearAppCache,
                      doneMessage: 'App cache cleared',
                    ),
                  ),
                ],
              ),
              ),
            ),
    );
  }
}

class _StorageCategoryCard extends StatelessWidget {
  const _StorageCategoryCard({
    required this.icon,
    required this.title,
    required this.bytes,
    required this.fraction,
    required this.enabled,
    required this.onDelete,
  });

  final IconData icon;
  final String title;
  final int bytes;
  final double fraction;
  final bool enabled;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final clamped = bytes > 0 ? fraction.clamp(0.03, 1.0) : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Row(
          children: [
            Icon(icon, color: cs.onSurfaceVariant),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    StorageManager.formatBytes(bytes),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _RoundedStorageBar(
                    fraction: clamped,
                    height: 5,
                    borderRadius: 4,
                    activeColor: cs.primary,
                    trackColor: cs.primaryContainer.withValues(alpha: 0.45),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Delete $title',
              onPressed: enabled ? onDelete : null,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundedStorageBar extends StatelessWidget {
  const _RoundedStorageBar({
    required this.fraction,
    required this.height,
    required this.borderRadius,
    required this.activeColor,
    required this.trackColor,
  });

  final double fraction;
  final double height;
  final double borderRadius;
  final Color activeColor;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: trackColor)),
            if (fraction > 0)
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction.clamp(0.0, 1.0),
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: activeColor,
                    borderRadius: BorderRadius.circular(borderRadius),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
