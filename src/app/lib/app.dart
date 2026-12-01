import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n/strings.dart';
import 'screens/downloaded_screen.dart';
import 'screens/home_screen.dart';
import 'screens/queue_screen.dart';
import 'screens/settings_screen.dart';
import 'state/app_controller.dart';
import 'theme/faltcalt_theme.dart';

/// Root Material You (Android 17 / Material 3 Expressive) application widget.
class FaltCaltApp extends StatefulWidget {
  const FaltCaltApp({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<FaltCaltApp> createState() => _FaltCaltAppState();
}

class _FaltCaltAppState extends State<FaltCaltApp> {
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    // Ask for the notification permission once the UI is visible (Android 13+).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.ensureNotificationPermission();
    });
  }

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  ThemeMode _resolveThemeMode(String mode) {
    return switch (mode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final settings = widget.controller.settings;
        return DynamicColorBuilder(
          builder: (lightDynamic, darkDynamic) {
            final useDynamic = settings.useDynamicColor;
            final seed = Color(settings.seedColor);
            final lightTheme = FaltCaltTheme.light(
              dynamicScheme: useDynamic ? lightDynamic : null,
              seed: seed,
            );
            final darkTheme = FaltCaltTheme.dark(
              dynamicScheme: useDynamic ? darkDynamic : null,
              seed: seed,
            );

            return MaterialApp(
              title: 'Ice Downloader',
              debugShowCheckedModeBanner: false,
              themeMode: _resolveThemeMode(settings.themeMode),
              theme: lightTheme,
              darkTheme: darkTheme,
              builder: (context, child) => L10nScope(
                strings: S.forCode(settings.language),
                child: child ?? const SizedBox.shrink(),
              ),
              home: _RootShell(
                controller: widget.controller,
                selectedTab: _selectedTab,
                onTabSelected: (index) => setState(() => _selectedTab = index),
                onNavigateToQueue: () => setState(() => _selectedTab = 1),
              ),
            );
          },
        );
      },
    );
  }
}

class _RootShell extends StatelessWidget {
  const _RootShell({
    required this.controller,
    required this.selectedTab,
    required this.onTabSelected,
    required this.onNavigateToQueue,
  });

  final AppController controller;
  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onNavigateToQueue;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final activeCount = controller.activeTasksCount;
    final s = S.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness:
            brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        systemNavigationBarIconBrightness:
            brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        body: IndexedStack(
          index: selectedTab,
          children: <Widget>[
            HomeScreen(
              controller: controller,
              onDownloadStarted: onNavigateToQueue,
            ),
            QueueScreen(controller: controller),
            DownloadedScreen(controller: controller),
            SettingsScreen(controller: controller),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedTab,
          onDestinationSelected: onTabSelected,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: <Widget>[
            NavigationDestination(
              icon: const Icon(Icons.link_rounded),
              selectedIcon: const Icon(Icons.download_for_offline_rounded),
              label: s.tabDownload,
            ),
            NavigationDestination(
              icon: Badge.count(
                count: activeCount,
                isLabelVisible: activeCount > 0,
                child: const Icon(Icons.layers_outlined),
              ),
              selectedIcon: Badge.count(
                count: activeCount,
                isLabelVisible: activeCount > 0,
                child: const Icon(Icons.layers_rounded),
              ),
              label: s.tabQueue,
            ),
            NavigationDestination(
              icon: const Icon(Icons.folder_outlined),
              selectedIcon: const Icon(Icons.folder_rounded),
              label: s.tabDownloaded,
            ),
            NavigationDestination(
              icon: const Icon(Icons.tune_outlined),
              selectedIcon: const Icon(Icons.tune_rounded),
              label: s.tabSettings,
            ),
          ],
        ),
      ),
    );
  }
}
