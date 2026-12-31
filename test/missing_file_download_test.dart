// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The download offered where a Calculation failed for want of a file
/// (swe-dashboard/152): which errors get one, that showing it stays offline,
/// and that pressing it asks first, then downloads in place.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'package:swe_dashboard/core/ephemeris/fake_ephemeris.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/coordinates/coordinates_provider.dart';
import 'package:swe_dashboard/tabs/coordinates/coordinates_tab.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_provider.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_tab.dart';
import 'package:swe_dashboard/tabs/planetocentric/planetocentric_provider.dart';
import 'package:swe_dashboard/tabs/planetocentric/planetocentric_tab.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_tab.dart';
import 'package:swe_dashboard/widgets/missing_file_download.dart';
import 'package:swisseph_rs/swisseph_rs.dart'
    show CErrorException, EphemerisNotAvailableException;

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
    EpheFileStatus status = EpheFileStatus.installed,
    List<Override> overrides = const [],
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
                  status: status,
                ),
            ],
            DateTime(2026),
            '',
          ),
        ),
        manifestSourceProvider.overrideWithValue(manifests),
        downloaderProvider.overrideWithValue(downloader),
        if (globals != null) appliedGlobalsProvider.overrideWithValue(globals),
        ...overrides,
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

  testWidgets('a damaged file is named, and offered if it can be', (
    tester,
  ) async {
    await pump(
      tester,
      const MissingFileDownload(filenames: {'sepl_24.se3', 'sepl_96.se3'}),
      installed: ['sepl_24.se3', 'sepl_96.se3'],
      status: EpheFileStatus.corrupt,
    );
    expect(find.text('sepl_24.se3 is damaged'), findsOneWidget);
    expect(find.text('sepl_96.se3 is damaged'), findsOneWidget);
    expect(find.text('Download sepl_24.se3'), findsOneWidget);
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

  // swe-dashboard/156: the tabs whose errors are per row, or drawn by hand.
  group('tab error views', () {
    final swiss = _globals(EpheSource.swissEph);
    const missing = EphemerisNotAvailableException('no Sun');

    /// The `.se3` the button should name: the default Context is now, inside
    /// 1800-2400.
    final se3Button = find.text('Download sepl_18.se3');

    HeliacalCalcResult heliacalRow({required bool missingFile}) =>
        HeliacalCalcResult(
          objectName: 'Sirius',
          eventType: seHeliacalRising,
          startVisibleJd: double.nan,
          bestVisibleJd: double.nan,
          endVisibleJd: double.nan,
          error: 'failed',
          missingFile: missingFile,
        );

    testWidgets('Heliacal: a whole-tab error', (tester) async {
      await pump(
        tester,
        const HeliacalTab(),
        globals: swiss,
        overrides: [
          heliacalResultProvider.overrideWithValue(
            const CalcError('failed', missingFile: true),
          ),
        ],
      );
      expect(find.text('Calculation error: failed'), findsOneWidget);
      expect(se3Button, findsOneWidget);
    });

    testWidgets('Heliacal: only a row that lacked data', (tester) async {
      await pump(
        tester,
        const HeliacalTab(),
        globals: swiss,
        overrides: [
          heliacalResultProvider.overrideWithValue(
            CalcOk([
              heliacalRow(missingFile: true),
              heliacalRow(missingFile: false),
            ]),
          ),
        ],
      );
      expect(se3Button, findsOneWidget);
    });

    testWidgets('Coordinates: the JPL file', (tester) async {
      await pump(
        tester,
        const CoordinatesTab(),
        globals: _globals(EpheSource.jpl, jplFile: 'de441.eph'),
        overrides: [
          azAltResultProvider.overrideWithValue(
            const CalcError('failed', missingFile: true),
          ),
        ],
      );
      expect(find.text('Download de441.eph'), findsWidgets);
    });

    for (final target in const [
      RiseSetTarget.body(seMoon),
      RiseSetTarget.star('Sirius'),
    ]) {
      testWidgets('Rise/Set: once for ${target.label}', (tester) async {
        await pump(
          tester,
          const RiseSetTab(),
          globals: swiss,
          overrides: [
            riseSetResultProvider.overrideWithValue(
              CalcOk([
                RiseSetGroupResult(
                  target: target,
                  result: const RiseSetResult(riseError: 'x', setError: 'x'),
                ),
              ]),
            ),
          ],
        );
        expect(se3Button, findsOneWidget);
      });
    }

    testWidgets(
      'Rise/Set: a polar day with the file installed offers nothing',
      (tester) async {
        await pump(
          tester,
          const RiseSetTab(),
          globals: swiss,
          installed: ['sepl_18.se3'],
          overrides: [
            riseSetResultProvider.overrideWithValue(
              const CalcOk([
                RiseSetGroupResult(
                  target: RiseSetTarget.body(seSun),
                  result: RiseSetResult(riseError: 'circumpolar'),
                ),
              ]),
            ),
          ],
        );
        expect(find.byType(OutlinedButton), findsNothing);
      },
    );

    List<PlanetoCentricResult> planetocentric(SweException error) =>
        computePlanetocentric(
          eph: FakeEphemeris()..onCalcPctr = (_, _, _, _) => throw error,
          jdEt: 2461041.5,
          iflag: seFlgSwiEph,
          centerBody: seJupiter,
          centerName: 'Jupiter',
          targetBodies: const [9401],
          getName: (b) => 'Body $b',
        );

    testWidgets("Planetocentric: the body's file and the center's", (
      tester,
    ) async {
      await pump(
        tester,
        const PlanetoCentricTab(),
        globals: swiss,
        overrides: [
          planetocentricResultsProvider.overrideWithValue(
            CalcOk(planetocentric(missing)),
          ),
        ],
      );
      expect(find.text('no Sun'), findsOneWidget);
      expect(find.text('Download 2 files'), findsOneWidget);
    });

    test('Planetocentric: a refusal still fails the whole Calculation', () {
      expect(
        () => planetocentric(const CErrorException('not supported')),
        throwsA(isA<CErrorException>()),
      );
    });

    test('Heliacal: the row takes the kind from the exception', () {
      HeliacalCalcResult run(Exception error) => computeHeliacal(
        eph: FakeEphemeris()
          ..onHeliacalUt =
              ((
                _, {
                required geolon,
                required geolat,
                geoalt = 0,
                required atmo,
                required observer,
                required objectName,
                required typeEvent,
                flags = 0,
              }) => throw error),
        jdUt: 2461041.5,
        targets: const ['Venus'],
        typeEvent: seHeliacalRising,
        geolon: 0,
        geolat: 0,
        geoalt: 0,
        atmo: const AtmoConditions(
          pressure: 1013.25,
          temperature: 25,
          humidity: 50,
          extinction: 0.2,
        ),
        observer: const ObserverConditions(
          age: 36,
          snellenRatio: 1,
          monoNoBino: 1,
          telescopeMag: 0,
          telescopeDia: 0,
          transmission: 0,
        ),
        epheflag: seFlgSwiEph,
      ).single;
      expect(run(missing).missingFile, isTrue);
      expect(run(const CErrorException('x')).missingFile, isFalse);
      expect(run(const FormatException('x')).missingFile, isFalse);
    });
  });
}
