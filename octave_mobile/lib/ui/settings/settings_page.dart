import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/download/storage_helper.dart';
import '../../core/player/equalizer_controller.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/stats/listening_stats_controller.dart';
import '../../core/update/update_controller.dart';
import '../stats/stats_page.dart';
import '../widgets/octave_logo.dart';
import 'backup_import_page.dart';
import 'equalizer_page.dart';
import 'storage_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _handleUpdateTap(
    BuildContext context,
    UpdateController updater,
  ) async {
    final release = updater.availableUpdate ?? await updater.checkForUpdates();
    if (!context.mounted) return;
    if (release == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updater.error ?? 'Octave v${updater.currentVersion} is up to date',
          ),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useRootNavigator: true,
      builder: (ctx) {
        return Consumer<UpdateController>(
          builder: (ctx, ctrl, _) {
            final theme = Theme.of(ctx);
            final info = ctrl.availableUpdate ?? release;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const OctaveLogo(size: 34),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Update to v${info.version}',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (info.formattedSize.isNotEmpty)
                                Text(
                                  'APK size: ${info.formattedSize}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (info.notes.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 180),
                        child: SingleChildScrollView(
                          child: Text(
                            info.notes,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (ctrl.downloading) ...[
                      const SizedBox(height: 16),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ctrl.downloadProgress > 0
                              ? ctrl.downloadProgress
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Downloading ${(ctrl.downloadProgress * 100).round()}%…',
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                    if (ctrl.error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        ctrl.error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: ctrl.downloading
                            ? null
                            : () async {
                                final status = await ctrl.downloadAndInstall();
                                if (!ctx.mounted) return;
                                if (status == 'permission_required') {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Allow installing unknown apps, then tap Download & Install again.',
                                      ),
                                    ),
                                  );
                                } else if (status == 'launched') {
                                  Navigator.of(ctx).pop();
                                }
                              },
                        icon: const Icon(Icons.download_rounded),
                        label: Text(
                          ctrl.downloading
                              ? 'Downloading…'
                              : 'Download & Install',
                        ),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();
    final stats = context.watch<ListeningStatsController>();
    final updater = context.watch<UpdateController>();
    final eq = context.watch<EqualizerController>();
    final totalPlays = stats.totalPlays(StatsRange.allTime);
    final totalTime = ListeningStatsController.formatDuration(
      stats.totalSeconds(StatsRange.allTime),
    );

    final themeSummary = switch (settings.themeMode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => settings.pureBlack ? 'Pure black' : 'Dark',
      ThemeMode.system => 'System',
    };
    final appearanceSubtitle = settings.artworkDynamicColor
        ? '$themeSummary • Match song artwork'
        : settings.dynamicColor
            ? '$themeSummary • Material You'
            : '$themeSummary • Custom color';

    final listeningSubtitle = eq.enabled
        ? 'Equalizer (${eq.preset}) • Statistics • Background'
        : totalPlays > 0
            ? '$totalPlays plays • $totalTime • Equalizer'
            : 'Equalizer, statistics, background playback';

    final downloadsSubtitle =
        '${settings.audioQuality == AudioQuality.high ? 'High quality' : 'Data saver'} • ${settings.downloadDir != null ? 'Custom folder' : 'Music/Octave'}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionHeader(title: 'Preferences', theme: theme),
          Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Appearance'),
                  subtitle: Text(
                    appearanceSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AppearanceSettingsPage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: const Icon(Icons.headphones_rounded),
                  title: const Text('Listening'),
                  subtitle: Text(
                    listeningSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ListeningSettingsPage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('Downloads'),
                  subtitle: Text(
                    downloadsSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const DownloadsSettingsPage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: const Icon(Icons.storage_rounded),
                  title: const Text('Storage'),
                  subtitle: const Text(
                    'Manage downloads and cache',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StoragePage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: const Icon(Icons.import_export_rounded),
                  title: const Text('Backup & import'),
                  subtitle: const Text(
                    'Import Spotify, Apple Music, or YouTube playlists',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BackupImportPage(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'About', theme: theme),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const OctaveLogo(size: 36),
                  title: const Text('Octave'),
                  subtitle: Text(
                    'Version ${updater.currentVersion} • Powered by YouTube Music',
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: Badge(
                    isLabelVisible: updater.hasUpdate,
                    child: const Icon(Icons.system_update_rounded),
                  ),
                  title: const Text('App update'),
                  subtitle: Text(
                    updater.checking
                        ? 'Checking for updates…'
                        : updater.hasUpdate
                            ? 'Update available: v${updater.availableUpdate!.version}'
                            : 'Up to date • Tap to check',
                  ),
                  trailing: updater.checking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: () => _handleUpdateTap(context, updater),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                const ListTile(
                  leading: Icon(Icons.code_rounded),
                  title: Text('Developed by Nathaniel Lemuel Chandra'),
                  subtitle: Text('© 2026'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionHeader(title: 'Theme mode', theme: theme),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('System'),
                          icon: Icon(Icons.brightness_auto_rounded),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('Light'),
                          icon: Icon(Icons.light_mode_rounded),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('Dark'),
                          icon: Icon(Icons.dark_mode_rounded),
                        ),
                      ],
                      selected: {settings.themeMode},
                      onSelectionChanged: (set) =>
                          settings.setThemeMode(set.first),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pure black'),
                    subtitle: const Text('Use true AMOLED black in dark mode'),
                    value: settings.pureBlack,
                    onChanged: (value) {
                      final isCurrentlyLight =
                          Theme.of(context).brightness == Brightness.light;
                      settings.setPureBlack(
                        value,
                        forceDarkMode: isCurrentlyLight,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Colors', theme: theme),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Match song artwork color'),
                    subtitle: const Text(
                      'Adapt app theme color to the currently playing song',
                    ),
                    value: settings.artworkDynamicColor,
                    onChanged: settings.setArtworkDynamicColor,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dynamic color (Material You)'),
                    subtitle: const Text('Match wallpaper palette when supported'),
                    value: settings.dynamicColor,
                    onChanged: settings.setDynamicColor,
                  ),
                  const SizedBox(height: 8),
                  Text('Accent palette', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: SettingsController.themeColors.length,
                      separatorBuilder: (c, i) => const SizedBox(width: 10),
                      itemBuilder: (c, i) {
                        final preset = SettingsController.themeColors[i];
                        final selected = !settings.dynamicColor &&
                            settings.themeColorValue == preset.color;
                        return Tooltip(
                          message: preset.name,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => settings.setThemeColor(preset.color),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Color(preset.color),
                                shape: BoxShape.circle,
                                border: selected
                                    ? Border.all(
                                        color: theme.colorScheme.onSurface,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child: selected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    )
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ListeningSettingsPage extends StatelessWidget {
  const ListeningSettingsPage({super.key});

  static const _powerChannel = MethodChannel('octave/power');

  Future<void> _openBatterySettings(BuildContext context) async {
    try {
      await _powerChannel.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open battery settings: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = context.watch<ListeningStatsController>();
    final eq = context.watch<EqualizerController>();
    final totalPlays = stats.totalPlays(StatsRange.allTime);
    final totalTime = ListeningStatsController.formatDuration(
      stats.totalSeconds(StatsRange.allTime),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Listening')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionHeader(title: 'Audio', theme: theme),
          Card(
            child: ListTile(
              leading: const Icon(Icons.equalizer_rounded),
              title: const Text('Equalizer'),
              subtitle: Text(
                eq.enabled ? 'On • ${eq.preset}' : 'Off • 5-band EQ & Bass boost',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EqualizerPage(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Activity', theme: theme),
          Card(
            child: ListTile(
              leading: const Icon(Icons.bar_chart_rounded),
              title: const Text('Statistics'),
              subtitle: Text(
                totalPlays > 0
                    ? '$totalPlays plays • $totalTime listened'
                    : 'View top songs, artists, and Wrapped',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StatsPage(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Playback reliability', theme: theme),
          Card(
            child: ListTile(
              leading: const Icon(Icons.battery_saver_rounded),
              title: const Text('Background playback'),
              subtitle: const Text(
                'Allow unrestricted battery use so music keeps playing',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openBatterySettings(context),
            ),
          ),
        ],
      ),
    );
  }
}

class DownloadsSettingsPage extends StatelessWidget {
  const DownloadsSettingsPage({super.key});

  Future<void> _pickDownloadFolder(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final picked = await StorageHelper.pickDir();
    if (picked == null || picked.isEmpty) return;
    if (!context.mounted) return;
    try {
      await StorageHelper.ensureWritable(picked, context: context);
      await settings.setDownloadDir(picked);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download folder set to $picked')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Downloads')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionHeader(title: 'Storage', theme: theme),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('Download folder'),
                  subtitle: Text(
                    settings.downloadDir ?? 'Default (Music/Octave)',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _pickDownloadFolder(context),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.help_outline_rounded),
                  title: const Text('Ask folder every time'),
                  subtitle: const Text('Confirm destination before downloading'),
                  value: settings.askEveryTime,
                  onChanged: settings.setAskEveryTime,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Quality', theme: theme),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Audio quality', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<AudioQuality>(
                      segments: const [
                        ButtonSegment(
                          value: AudioQuality.high,
                          label: Text('High'),
                          icon: Icon(Icons.high_quality_rounded),
                        ),
                        ButtonSegment(
                          value: AudioQuality.saver,
                          label: Text('Data saver'),
                          icon: Icon(Icons.data_saver_on_rounded),
                        ),
                      ],
                      selected: {settings.audioQuality},
                      onSelectionChanged: (set) =>
                          settings.setAudioQuality(set.first),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.theme});

  final String title;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
