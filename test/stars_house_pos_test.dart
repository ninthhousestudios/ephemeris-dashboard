// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Stars computes house positions only for the origins that have a horizon, as
/// Planets does (swe-dashboard/188).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/fake_ephemeris.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';

void main() {
  for (final (origin, placed) in const [
    (Origin.geocentric, true),
    (Origin.topocentric, true),
    (Origin.heliocentric, false),
    (Origin.barycentric, false),
  ]) {
    test('${origin.name}: house position ${placed ? 'shown' : 'left out'}', () {
      final fake = FakeEphemeris()
        ..onCalcUt = ((_, _, flags) => CalcResult(
          longitude: 23.4,
          latitude: 0,
          distance: 0,
          longitudeSpeed: 0,
          latitudeSpeed: 0,
          distanceSpeed: 0,
          returnFlag: flags,
        ))
        ..onFixstar2Ut = ((star, _, flags) => FixstarResult(
          starName: 'Aldebaran,alTau',
          longitude: 69.8,
          latitude: -5.5,
          distance: 1,
          longitudeSpeed: 0,
          latitudeSpeed: 0,
          distanceSpeed: 0,
          returnFlag: flags,
        ))
        ..onHouses = ((_, _, _, _) => const HouseResult(
          cusps: [0, 1, 2],
          ascmc: [10, 20, 123.456, 30],
          returnFlag: 0,
        ))
        ..onHousePos = (_, _, _, _, _, _) => 3.5;

      final star = computeStars(
        eph: fake,
        jdUt: 2461041.5,
        iflag: seFlgSwiEph,
        searchTerms: const ['Aldebaran'],
        getMagnitude: (_) => 0.86,
        origin: origin,
        geolon: 13.4,
        geolat: 52.5,
        includeHousePos: true,
      ).single;

      expect(star.errorMessage, isNull);
      expect(star.houseRequested, placed);
      expect(star.housePos, placed ? 3.5 : isNaN);
    });
  }
}
