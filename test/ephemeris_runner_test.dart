// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/context_state.dart' show EpheSource;
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';

void main() {
  late EphemerisRunner runner;

  setUp(() {
    runner = EphemerisRunner();
  });

  tearDown(() {
    runner.close();
  });

  group('apply configures engine', () {
    test('apply with sidereal globals produces sidereal results', () {
      const tropical = AppliedGlobals(
        ephePath: null,
        epheSource: EpheSource.moshier,
        sidMode: null,
        userAyanT0: 0,
        userAyanValue: 0,
        topo: null,
        jplFile: null,
      );
      const sidereal = AppliedGlobals(
        ephePath: null,
        epheSource: EpheSource.moshier,
        sidMode: 1,
        userAyanT0: 0,
        userAyanValue: 0,
        topo: null,
        jplFile: null,
      );

      runner.apply(tropical);
      final tropResult = runner.eph.calcUt(2460412.5, seSun, seFlgSpeed);

      runner.apply(sidereal);
      final sidResult = runner.eph.calcUt(
        2460412.5,
        seSun,
        seFlgSpeed | seFlgSidereal,
      );

      expect(tropResult.longitude, isNot(equals(sidResult.longitude)));
    });

    test('apply skips reconfigure when globals unchanged', () {
      const globals = AppliedGlobals(
        ephePath: null,
        epheSource: EpheSource.moshier,
        sidMode: null,
        userAyanT0: 0,
        userAyanValue: 0,
        topo: null,
        jplFile: null,
      );

      runner.apply(globals);
      final engineBefore = runner.eph.engine;
      runner.apply(globals);
      expect(identical(runner.eph.engine, engineBefore), isTrue);
    });
  });

  group('exposes RustEph', () {
    test('eph returns RustEph', () {
      expect(runner.eph, isA<RustEph>());
    });
  });

  test('a new epheFilesRevision makes the engine see new files', () {
    final dir = Directory.systemTemp.createTempSync('runner_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    // The geocentric Sun also needs the Moon, for the Earth's own position.
    void install(String chunk) {
      for (final name in ['sepl_$chunk.se1', 'semo_$chunk.se1']) {
        File('assets/ephe/$name').copySync('${dir.path}/$name');
      }
    }

    install('18');

    AppliedGlobals globals(int revision) => AppliedGlobals(
      ephePath: dir.path,
      epheSource: EpheSource.swissEph,
      sidMode: null,
      userAyanT0: 0,
      userAyanValue: 0,
      topo: null,
      jplFile: null,
      epheFilesRevision: revision,
    );
    // 1 Jan 1500, which only the 12 chunks cover.
    double sun() => runner.eph.calcUt(2268932.5, seSun, seFlgSwiEph).longitude;

    runner.apply(globals(0));
    expect(sun, throwsA(anything));

    install('12');
    runner.apply(globals(0));
    expect(sun, throwsA(anything), reason: 'files are listed at creation');

    runner.apply(globals(1));
    expect(sun(), inInclusiveRange(0, 360));
  });

  group('integration: calc values', () {
    test('values match a direct engine calculation', () {
      const globals = AppliedGlobals(
        ephePath: null,
        epheSource: EpheSource.moshier,
        sidMode: null,
        userAyanT0: 0,
        userAyanValue: 0,
        topo: null,
        jplFile: null,
      );

      runner.apply(globals);
      // The ephe flag must match the Moshier config. This used to request
      // SEFLG_SWIEPH and pass only because pre-SE3 engines silently fell back
      // to Moshier; SE3 errors instead (swe-dashboard/123). App code cannot
      // produce the mismatch — ephe bits come only from the Locked Flags.
      final traced = runner.eph.calcUt(
        2460412.5,
        seSun,
        seFlgMosEph | seFlgSpeed,
      );

      final direct = RustEph();
      try {
        final expected = direct.calcUt(
          2460412.5,
          seSun,
          seFlgMosEph | seFlgSpeed,
        );
        expect(traced.longitude, equals(expected.longitude));
        expect(traced.latitude, equals(expected.latitude));
        expect(traced.distance, equals(expected.distance));
      } finally {
        direct.close();
      }
    });
  });
}
