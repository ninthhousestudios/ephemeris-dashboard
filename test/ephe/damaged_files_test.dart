// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/context_state.dart' show EpheSource;
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/se_header.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/ephe_stand_in.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';
import 'package:swe_dashboard/core/swe_constants.dart';

const _sedna = 90377;
const _jd2000 = 2451545.0;
const _jd1500 = 2268932.5; // in the 12 chunk only

void main() {
  late Directory dir;
  late EphemerisRunner runner;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('damaged_files_test_');
    runner = EphemerisRunner();
  });
  tearDown(() {
    runner.close();
    dir.deleteSync(recursive: true);
  });

  File installChunk(String name) =>
      File('assets/ephe/$name').copySync('${dir.path}/$name');

  File installSedna() {
    Directory('${dir.path}/ast90').createSync();
    return File(
      'test/fixtures/se90377s.se1',
    ).copySync('${dir.path}/ast90/se90377s.se1');
  }

  /// Flips a byte of the header's text, which only its checksum notices.
  void damage(File file) {
    final bytes = file.readAsBytesSync();
    bytes[20] ^= 0x01;
    file.writeAsBytesSync(bytes);
  }

  AppliedGlobals globals({
    List<int> asteroids = const [],
    EpheSource source = EpheSource.swissEph,
    int revision = 0,
  }) => AppliedGlobals(
    ephePath: dir.path,
    epheSource: source,
    sidMode: null,
    userAyanT0: 0,
    userAyanValue: 0,
    topo: null,
    jplFile: null,
    asteroidNumbers: asteroids,
    epheFilesRevision: revision,
  );

  double longitude(int body, [double jd = _jd2000, int flag = seFlgSwiEph]) =>
      runner.eph.calcUt(jd, body, flag).longitude;

  test('a damaged asteroid fails alone', () {
    installChunk('sepl_18.se3');
    final sedna = installSedna();
    runner.apply(globals(asteroids: [_sedna]));
    final good = longitude(seAstOffset + _sedna);

    damage(sedna);
    runner.apply(globals(asteroids: [_sedna], revision: 1));
    expect(longitude(seSun), inInclusiveRange(0, 360));
    expect(longitude(seChiron), inInclusiveRange(0, 360));
    expect(() => longitude(seAstOffset + _sedna), throwsA(isException));

    installSedna();
    runner.apply(globals(asteroids: [_sedna], revision: 2));
    expect(longitude(seAstOffset + _sedna), good);
  });

  test('a moon is not taken for the asteroid of the same number', () {
    installChunk('sepl_18.se3');
    damage(installChunk('sepl_12.se3'));
    Directory('${dir.path}/sat').createSync();
    File('${dir.path}/sat/sepm9401.se1').writeAsStringSync('SWISSEPH');
    const shared = AppliedGlobals(
      ephePath: null,
      epheSource: EpheSource.moshier,
      sidMode: null,
      userAyanT0: 0,
      userAyanValue: 0,
      topo: null,
      jplFile: null,
    );
    final g = shared.withFiles(
      ephePath: dir.path,
      jplFile: null,
      asteroidNumbers: const [9401],
      planetMoonNumbers: const [9401],
    );
    final standIn = EpheStandIn.forDamageIn(g)!;
    addTearDown(standIn.dispose);
    expect(standIn.adapt(g).asteroidNumbers, [9401]);
    expect(standIn.adapt(g).planetMoonNumbers, isEmpty);
  });

  test('a damaged chunk fails only the dates it covers', () {
    installChunk('sepl_18.se3');
    installSedna();
    damage(installChunk('sepl_12.se3'));

    runner.apply(globals(asteroids: [_sedna]));
    expect(longitude(seSun), inInclusiveRange(0, 360));
    expect(longitude(seAstOffset + _sedna), inInclusiveRange(0, 360));
    expect(() => longitude(seSun, _jd1500), throwsA(isException));
  });

  test('a damaged .se1 the .se3 replaces costs nothing', () {
    installChunk('sepl_18.se3');
    damage(installChunk('sepl_18.se3').copySync('${dir.path}/semo_18.se1'));
    runner.apply(globals());
    expect(longitude(seMoon), inInclusiveRange(0, 360));
  });

  test('Moshier calculates beside a damaged chunk', () {
    damage(installChunk('sepl_18.se3'));
    runner.apply(globals(source: EpheSource.moshier));
    expect(longitude(seSun, _jd2000, seFlgMosEph), inInclusiveRange(0, 360));
  });

  test('the scan marks files whose header does not parse corrupt', () async {
    installChunk('sepl_18.se3');
    damage(installChunk('sepl_12.se3'));
    damage(installSedna());
    final short = installChunk('sepl_24.se3');
    short.writeAsBytesSync(
      Uint8List.sublistView(short.readAsBytesSync(), 0, 100000),
    );

    final scan = await scanEphemerisDirectory(dir.path);
    expect(
      {for (final f in scan.files) f.filename: f.status},
      {
        'sepl_18.se3': EpheFileStatus.installed,
        'sepl_12.se3': EpheFileStatus.corrupt,
        'sepl_24.se3': EpheFileStatus.corrupt,
        'se90377s.se1': EpheFileStatus.corrupt,
      },
    );
  });

  test('the header check agrees with the engine', () {
    runner.apply(globals(source: EpheSource.moshier));
    for (final (path, install) in [
      ('ast90/se90377s.se1', installSedna),
      ('sepl_18.se3', () => installChunk('sepl_18.se3')),
    ]) {
      final original = install().readAsBytesSync();
      final file = File('${dir.path}/$path');
      void check(String what, List<int> bytes) {
        file.writeAsBytesSync(bytes);
        var refused = false;
        final engine = RustEph();
        try {
          engine.reconfigure(
            globals(
              source: EpheSource.moshier,
              asteroids: [if (path.startsWith('ast')) _sedna],
            ).toEphemerisConfig(),
          );
        } on Exception {
          refused = true;
        } finally {
          engine.close();
        }
        expect(isSwissEphFileDamaged(file), refused, reason: '$path $what');
      }

      check('intact', original);
      for (final length in [0, 5, 300, original.length - 1]) {
        check('cut to $length', original.sublist(0, length));
      }
      // Past the magic, which the engine does not look at.
      for (var at = 9; at < 900; at += 7) {
        check('byte $at', [...original]..[at] ^= 0xFF);
      }
      file.deleteSync();
    }
  });
}
