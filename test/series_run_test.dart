// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The run/preview cycle (ADR-0004) through the real app shell, the real
/// Planets tab and the real engine: what a unit test of the gate cannot show is
/// that nothing in the running app re-evaluates a finished series behind the
/// user's back, which would drop it to its preview.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/active_tab.dart';
import 'package:swe_dashboard/core/body_selection.dart';
import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/layout/app_shell.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/widgets/export_button.dart';
import 'package:swe_dashboard/widgets/series_view.dart';

import 'support/widget_fixtures.dart';

void main() {
  final tabId = AppTab.planets.name;

  testWidgets('preview, run, and back to the preview on a change', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
      ],
    );
    addTearDown(c.dispose);

    // A series left on by a past run, on a tab that is not the first shown.
    c.read(activeTabProvider.notifier).state = AppTab.dates;
    c
        .read(bodySelectionProvider(BodySelection.planetsBodies).notifier)
        .setSingle(seSun);
    c.read(seriesSettingsProvider(tabId).notifier)
      ..setEnabled(true)
      ..setRowCount(4);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pumpAndSettle();

    final preview = find.textContaining('Preview: 1 of 4 rows');
    int rows() => c.read(planetsSeriesProvider).length;
    // The tab's header has an export button of its own, for the cards.
    bool canExport() => tester
        .widget<ExportButton>(
          find.descendant(
            of: find.byType(SeriesView),
            matching: find.byType(ExportButton),
          ),
        )
        .hasResults;

    c.read(activeTabProvider.notifier).state = AppTab.planets;
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(rows(), 1);
    expect(canExport(), isFalse);

    // Quantities can be narrowed from the preview, before anything has run.
    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    expect(find.text('Sun Longitude'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Longitude'));
    await tester.pumpAndSettle();
    expect(find.text('Sun Longitude'), findsOneWidget);
    expect(find.text('Sun Latitude'), findsNothing);

    await tester.tap(find.text('Calculate'));
    await tester.pump();
    expect(find.text('Calculating…'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    expect(rows(), 4);
    expect(canExport(), isTrue);

    // Leaving the tab and coming back changes no input.
    c.read(activeTabProvider.notifier).state = AppTab.dates;
    await tester.pumpAndSettle();
    c.read(activeTabProvider.notifier).state = AppTab.planets;
    await tester.pumpAndSettle();
    expect(rows(), 4);

    c
        .read(bodySelectionProvider(BodySelection.planetsBodies).notifier)
        .setSingle(seMoon);
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(find.text('Moon Longitude'), findsOneWidget);
    expect(rows(), 1);
  });
}
