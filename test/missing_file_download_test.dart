// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The download offered where a Calculation failed for want of a file
/// (swe-dashboard/152): which errors get one, that showing it stays offline,
/// and that pressing it asks first, then downloads in place.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/core/ephe/manifest_provider.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/widgets/missing_file_download.dart';

import 'support/fake_downloader.dart';
import 'support/fake_manifest_source.dart';
import 'support/widget_fixtures.dart';

const _gb = 1024 * 1024 * 1024;

AppliedGlobals _globals(EpheSource source, {String? jplFile}) => AppliedGlobals(
  ephePath: null,
  epheSource: source,
  sidMode: null,
  userAyanT0: 0,
  userAyanValue: 0,
  topo: null,
  jplFile: jplFile,
);

void main() {
  late FakeDownloader downloader;
  late FakeManifestSource manifests;

  Future<void> pump(
    WidgetTester tester,
    Widget widget, {
    AppliedGlobals? globals,
    List<String> installed = const [],
  }) async {
    downloader = FakeDownloader();
    manifests = FakeManifestSource(
      bundledText: manifestText(
        1,
        asteroidUrlTemplate: 'https://example.org/{subdir}/{filename}',
        files: [
          manifestEntry('sepl_18.se3'),
          manifestEntry('sepl_24.se3'),
          {
            'filename': 'sepm9401.se1',
            'family': 'satellite',
            'subdir': 'sat',
            'url': 'https://example.org/sepm9401.se1',
            'sizeBytes': 10,
            'sha256': 'a' * 64,
          },
          {
            'filename': 'de441.eph',
            'family': 'jpl',
            'url': 'https://example.org/de441.eph',
            'sizeBytes': 3 * _gb,
            'sha256': 'a' * 64,
          },
        ],
      ),
    );
    await pumpAppWidget(
      tester,
      widget,
      size: kDesktop,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        epheSeedProvider.overrideWithValue(
          const EpheBootstrap(
            bundledPath: null,
            managedPath: '/nonexistent/ephe',
            webFilenames: [],
            failures: [],
          ),
        ),
        ephemerisScanProvider.overrideWith(
          (ref) async => EphemerisScan(
            [
              for (final f in installed)
                EpheFile(
                  filename: f,
                  family: BodyFamily.se3,
                  startJd: 0,
                  endJd: 0,
                  startYear: 0,
                  endYear: 0,
                  sizeBytes: 1,
                  status: EpheFileStatus.installed,
                ),
            ],
            DateTime(2026),
            '',
          ),
        ),
        manifestSourceProvider.overrideWithValue(manifests),
        downloaderProvider.overrideWithValue(downloader),
        if (globals != null) appliedGlobalsProvider.overrideWithValue(globals),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// Accept the licence notice, then let the download start. A running
  /// download spins, so from here on nothing settles.
  Future<void> acceptLicence(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (find.text('I understand').evaluate().isNotEmpty) {
      await tester.tap(find.text('I understand'));
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a missing file is offered, and showing it stays offline', (
    tester,
  ) async {
    await pump(tester, const MissingFileDownload(filenames: {'sepl_24.se3'}));
    expect(find.text('Download sepl_24.se3'), findsOneWidget);
    expect(manifests.fetchCount, 0);
  });

  testWidgets('an installed file, or one the manifest lacks, is not', (
    tester,
  ) async {
    await pump(
      tester,
      const MissingFileDownload(filenames: {'sepl_18.se3', 'sepl_96.se3'}),
      installed: ['sepl_18.se3'],
    );
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('press: licence, then the download in place with cancel', (
    tester,
  ) async {
    await pump(tester, const MissingFileDownload(filenames: {'sepl_24.se3'}));
    await tester.tap(find.text('Download sepl_24.se3'));
    await acceptLicence(tester);
    expect(downloader.filenames, ['sepl_24.se3']);
    expect(find.text('Downloading sepl_24.se3'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Download sepl_24.se3'), findsOneWidget);
  });

  testWidgets('several files go together, queued, and cancel together', (
    tester,
  ) async {
    await pump(
      tester,
      const MissingFileDownload(
        filenames: {'sepl_24.se3', 'sepl_18.se3', 'sepm9401.se1'},
      ),
    );
    await tester.tap(find.text('Download 3 files'));
    await acceptLicence(tester);
    expect(downloader.filenames, ['sepl_18.se3']);
    expect(find.text('Downloading sepl_18.se3 (+2 more)'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(downloader.filenames, ['sepl_18.se3']);
    expect(find.text('Download 3 files'), findsOneWidget);
  });

  group('whole-Calculation error', () {
    testWidgets('JPL: the JPL file, after the large-file confirmation', (
      tester,
    ) async {
      await pump(
        tester,
        const CalcErrorView(
          CalcError<void>('file not found: de441.eph', missingFile: true),
        ),
        globals: _globals(EpheSource.jpl, jplFile: 'de441.eph'),
      );
      expect(find.text('Download de441.eph'), findsOneWidget);

      await tester.tap(find.text('Download de441.eph'));
      await acceptLicence(tester);
      expect(find.textContaining('Download de441.eph —'), findsOneWidget);
      expect(downloader.filenames, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Download'));
      await tester.pump();
      await tester.pump();
      expect(downloader.filenames, ['de441.eph']);
    });

    testWidgets('an error not for want of data offers nothing', (tester) async {
      await pump(
        tester,
        const CalcErrorView(CalcError<void>('invalid house system')),
        globals: _globals(EpheSource.jpl, jplFile: 'de441.eph'),
      );
      expect(find.text('Calculation error: invalid house system'), findsOne);
      expect(find.byType(OutlinedButton), findsNothing);
    });

    testWidgets('Moshier offers nothing: no body to blame', (tester) async {
      await pump(
        tester,
        const CalcErrorView(CalcError<void>('x', missingFile: true)),
        globals: _globals(EpheSource.moshier),
      );
      expect(find.byType(OutlinedButton), findsNothing);
    });
  });

  testWidgets('a planetary moon row offers its sat/ file', (tester) async {
    await pump(
      tester,
      const BodyFileDownload(body: 9401),
      globals: _globals(EpheSource.swissEph),
    );
    expect(find.text('Download sepm9401.se1'), findsOneWidget);
  });
}
