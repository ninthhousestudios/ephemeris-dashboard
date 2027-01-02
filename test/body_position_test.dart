// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The one calculation behind Planets, Other Bodies and Stars
/// (swe-dashboard/200): which lookups it makes, in which frame, for which
/// origins, and what a failure leaves. The numbers are checked against swetest
/// in house_pos_parity_test.dart and planets_series_parity_test.dart.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/calculation/flag_masks.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/fake_ephemeris.dart';
import 'package:swe_dashboard/core/swe_constants.dart';

const _armc = 123.456;
const _eps = 23.4;
const _failure = InvalidArgException('injected');

/// Longitudes tell the frames apart: 200 for right ascension, 100 for a
/// frame-of-date position, 50 for anything else.
CalcResult _calc(int flags) => CalcResult(
  longitude: flags & seFlgEquatorial != 0
      ? 200
      : isFrameOfDate(flags)
      ? 100
      : 50,
  latitude: 1,
  distance: 2,
  longitudeSpeed: 0.5,
  latitudeSpeed: 0.01,
  distanceSpeed: -0.001,
  returnFlag: flags,
);

/// An engine where everything works, counting and recording its calls.
class _Engine extends FakeEphemeris {
  _Engine() {
    onCalcUt = (_, body, flags) {
      if (body != seEclNut) return _calc(flags);
      epsFlags.add(flags);
      return const CalcResult(
        longitude: _eps,
        latitude: 0,
        distance: 0,
        longitudeSpeed: 0,
        latitudeSpeed: 0,
        distanceSpeed: 0,
        returnFlag: 0,
      );
    };
    onSidTime = (_) {
      sidTimeCalls++;
      return 6; // 90°
    };
    onHouses = (_, _, _, _) {
      housesCalls++;
      return const HouseResult(
        cusps: [0, 1, 2],
        ascmc: [10, 20, _armc, 30],
        returnFlag: 0,
      );
    };
    onHousePos = (armc, _, eps, _, bodyLon, bodyLat) {
      placed.add((armc, eps, bodyLon, bodyLat));
      return 3.5;
    };
    onAzAlt =
        (
          _,
          _, {
          required geolon,
          required geolat,
          geoalt = 0,
          atpress = 1013.25,
          attemp = 15.0,
          required bodyLon,
          required bodyLat,
          bodyDist = 1.0,
        }) {
          azAltLongitudes.add(bodyLon);
          return const AzAltResult(
            azimuth: 123,
            trueAltitude: 40,
            apparentAltitude: 40.5,
          );
        };
    onOrbitMaxMinTrueDistance = (_, _, _) {
      orbitCalls++;
      return const OrbitDistanceResult(maxDist: 3, minDist: 1, trueDist: 2);
    };
  }

  final epsFlags = <int>[];
  final placed = <(double, double, double, double)>[];
  final azAltLongitudes = <double>[];
  int sidTimeCalls = 0, housesCalls = 0, orbitCalls = 0;
}

void main() {
  late _Engine eph;
  setUp(() => eph = _Engine());

  BodyPositions positions({
    int iflag = seFlgSwiEph,
    Origin origin = Origin.geocentric,
    bool all = true,
  }) => BodyPositions(
    eph,
    moment: Moment(ut: 2461041.5, deltaT: 0),
    iflag: iflag,
    origin: origin,
    geolon: 13.4,
    geolat: 52.5,
    geoalt: 0,
    includeHorizontal: all,
    includeHousePos: all,
    includeRelDist: all,
  );

  BodyPosition mars(BodyPositions p) => p.body(seMars, 'Mars').position;

  test('every quantity of a body', () {
    final result = positions().body(seMars, 'Mars');
    expect((result.body, result.bodyName), (seMars, 'Mars'));

    final p = result.position;
    expect((p.longitude, p.latitude, p.distance), (100, 1, 2));
    expect((p.speedLon, p.speedLat, p.speedDist), (0.5, 0.01, -0.001));
    expect(p.returnFlag, seFlgSwiEph | seFlgSpeed);
    expect((p.rascension, p.declination), (200, 1));
    expect((p.dmin, p.relDistSkipped), (1, false));
    expect(p.horizontal.azimuth, 123);
    expect(p.horizontal.trueAltitude, 40);
    expect(p.horizontal.apparentAltitude, 40.5);
    expect(p.horizontal.zenithDistance, 50);
    // GMST + geolon - RA.
    expect(p.horizontal.meridianDistance, closeTo(90 + 13.4 - 200, 1e-9));
    expect((p.houseRequested, p.housePos, p.houseError), (true, 3.5, null));
    expect(p.errorMessage, isNull);
    expect(eph.placed, [(_armc, _eps, 100.0, 1.0)]);
  });

  test('the inputs every body shares are computed once per Moment', () {
    final p = positions();
    for (final body in [seSun, seMoon, seMars]) {
      p.body(body, '$body');
    }
    expect((eph.sidTimeCalls, eph.housesCalls), (1, 1));
    expect(eph.epsFlags, hasLength(1));
    expect(eph.placed, hasLength(3));
    expect(eph.azAltLongitudes, hasLength(3));
  });

  test('nothing optional is calculated unless requested', () {
    final p = mars(positions(all: false));
    expect((eph.sidTimeCalls, eph.housesCalls, eph.orbitCalls), (0, 0, 0));
    expect(eph.azAltLongitudes, isEmpty);
    expect(p.horizontal.hasValue, isFalse);
    expect((p.houseRequested, p.housePos.isNaN), (false, true));
    expect((p.dmin, p.relDistSkipped), (null, true));
  });

  for (final origin in Origin.values) {
    final onEarth = origin == Origin.geocentric || origin == Origin.topocentric;
    test('${origin.name}: horizontal coordinates and house position '
        '${onEarth ? 'shown' : 'left out'}', () {
      final p = mars(positions(origin: origin));
      expect(p.horizontal.hasValue, onEarth);
      expect(p.houseRequested, onEarth);
      expect(p.housePos, onEarth ? 3.5 : isNaN);
      expect(eph.sidTimeCalls, onEarth ? 1 : 0);
      expect(eph.housesCalls, onEarth ? 1 : 0);
    });
  }

  for (final (name, flag) in const [
    ('sidereal', seFlgSidereal),
    ('XYZ', seFlgXyz),
    ('equatorial', seFlgEquatorial),
    ('J2000', seFlgJ2000),
    ('no nutation', seFlgNoNut),
  ]) {
    test('$name: az/alt and house position use the frame of date', () {
      final p = mars(positions(iflag: seFlgSwiEph | flag));
      expect(p.longitude, flag == seFlgEquatorial ? 200 : 50);
      expect(eph.azAltLongitudes, [100]);
      expect(eph.placed, [(_armc, _eps, 100.0, 1.0)]);
      expect(eph.epsFlags, [seFlgSwiEph]);
    });
  }

  group('a failure', () {
    void failWhen(bool Function(int body, int flags) fails) {
      final works = eph.onCalcUt!;
      eph.onCalcUt = (jdUt, body, flags) =>
          fails(body, flags) ? throw _failure : works(jdUt, body, flags);
    }

    test('of the main position gives an error, and the next body works', () {
      failWhen((body, _) => body == seMoon);
      final p = positions();
      final moon = p.body(seMoon, 'Moon').position;
      expect(moon.errorMessage, 'injected');
      expect((moon.longitude.isNaN, moon.returnFlag), (true, -1));
      // Keeps the House columns of a series stable.
      expect(moon.houseRequested, isTrue);
      expect(mars(p).errorMessage, isNull);
    });

    test('for an asteroid names the missing file', () {
      failWhen((body, _) => body == seAstOffset + 61);
      final p = positions().body(seAstOffset + 61, 'Danaë').position;
      expect(p.errorMessage, contains('se00061s.se1'));
    });

    test('of the equatorial lookup costs only RA/Dec and what needs them', () {
      failWhen((_, flags) => flags & seFlgEquatorial != 0);
      final p = mars(positions());
      expect(p.errorMessage, isNull);
      expect((p.longitude, p.rascension.isNaN), (100, true));
      expect(p.declination, isNaN);
      expect(p.horizontal.azimuth, 123);
      expect(p.horizontal.meridianDistance, isNaN);
      expect(p.housePos, 3.5);
    });

    test('of the sidereal time costs only the meridian distance', () {
      eph.onSidTime = (_) => throw _failure;
      final p = mars(positions());
      expect(p.horizontal.azimuth, 123);
      expect(p.horizontal.meridianDistance, isNaN);
    });

    test('of the orbit leaves Dist (rel) undefined, not skipped', () {
      eph.onOrbitMaxMinTrueDistance = (_, _, _) => throw _failure;
      final p = mars(positions());
      expect((p.dmin, p.relDistSkipped), (null, false));
      expect(p.errorMessage, isNull);
    });

    test('of the placement is the house error alone', () {
      eph.onHousePos = (_, _, _, _, _, _) => throw _failure;
      final p = mars(positions());
      expect((p.houseError, p.errorMessage), ('injected', null));
    });

    test('to place the body is no error and keeps the House columns', () {
      eph.onHousePos = (_, _, _, _, _, _) => double.nan;
      final p = mars(positions());
      expect((p.houseRequested, p.houseError), (true, null));
      expect(p.housePos, isNaN);
      expect(p.errorMessage, isNull);
    });
  });

  group('a star', () {
    test('goes through its own lookup, without an orbit', () {
      final flags = <int>[];
      eph.onCalcUt = (_, body, flags) =>
          body == seEclNut ? _calc(flags) : fail('a star has no body number');
      final p = positions(iflag: seFlgSwiEph | seFlgSidereal);
      final star = p.at((flag) {
        flags.add(flag);
        return _calc(flag);
      }, known: _calc(p.positionFlag));

      expect(flags, isNot(contains(p.positionFlag)), reason: 'already known');
      expect((star.longitude, star.rascension), (50, 200));
      expect(star.horizontal.azimuth, 123);
      expect(eph.azAltLongitudes, [100]);
      expect(star.housePos, 3.5);
      expect(
        (star.dmin, star.relDistSkipped, eph.orbitCalls),
        (null, false, 0),
      );
    });

    test('throws when its main position fails', () {
      expect(() => positions().at((_) => throw _failure), throwsA(_failure));
    });
  });
}
