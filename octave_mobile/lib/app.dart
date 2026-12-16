import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/engine/engine_view.dart';
import 'core/settings/settings_controller.dart';
import 'theme/app_theme.dart';
import 'ui/shell.dart';

class OctaveApp extends StatelessWidget {
  const OctaveApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return MaterialApp(
          title: 'Octave',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: AppTheme.build(
            brightness: Brightness.light,
            dynamicSeedColor: lightDynamic?.primary,
            useDynamicColor: settings.dynamicColor,
            customSeedColor: Color(settings.themeColorValue),
            pureBlack: settings.pureBlack,
          ),
          darkTheme: AppTheme.build(
            brightness: Brightness.dark,
            dynamicSeedColor: darkDynamic?.primary,
            useDynamicColor: settings.dynamicColor,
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
