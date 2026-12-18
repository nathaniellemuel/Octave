import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/player/equalizer_controller.dart';

class EqualizerPage extends StatelessWidget {
  const EqualizerPage({super.key});

  String _formatDb(int millibels) {
    final db = millibels / 100.0;
    final sign = db > 0 ? '+' : '';
    return '$sign${db.toStringAsFixed(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final eq = context.watch<EqualizerController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Equalizer'),
        actions: [
          TextButton(
            onPressed: eq.reset,
            child: const Text('Reset'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Card(
            child: SwitchListTile(
              secondary: Icon(
                Icons.equalizer_rounded,
                color: eq.enabled ? cs.primary : cs.onSurfaceVariant,
              ),
              title: const Text('Enable equalizer'),
              subtitle: Text(
                eq.supported
                    ? (eq.enabled ? 'Active • ${eq.preset}' : 'Off')
                    : 'Use System audio effects on this device',
              ),
              value: eq.enabled,
              onChanged: eq.supported ? eq.setEnabled : null,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: EqualizerController.presets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final name = EqualizerController.presets.keys.elementAt(i);
                final selected = eq.enabled && eq.preset == name;
                return ChoiceChip(
                  label: Text(name),
                  selected: selected,
                  onSelected: eq.supported
                      ? (_) => eq.applyPreset(name)
                      : null,
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
              child: Opacity(
                opacity: eq.enabled && eq.supported ? 1.0 : 0.45,
                child: SizedBox(
                  height: 248,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final band in eq.bands)
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                '${_formatDb(band.levelMb)} dB',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: Slider(
                                    value: band.levelMb.toDouble(),
                                    min: band.minLevelMb.toDouble(),
                                    max: band.maxLevelMb.toDouble(),
                                    onChanged: eq.enabled && eq.supported
                                        ? (v) => eq.setBandLevel(
                                              band.index,
                                              v.round(),
                                            )
                                        : null,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                band.freqLabel,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Opacity(
                opacity: eq.enabled && eq.supported ? 1.0 : 0.45,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Bass boost',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${(eq.bassBoost / 10).round()}%',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: eq.bassBoost.toDouble(),
                      min: 0,
                      max: 1000,
                      onChanged: eq.enabled && eq.supported
                          ? (v) => eq.setBassBoost(v.round())
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('System audio effects'),
              subtitle: const Text(
                'Open device Dolby / Mi Sound Enhancer if available',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final opened = await eq.openSystemEqualizer();
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('No system equalizer app found on this device'),
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
