// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Tab state that survives a restart (swe-dashboard/128).
///
/// [persistedCases] must name every `persistedState` declared under `lib/`: the source
/// scan below fails on one that is missing, so a new setting cannot arrive
/// without a round trip.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/core/horizons/horizons_types.dart';
import 'package:swe_dashboard/core/persisted_state.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/pref_field.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/ayanamsa/ayanamsa_provider.dart';
import 'package:swe_dashboard/tabs/eclipses/eclipses_provider.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_provider.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_tab.dart';
import 'package:swe_dashboard/tabs/jpl_horizons/horizons_draft.dart';
import 'package:swe_dashboard/tabs/jpl_horizons/horizons_tab_providers.dart';
import 'package:swe_dashboard/tabs/nodes_apsides/nodes_apsides_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_tab.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';

import 'support/persisted_cases.dart';
import 'support/widget_fixtures.dart';

/// Every declaration in `lib/`: provider name to stored key.
Map<String, String> _declared() {
  final pattern = RegExp(
    r"final (\w+) = persistedState<[^(]+\(\s*key: '(\w+)'",
  );
  return {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        for (final m in pattern.allMatches(file.readAsStringSync()))
          m.group(1)!: m.group(2)!,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  /// One launch of the app over the shared store.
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

  test('every persisted setting is covered here, under its own key', () {
    final declared = _declared();
    expect(persistedCases.keys.toSet(), declared.keys.toSet());
    expect(declared.values.toSet(), hasLength(declared.length));
  });

  test('every setting survives a restart, without disturbing another', () {
    final before = launch();
    for (final MapEntry(key: name, value: c) in persistedCases.entries) {
      expect(
        comparable(c.read(before)),
        isNot(comparable(c.value)),
        reason: '$name needs an off-default value here',
      );
    }
    for (final c in persistedCases.values) {
      c.set(before);
    }
    final after = launch();
    for (final MapEntry(key: name, value: c) in persistedCases.entries) {
      expect(comparable(c.read(after)), comparable(c.value), reason: name);
    }
  });

  test('a setting that was only read stores nothing', () {
    final container = launch();
    for (final c in persistedCases.values) {
      c.read(container);
    }
    container.read(horizonsTabProvider);
    expect(prefs.getKeys(), isEmpty);
  });

  test('a stored option that is no longer offered reads as the default', () {
    prefs
      ..setString('planets_format', 'gone')
      ..setInt('eclipses_count', 7)
      ..setInt('nodesApsides_method', 999)
      ..setStringList('ayanamsa_selected', ['98765'])
      ..setStringList('riseSet_targets', ['98765', '*'])
      ..setString('riseSet_modifiers', '{not json');
    final c = launch();
    expect(c.read(planetsFormatProvider), DisplayFormat.dms);
    expect(c.read(eclipseCountProvider), 5);
    expect(c.read(nodesMethodProvider), seNodBitMean);
    expect(c.read(selectedAyanamsasProvider), [1]);
    expect(c.read(riseSetTargetsProvider), [const RiseSetTarget.body(seSun)]);
    expect(c.read(riseSetModifiersProvider).rsmi, 0);
  });

  test('a list the user emptied stays empty', () {
    launch().read(selectedStarsProvider.notifier).state = const [];
    expect(launch().read(selectedStarsProvider), isEmpty);
  });

  test('a non-finite number keeps the last stored value', () {
    launch().read(heliacalPressureProvider.notifier)
      ..state = 900.0
      ..state = double.nan
      ..state = double.infinity;
    expect(launch().read(heliacalPressureProvider), 900.0);
  });

  test('each section remembers whether it was open', () {
    final container = launch();
    for (final section in Disclosure.values) {
      expect(container.read(disclosureProvider(section)), isFalse);
    }
    container
            .read(disclosureProvider(Disclosure.planetsBodies).notifier)
            .state =
        true;
    final next = launch();
    for (final section in Disclosure.values) {
      expect(
        next.read(disclosureProvider(section)),
        section == Disclosure.planetsBodies,
        reason: section.name,
      );
    }
  });

  group('Horizons draft', () {
    // Every enum on its last value and every bool flipped.
    const defaults = HorizonsDraft();
    final custom = defaults.copyWith(
      ephemType: EphemType.vectors,
      target: '499',
      centerMode: CenterMode.custom,
      customCenter: '500@499',
      topoBodyId: '301',
      coordType: CoordType.values.lastWhere((v) => v != defaults.coordType),
      siteCoord: '1,2,3',
      timeMode: TimeMode.list,
      stepSize: '1 d',
      tlistType: TimeListType.values.lastWhere((v) => v != defaults.tlistType),
      timeScale: TimeScale.values.lastWhere((v) => v != defaults.timeScale),
      calendarFormat: CalendarFormat.values.lastWhere(
        (v) => v != defaults.calendarFormat,
      ),
      refSystem: RefSystem.values.lastWhere((v) => v != defaults.refSystem),
      quantities: {1, 20},
      extraQuantitiesText: '43',
      angleFormat: AngleFormat.values.lastWhere(
        (v) => v != defaults.angleFormat,
      ),
      apparent: ApparentType.values.lastWhere((v) => v != defaults.apparent),
      rangeUnits: RangeUnits.values.lastWhere((v) => v != defaults.rangeUnits),
      suppressRangeRate: !defaults.suppressRangeRate,
      skipDaylight: !defaults.skipDaylight,
      riseTransitSetOnly: !defaults.riseTransitSetOnly,
      elevCut: '10',
      airmass: '2',
      lhaCutoff: '6',
      angRateCutoff: '5',
      solarElong: '20,180',
      timeZone: '-05:00',
      vectorTable: VectorTable.values.lastWhere(
        (v) => v != defaults.vectorTable,
      ),
      vectorCorrection: VectorCorrection.values.lastWhere(
        (v) => v != defaults.vectorCorrection,
      ),
      vectorOutUnits: OutUnits.values.lastWhere(
        (v) => v != defaults.vectorOutUnits,
      ),
      vectorRefPlane: RefPlane.values.lastWhere(
        (v) => v != defaults.vectorRefPlane,
      ),
      vectorLabels: !defaults.vectorLabels,
      vectorDeltaT: !defaults.vectorDeltaT,
      elementOutUnits: OutUnits.values.lastWhere(
        (v) => v != defaults.elementOutUnits,
      ),
      elementRefPlane: RefPlane.values.lastWhere(
        (v) => v != defaults.elementRefPlane,
      ),
      elementLabels: !defaults.elementLabels,
      tpType: PeriapsisTimeType.values.lastWhere((v) => v != defaults.tpType),
      approachTableType: ApproachTableType.values.lastWhere(
        (v) => v != defaults.approachTableType,
      ),
      csvFormat: !defaults.csvFormat,
      objData: !defaults.objData,
      extraPrecision: !defaults.extraPrecision,
      rawOverridesText: 'A=B',
    );

    /// What the store holds for [draft], field by field: the draft has no value
    /// equality, and this names the field that is wrong.
    Future<Map<String, Object?>> stored(HorizonsDraft draft) async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      PersistenceService(
        p,
      ).saveChanged(horizonsDraftPrefFields, defaults, draft);
      return {for (final key in p.getKeys()) key: p.get(key)};
    }

    test('every persisted field survives a restart', () async {
      final keys = {for (final f in horizonsDraftPrefFields) f.key};
      expect(keys, hasLength(horizonsDraftPrefFields.length));
      expect(keys, everyElement(startsWith('horizons_')));

      final written = await stored(custom);
      expect(written.keys.toSet(), keys, reason: 'needs an off-default value');

      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      launch().read(horizonsTabProvider.notifier).updateDraft((_) => custom);
      final restored = launch().read(horizonsTabProvider).draft;
      expect(await stored(restored), written);
    });

    test('each field restores on its own, into its own place', () {
      for (final PrefField<HorizonsDraft> field in horizonsDraftPrefFields) {
        field.save(prefs, custom);
        final restored = field.restore(prefs, defaults);
        for (final other in horizonsDraftPrefFields) {
          if (other.key == 'horizons_quantities' && field.key != other.key) {
            expect(restored.quantities, defaults.quantities);
            continue;
          }
          expect(
            other.differs(defaults, restored),
            other.key == field.key,
            reason: '${field.key} restored, looking at ${other.key}',
          );
        }
      }
    });

    test('epochs do not come back', () {
      launch()
          .read(horizonsTabProvider.notifier)
          .updateDraft(
            (d) => d.copyWith(
              target: '499',
              startTime: '2026-01-01',
              stopTime: '2026-02-01',
              tlistText: '2461273.25',
            ),
          );
      final draft = launch().read(horizonsTabProvider).draft;
      expect(draft.target, '499');
      expect([draft.startTime, draft.stopTime, draft.tlistText], ['', '', '']);
    });
  });

  // pumpAppWidget brings its own empty store, so the restored value is put
  // there by overriding it with the one the previous launch wrote.
  Future<ProviderContainer> pumpOverStore(
    WidgetTester tester,
    Widget tab,
  ) async {
    await pumpAppWidget(
      tester,
      tab,
      size: kDesktop,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...tabOverrides,
        heliacalResultOverride,
        sharedPrefsProvider.overrideWithValue(prefs),
      ],
    );
    return ProviderScope.containerOf(tester.element(find.byWidget(tab)));
  }

  testWidgets('Heliacal fields show the restored conditions', (tester) async {
    launch()
      ..read(heliacalPressureProvider.notifier).state = 900.5
      ..read(heliacalTransmissionProvider.notifier).state = 0.8
      ..read(disclosureProvider(Disclosure.heliacalConditions).notifier).state =
          true;
    await pumpOverStore(tester, const HeliacalTab());
    expect(find.widgetWithText(TextField, '900.5'), findsOneWidget);
    expect(find.widgetWithText(TextField, '0.8'), findsOneWidget);
  });

  testWidgets('a star added to Heliacal by name can be removed', (
    tester,
  ) async {
    launch().read(heliacalTargetsProvider.notifier).state = const [
      'Venus',
      'Sirius',
    ];
    final container = await pumpOverStore(tester, const HeliacalTab());
    final chip = find.widgetWithText(InputChip, 'Sirius');
    expect(chip, findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Venus'), findsNothing);
    tester.widget<InputChip>(chip).onDeleted!();
    await tester.pump();
    expect(chip, findsNothing);
    expect(container.read(heliacalTargetsProvider), ['Venus']);
    expect(launch().read(heliacalTargetsProvider), ['Venus']);
  });

  testWidgets('Rise/Set fields show the restored conditions', (tester) async {
    launch()
      ..read(riseSetAtpressProvider.notifier).state = 850.0
      ..read(riseSetAttempProvider.notifier).state = 3.5
      ..read(disclosureProvider(Disclosure.riseSetConditions).notifier).state =
          true;
    await pumpOverStore(tester, const RiseSetTab());
    expect(find.widgetWithText(TextField, '850.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '3.5'), findsOneWidget);
  });
}
