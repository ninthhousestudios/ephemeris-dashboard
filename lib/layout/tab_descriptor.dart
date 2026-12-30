// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/body_selection.dart';
import '../core/calculation/series_settings_provider.dart';
import '../core/resettable.dart';
import 'tab_definitions.dart';

class TabDescriptor {
  TabDescriptor({
    required this.tab,
    required this.content,
    this.flagBarTrailing,
    this.settings,
  });

  final AppTab tab;
  final Widget Function() content;
  final Widget Function()? flagBarTrailing;

  /// The tab's own persisted settings, for a tab reset. `test/tab_reset_test.dart`
  /// fails on one left out. Null for a tab that has nothing to reset.
  final List<ProviderListenable<Resettable>>? settings;

  /// Everything a reset of this tab covers. Body selections and series settings
  /// are found by the tab's id, so no tab lists them.
  List<ProviderListenable<Resettable>> get resettable => [
    if (settings case final settings?) ...[
      ...settings,
      for (final selection in BodySelection.values)
        if (selection.tab == id) bodySelectionProvider(selection).notifier,
      seriesSettingsProvider(id).notifier,
    ],
  ];

  String get id => tab.name;
  String get label => tab.label;
  IconData get icon => tab.icon;
  bool get hasFlags => tab.hasFlags;
  bool get isMore => tab.isMore;
}
