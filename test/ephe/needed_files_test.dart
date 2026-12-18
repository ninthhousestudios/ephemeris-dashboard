// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/needed_files.dart';
import 'package:swe_dashboard/core/swe_constants.dart';

/// Mid-year in proleptic Gregorian [year], clear of any block edge.
double _midYear(int year) => gregorianYearStartJd(year) + 182;

/// 1 Jan 2026, 00:00 UT.
const double _jd2026 = 2461041.5;

void main() {
  group('se3FilenameFor', () {
    test('AD blocks', () {
      expect(se3FilenameFor(_jd2026), 'sepl_18.se3');
      expect(se3FilenameFor(_midYear(0)), 'sepl_00.se3');
      expect(se3FilenameFor(_midYear(599)), 'sepl_00.se3');
      expect(se3FilenameFor(_midYear(600)), 'sepl_06.se3');
      expect(se3FilenameFor(_midYear(5000)), 'sepl_48.se3');
      expect(se3FilenameFor(_midYear(10800)), 'sepl_108.se3');
    });

    test('BCE blocks count from the block start', () {
      expect(se3FilenameFor(_midYear(-1)), 'seplm06.se3');
      expect(se3FilenameFor(_midYear(-600)), 'seplm06.se3');
      expect(se3FilenameFor(_midYear(-601)), 'seplm12.se3');
      expect(se3FilenameFor(_midYear(-13000)), 'seplm132.se3');
    });

    test('the edges of a block fall on the year the parser gives it', () {
      // The name round-trips through the parser to the block it names.
      for (final year in [-13200, -600, 0, 1800, 2400]) {
        final name = se3FilenameFor(gregorianYearStartJd(year))!;
        expect(parseEpheFilename(name, 0)?.startYear, year, reason: name);
      }
    });

    test('no file for a Moment that could not be computed', () {
      expect(se3FilenameFor(double.nan), isNull);
    });
  });

  group('neededFileForBody', () {
    test('planets and the Moon read the .se3 under Swiss only', () {
      for (final body in [seSun, seMoon, sePluto, seEarth, seTrueNode]) {
        expect(
          neededFileForBody(body, _jd2026, EpheSource.swissEph),
          'sepl_18.se3',
          reason: 'body $body',
        );
        expect(neededFileForBody(body, _jd2026, EpheSource.moshier), isNull);
        expect(neededFileForBody(body, _jd2026, EpheSource.jpl), isNull);
      }
    });

    test('Chiron to Vesta read the .se3 whatever the source', () {
      for (final source in EpheSource.values) {
        expect(neededFileForBody(seChiron, _jd2026, source), 'sepl_18.se3');
        expect(neededFileForBody(seVesta, _jd2026, source), 'sepl_18.se3');
      }
    });

    test('mean node and mean apogee read nothing', () {
      expect(neededFileForBody(seMeanNode, _jd2026, EpheSource.swissEph), null);
      expect(neededFileForBody(seMeanApog, _jd2026, EpheSource.swissEph), null);
    });

    test('a numbered asteroid reads its own file whatever the source', () {
      for (final source in EpheSource.values) {
        expect(
          neededFileForBody(seAstOffset + 433, _jd2026, source),
          'se00433s.se1',
        );
        expect(
          neededFileForBody(seAstOffset + 123456, _jd2026, source),
          's123456s.se1',
        );
      }
    });

    test('MPC 1–4 are in the .se3', () {
      expect(
        neededFileForBody(seAstOffset + 1, _jd2026, EpheSource.moshier),
        'sepl_18.se3',
      );
    });

    test('a comet names its file; the manifest decides if it is offered', () {
      expect(
        neededFileForBody(seAstOffset + 999044, _jd2026, EpheSource.swissEph),
        's999044s.se1',
      );
    });

    test('a planetary moon reads its sat/ file whatever the source', () {
      for (final source in EpheSource.values) {
        expect(neededFileForBody(9401, _jd2026, source), 'sepm9401.se1');
        expect(neededFileForBody(9599, _jd2026, source), 'sepm9599.se1');
      }
    });

    test('fictitious bodies read nothing', () {
      expect(neededFileForBody(40, _jd2026, EpheSource.swissEph), isNull);
    });
  });

  group('neededFilesForCalculation', () {
    test('JPL: the JPL file, whatever the Moment', () {
      expect(
        neededFilesForCalculation(double.nan, EpheSource.jpl, 'de441.eph'),
        {'de441.eph'},
      );
      expect(neededJplFile(EpheSource.jpl, 'de440.eph'), 'de440.eph');
      expect(neededJplFile(EpheSource.swissEph, 'de440.eph'), isNull);
    });

    test('Swiss: the .se3 for the Moment', () {
      expect(
        neededFilesForCalculation(_jd2026, EpheSource.swissEph, 'de441.eph'),
        {'sepl_18.se3'},
      );
    });

    test('Moshier: nothing, with no body to blame', () {
      expect(
        neededFilesForCalculation(_jd2026, EpheSource.moshier, null),
        isEmpty,
      );
    });
  });
}
