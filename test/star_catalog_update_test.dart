// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/sefstars_file.dart';
import 'package:swe_dashboard/core/ephe/star_catalog_update.dart';

const _vega = 'Vega,alfLyr,ICRS,18,36,56.3,+38,47,01.3,200,286,-20,130,0.03\n';
const _oldVega = 'Vega,alLyr,ICRS,18,36,56.0,+38,47,01.0,200,286,-20,130,0\n';
const _wega = 'Wega,alfLyr,ICRS,18,36,56.3,+38,47,01.3,200,286,-20,130,0.03\n';
const _spica = 'Spica,alfVir,ICRS,13,25,11.5,-11,09,40.7,-42,-30,1,12,0.97\n';
const _mine =
    '#0# M39, my cluster\n'
    'My Cluster,M39,ICRS,21,31,33.4,+48,14,49,-7.3,-19.5,-5.2,3.3,0\n';

String _merge(String existing, {String bundled = '# v2\n$_vega$_wega$_spica'}) {
  final merged = mergeStarCatalog(
    bundled: bundled,
    existing: existing,
    retired: '# v1\n$_oldVega',
  );
  expect(
    mergeStarCatalog(
      bundled: bundled,
      existing: merged,
      retired: '# v1\n$_oldVega',
    ),
    merged,
    reason: 'the merge runs on every launch, so it must be idempotent',
  );
  return merged;
}

void main() {
  group('mergeStarCatalog', () {
    const bundled = '# v2\n$_vega$_wega$_spica';

    test('an untouched older file becomes the bundled one', () {
      expect(_merge('# v1\n$_oldVega'), bundled);
      expect(_merge('# v1\r\n${_oldVega.trim()}\r\n'), bundled);
      expect(_merge(''), bundled);
    });

    test('added stars survive with their comment', () {
      expect(_merge('# v1\n$_oldVega$_mine'), '$bundled$_mine');
    });

    test('an edited star keeps its edit, in place', () {
      final edited = _vega.replaceFirst('0.03', '0.05');
      expect(
        _merge('# v1\n# mine\n$edited'),
        '# v2\n# mine\n$edited$_wega$_spica',
      );
    });

    test('a name the user gave another star stays on that star', () {
      final taken = _mine.replaceFirst('My Cluster,', 'Spica,');
      expect(_merge('# v1\n$_oldVega$taken'), '# v2\n$_vega$_wega$taken');
    });

    test('an edited nameless line replaces its bundled counterpart', () {
      const line = ',109Vir,ICRS,14,46,14.9,+01,53,34.3,-116,-21,-6,25,3.72\n';
      final edited = line.replaceFirst('3.72', '3.80');
      expect(_merge(edited, bundled: '$_vega$line'), '$_vega$edited');
    });
  });

  group('the shipped catalogue', () {
    final bundled = File('assets/ephe/sefstars.txt').readAsStringSync();
    final retired = File(retiredLinesAsset).readAsStringSync();

    test('changes only together with retired-lines.txt', () {
      expect(
        sha256.convert(utf8.encode(bundled)).toString(),
        'c2f0462b4adfacae4594cbe6cae94e368a7ebdca30eeb80fd145f96968ce7f16',
        reason:
            'Replace sefstars.txt with tool/update_star_catalog.dart, which '
            'records dropped lines, and then update this hash.',
      );
    });

    test('has no prefix-order violations and knows Polaris', () {
      expect(prefixOrderViolations(bundled), isEmpty);
      expect(bundled, contains('\nPolaris,alfUMi,'));
    });

    test('keeps names that earlier releases resolved', () {
      expect(bundled, contains('\nalfVir,alfVir,'));
      expect(bundled, contains('\n62Sgr,62Sgr,'));
      expect(bundled, contains('\ncSgr,cSgr,'));
    });

    test('merges the user\'s stars and nothing else', () {
      final old = '$retired$_mine';
      final merged = mergeStarCatalog(
        bundled: bundled,
        existing: old,
        retired: retired,
      );
      expect(prefixOrderViolations(merged), isEmpty);
      expect(merged.split('\n')..sort(), '$bundled$_mine'.split('\n')..sort());
    });
  });

  group('updateStarCatalogFile', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('star_catalog_'));
    tearDown(() => tmp.deleteSync(recursive: true));

    bool update() => updateStarCatalogFile(
      tmp.path,
      bundled: '# v2\n$_vega',
      retired: '# v1\n$_oldVega',
    );

    test('creates, then leaves a current file alone', () {
      final file = File('${tmp.path}/sefstars.txt');
      expect(update(), isTrue);
      expect(file.readAsStringSync(), '# v2\n$_vega');
      expect(update(), isFalse);
      expect(File('${file.path}.tmp').existsSync(), isFalse);
    });

    test('never writes through a symlink', () {
      final shared = File('${tmp.path}/shared.txt')
        ..writeAsStringSync('# v1\n$_oldVega');
      Link('${tmp.path}/sefstars.txt').createSync(shared.path);
      expect(update(), isFalse);
      expect(shared.readAsStringSync(), '# v1\n$_oldVega');
    }, testOn: '!windows');
  });
}
