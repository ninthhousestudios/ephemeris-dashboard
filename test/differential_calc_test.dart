// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Differential compares ecliptic longitudes. The coordinate mode is app-wide,
/// so one set on another tab must not reach it (swe-dashboard/179), while the
/// zodiac must.
@Tags(['integration'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/flag_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/differential/differential_provider.dart';

import 'support/widget_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<DiffResult> compute({
    required int coord,
    required bool sidereal,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
      ],
    );
    addTearDown(c.dispose);
    final context = c.read(contextBarProvider.notifier)..setJd(2451545.0);
    if (sidereal) context.setZodiacRef(ZodiacRef.sidereal);
    c.read(flagBarProvider.notifier).setCoordGroup(coord);
    expect(c.read(flagBarProvider).iflag & coord, coord);
    expect(c.read(flagBarProvider).iflag & seFlgSidereal != 0, sidereal);
    return (c.read(diffResultProvider) as CalcOk<DiffResult>).value;
  }

  for (final sidereal in [false, true]) {
    final zodiac = sidereal ? 'sidereal' : 'tropical';
    for (final (name, coord) in [
      ('Equatorial', seFlgEquatorial),
      ('XYZ', seFlgXyz),
    ]) {
      test('$name mode leaves the $zodiac longitudes alone', () async {
        final expected = await compute(coord: 0, sidereal: sidereal);
        final actual = await compute(coord: coord, sidereal: sidereal);
        expect(actual.lonA, expected.lonA);
        expect(actual.lonB, expected.lonB);
        expect(actual.difference, expected.difference);
        expect(actual.midpoint, expected.midpoint);
      });
    }
  }

  test('the longitudes are in the Context zodiac', () async {
    final tropical = await compute(coord: seFlgXyz, sidereal: false);
    final sidereal = await compute(coord: seFlgXyz, sidereal: true);
    expect((tropical.lonA - sidereal.lonA) % 360, inInclusiveRange(20, 30));
  });
}
