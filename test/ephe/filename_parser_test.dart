// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/types.dart';

void main() {
  group('parseEpheFilename', () {
    test('AD planets chunk sepl_18.se1 → 1800–2400 CE', () {
      final f = parseEpheFilename('sepl_18.se1', 1300000)!;
      expect(f.family, BodyFamily.planets);
      expect(f.startYear, 1800);
      expect(f.endYear, 2400);
      expect(f.startJd, lessThan(f.endJd));
    });

    test('BCE planets chunk seplm06.se1 → years -600 to 0', () {
      final f = parseEpheFilename('seplm06.se1', 1300000)!;
      expect(f.family, BodyFamily.planets);
      expect(f.startYear, -600);
      expect(f.endYear, 0);
    });

    test('BCE chunks meet without a gap, three-digit ones included', () {
      EpheFile f(String name) => parseEpheFilename(name, 1)!;
      expect(f('seplm12.se1').endJd, f('seplm06.se1').startJd);
      expect(f('seplm06.se1').endJd, f('sepl_00.se1').startJd);
      expect(f('seplm102.se1').family, BodyFamily.planets);
      expect(f('seplm102.se1').startYear, -10200);
      expect(f('seplm102.se1').endJd, f('seplm96.se1').startJd);
    });

    test('gregorianYearOf inverts gregorianYearStartJd', () {
      for (final y in [-13000, -401, -400, -1, 0, 1, 1600, 1900, 2026, 17000]) {
        expect(gregorianYearOf(gregorianYearStartJd(y)), y);
        expect(gregorianYearOf(gregorianYearStartJd(y) - 1), y - 1);
      }
    });

    test('.se3 chunks, with 2 and 3 digits, AD and BCE', () {
      void check(String name, int start, int end) {
        final f = parseEpheFilename(name, 1)!;
        expect(f.family, BodyFamily.se3, reason: name);
        expect((f.startYear, f.endYear), (start, end), reason: name);
      }

      check('sepl_18.se3', 1800, 2400);
      check('sepl_168.se3', 16800, 17400);
      check('seplm06.se3', -600, 0);
      check('seplm132.se3', -13200, -12600);
      // The format has no Moon or asteroid files of its own.
      expect(parseEpheFilename('semo_18.se3', 1)!.family, BodyFamily.unknown);
    });

    test('Moon chunk semo_18.se1', () {
      final f = parseEpheFilename('semo_18.se1', 1000)!;
      expect(f.family, BodyFamily.moon);
      expect(f.startYear, 1800);
    });

    test('Asteroids chunk seas_18.se1', () {
      final f = parseEpheFilename('seas_18.se1', 1000)!;
      expect(f.family, BodyFamily.mainAsteroids);
    });

    test('JPL file de431.eph', () {
      final f = parseEpheFilename('de431.eph', 1000)!;
      expect(f.family, BodyFamily.jpl);
    });

    test('JPL file with letter suffix de406e.eph', () {
      final f = parseEpheFilename('de406e.eph', 1000)!;
      expect(f.family, BodyFamily.jpl);
    });

    test('Fixed stars catalog sefstars.txt', () {
      final f = parseEpheFilename('sefstars.txt', 500000)!;
      expect(f.family, BodyFamily.fixedStars);
    });

    test('Asteroid data pack asteroid_data.zip', () {
      final f = parseEpheFilename('asteroid_data.zip', 3482779)!;
      expect(f.family, BodyFamily.asteroidData);
      expect(f.subdir, 'asteroids');
      expect(
        parseEpheFilename('asteroid_data2.zip', 1)!.family,
        BodyFamily.unknown,
      );
    });

    test('Unknown file readme.txt', () {
      final f = parseEpheFilename('readme.txt', 100)!;
      expect(f.family, BodyFamily.unknown);
    });

    test('sizeBytes is preserved', () {
      final f = parseEpheFilename('sepl_18.se1', 424242)!;
      expect(f.sizeBytes, 424242);
    });
  });
}
