// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// House position in a sidereal Context (swe-dashboard/172): Whole Sign and
/// Equal/1=Aries count sidereal signs; every other system is unaffected by the
/// zodiac.
///
/// Expected values are worked out from the longitudes and Ascendant of the C
/// Swiss Ephemeris 3 `swetest -bj2460000.25 -ut -p0123456789
/// -house13.41,52.52,W -fPl -eswe` with `-sid1`, `-sidt01` or `-sidsp1`. Its own
/// `-fj` is no reference: with `-sid1` it measures a sidereal body from the
/// tropical Ascendant.
@Tags(['integration'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/body_selection.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calculation/house_pos.dart';
import 'package:swe_dashboard/core/calculation/series_settings.dart';
import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/flag_provider.dart';
import 'package:swe_dashboard/core/house_systems.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';

const _jd = 2460000.25;
const _lahiri = 1;

/// Sidereal longitudes, `-sid1`, and the Whole Sign first cusp (Asc 147.305).
const _sid1 = {
  seSun: 311.6774415,
  seSaturn: 304.5328121,
  seNeptune: 330.2183111,
  sePluto: 275.2023506,
};
const _firstCusp = 120.0;

T _value<T>(CalcOutcome<T> outcome) => switch (outcome) {
  CalcOk(:final value) => value,
  CalcError(:final message) => fail(message),
};

void main() {
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheSeedProvider.overrideWithValue(
          const EpheBootstrap(
            bundledPath: 'assets/ephe',
            managedPath: null,
            webFilenames: [],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(contextBarProvider.notifier)
      ..setEpheSource(EpheSource.swissEph)
      ..setJd(_jd)
      ..setLatitude(52.52)
      ..setLongitude(13.41);
    container
        .read(bodySelectionProvider(BodySelection.planetsBodies).notifier)
        .setAll([for (var body = seSun; body <= sePluto; body++) body]);
    container.read(planetsShowHousePosProvider.notifier).state = true;
    container.read(starsShowHousePosProvider.notifier).state = true;
  });

  void sidereal() {
    container.read(contextBarProvider.notifier)
      ..setZodiacRef(ZodiacRef.sidereal)
      ..setAyanamsa(_lahiri);
  }

  void system(int hsys) =>
      container.read(selectedHouseSystemProvider.notifier).state = hsys;

  Map<int, double> planets() {
    final results = _value(container.read(planetsResultsProvider));
    return {for (final r in results) r.body: r.position.housePos};
  }

  double houseFrom(double lon, double first) => (lon - first) % 360 / 30 + 1;

  test('Whole Sign counts from the sidereal Ascendant sign', () {
    system(hsysWholeSign);
    sidereal();
    final actual = planets();
    for (final MapEntry(key: body, value: lon) in _sid1.entries) {
      expect(actual[body], closeTo(houseFrom(lon, _firstCusp), 1e-6));
    }
    expect(houseNumberOf(actual[seSaturn]!), 7);
    expect(houseNumberOf(actual[seNeptune]!), 8);
    expect(houseNumberOf(actual[sePluto]!), 6);
  });

  test('Equal/1=Aries house position is the sidereal longitude', () {
    system(hsysEqualAries);
    sidereal();
    final actual = planets();
    for (final MapEntry(key: body, value: lon) in _sid1.entries) {
      expect(housePositionDegrees(actual[body]!), closeTo(lon, 1e-5));
    }
  });

  test('every other system ignores the zodiac', () {
    for (final hs in houseSystems) {
      if (hs.code == hsysWholeSign || hs.code == hsysEqualAries) continue;
      container
          .read(contextBarProvider.notifier)
          .setZodiacRef(ZodiacRef.tropical);
      system(hs.code);
      final tropical = planets();
      sidereal();
      expect(planets(), equals(tropical), reason: hs.label);
    }
  });

  test('tropical Whole Sign and Equal/1=Aries match swetest -fj', () {
    system(hsysWholeSign);
    expect(planets()[seSaturn], closeTo(6.9570239, 1e-6));
    system(hsysEqualAries);
    expect(planets()[seSaturn], closeTo(11.9570239, 1e-6));
  });

  test('the equinox and output coordinates do not move the houses', () {
    system(hsysWholeSign);
    sidereal();
    final expected = planets();
    final context = container.read(contextBarProvider.notifier);
    for (final eqRef in EqRef.values) {
      context.setEqRef(eqRef);
      expect(
        planets()[seNeptune],
        closeTo(expected[seNeptune]!, 1e-6),
        reason: eqRef.name,
      );
    }
    context.setEqRef(EqRef.trueEquinoxOfDate);
    for (final coord in const [seFlgEquatorial, seFlgXyz]) {
      container.read(flagBarProvider.notifier).setCoordGroup(coord);
      expect(planets(), equals(expected), reason: 'coordinates $coord');
    }
  });

  test('projections (-sidt01, -sidsp1) count from the sign too', () {
    system(hsysWholeSign);
    sidereal();
    final context = container.read(contextBarProvider.notifier)
      ..setSiderealProjection(SiderealProjection.eclipticT0);
    expect(planets()[seNeptune], closeTo(houseFrom(330.218133, 120), 1e-6));
    context.setSiderealProjection(SiderealProjection.solarSystemPlane);
    expect(planets()[seNeptune], closeTo(houseFrom(330.229216, 120), 1e-6));
  });

  test('a body on a Whole Sign cusp is in the house it starts', () {
    const inputs = HousePosInputs(
      armc: 0,
      eps: 0,
      geolat: 0,
      hsys: hsysWholeSign,
      bodyFlag: 0,
      firstSignCusp: 120,
    );
    final eph = container.read(ephemerisRunnerProvider).eph;
    expect(houseNumberOf(housePosOf(eph, inputs, 120 - 1e-10, 0)), 1);
    expect(houseNumberOf(housePosOf(eph, inputs, 119.999, 0)), 12);
  });

  test('inside the polar circle house 1 is the sidereal first cusp', () {
    system(hsysWholeSign);
    sidereal();
    final runner = container.read(ephemerisRunnerProvider)
      ..apply(container.read(appliedGlobalsProvider));
    const flags = seFlgSwiEph | seFlgSidereal;
    for (var hour = 0; hour < 24; hour++) {
      final jd = _jd + hour / 24;
      final inputs = housePosInputs(
        runner.eph,
        jdUt: jd,
        lat: 75,
        lon: 13.41,
        hsys: hsysWholeSign,
        iflag: flags,
      );
      final cusps = runner.eph.housesEx(jd, flags, 75, 13.41, hsysWholeSign);
      expect(inputs.firstSignCusp, cusps.cusps[1], reason: 'hour $hour');
    }
  });

  test('Other Bodies and Stars', () {
    container.read(otherBodiesShowHousePosProvider.notifier).state = true;
    container
        .read(bodySelectionProvider(BodySelection.otherBodies).notifier)
        .state = const [
      seChiron,
    ];
    container.read(selectedStarsProvider.notifier).state = const ['Aldebaran'];
    system(hsysWholeSign);
    sidereal();
    final other = _value(container.read(otherBodiesResultsProvider)).single;
    expect(
      other.position.housePos,
      closeTo(houseFrom(other.position.longitude, _firstCusp), 1e-6),
    );
    final star = _value(container.read(starResultProvider)).single;
    expect(
      star.position.housePos,
      closeTo(houseFrom(star.position.longitude, _firstCusp), 1e-6),
    );
  });

  test('the series and the export give the sidereal house', () {
    system(hsysWholeSign);
    sidereal();
    container.read(seriesSettingsProvider(AppTab.planets.name).notifier).state =
        const SeriesSettings(enabled: true);
    final (_, first) = container.read(planetsSeriesProvider).first;
    final results = _value(first);
    final row = planetsToExportRows(
      results.where((r) => r.body == seNeptune).toList(),
      DisplayFormat.decimal,
    ).single;
    expect(row.fields.firstWhere((f) => f.$1 == 'House').$2, '8');
  });
}
