// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/calculation/series_settings_provider.dart';
import '../core/resettable.dart';
import 'tab_descriptor.dart';

/// Returns [tab]'s settings to their defaults (swe-dashboard/158). The Context,
/// the flags and the house system belong to the app, not to a tab, and stay.
///
/// Returns the undo.
void Function() resetTab(ProviderContainer container, TabDescriptor tab) {
  void refreshFields() =>
      container.read(tabResetProvider(tab.id).notifier).update((n) => n + 1);

  final undos = [
    for (final setting in tab.resettable) container.read(setting).reset(),
  ];
  refreshFields();
  return () {
    for (final undo in undos) {
      undo();
    }
    // A series coming back runs behind its "Calculating…" placeholder, as it
    // does when the series controls turn it on.
    if (container.read(seriesSettingsProvider(tab.id)).enabled) {
      container.read(seriesCalculatingProvider(tab.id).notifier).state = true;
    }
    refreshFields();
  };
}

/// Resets the tab on screen, and offers the undo instead of asking first.
class TabResetButton extends StatelessWidget {
  const TabResetButton({super.key, required this.tab});

  final TabDescriptor tab;

  void _reset(BuildContext context) {
    final undo = resetTab(ProviderScope.containerOf(context), tab);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          persist: false, // the default is to stay, when there is an action
          content: Text('${tab.label} reset to defaults'),
          action: SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.restart_alt),
    tooltip: 'Reset ${tab.label} to defaults',
    onPressed: () => _reset(context),
  );
}
