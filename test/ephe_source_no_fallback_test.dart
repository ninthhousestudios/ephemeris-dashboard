// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Pins the SE3 contract (swe-dashboard/123): a Swiss or JPL Ephemeris Source
/// whose file is missing or does not cover the Moment produces an **error
/// row**, never a Moshier answer. Pre-SE3 engines silently fell back to
/// Moshier, which made the selected source a lie; the app keeps Moshier /
/// Swiss / JPL as distinct choices and must not reintroduce that fallback.
///
/// Driven from the Context (`epheSource`) through the Locked Flags and the
/// runner's applied config to the Planets tab's own compute, so the ephe bits
/// are the ones the app would actually send.
@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/flag_state.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';

/// 1 Jan 2026, 00:00 UT — inside `assets/ephe` coverage.
const double _jdCovered = 2461041.5;

/// ~7000 CE: past the last staged file (`sepl_48.se1`, 4800–5400 CE) but
/// inside DE431's range, so only file coverage — not the theory — is missing.
const double _jdUncovered = 4277000.5;

void main() {
  late EphemerisRunner runner;

  setUp(() => runner = EphemerisRunner());
  tearDown(() => runner.close());

  List<BodyResult> planetsFor(
    EpheSource source,
    double jd, {
    String? ephePath,
    String? jplFile,
  }) {
    runner.apply(
      AppliedGlobals(
        ephePath: ephePath,
        epheSource: source,
        sidMode: null,
        userAyanT0: 0,
        userAyanValue: 0,
        topo: null,
        jplFile: jplFile,
      ),
    );
    final iflag = FlagBarState.lockedFlagsFrom(
      ContextBarState(utcOffset: 0, jdUt: jd, epheSource: source),
    );
    return computePlanets(
      eph: runner.eph,
      moment: Moment.fromUt(jd, runner.eph),
      iflag: iflag,
      origin: Origin.geocentric,
      bodies: const [seSun, seMoon],
      getName: (body) => 'Body $body',
      geolon: 0,
      geolat: 0,
      geoalt: 0,
    );
  }

  void expectErrorRows(List<BodyResult> rows) {
    for (final r in rows) {
      expect(r.position.errorMessage, isNotNull, reason: 'body ${r.body}');
      expect(r.position.longitude, isNaN, reason: 'body ${r.body}');
    }
  }

  test('Swiss inside staged coverage answers (control)', () {
    final rows = planetsFor(
      EpheSource.swissEph,
      _jdCovered,
      ephePath: 'assets/ephe',
    );
    for (final r in rows) {
      expect(r.position.errorMessage, isNull, reason: 'body ${r.body}');
    }
  });

  test('Swiss with no ephemeris files errors, not Moshier', () {
    final empty = Directory.systemTemp.createTempSync('no_ephe_');
    addTearDown(() => empty.deleteSync(recursive: true));
    expectErrorRows(
      planetsFor(EpheSource.swissEph, _jdCovered, ephePath: empty.path),
    );
  });

  test('Swiss at a Moment no staged file covers errors, not Moshier', () {
    expectErrorRows(
      planetsFor(EpheSource.swissEph, _jdUncovered, ephePath: 'assets/ephe'),
    );
  });

  // A missing JPL file fails at engine construction, not per body: `apply`
  // throws, and `_runTabCalc` / `_runTabCalcSeries` (run_tab_calc.dart) turn
  // that SweException into a CalcError for the whole card or series.
  test('JPL with a missing file throws at apply, never answers', () {
    final empty = Directory.systemTemp.createTempSync('no_jpl_');
    addTearDown(() => empty.deleteSync(recursive: true));
    expect(
      () => planetsFor(
        EpheSource.jpl,
        _jdCovered,
        ephePath: empty.path,
        jplFile: 'de441.eph',
      ),
      throwsA(isA<SweException>()),
    );
  });

  test('JPL with no file chosen errors, never answers', () {
    final empty = Directory.systemTemp.createTempSync('no_jpl_');
    addTearDown(() => empty.deleteSync(recursive: true));
    List<BodyResult> run() =>
        planetsFor(EpheSource.jpl, _jdCovered, ephePath: empty.path);
    try {
      expectErrorRows(run());
    } on SweException {
      // Equally acceptable: rejected at apply, surfaced as a CalcError.
    }
  });
}
