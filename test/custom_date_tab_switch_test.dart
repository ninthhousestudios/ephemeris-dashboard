// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The date fields of Differential and Dates name the Moment their results are
/// for, across a tab switch (swe-dashboard/159) and after a JD entry
/// (swe-dashboard/160) or a Calendar switch (swe-dashboard/161).
///
/// The shell mounts only the active tab, so widget state dies on a switch while
/// the override JD does not.
@Tags(['integration'])
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/active_tab.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calendar.dart';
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

      testWidgets('a JD entry moves the Date and Time fields', (tester) async {
        final c = await pump(tester);
        await tester.enterText(field(2), '2433448.25');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(c.read(override), 2433448.25);
        expect(text(tester, 0), '1950-06-15');
        expect(text(tester, 1), '18:00:00');

        // And back: a date entry still moves the JD, keeping the new time.
        await tester.enterText(field(0), '1950-06-16');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(double.parse(text(tester, 2)), 2433449.25);
        expect(c.read(override), 2433449.25);
      });

      testWidgets('typing a JD leaves its text and cursor alone', (
        tester,
      ) async {
        await pump(tester);
        await tester.showKeyboard(field(2));
        const typed = TextEditingValue(
          text: '2433448.25',
          selection: TextSelection.collapsed(offset: 4),
        );
        tester.testTextInput.updateEditingValue(typed);
        await tester.pumpAndSettle();
        final value = tester.widget<TextField>(field(2)).controller!.value;
        expect(value.text, typed.text);
        expect(value.selection, typed.selection);
      });

      testWidgets('a JD with no civil date blanks Date and Time', (
        tester,
      ) async {
        final c = await pump(tester);
        await tester.enterText(field(2), '999999999999');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(text(tester, 0), isEmpty);
        expect(text(tester, 1), isEmpty);

        await leaveAndReturn(tester, c);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a JD too long for a double is not committed', (
        tester,
      ) async {
        final c = await pump(tester);
        // The field admits digits only, but enough of them parse to Infinity.
        await tester.enterText(field(2), '9' * 400);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(c.read(override), isNull);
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

  for (final (tab, type, override, _, _) in cases) {
    group('${tab.name}, switching the Context Calendar', () {
      final fields = find.descendant(
        of: find.byType(type),
        matching: find.byType(TextField),
      );
      String text(WidgetTester tester, int i) =>
          tester.widget<TextField>(fields.at(i)).controller!.text;

      Future<void> submit(WidgetTester tester, int i, String value) async {
        await tester.enterText(fields.at(i), value);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }

      Future<void> switchTo(
        WidgetTester tester,
        ProviderContainer c,
        Calendar calendar,
      ) async {
        c.read(contextBarProvider.notifier).setCalendar(calendar);
        await tester.pumpAndSettle();
      }

      /// The tab on the Gregorian calendar, overridden to 1950-06-15 18:00 UT.
      Future<ProviderContainer> pumpOverridden(WidgetTester tester) async {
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
        c.read(contextBarProvider.notifier).setCalendar(Calendar.gregorian);
        c.read(activeTabProvider.notifier).state = tab;
        await tester.pumpAndSettle();
        await submit(tester, 2, '2433448.25');
        expect(text(tester, 0), '1950-06-15');
        return c;
      }

      testWidgets('shows a JD entry on the calendar', (tester) async {
        final c = await pumpOverridden(tester);
        await switchTo(tester, c, Calendar.julian);
        await submit(tester, 2, '2433449.25');
        // 13 days behind the Gregorian 1950-06-16.
        expect(text(tester, 0), '1950-06-03');
      });

      testWidgets('re-renders the Date and keeps the Moment', (tester) async {
        final c = await pumpOverridden(tester);
        await switchTo(tester, c, Calendar.julian);
        expect(text(tester, 0), '1950-06-02');
        expect(text(tester, 1), '18:00:00');
        expect(double.parse(text(tester, 2)), 2433448.25);
        expect(c.read(override), 2433448.25);

        // Resubmitting the untouched Date is a no-op.
        await tester.showKeyboard(fields.at(0));
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(c.read(override), 2433448.25);
      });

      testWidgets('re-renders a Date that was typed and submitted', (
        tester,
      ) async {
        final c = await pumpOverridden(tester);
        await submit(tester, 0, '1950-06-16');
        await switchTo(tester, c, Calendar.julian);
        expect(text(tester, 0), '1950-06-03');
        expect(c.read(override), 2433449.25);
      });

      testWidgets('reads a typed Date on the calendar', (tester) async {
        final c = await pumpOverridden(tester);
        await switchTo(tester, c, Calendar.julian);
        await submit(tester, 0, '1950-06-03');
        expect(c.read(override), 2433449.25);

        // A Julian leap day that the Gregorian calendar does not have.
        await submit(tester, 0, '1900-02-29');
        expect(text(tester, 0), '1900-02-29');
        expect(c.read(override), 2415092.25);
      });

      testWidgets('reads a picked Date on the calendar', (tester) async {
        final c = await pumpOverridden(tester);
        await switchTo(tester, c, Calendar.julian);
        final pick = find.descendant(
          of: find.byType(type),
          matching: find.byTooltip('Pick date'),
        );
        await tester.ensureVisible(pick);
        await tester.tap(pick);
        await tester.pumpAndSettle();
        await tester.tap(find.text('3'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(text(tester, 0), '1950-06-03');
        expect(c.read(override), 2433449.25);
      });

      if (tab == AppTab.differential) {
        testWidgets('a Date commits while it is typed', (tester) async {
          final c = await pumpOverridden(tester);
          await tester.enterText(fields.at(0), '1950-06-16');
          await tester.pumpAndSettle();
          expect(c.read(override), 2433449.25);

          // Half a date is no Moment: the last one stays.
          await tester.enterText(fields.at(0), '1950-');
          await tester.pumpAndSettle();
          expect(c.read(override), 2433449.25);
        });
        return;
      }

      testWidgets('leaves an uncommitted Date as typed', (tester) async {
        final c = await pumpOverridden(tester);
        await tester.enterText(fields.at(0), '1950-06-03');
        await switchTo(tester, c, Calendar.julian);
        expect(text(tester, 0), '1950-06-03');
        expect(c.read(override), 2433448.25);

        // Read on the calendar now showing.
        await submit(tester, 0, '1950-06-03');
        expect(c.read(override), 2433449.25);
      });

      testWidgets('keeps an uncommitted Time and re-renders the Date', (
        tester,
      ) async {
        final c = await pumpOverridden(tester);
        await tester.enterText(fields.at(1), '12:00:00');
        await switchTo(tester, c, Calendar.julian);
        expect(text(tester, 0), '1950-06-02');
        expect(text(tester, 1), '12:00:00');

        await submit(tester, 1, '12:00:00');
        expect(c.read(override), 2433448.0);
      });
    });
  }
}
