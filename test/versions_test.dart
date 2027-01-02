// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Versions written by hand in more than one place, checked against the file
/// that decides them. Each of these had gone stale unnoticed by v2.2.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/astro_model_relevance.dart';
import 'package:swe_dashboard/tabs/config/config_tab.dart';

String _firstMatch(String path, String pattern) {
  final match = RegExp(
    pattern,
    multiLine: true,
  ).firstMatch(File(path).readAsStringSync());
  return match?.group(1) ?? fail('$path has no match for $pattern');
}

void main() {
  final appVersion = _firstMatch('pubspec.yaml', r'^version: ([\d.]+)\+\d+');

  final lockedSwissephRs = _firstMatch(
    'pubspec.lock',
    r'^  swisseph_rs:\r?\n(?:    .*\r?\n)*?    version: "([^"]+)"',
  );

  test('the About tab names the swisseph_rs release in pubspec.lock', () {
    expect(swissephRsVersion, lockedSwissephRs);
  });

  test('the model relevance rules were checked against the swisseph_rs '
      'release in pubspec.lock', () {
    expect(
      modelRelevanceCheckedVersion,
      lockedSwissephRs,
      reason:
          'lib/core/astro_model_relevance.dart copies how the engine chooses '
          'its models. In the swisseph-rs repository, diff these files from '
          'the commit named on modelRelevanceCheckedVersion to the one the new '
          'package pins in rust/Cargo.toml: deltat/mod.rs, sidereal_time.rs, '
          'precession.rs, obliquity.rs, nutation/mod.rs, bias.rs, calc.rs, '
          'context.rs, eclipse.rs, nodaps.rs, constants.rs, math.rs. Correct '
          'any rule that changed, then update the constant and its commit.',
    );
  });

  test('the Windows installer has the app version', () {
    expect(
      _firstMatch(
        'installer/ephemeris-dashboard.iss',
        r'#define MyAppVersion "([^"]+)"',
      ),
      appVersion,
    );
  });

  test('the newest CHANGELOG release is the app version', () {
    expect(_firstMatch('CHANGELOG.md', r'^## \[(\d[^\]]*)\]'), appVersion);
  });
}
