// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The UI renders at system font size x app zoom, capped (swe-dashboard/165).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/app.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/layout/app_shell.dart';
import 'package:swe_dashboard/theme/theme_provider.dart';

import 'support/widget_fixtures.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  required double system,
  double zoom = 1.0,
}) async {
  tester.view.physicalSize = kDesktop;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = system;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  SharedPreferences.setMockInitialValues({'zoom': zoom});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
        ...tabOverrides,
      ],
      child: const SweDashboardApp(),
    ),
  );
  await tester.pump();
}

double _scale(WidgetTester tester) =>
    MediaQuery.textScalerOf(tester.element(find.byType(AppShell))).scale(1.0);

void main() {
  for (final (system, zoom, expected) in [
    (1.0, 1.0, 1.0),
    (1.0, 1.5, 1.5),
    (1.3, 1.0, 1.3),
    (1.3, 1.2, 1.56),
    (1.5, 2.0, 2.0),
    (3.0, 1.0, 2.0),
  ]) {
    testWidgets('system $system x zoom $zoom renders at $expected', (
      tester,
    ) async {
      await _pumpApp(tester, system: system, zoom: zoom);
      expect(_scale(tester), closeTo(expected, 1e-9));
    });
  }

  test('small system text cannot push the scale below the minimum zoom', () {
    expect(0.8 * effectiveZoom(0.6, 0.8), closeTo(0.6, 1e-9));
  });

  testWidgets('a system font-size change applies while running', (
    tester,
  ) async {
    await _pumpApp(tester, system: 1.0);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    await tester.pump();
    expect(_scale(tester), closeTo(1.4, 1e-9));
  });

  testWidgets('at the cap, the first zoom-out press has an effect', (
    tester,
  ) async {
    await _pumpApp(tester, system: 1.6, zoom: 2.0);
    expect(find.text('125%'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    expect(_scale(tester), closeTo(2.0, 1e-9));

    await tester.tap(find.byIcon(Icons.remove).first);
    await tester.pump();
    expect(_scale(tester), closeTo(1.6 * 1.2, 1e-9));
    expect(find.text('120%'), findsOneWidget);
  });
}
