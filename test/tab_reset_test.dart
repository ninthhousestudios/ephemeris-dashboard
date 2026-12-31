// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Resetting a tab, and the mark on a closed section that holds a changed
/// setting (swe-dashboard/158).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/active_tab.dart';
import 'package:swe_dashboard/core/body_selection.dart';
import 'package:swe_dashboard/core/calculation/series_layout.dart';
import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/persisted_state.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/layout/app_shell.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/layout/tab_registry.dart';
import 'package:swe_dashboard/layout/tab_reset.dart';
import 'package:swe_dashboard/tabs/crossings/crossings_provider.dart';
import 'package:swe_dashboard/tabs/crossings/crossings_tab.dart';
import 'package:swe_dashboard/tabs/differential/differential_tab.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_provider.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_tab.dart';
import 'package:swe_dashboard/tabs/jpl_horizons/horizons_tab_providers.dart';
import 'package:swe_dashboard/tabs/jpl_horizons/jpl_horizons_tab.dart';
import 'package:swe_dashboard/tabs/nodes_apsides/nodes_apsides_tab.dart';
import 'package:swe_dashboard/tabs/phenomena/phenomena_tab.dart';
import 'package:swe_dashboard/tabs/planetocentric/planetocentric_tab.dart';
import 'package:swe_dashboard/tabs/planets/planets_tab.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_tab.dart';
import 'package:swe_dashboard/widgets/series_bar.dart';

import 'support/persisted_cases.dart';
import 'support/widget_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  ProviderContainer launch() {
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  final resettable = [
    for (final d in tabRegistry)
      if (d.settings != null) d,
  ];

  /// Changes every persisted setting of every tab, and some that no tab owns.
  void changeEverything(ProviderContainer c) {
    for (final setting in persistedCases.values) {
      setting.set(c);
    }
    for (final s in BodySelection.values) {
      c.read(bodySelectionProvider(s).notifier).setSingle(sePluto);
    }
    for (final d in resettable) {
      c.read(seriesSettingsProvider(d.id).notifier)
        ..setEnabled(true)
        ..setRowCount(7);
    }
    c
        .read(horizonsTabProvider.notifier)
        .updateDraft((d) => d.copyWith(target: '499', csvFormat: false));
    c.read(disclosureProvider(Disclosure.planetsBodies).notifier).state = true;
    c.read(persistenceProvider).saveHouseSystem(0x4B);
  }

  /// `tab.name` leads every key a tab owns; Horizons shortens its own.
  bool owns(String id, String key) =>
      key != 'houses_hsys' &&
      (key.startsWith('${id}_') ||
          key.startsWith('bodies_$id.') ||
          key.startsWith('series_${id}_') ||
          (id == 'jplHorizons' && key.startsWith('horizons_')));

  Map<String, Object?> stored() => {
    for (final k in prefs.getKeys()) k: prefs.get(k),
  };

  test('nothing a tab persists is missing from its reset', () {
    final c = launch();
    changeEverything(c);
    for (final d in resettable) {
      resetTab(c, d);
    }
    // What belongs to the app rather than to a tab. A new tab setting that
    // shows up here must be listed in its TabDescriptor.settings.
    expect(prefs.getKeys(), {
      'output_clock',
      'houses_hsys',
      'open_planetsBodies',
    });
  });

  for (final d in resettable) {
    test('${d.id}: a reset erases its own settings and only those', () {
      final c = launch();
      changeEverything(c);
      final before = stored();
      final undo = resetTab(c, d);
      expect(stored(), {
        for (final e in before.entries)
          if (!owns(d.id, e.key)) e.key: e.value,
      });

      // The same as a launch that never had the settings.
      final live = [for (final s in d.resettable) c.read(s)];
      expect(live, isNotEmpty);
      final restarted = launch();
      for (final MapEntry(key: name, value: setting)
          in persistedCases.entries) {
        expect(
          comparable(setting.read(c)),
          comparable(setting.read(restarted)),
          reason: name,
        );
      }
      for (final s in BodySelection.values) {
        expect(
          c.read(bodySelectionProvider(s)),
          s.tab == d.id ? s.initial : [sePluto],
        );
      }
      expect(c.read(seriesSettingsProvider(d.id)).enabled, isFalse);

      undo();
      expect(stored(), before);
      expect(c.read(seriesSettingsProvider(d.id)).rowCount, 7);
    });
  }

  test('undoing the reset of an untouched tab stores nothing', () {
    final c = launch();
    for (final d in resettable) {
      resetTab(c, d)();
    }
    expect(prefs.getKeys(), isEmpty);
  });

  test('an undo also discards what was changed since the reset', () {
    final c = launch();
    final undos = [for (final d in resettable) resetTab(c, d)];
    // Only what a tab owns: an app-wide setting is not the undo's to restore.
    for (final s in BodySelection.values) {
      c.read(bodySelectionProvider(s).notifier).setSingle(sePluto);
    }
    c.read(heliacalPressureProvider.notifier).state = 900.5;
    for (final d in resettable) {
      c.read(seriesSettingsProvider(d.id).notifier).setRowCount(7);
    }
    c
        .read(horizonsTabProvider.notifier)
        .updateDraft((d) => d.copyWith(target: '499', csvFormat: false));
    expect(prefs.getKeys(), isNotEmpty);
    for (final undo in undos) {
      undo();
    }
    expect(prefs.getKeys(), isEmpty);
  });

  test('a series layout stored by an old version does not come back', () {
    prefs.setString('series_planets_export_layout', 'vertical');
    final c = launch();
    expect(
      c.read(seriesSettingsProvider('planets')).layout,
      isNot(SeriesLayout.horizontal),
    );
    resetTab(c, tabDescriptorMap[AppTab.planets]!);
    expect(
      launch().read(seriesSettingsProvider('planets')).layout,
      SeriesLayout.horizontal,
    );
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget widget, {
    bool shell = false,
  }) async {
    await pumpAppWidget(
      tester,
      widget,
      size: kDesktop,
      isLight: true,
      hostInScrollView: !shell,
      overrides: [
        ...tabOverrides,
        heliacalResultOverride,
        sharedPrefsProvider.overrideWithValue(prefs),
      ],
    );
    return ProviderScope.containerOf(tester.element(find.byWidget(widget)));
  }

  group('text fields follow a reset and its undo', () {
    testWidgets('Heliacal, with an edit still waiting', (tester) async {
      launch()
        ..read(heliacalPressureProvider.notifier).state = 900.5
        ..read(
          disclosureProvider(Disclosure.heliacalConditions).notifier,
        ).state = true;
      final c = await pump(tester, const HeliacalTab());
      await tester.enterText(find.widgetWithText(TextField, '900.5'), '800.5');
      final undo = resetTab(c, tabDescriptorMap[AppTab.heliacal]!);
      await tester.pump(const Duration(seconds: 1));
      final initial = c.read(heliacalPressureProvider.notifier).initial;
      expect(c.read(heliacalPressureProvider), initial);
      expect(find.widgetWithText(TextField, '$initial'), findsOneWidget);
      undo();
      await tester.pump();
      expect(find.widgetWithText(TextField, '900.5'), findsOneWidget);
    });

    testWidgets('Rise/Set, with text not submitted', (tester) async {
      launch()
              .read(disclosureProvider(Disclosure.riseSetConditions).notifier)
              .state =
          true;
      final c = await pump(tester, const RiseSetTab());
      final initial = c.read(riseSetAtpressProvider);
      final field = find.widgetWithText(TextField, '$initial');
      await tester.enterText(field, '777');
      resetTab(c, tabDescriptorMap[AppTab.riseSet]!);
      await tester.pump();
      expect(field, findsOneWidget);
      expect(find.text('777'), findsNothing);
    });

    testWidgets('Crossings', (tester) async {
      launch().read(crossingLonProvider.notifier).state = 123.5;
      final c = await pump(tester, const CrossingsTab());
      expect(find.text('123.5'), findsOneWidget);
      resetTab(c, tabDescriptorMap[AppTab.crossings]!);
      await tester.pump();
      expect(find.text('123.5'), findsNothing);
    });

    testWidgets('Horizons, epochs included', (tester) async {
      final c = await pump(tester, const JplHorizonsTab());
      final target = find.byType(TextField).first;
      await tester.enterText(target, '499');
      expect(c.read(horizonsTabProvider).draft.target, '499');
      c
          .read(horizonsTabProvider.notifier)
          .updateDraft((d) => d.copyWith(startTime: '2026-01-01'));
      resetTab(c, tabDescriptorMap[AppTab.jplHorizons]!);
      await tester.pump();
      expect(tester.widget<TextField>(target).controller!.text, isEmpty);
      expect(c.read(horizonsTabProvider).draft.startTime, isEmpty);
    });

    testWidgets('the series bar', (tester) async {
      launch().read(seriesSettingsProvider('dates').notifier)
        ..setEnabled(true)
        ..setRowCount(7);
      final c = await pump(tester, const SeriesBar(tabId: 'dates'));
      expect(find.text('7'), findsOneWidget);
      resetTab(c, tabDescriptorMap[AppTab.dates]!);
      c.read(seriesSettingsProvider('dates').notifier).setEnabled(true);
      await tester.pump();
      expect(find.text('7'), findsNothing);
      expect(find.text('30'), findsOneWidget);
    });
  });

  testWidgets('the button resets the tab on screen, and offers the undo', (
    tester,
  ) async {
    launch()
        .read(bodySelectionProvider(BodySelection.planetsBodies).notifier)
        .setSingle(seMars);
    final c = await pump(tester, const AppShell(), shell: true);
    final bodies = bodySelectionProvider(BodySelection.planetsBodies);
    await tester.tap(find.byTooltip('Reset Planets to defaults'));
    await tester.pumpAndSettle();
    expect(c.read(bodies), BodySelection.planetsBodies.initial);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(c.read(bodies), [seMars]);

    c.read(activeTabProvider.notifier).state = AppTab.math;
    await tester.pump();
    expect(find.byIcon(Icons.restart_alt), findsNothing);
  });

  group('a closed section is marked while something in it is changed', () {
    final mark = find.byTooltip('Changed from the defaults');

    void body(ProviderContainer c, BodySelection s, int id) =>
        c.read(bodySelectionProvider(s).notifier).setSingle(id);

    final cases =
        <
          (
            AppTab,
            Widget,
            Disclosure,
            void Function(ProviderContainer),
            void Function(ProviderContainer)?,
          )
        >[
          (
            AppTab.planets,
            const PlanetsTab(),
            Disclosure.planetsBodies,
            (c) => body(c, BodySelection.planetsBodies, seChiron),
            (c) => body(c, BodySelection.planetsBodies, seMars),
          ),
          (
            AppTab.phenomena,
            const PhenomenaTab(),
            Disclosure.phenomenaBodies,
            (c) => body(c, BodySelection.phenomenaBodies, seAstOffset + 433),
            (c) => body(c, BodySelection.phenomenaBodies, seMars),
          ),
          (
            AppTab.planetocentric,
            const PlanetoCentricTab(),
            Disclosure.planetocentricBodies,
            // The Earth is behind the section, and on by default.
            (c) => body(c, BodySelection.planetocentricBodies, seMars),
            (c) => body(c, BodySelection.planetocentricBodies, seEarth),
          ),
          (
            AppTab.nodesApsides,
            const NodesApsidesTab(),
            Disclosure.nodesApsidesBodies,
            (c) => body(c, BodySelection.nodesApsidesBody, seChiron),
            (c) => body(c, BodySelection.nodesApsidesBody, seMars),
          ),
          (
            AppTab.differential,
            const DifferentialTab(),
            Disclosure.differentialBodies,
            (c) => body(c, BodySelection.differentialBodyB, seAstOffset + 433),
            (c) => body(c, BodySelection.differentialBodyB, seMars),
          ),
          (
            AppTab.riseSet,
            const RiseSetTab(),
            Disclosure.riseSetConditions,
            (c) => c.read(riseSetModifiersProvider.notifier).state =
                const RiseSetModifiers(twilight: TwilightMode.civil),
            (c) => c.read(riseSetModifiersProvider.notifier).state =
                const RiseSetModifiers(noRefraction: true),
          ),
          (
            AppTab.heliacal,
            const HeliacalTab(),
            Disclosure.heliacalConditions,
            (c) => c.read(heliacalExtinctionProvider.notifier).state = 0.31,
            null,
          ),
        ];

    for (final (tab, widget, section, change, changeOutside) in cases) {
      testWidgets(tab.name, (tester) async {
        final c = await pump(tester, widget);
        expect(mark, findsNothing);
        change(c);
        await tester.pump();
        expect(mark, findsOneWidget);
        void toggle(bool open) =>
            c.read(disclosureProvider(section).notifier).state = open;
        toggle(true);
        await tester.pump();
        if (tab == AppTab.differential) {
          // The asteroid is one section further in.
          expect(mark, findsOneWidget);
          c
                  .read(
                    disclosureProvider(
                      Disclosure.differentialAsteroids,
                    ).notifier,
                  )
                  .state =
              true;
          await tester.pump();
        }
        expect(mark, findsNothing);
        toggle(false);
        resetTab(c, tabDescriptorMap[tab]!);
        await tester.pump();
        expect(mark, findsNothing);
        if (changeOutside != null) {
          changeOutside(c);
          await tester.pump();
          expect(mark, findsNothing, reason: 'that setting is in plain view');
        }
      });
    }
  });
}
