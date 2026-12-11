// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Exact parity of the Planets calculation against **stock SE3 swetest**
/// (Swiss Ephemeris 3.00.01) on identical data (swe-dashboard/133).
///
/// [planets_series_parity_test.dart] checks the app's shipped `.se1` set, but
/// only against swetest 2.10 at widened SE2→SE3 tolerances, because no SE3
/// swetest reads `.se1` planet files. This file is the tight SE3 check: both
/// sides read the same `sepl_18.se3`, so any difference beyond swetest's
/// printed rounding is an engine defect.
///
/// The fixture is not committed (2.3 MB binary). Fetch it once with
/// `tool/fetch_se3_fixture.sh` — it is `swisseph-rs-se3-data` 0.1.0 from
/// crates.io, sha256-pinned, byte-identical to the data compiled into stock
/// SE3. A missing fixture **fails** this test rather than skipping it: a
/// skipped oracle reads green while checking nothing.
///
/// Expected values captured with stock `../swisseph3/bin/swetest` 3.00.01:
///
/// ```
/// swetest -edir.dart_tool/se3_fixture -p0123456789 -b1.1.2026 -ut0:00 -n3 -s1 -fPlbRSS -head
/// ```
///
/// A `-DSE3_NOBUILTIN` build of the same swetest (no compiled-in data, so
/// nothing can come from anywhere but the fixture) printed identical output.
@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';

const String _fixtureDir = '.dart_tool/se3_fixture';

/// 1 Jan 2026, 00:00 UT.
const double _jd20260101 = 2461041.5;

/// swetest prints 7 dp on degrees and 9 dp on AU, so ±5e-8° / ±5e-10 AU is
/// the reference's own rounding; these leave headroom over it and nothing
/// else. Distance speed gets 1e-8: measured agreement there is 6.5e-9 AU/day,
/// a hair over 9-dp rounding.
const double _degTol = 1e-7;
const double _auTol = 1e-9;
const double _auSpeedTol = 1e-8;

/// Sun … Pluto, in swetest's `-p0123456789` order.
const _bodies = [
  seSun,
  seMoon,
  seMercury,
  seVenus,
  seMars,
  seJupiter,
  seSaturn,
  seUranus,
  seNeptune,
  sePluto,
];

/// (longitude, latitude, distance AU, longitude speed, latitude speed,
/// distance speed) per body, per daily step from 1 Jan 2026.
const _swetestSe3Daily = <List<List<double>>>[
  [
    [280.5685894, 0.0001811, 0.983326662, 1.0188682, 0.0000018, -0.000017986],
    [66.7156359, 5.0491029, 0.002413438, 14.9877664, 0.0974832, -0.000009864],
    [268.6516230, -0.5700613, 1.377558996, 1.5254206, -0.1101655, 0.007566265],
    [279.2064854, -0.5050747, 1.709952073, 1.2583158, -0.0373626, 0.000276127],
    [282.6881599, -0.8911140, 2.410698768, 0.7663626, -0.0062538, -0.000786042],
    [111.3575928, 0.2391368, 4.242665788, -0.1305568, 0.0024496, -0.002623295],
    [356.1672419, -2.2587469, 9.715233800, 0.0583282, 0.0032738, 0.016052183],
    [57.9492511, -0.1975946, 18.755298220, -0.0274410, 0.0002784, 0.011545817],
    [359.5068538, -1.3324150, 30.057916821, 0.0124424, 0.0006353, 0.017023910],
    [302.7186295, -3.7707214, 36.328069189, 0.0301392, -0.0006584, 0.007219266],
  ],
  [
    [281.5874539, 0.0001782, 0.983311922, 1.0188602, -0.0000079, -0.000011465],
    [81.7534304, 4.9720111, 0.002408909, 15.0612508, -0.2516002, 0.000001015],
    [270.1799979, -0.6788653, 1.384847101, 1.5313271, -0.1074183, 0.007011057],
    [280.4647749, -0.5422424, 1.710209221, 1.2582628, -0.0369688, 0.000238203],
    [283.4548575, -0.8973302, 2.409903786, 0.7670308, -0.0061785, -0.000803830],
    [111.2266008, 0.2415777, 4.240197908, -0.1314132, 0.0024321, -0.002312284],
    [356.2263460, -2.2554868, 9.731250403, 0.0598758, 0.0032463, 0.015980368],
    [57.9221504, -0.1973155, 18.766956806, -0.0267604, 0.0002799, 0.011770702],
    [359.5195797, -1.3317815, 30.074910775, 0.0130070, 0.0006316, 0.016963221],
    [302.7488587, -3.7713940, 36.335152193, 0.0303159, -0.0006868, 0.006946509],
  ],
  [
    [282.6063101, 0.0001657, 0.983303778, 1.0188518, -0.0000171, -0.000004809],
    [96.7826645, 4.5524190, 0.002415679, 14.9693292, -0.5812074, 0.000012520],
    [271.7142801, -0.7848499, 1.391583166, 1.5372424, -0.1045269, 0.006462023],
    [281.7230100, -0.5790042, 1.710428532, 1.2582070, -0.0365505, 0.000200438],
    [284.2222176, -0.9034707, 2.409091273, 0.7676875, -0.0061025, -0.000821123],
    [111.0947934, 0.2440008, 4.238041570, -0.1321880, 0.0024140, -0.002000216],
    [356.2869846, -2.2522546, 9.747193232, 0.0613969, 0.0032180, 0.015904652],
    [57.8957297, -0.1970348, 18.778838344, -0.0260812, 0.0002814, 0.011991730],
    [359.5328629, -1.3311518, 30.091841717, 0.0135568, 0.0006278, 0.016897901],
    [302.7792554, -3.7720950, 36.341961701, 0.0304739, -0.0007152, 0.006672260],
  ],
];

void main() {
  late RustEph eph;

  setUpAll(() {
    if (!File('$_fixtureDir/sepl_18.se3').existsSync()) {
      fail(
        'SE3 fixture missing: $_fixtureDir/sepl_18.se3. '
        'Run tool/fetch_se3_fixture.sh once, then re-run the tests.',
      );
    }
  });

  setUp(() {
    eph = RustEph(
      const rs.EphemerisConfig(
        ephemerisSource: rs.EphemerisSource.swiss,
        ephePath: _fixtureDir,
      ),
    );
  });

  tearDown(() => eph.close());

  test('Sun … Pluto match stock SE3 swetest on the same sepl_18.se3', () {
    for (var i = 0; i < _swetestSe3Daily.length; i++) {
      final moment = Moment.fromUt(_jd20260101 + i, eph);
      final results = computePlanets(
        eph: eph,
        moment: moment,
        iflag: seFlgSwiEph,
        origin: Origin.geocentric,
        bodies: _bodies,
        getName: (body) => 'Body $body',
        geolon: 0,
        geolat: 0,
        geoalt: 0,
      );
      for (var b = 0; b < _bodies.length; b++) {
        final e = _swetestSe3Daily[i][b];
        final r = results[b];
        final where = 'day $i body ${_bodies[b]}';
        expect(r.errorMessage, isNull, reason: where);
        expect(r.longitude, closeTo(e[0], _degTol), reason: '$where lon');
        expect(r.latitude, closeTo(e[1], _degTol), reason: '$where lat');
        expect(r.distance, closeTo(e[2], _auTol), reason: '$where dist');
        expect(r.speedLon, closeTo(e[3], _degTol), reason: '$where lon speed');
        expect(r.speedLat, closeTo(e[4], _degTol), reason: '$where lat speed');
        expect(
          r.speedDist,
          closeTo(e[5], _auSpeedTol),
          reason: '$where dist speed',
        );
      }
    }
  });
}
