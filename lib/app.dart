// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'theme/app_themes.dart';
import 'theme/theme_provider.dart';
import 'layout/app_shell.dart';
import 'widgets/download_host.dart';

class SweDashboardApp extends ConsumerWidget {
  const SweDashboardApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final zoom = ref.watch(scaleFactorProvider);

    return MaterialApp(
      title: 'Swiss Ephemeris Dashboard',
      debugShowCheckedModeBanner: false,
      theme: AppThemes.light,
      darkTheme: AppThemes.dark,
      themeMode: themeMode,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final system = linearTextScale(mq.textScaler);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(system * effectiveZoom(zoom, system)),
          ),
          child: child!,
        );
      },
      home: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
              zoomIn(ref),
          const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
              zoomOut(ref),
          const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
              zoomReset(ref),
        },
        child: const Focus(
          autofocus: true,
          child: DownloadHost(child: AppShell()),
        ),
      ),
    );
  }
}
