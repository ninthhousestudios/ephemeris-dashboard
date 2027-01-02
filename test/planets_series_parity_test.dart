// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Exact parity of the Planets series against stock SE3 `swetest` (Swiss
/// Ephemeris 3.00.01). Both sides read the `sepl_18.se3` this app ships, so any
/// difference beyond swetest's printed rounding is an engine defect.
///
/// The expected values are the output of `../swisseph3/bin/swetest`:
///
/// ```
/// swetest -edirassets/ephe -p0123456789 -b1.1.2026 -ut0:00 -n3 -s1 -fPlbRSS -head
/// swetest -edirassets/ephe -p0          -b30.12.2025 -ut0:00 -n3 -s1 -fTJlbRSS -head
/// swetest -edirassets/ephe -p0          -b15.1.2026  -ut0:00 -n4 -s1mo -fTJl    -head
/// ```
///
/// The `SS` tail is swetest's speed-in-all-three-coordinates: longitude,
/// latitude and distance speed, not longitude speed alone. Pinning all three is
/// swe-dashboard/57 — the tabs already surface them, this proves the values.
///
/// On top of parity, this file pins that the series lands on the right Moments
/// and reproduces the tab's own calculation at each of them — see
/// "every step equals the single-Moment calculation", which is exact.
@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/calculation/run_tab_calc.dart';
import 'package:swe_dashboard/core/calculation/series_settings.dart';
import 'package:swe_dashboard/core/calculation/series_spec.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';

/// 1 Jan 2026, 00:00 UT.
const double _jd20260101 = 2461041.5;

/// swetest prints 7 dp on degrees and 9 dp on AU, so ±5e-8° / ±5e-10 AU is
/// the reference's own rounding; these leave headroom over it and nothing
/// else. Distance speed gets 1e-8: measured agreement there is 6.5e-9 AU/day,
/// a hair over 9-dp rounding.
const double _degTol = 1e-7;
const double _distTol = 1e-9;
const double _distSpeedTol = 1e-8;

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
/// distance speed) per body, per step. Angles/speeds in degrees (per day for
/// speed), distance and distance speed in AU (per day).
const _swetestDaily = <List<List<double>>>[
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

/// Sun, 30.12.2025 → 01.01.2026 — the backward series read in reverse.
/// Same six columns as [_swetestDaily].
const _swetestSunBackward = <List<double>>[
  // 01.01.2026, step 0
  [280.5685894, 0.0001811, 0.983326662, 1.0188682, 0.0000018, -0.000017986],
  // 31.12.2025, step -1
  [279.5497169, 0.0001745, 0.983347815, 1.0188761, 0.0000113, -0.000024274],
  // 30.12.2025, step -2
  [278.5308359, 0.0001588, 0.983375109, 1.0188851, 0.0000198, -0.000030258],
];

/// Sun longitude at monthly steps from 15.1.2026, with the step's JD.
const _swetestSunMonthly = <(double, double)>[
  (2461055.5, 294.8329147),
  (2461086.5, 326.3027713),
  (2461114.5, 354.4098091),
  (2461145.5, 25.0406848),
];

void main() {
  late RustEph eph;

  setUp(() {
    eph = RustEph(
      const rs.EphemerisConfig(
        // `EphemerisConfig` defaults to Moshier; without this the engine
        // silently ignores `assets/ephe` and the SEFLG_SWIEPH request below.
        ephemerisSource: rs.EphemerisSource.swiss,
        ephePath: 'assets/ephe',
      ),
    );
  });

  tearDown(() {
    eph.close();
  });

  /// The series exactly as the Planets tab computes it, minus Riverpod:
  /// `computeSeries` over the tab's own `computePlanets`.
  List<(Moment, CalcOutcome<List<BodyResult>>)> series({
    double startUt = _jd20260101,
    double stepValue = 1,
    StepUnit stepUnit = StepUnit.days,
    int rowCount = 3,
    List<int> bodies = _bodies,
  }) {
    final settings = SeriesSettings(
      enabled: true,
      stepValue: stepValue,
      stepUnit: stepUnit,
      rowCount: rowCount,
    );
    return computeSeries(
      eph,
      settings.specFrom(Moment.fromUt(startUt, eph)),
      (e, moment) => computePlanets(
        eph: e,
        moment: moment,
        // swetest's default: Swiss Ephemeris files, geocentric, tropical.
        // `computePlanets` adds SEFLG_SPEED itself.
        iflag: seFlgSwiEph,
        origin: Origin.geocentric,
        bodies: bodies,
        getName: (body) => 'Body $body',
        geolon: 0,
        geolat: 0,
        geoalt: 0,
      ),
    );
  }

  List<BodyResult> ok((Moment, CalcOutcome<List<BodyResult>>) step) =>
      switch (step.$2) {
        CalcOk(value: final v) => v,
        CalcError(message: final m) => fail('step failed: $m'),
      };

  test('daily series matches swetest -p0123456789 -n3 -s1', () {
    final steps = series();
    expect(steps, hasLength(3));

    for (var i = 0; i < steps.length; i++) {
      expect(steps[i].$1.ut, closeTo(_jd20260101 + i, 1e-9), reason: 'step $i');
      final results = ok(steps[i]);
      expect(results, hasLength(_bodies.length));

      for (var b = 0; b < _bodies.length; b++) {
        final expected = _swetestDaily[i][b];
        final r = results[b];
        final where = 'step $i body ${_bodies[b]}';
        expect(r.position.errorMessage, isNull, reason: where);
        expect(
          r.position.longitude,
          closeTo(expected[0], _degTol),
          reason: '$where lon',
        );
        expect(
          r.position.latitude,
          closeTo(expected[1], _degTol),
          reason: '$where lat',
        );
        expect(
          r.position.distance,
          closeTo(expected[2], _distTol),
          reason: '$where dist',
        );
        expect(
          r.position.speedLon,
          closeTo(expected[3], _degTol),
          reason: '$where lon speed',
        );
        expect(
          r.position.speedLat,
          closeTo(expected[4], _degTol),
          reason: '$where lat speed',
        );
        expect(
          r.position.speedDist,
          closeTo(expected[5], _distSpeedTol),
          reason: '$where dist speed',
        );
      }
    }
  });

  test('every step equals the single-Moment calculation at that Moment', () {
    // Exact, not close: series mode is the tab's own calculation repeated, so
    // a step must be bit-identical to what the tab shows with the Context set
    // to that Moment. This is the assertion swetest's rounding
    // cannot make.
    final steps = series(rowCount: 30);
    expect(steps, hasLength(30));

    for (var i = 0; i < steps.length; i++) {
      final direct = ok(series(startUt: _jd20260101 + i, rowCount: 1).single);
      final stepped = ok(steps[i]);
      for (var b = 0; b < _bodies.length; b++) {
        final where = 'step $i body ${_bodies[b]}';
        expect(
          stepped[b].position.longitude,
          direct[b].position.longitude,
          reason: '$where lon',
        );
        expect(
          stepped[b].position.latitude,
          direct[b].position.latitude,
          reason: '$where lat',
        );
        expect(
          stepped[b].position.distance,
          direct[b].position.distance,
          reason: '$where dist',
        );
        expect(
          stepped[b].position.speedLon,
          direct[b].position.speedLon,
          reason: '$where lon speed',
        );
        expect(
          stepped[b].position.speedLat,
          direct[b].position.speedLat,
          reason: '$where lat speed',
        );
        expect(
          stepped[b].position.speedDist,
          direct[b].position.speedDist,
          reason: '$where dist speed',
        );
      }
    }
  });

  test('backward series steps back through the calendar', () {
    final steps = series(stepValue: -1, bodies: const [seSun]);

    for (var i = 0; i < steps.length; i++) {
      expect(steps[i].$1.ut, closeTo(_jd20260101 - i, 1e-9), reason: 'step $i');
      final sun = ok(steps[i]).single;
      final expected = _swetestSunBackward[i];
      expect(
        sun.position.longitude,
        closeTo(expected[0], _degTol),
        reason: 'step $i lon',
      );
      expect(
        sun.position.latitude,
        closeTo(expected[1], _degTol),
        reason: 'step $i lat',
      );
      expect(
        sun.position.distance,
        closeTo(expected[2], _distTol),
        reason: 'step $i dist',
      );
      expect(
        sun.position.speedLon,
        closeTo(expected[3], _degTol),
        reason: 'step $i lon speed',
      );
      expect(
        sun.position.speedLat,
        closeTo(expected[4], _degTol),
        reason: 'step $i lat speed',
      );
      expect(
        sun.position.speedDist,
        closeTo(expected[5], _distSpeedTol),
        reason: 'step $i dist speed',
      );
    }
  });

  test('monthly series lands on the calendar date, not a 30.44-day drift', () {
    final steps = series(
      startUt: 2461055.5, // 15.1.2026 00:00 UT
      stepUnit: StepUnit.months,
      rowCount: 4,
      bodies: const [seSun],
    );

    for (var i = 0; i < steps.length; i++) {
      final (expectedJd, expectedLon) = _swetestSunMonthly[i];
      expect(steps[i].$1.ut, closeTo(expectedJd, 1e-9), reason: 'step $i JD');
      expect(
        ok(steps[i]).single.position.longitude,
        closeTo(expectedLon, _degTol),
        reason: 'step $i lon',
      );
    }
  });
}
