import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/engine/engine_view.dart';
import 'core/settings/settings_controller.dart';
import 'core/theme/artwork_color_controller.dart';
import 'core/theme/weather_theme_controller.dart';
import 'theme/app_theme.dart';
import 'ui/shell.dart';
import 'ui/widgets/weather_ambience_overlay.dart';

class OctaveApp extends StatelessWidget {
  const OctaveApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final artworkSeed = context.select<ArtworkColorController, Color?>(
      (c) => c.activeSeedColor,
    );
    final weatherSeed = context.select<WeatherThemeController, Color?>(
      (w) => w.activeSeedColor,
    );
    final weatherAmbience = settings.weatherTheme
        ? context.select<WeatherThemeController, WeatherAmbience>(
            (w) => w.info?.ambience ?? WeatherAmbience.none,
          )
        : WeatherAmbience.none;

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final useWeatherSeed = settings.weatherTheme && weatherSeed != null;
        final useArtworkSeed =
            !useWeatherSeed && settings.artworkDynamicColor && artworkSeed != null;
        return MaterialApp(
          title: 'Octave',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _SmoothScrollBehavior(),
          themeMode: settings.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 450),
          themeAnimationCurve: Curves.easeOutCubic,
          theme: AppTheme.build(
            brightness: Brightness.light,
            dynamicSeedColor: useWeatherSeed
                ? weatherSeed
                : (useArtworkSeed ? artworkSeed : lightDynamic?.primary),
            useDynamicColor:
                useWeatherSeed || useArtworkSeed || settings.dynamicColor,
            customSeedColor: Color(settings.themeColorValue),
            pureBlack: settings.pureBlack,
          ),
          darkTheme: AppTheme.build(
            brightness: Brightness.dark,
            dynamicSeedColor: useWeatherSeed
                ? weatherSeed
                : (useArtworkSeed ? artworkSeed : darkDynamic?.primary),
            useDynamicColor:
                useWeatherSeed || useArtworkSeed || settings.dynamicColor,
            customSeedColor: Color(settings.themeColorValue),
            pureBlack: settings.pureBlack,
          ),
          builder: (ctx, child) {
            return Stack(
              children: [
                const Positioned(
                  left: 0,
                  top: 0,
                  width: 1,
                  height: 1,
                  child: Opacity(
                    opacity: 0.01,
                    child: IgnorePointer(child: EngineView()),
                  ),
                ),
                if (child != null) Positioned.fill(child: child),
                Positioned.fill(
                  child: WeatherAmbienceOverlay(ambience: weatherAmbience),
                ),
              ],
            );
          },
          home: const AppShell(),
        );
      },
    );
  }
}

class _SmoothScrollBehavior extends MaterialScrollBehavior {
  const _SmoothScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      StretchingOverscrollIndicator(
        axisDirection: details.direction,
        child: child,
      );
}
