// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The JPL Horizons approximation flag on a real JPL file, the only source on
/// which the engine reads it (swe-dashboard/138).
///
/// Skipped when there is no `de441.eph` (2.6 GB, not committed). Looked for in
/// the directory named by `SWE_JPL_DIR`, else in the sibling `swisseph-rs`
/// checkout.
@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/astro_models.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';

const _jplFile = 'de441.eph';
final _jplDir = Platform.environment['SWE_JPL_DIR'] ?? '../swisseph-rs/ephe';

const _year1900 = 2415020.5;
const _year2026 = 2461041.5;

void main() {
  final skip = File('$_jplDir/$_jplFile').existsSync()
      ? null
      : 'no $_jplFile in $_jplDir (set SWE_JPL_DIR)';

  late EphemerisRunner runner;
  setUp(() => runner = EphemerisRunner());
  tearDown(() => runner.close());

  BodyResult mars(int flags, double jd, {JplHoraMode? mode}) {
    runner.apply(
      AppliedGlobals(
        ephePath: _jplDir,
        epheSource: EpheSource.jpl,
        sidMode: null,
        userAyanT0: 0,
        userAyanValue: 0,
        topo: null,
        jplFile: _jplFile,
        astroModels: AstroModelSettings(jplhoraMode: mode),
      ),
    );
    final row = computePlanets(
      eph: runner.eph,
      moment: Moment.fromUt(jd, runner.eph),
      iflag: seFlgJplEph | flags,
      origin: Origin.geocentric,
      bodies: const [seMars],
      getName: (_) => 'Mars',
      geolon: -86.0086,
      geolat: 40.0456,
      geoalt: 0,
      includeHorizontal: true,
    ).single;
    expect(row.position.errorMessage, isNull);
    return row;
  }

  test('V3 moves a planet before 1962', () {
    final shift =
        (mars(
                  seFlgJplHorApprox,
                  _year1900,
                  mode: JplHoraMode.v3,
                ).position.longitude -
                mars(0, _year1900, mode: JplHoraMode.v3).position.longitude)
            .abs() *
        3600;
    expect(shift, inExclusiveRange(0.001, 5));
  }, skip: skip);

  test('a sidereal position ignores the flag', () {
    expect(
      mars(seFlgSidereal | seFlgJplHorApprox, _year1900).position.longitude,
      mars(seFlgSidereal, _year1900).position.longitude,
    );
  }, skip: skip);

  // The sidereal rows are the sharp ones: the frame-of-date calc strips the
  // sidereal bit, which is what kept the engine from reading this one.
  for (final (name, frame) in const [
    ('ecliptic', 0),
    ('equatorial', seFlgEquatorial),
    ('sidereal', seFlgSidereal),
    ('sidereal equatorial', seFlgSidereal | seFlgEquatorial),
  ]) {
    for (final jd in const [_year1900, _year2026]) {
      test('$name at $jd: the flag leaves the horizontal frame alone', () {
        final off = mars(frame, jd).position.horizontal;
        final on = mars(frame | seFlgJplHorApprox, jd).position.horizontal;
        expect(off.hasValue, isTrue);
        expect(on.azimuth, closeTo(off.azimuth, 1e-9));
        expect(on.trueAltitude, closeTo(off.trueAltitude, 1e-9));
        expect(on.meridianDistance, closeTo(off.meridianDistance, 1e-9));
      }, skip: skip);
    }
  }
}
