// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Versions written by hand in more than one place, checked against the file
/// that decides them. Each of these had gone stale unnoticed by v2.2.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

  test('the About tab names the swisseph_rs release in pubspec.lock', () {
    expect(
      swissephRsVersion,
      _firstMatch(
        'pubspec.lock',
        r'^  swisseph_rs:\r?\n(?:    .*\r?\n)*?    version: "([^"]+)"',
      ),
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
