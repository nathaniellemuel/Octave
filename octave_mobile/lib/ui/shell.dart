import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'home/home_page.dart';
import 'library/library_page.dart';
import 'player/mini_player.dart';
import 'search/search_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tabIndex = 0;
  final ValueNotifier<int> _libraryTabNotifier = ValueNotifier<int>(0);

  final List<GlobalKey<NavigatorState>> _navKeys = [
    GlobalKey<NavigatorState>(),
    GlobalKey<NavigatorState>(),
    GlobalKey<NavigatorState>(),
  ];

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      unawaited(_ensureNotificationPermission());
    }
  }

  Future<void> _ensureNotificationPermission() async {
    try {
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _libraryTabNotifier.dispose();
    super.dispose();
  }

  void _openDownloadsTab() {
    setState(() => _tabIndex = 2);
    _libraryTabNotifier.value = 1;
  }

  void _onDestinationSelected(int index) {
    if (index == _tabIndex) {
      _navKeys[index].currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _tabIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final currentNav = _navKeys[_tabIndex].currentState;
        if (currentNav != null && currentNav.canPop()) {
          currentNav.pop();
        } else if (_tabIndex != 0) {
          setState(() => _tabIndex = 0);
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tabIndex,
          children: [
            _TabNavigator(
              navigatorKey: _navKeys[0],
              child: HomePage(
                onViewDownloads: _openDownloadsTab,
              ),
            ),
            _TabNavigator(
              navigatorKey: _navKeys[1],
              child: SearchPage(onViewDownloads: _openDownloadsTab),
            ),
            _TabNavigator(
              navigatorKey: _navKeys[2],
              child: LibraryPage(tabNotifier: _libraryTabNotifier),
            ),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiniPlayer(onViewDownloads: _openDownloadsTab),
            NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: _onDestinationSelected,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_outlined),
                  selectedIcon: Icon(Icons.search_rounded),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music_rounded),
                  label: 'Library',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TabNavigator extends StatelessWidget {
  const _TabNavigator({
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => child,
      ),
    );
  }
}
