// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The date fields of Differential and Dates name the Moment their results are
/// for, across a tab switch (swe-dashboard/159).
///
/// The shell mounts only the active tab, so widget state dies on a switch while
/// the override JD does not.
@Tags(['integration'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/active_tab.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/layout/app_shell.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/tabs/dates/dates_provider.dart';
import 'package:swe_dashboard/tabs/dates/dates_tab.dart';
import 'package:swe_dashboard/tabs/differential/differential_provider.dart';
import 'package:swe_dashboard/tabs/differential/differential_tab.dart';

import 'support/widget_fixtures.dart';

double _diffValue(ProviderContainer c) =>
    (c.read(diffResultProvider) as CalcOk<DiffResult>).value.lonA;

/// The civil date the Dates result was computed for, as YYYYMMDD.
double _datesValue(ProviderContainer c) {
  final r = (c.read(datesResultProvider) as CalcOk<DatesResult>).value;
  return r.revjulYear * 10000.0 + r.revjulMonth * 100 + r.revjulDay;
}

void main() {
  final cases =
      <
        (
          AppTab,
          Type,
          StateProvider<double?>,
          double Function(ProviderContainer),
          Finder,
        )
      >[
        (
          AppTab.differential,
          DifferentialTab,
          diffOverrideJdProvider,
          _diffValue,
          find.byTooltip('Reset to context'),
        ),
        (
          AppTab.dates,
          DatesTab,
          datesOverrideJdProvider,
          _datesValue,
          find.text('Reset to Context'),
        ),
      ];

  for (final (tab, type, override, value, reset) in cases) {
    group(tab.name, () {
      Finder field(int i) => find
          .descendant(of: find.byType(type), matching: find.byType(TextField))
          .at(i);
      String text(WidgetTester tester, int i) =>
          tester.widget<TextField>(field(i)).controller!.text;
      List<String> texts(WidgetTester tester) => [
        for (var i = 0; i < 3; i++) text(tester, i),
      ];

      Future<ProviderContainer> pump(WidgetTester tester) async {
        await pumpAppWidget(
          tester,
          const AppShell(),
          size: kDesktop,
          isLight: true,
          overrides: tabOverrides,
        );
        final c = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        );
        c.read(contextBarProvider.notifier).setJd(2451545.0);
        c.read(activeTabProvider.notifier).state = tab;
        await tester.pumpAndSettle();
        return c;
      }

      Future<void> leaveAndReturn(
        WidgetTester tester,
        ProviderContainer c,
      ) async {
        c.read(activeTabProvider.notifier).state = AppTab.math;
        await tester.pumpAndSettle();
        expect(find.byType(type), findsNothing);
        c.read(activeTabProvider.notifier).state = tab;
        await tester.pumpAndSettle();
      }

      testWidgets('a custom date survives leaving and returning', (
        tester,
      ) async {
        final c = await pump(tester);
        final contextTexts = texts(tester);
        final contextValue = value(c);
        expect(reset, findsNothing);

        await tester.enterText(field(0), '1950-06-15');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        final customTexts = texts(tester);
        final customValue = value(c);
        expect(customTexts.first, '1950-06-15');
        expect(customValue, isNot(contextValue));

        await leaveAndReturn(tester, c);
        expect(texts(tester), customTexts);
        expect(value(c), customValue);
        expect(reset, findsOneWidget);

        await tester.ensureVisible(reset);
        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(texts(tester), contextTexts);
        expect(value(c), contextValue);
        expect(reset, findsNothing);

        await leaveAndReturn(tester, c);
        expect(texts(tester), contextTexts);
        expect(reset, findsNothing);
      });

      testWidgets('Now moves the results with the fields', (tester) async {
        final c = await pump(tester);
        final contextValue = value(c);
        final now = find.descendant(
          of: find.byType(type),
          matching: find.byIcon(Icons.update),
        );
        await tester.ensureVisible(now);
        await tester.tap(now);
        await tester.pumpAndSettle();
        expect(c.read(override), double.parse(text(tester, 2)));
        expect(value(c), isNot(contextValue));
        expect(reset, findsOneWidget);
      });

      testWidgets('a custom date is not restored after a restart', (
        tester,
      ) async {
        final c = await pump(tester);
        await tester.enterText(field(0), '1950-06-15');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(c.read(override), isNotNull);

        final restarted = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
            epheBootstrapOverride,
          ],
        );
        addTearDown(restarted.dispose);
        expect(restarted.read(override), isNull);
      });
    });
  }
}
