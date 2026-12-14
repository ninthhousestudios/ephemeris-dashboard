// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/sefstars_file.dart';

const _australis =
    '#0# sigOct\n'
    'Polaris Australis,sigOct,ICRS,21,08,46.8,-88,57,23.4,25.75,4.98,11.9,11.61,5.42\n';
const _polaris =
    '#0# alfUMi\n'
    'Polaris,alfUMi,ICRS,02,31,49.1,+89,15,50.8,44.48,-11.85,-16.42,7.54,2.02\n';
const _vega =
    'Vega,alfLyr,ICRS,18,36,56.3,+38,47,01.3,200.94,286.23,-20.6,130.23,0.03\n';

/// The star each name resolves to under exact, first-line-wins lookup.
Map<String, String> _resolution(String content) {
  final out = <String, String>{};
  for (final line in content.split('\n').where(isStarDataLine)) {
    final fields = line.split(',');
    final name = starNameKey(fields[0].trim());
    if (name.isNotEmpty) out.putIfAbsent(name, () => fields[1].trim());
  }
  return out;
}

void main() {
  test('a short name is placed before another star\'s longer one', () {
    const existing = '# header\n$_vega$_australis';
    final out = appendToSefstars(existing, [_polaris]);
    expect(out, '# header\n$_vega$_polaris$_australis');
    expect(prefixOrderViolations(out), isEmpty);
  });

  test('an add that keeps the order is a plain append', () {
    expect(
      appendToSefstars('# header\n\n$_polaris', [_australis]),
      '# header\n\n$_polaris$_australis',
    );
  });

  test('a missing trailing newline is supplied', () {
    expect(appendToSefstars(_vega.trimRight(), [_polaris]), '$_vega$_polaris');
    expect(appendToSefstars('', [_polaris]), _polaris);
  });

  test('two stars owning prefixes of each other fall back to an append', () {
    const a =
        'Foo,a,ICRS,1,0,0,+10,0,0,0,0,0,0,1\n'
        'Barbar,a,ICRS,1,0,0,+10,0,0,0,0,0,0,1\n';
    const b =
        'Bar,b,ICRS,9,0,0,+10,0,0,0,0,0,0,1\n'
        'Foofoo,b,ICRS,9,0,0,+10,0,0,0,0,0,0,1\n';
    expect(fixPrefixOrder('$a$b'), isNull);
    expect(appendToSefstars(a, [b]), '$a$b');
  });

  test('exact duplicates are not violations', () {
    const text =
        'Dabih,betCap,ICRS,20,21,0,-14,46,52,0,0,0,0,3\n'
        'Dabih,bet01Cap,ICRS,20,21,0,-14,46,52,0,0,0,0,3\n';
    expect(prefixOrderViolations(text), isEmpty);
  });

  test('two records of the same star are not violations', () {
    const text =
        'Gamma Leonis 01,gam01Leo,ICRS,10,19,58.427,+19,50,28.53,0,0,0,0,1.98\n'
        'Gamma Leonis,gamLeo,ICRS,10,19,58.35056,+19,50,29.3468,0,0,0,0,0\n';
    expect(prefixOrderViolations(text), isEmpty);
  });

  test('reordering the bundled catalogue leaves every name on its star', () {
    final before = File('assets/ephe/sefstars.txt').readAsStringSync();
    final after = appendToSefstars(before, const []);
    expect(prefixOrderViolations(after), isEmpty);
    expect(_resolution(after), _resolution(before));
    expect(
      (after.split('\n')..sort()),
      (before.split('\n')..sort()),
      reason: 'lines may move but never change',
    );
  });
}
