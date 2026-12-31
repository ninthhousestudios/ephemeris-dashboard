// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The file-in-use badge says why ephemeris files are missing, and only gives
/// advice that works on the platform (swe-dashboard/183).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/widgets/context_bar/file_in_use_indicator.dart';

import 'support/widget_fixtures.dart';

final _scan = ephemerisScanProvider.overrideWith((ref) async {
  final names = ref.watch(epheBootstrapProvider).webFilenames;
  return EphemerisScan(
    [for (final name in names) parseEpheFilename(name, 484065)!],
    DateTime.utc(2026),
    '/ephe',
  );
});

StagingFailure _failed(String name) =>
    StagingFailure('load $name', 'no connection', filename: name);

EpheBootstrap _state(
  List<String> files, {
  List<StagingFailure> failures = const [],
  bool loading = false,
}) => EpheBootstrap(
  bundledPath: files.isEmpty ? null : '/ephe',
  managedPath: null,
  webFilenames: files,
  failures: failures,
  loading: loading,
);

void main() {
  /// The badge's label and tooltip at 1 January of [year].
  Future<(String, String)> badge(
    WidgetTester tester,
    EpheBootstrap bootstrap, {
    int year = 2026,
    bool isWeb = true,
  }) async {
    await pumpAppWidget(
      tester,
      FileInUseIndicator(isWeb: isWeb),
      size: kDesktop,
      isLight: true,
      overrides: [epheSeedProvider.overrideWithValue(bootstrap), _scan],
    );
    final badge = find.byType(FileInUseIndicator);
    ProviderScope.containerOf(
      tester.element(badge),
    ).read(contextBarProvider.notifier).setJd(gregorianYearStartJd(year));
    await tester.pumpAndSettle();
    final label = tester.widget<Text>(
      find.descendant(of: badge, matching: find.byType(Text)),
    );
    final tooltip = tester.widget<Tooltip>(
      find.descendant(of: badge, matching: find.byType(Tooltip)),
    );
    return (label.data!, tooltip.message!);
  }

  const today = 'sepl_18.se3';
  const older = 'sepl_12.se3';

  testWidgets('web: the file for the date failed to load', (tester) async {
    final (label, tip) = await badge(
      tester,
      _state([older], failures: [_failed(today)]),
    );
    expect(label, 'No Swiss file');
    expect(tip, contains('$today could not be loaded. Reload the page'));
    expect(tip, contains('no connection'));
    expect(tip, isNot(contains('Ephemeris Manager')));
  });

  testWidgets('a failed file for another date leaves the badge alone', (
    tester,
  ) async {
    final (label, tip) = await badge(
      tester,
      _state([today], failures: [_failed(older)]),
    );
    expect(label, today);
    expect(tip, isNot(contains('could not be loaded')));
  });

  testWidgets('web: while files load, a failure is not final', (tester) async {
    final (label, tip) = await badge(
      tester,
      _state([older], failures: [_failed(today)], loading: true),
    );
    expect(label, 'No Swiss file');
    expect(tip, contains('still loading'));
    expect(tip, isNot(contains('Reload')));
  });

  testWidgets('web: a date no file covers', (tester) async {
    final (label, tip) = await badge(tester, _state([today]), year: 1500);
    expect(label, 'No Swiss file');
    expect(tip, contains('web version has no file'));
    expect(tip, isNot(contains('Ephemeris Manager')));
  });

  testWidgets('native: a date no file covers can be fixed by installing', (
    tester,
  ) async {
    final (label, tip) = await badge(
      tester,
      _state([today]),
      year: 1500,
      isWeb: false,
    );
    expect(label, 'No Swiss file');
    expect(tip, contains('install a covering file'));
  });

  testWidgets('web: every file failed', (tester) async {
    final (label, tip) = await badge(
      tester,
      _state([], failures: [_failed('sefstars.txt'), _failed(today)]),
    );
    expect(label, 'Moshier (files failed)');
    expect(tip, contains('Reload the page'));
  });

  testWidgets('native: extraction failed', (tester) async {
    final (label, tip) = await badge(
      tester,
      _state([], failures: const [StagingFailure('assets', 'disk full')]),
      isWeb: false,
    );
    expect(label, 'Moshier (files failed)');
    expect(tip, allOf(contains('Restart the app'), contains('disk full')));
  });

  testWidgets('Moshier stays calm without a planet-file failure', (
    tester,
  ) async {
    final (none, _) = await badge(tester, _state([]));
    expect(none, 'Moshier');
    final (stars, _) = await badge(
      tester,
      _state([], failures: [_failed('sefstars.txt')]),
    );
    expect(stars, 'Moshier');
  });

  testWidgets('web: Moshier until the files have loaded', (tester) async {
    final (label, tip) = await badge(
      tester,
      _state([], failures: [_failed(today)], loading: true),
    );
    expect(label, 'Moshier');
    expect(tip, contains('until the Swiss Ephemeris files have loaded'));
  });
}
