import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/engine/engine_view.dart';
import 'core/settings/settings_controller.dart';
import 'core/theme/artwork_color_controller.dart';
import 'theme/app_theme.dart';
import 'ui/shell.dart';

class OctaveApp extends StatelessWidget {
  const OctaveApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final artworkSeed = context.select<ArtworkColorController, Color?>(
      (c) => c.activeSeedColor,
    );

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final useArtworkSeed =
            settings.artworkDynamicColor && artworkSeed != null;
        return MaterialApp(
          title: 'Octave',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 450),
          themeAnimationCurve: Curves.easeOutCubic,
          theme: AppTheme.build(
            brightness: Brightness.light,
            dynamicSeedColor: useArtworkSeed ? artworkSeed : lightDynamic?.primary,
            useDynamicColor: useArtworkSeed || settings.dynamicColor,
            customSeedColor: Color(settings.themeColorValue),
            pureBlack: settings.pureBlack,
          ),
          darkTheme: AppTheme.build(
            brightness: Brightness.dark,
            dynamicSeedColor: useArtworkSeed ? artworkSeed : darkDynamic?.primary,
            useDynamicColor: useArtworkSeed || settings.dynamicColor,
            customSeedColor: Color(settings.themeColorValue),
            pureBlack: settings.pureBlack,
          ),
          builder: (ctx, child) {
            return Stack(
              children: [
                const Positioned(
                  left: 0,
                  top: 0,
                  width: 160,
                  height: 90,
                  child: IgnorePointer(child: EngineView()),
                ),
                if (child != null) Positioned.fill(child: child),
              ],
            );
          },
          home: const AppShell(),
        );
      },
    );
  }
}
