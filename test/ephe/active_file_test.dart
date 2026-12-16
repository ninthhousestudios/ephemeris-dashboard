// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/active_file.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';

EpheFile _file({
  required String name,
  required BodyFamily family,
  required double startJd,
  required double endJd,
  EpheFileStatus status = EpheFileStatus.installed,
}) => EpheFile(
  filename: name,
  family: family,
  startJd: startJd,
  endJd: endJd,
  startYear: 0,
  endYear: 0,
  sizeBytes: 1,
  status: status,
);

void main() {
  group('resolveActiveFile', () {
    final scan = EphemerisScan(
      [
        _file(
          name: 'sepl_18.se1',
          family: BodyFamily.planets,
          startJd: 2378496.5,
          endJd: 2597640.5,
        ),
        _file(
          name: 'sepl_12.se1',
          family: BodyFamily.planets,
          startJd: 2159351.5,
          endJd: 2378496.5,
          status: EpheFileStatus.corrupt,
        ),
      ],
      DateTime(2026),
      '/tmp/fake',
    );

    test('an .se3 wins over the .se1 of its block, for all its bodies', () {
      EpheFile file(String name, BodyFamily family, [EpheFileStatus? status]) =>
          _file(
            name: name,
            family: family,
            startJd: 2378496.5,
            endJd: 2597640.5,
            status: status ?? EpheFileStatus.installed,
          );
      EphemerisScan withSe3(EpheFileStatus status) => EphemerisScan(
        [
          file('sepl_18.se1', BodyFamily.planets),
          file('semo_18.se1', BodyFamily.moon),
          file('sepl_18.se3', BodyFamily.se3, status),
        ],
        DateTime(2026),
        '/tmp/fake',
      );
      String? active(EphemerisScan s, BodyFamily f) =>
          resolveActiveFile(s, 2460000, f)?.filename;

      final good = withSe3(EpheFileStatus.installed);
      expect(active(good, BodyFamily.planets), 'sepl_18.se3');
      expect(active(good, BodyFamily.moon), 'sepl_18.se3');
      expect(active(good, BodyFamily.mainAsteroids), 'sepl_18.se3');
      expect(active(good, BodyFamily.jpl), isNull);

      final corrupt = withSe3(EpheFileStatus.corrupt);
      expect(active(corrupt, BodyFamily.moon), 'semo_18.se1');
    });

    test('in-range JD returns the covering file', () {
      final f = resolveActiveFile(scan, 2460000, BodyFamily.planets);
      expect(f, isNotNull);
      expect(f!.filename, 'sepl_18.se1');
    });

    test('out-of-range JD returns null', () {
      final f = resolveActiveFile(scan, 2700000, BodyFamily.planets);
      expect(f, isNull);
    });

    test('wrong family returns null', () {
      final f = resolveActiveFile(scan, 2460000, BodyFamily.moon);
      expect(f, isNull);
    });

    test('corrupt file in range is skipped', () {
      // 1400 CE sits inside sepl_12's range, but that file is corrupt.
      final f = resolveActiveFile(scan, 2232400, BodyFamily.planets);
      expect(f, isNull);
    });

    test('empty scan returns null', () {
      final empty = EphemerisScan(const [], DateTime(2026), '');
      expect(resolveActiveFile(empty, 2460000, BodyFamily.planets), isNull);
    });
  });
}
