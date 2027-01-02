// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// House position in the Sunshine systems, which need the Sun's declination
/// (swe-dashboard/174).
///
/// Reference: the C Swiss Ephemeris 3 over this repo's own `assets/ephe`:
///
/// ```
/// swetest -edir./assets/ephe -bj2460000.25 -ut -p0123456789D -house13.41,52.52,I -fPj -eswe
/// swetest -edir./assets/ephe -bj2460000.25 -ut -pf -xfAldebaran -house13.41,52.52,I -fPj -eswe
/// ```
///
/// `-house…,i` prints the same values: the two solutions differ in how they
/// find the cusps, not in where they put a body.
@Tags(['integration'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/body_selection.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/house_systems.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';

/// Sun … Pluto.
const _planets = <double>[
  6.3398302,
  8.9315752,
  5.6780465,
  7.7172858,
  9.9691210,
  7.9760424,
  6.0240049,
  9.2222576,
  7.1249770,
  5.0262707,
];
const _chiron = 8.1578006;
const _aldebaran = 9.8149416;
const _tol = 1e-6;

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
      ..setJd(2460000.25)
      ..setLatitude(52.52)
      ..setLongitude(13.41);
    container
        .read(bodySelectionProvider(BodySelection.planetsBodies).notifier)
        .setAll([for (var body = seSun; body <= sePluto; body++) body]);
    container
        .read(bodySelectionProvider(BodySelection.otherBodies).notifier)
        .setAll(const [seChiron]);
    container.read(selectedStarsProvider.notifier).state = const ['Aldebaran'];
    container.read(planetsShowHousePosProvider.notifier).state = true;
    container.read(otherBodiesShowHousePosProvider.notifier).state = true;
    container.read(starsShowHousePosProvider.notifier).state = true;
  });

  for (final (name, hsys) in const [
    ('Treindl', hsysSunshineTreindl),
    ('Makransky', hsysSunshineMakransky),
  ]) {
    for (final zodiac in ZodiacRef.values) {
      test('Sunshine ($name), ${zodiac.name}, matches swetest -fj', () {
        container.read(contextBarProvider.notifier).setZodiacRef(zodiac);
        container.read(selectedHouseSystemProvider.notifier).state = hsys;

        final planets = _value(container.read(planetsResultsProvider));
        expect(planets, hasLength(_planets.length));
        for (final r in planets) {
          expect(
            r.position.housePos,
            closeTo(_planets[r.body], _tol),
            reason: r.bodyName,
          );
        }
        final other = _value(container.read(otherBodiesResultsProvider));
        expect(other.single.position.housePos, closeTo(_chiron, _tol));
        final star = _value(container.read(starResultProvider));
        expect(star.single.position.housePos, closeTo(_aldebaran, _tol));
      });
    }
  }
}
