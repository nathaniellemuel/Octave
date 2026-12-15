import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/storage_helper.dart';
import '../../core/settings/settings_controller.dart';
import '../widgets/octave_logo.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionHeader(title: 'Appearance', theme: theme),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 10),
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
                    title: const Text('Dynamic color (Material You)'),
                    subtitle: const Text('Match wallpaper palette when supported'),
                    value: settings.dynamicColor,
                    onChanged: settings.setDynamicColor,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'Downloads', theme: theme),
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
                const Divider(height: 1, indent: 16, endIndent: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionHeader(title: 'About', theme: theme),
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: OctaveLogo(size: 36),
                  title: Text('Octave'),
                  subtitle: Text('Version 0.1.0 • Powered by YouTube Music'),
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
