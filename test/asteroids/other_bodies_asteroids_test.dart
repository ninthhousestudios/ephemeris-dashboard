// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_pack.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_pack_provider.dart';
import 'package:swe_dashboard/core/body_selection.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/core/ephe/manifest_provider.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/other_bodies/asteroid_browser.dart';
import 'package:swe_dashboard/tabs/other_bodies/asteroid_note_dialog.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_tab.dart';

import '../support/fake_downloader.dart';
import '../support/fake_manifest_source.dart';
import '../support/widget_fixtures.dart';

final _pack = AsteroidPack.parse(
  asteroidsTsv: 'number\tname\tthemes\n61\tDanaë\tmythgr\n433\tEros\tmythgr\n',
  themesTsv:
      'key\tgroup\tlabel\ttitle\nmythgr\tMythology\tGreek/Roman myth\tGreek\n',
);

/// Danaë, whose file is not installed.
const _danae = BodyResult(
  body: 10061,
  bodyName: 'Danaë',
  position: BodyPosition(
    longitude: 0,
    latitude: 0,
    distance: 0,
    speedLon: 0,
    speedLat: 0,
    speedDist: 0,
    returnFlag: 0,
    errorMessage: 'se00061s.se1 not found',
  ),
);

/// An asteroid the test pack does not name.
const _unnamed = BodyResult(
  body: 10000 + 99999,
  bodyName: '#99999',
  position: BodyPosition(
    longitude: 0,
    latitude: 0,
    distance: 0,
    speedLon: 0,
    speedLat: 0,
    speedDist: 0,
    returnFlag: 0,
  ),
);

const _danaeNote = AsteroidNote(
  number: 61,
  name: 'Danaë',
  discovery: 'Discovered 1860 Sept. 9 by H. Goldschmidt at Paris.',
  discoverySource: 'JPL SBDB',
  naming: 'Mother of Perseus.',
  namingSource: 'Wikipedia, 61 Danaë',
  namingLicence: 'CC-BY-SA-4.0',
  meaning: 'A name meaning "of the Danaans".',
  meaningSource: 'Wikipedia, Danaë (given name)',
);

void main() {
  late FakeDownloader downloader;
  late FakeManifestSource manifests;

  Future<void> pump(
    WidgetTester tester, {
    AsteroidPack? pack,
    List<BodyResult> results = const [],
    AsteroidNote? note,
    int? itemCount,
  }) async {
    downloader = FakeDownloader();
    manifests = FakeManifestSource(
      bundledText: manifestText(
        1,
        asteroidUrlTemplate: 'https://example.org/{subdir}/{filename}',
        files: [
          {
            'filename': 'asteroid_data.zip',
            'family': 'asteroidData',
            'url': 'https://example.org/asteroid_data.zip',
            'sizeBytes': 3482779,
            'sha256': 'b' * 64,
            'itemCount': ?itemCount,
          },
        ],
      ),
    );
    await pumpAppWidget(
      tester,
      const OtherBodiesTab(),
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
          (ref) async => EphemerisScan(const [], DateTime(2026), ''),
        ),
        manifestSourceProvider.overrideWithValue(manifests),
        downloaderProvider.overrideWithValue(downloader),
        asteroidPackProvider.overrideWith((ref) async => pack),
        otherBodiesResultsProvider.overrideWith((ref) => CalcOk(results)),
        asteroidNoteProvider.overrideWith((ref, number) async => note),
      ],
    );
    await tester.pumpAndSettle();
  }

  List<int> selected(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(OtherBodiesTab)),
  ).read(bodySelectionProvider(BodySelection.otherBodies));

  /// Accept the licence notice if it is up, then let the download start. A
  /// running download spins, so from here on nothing settles.
  Future<void> acceptLicence(WidgetTester tester) async {
    // Not pumpAndSettle: once the licence has been seen, the download starts
    // at once.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (find.text('I understand').evaluate().isNotEmpty) {
      await tester.tap(find.text('I understand'));
    }
    await tester.pump();
    await tester.pump();
  }

  Future<void> openNote(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Discovery and naming'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discovery and naming'));
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
  }

  testWidgets('no pack: the note, and showing the tab goes nowhere', (
    tester,
  ) async {
    await pump(tester);
    expect(
      find.text('Search named asteroids by name or theme (3.3 MB)'),
      findsOneWidget,
    );
    expect(find.text('Browse'), findsNothing);
    expect(manifests.fetchCount, 0);
    expect(downloader.requested, isEmpty);
  });

  testWidgets('no pack: the note gives the count when the manifest has it', (
    tester,
  ) async {
    await pump(tester, itemCount: 26664);
    expect(
      find.text('Search 26,664 named asteroids by name or theme (3.3 MB)'),
      findsOneWidget,
    );
    expect(manifests.fetchCount, 0);
  });

  testWidgets('no pack: Download fetches the pack', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Download'));
    await acceptLicence(tester);
    expect(downloader.filenames, ['asteroid_data.zip']);
    expect(downloader.requested.single.subdir, 'asteroids');
  });

  testWidgets('no pack: a number still adds, and fetches its file', (
    tester,
  ) async {
    await pump(tester);
    await enter(tester, '433');
    await acceptLicence(tester);
    expect(selected(tester), contains(10433));
    expect(downloader.filenames, ['se00433s.se1']);
  });

  testWidgets('Ceres, Pallas, Juno and Vesta start no download', (
    tester,
  ) async {
    await pump(tester);
    for (final n in ['1', '2', '3', '4']) {
      await enter(tester, n);
      await tester.pumpAndSettle();
    }
    expect(selected(tester), containsAll([10001, 10002, 10003, 10004]));
    expect(downloader.requested, isEmpty);
    expect(manifests.fetchCount, 0);
  });

  testWidgets('pack: no note; a name suggests, and picking fetches', (
    tester,
  ) async {
    await pump(tester, pack: _pack);
    expect(find.textContaining('Search named asteroids'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'dan');
    await tester.pumpAndSettle();
    expect(find.text('#61'), findsOneWidget);
    await tester.tap(find.text('#61'));
    await acceptLicence(tester);
    expect(selected(tester), contains(10061));
    expect(downloader.filenames, ['se00061s.se1']);
  });

  testWidgets('pack: a name typed in full and submitted is added', (
    tester,
  ) async {
    await pump(tester, pack: _pack);
    await enter(tester, 'eros');
    await acceptLicence(tester);
    expect(selected(tester), contains(10433));
  });

  testWidgets('pack: browse a theme and pick from it', (tester) async {
    await pump(tester, pack: _pack);
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    expect(find.text('Greek/Roman myth (2)'), findsOneWidget);
    expect(find.text('2 asteroids'), findsOneWidget);
    expect(find.byTooltip('File downloads when picked'), findsNWidgets(2));
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Eros')),
    );
    await acceptLicence(tester);
    expect(selected(tester), contains(10433));
    expect(downloader.filenames, ['se00433s.se1']);
  });

  testWidgets('card: progress, then the reason and a retry', (tester) async {
    await pump(tester, pack: _pack, results: [_danae]);
    expect(find.text('Download file'), findsOneWidget);

    await tester.tap(find.text('Download file'));
    await acceptLicence(tester);
    expect(find.text('Downloading the file…'), findsOneWidget);

    downloader.fail('se00061s.se1', const DownloadFailed('HTTP 404'));
    await tester.pumpAndSettle();
    expect(find.text('Download failed: HTTP 404'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await acceptLicence(tester);
    expect(downloader.filenames, ['se00061s.se1', 'se00061s.se1']);
    expect(find.text('Downloading the file…'), findsOneWidget);
  });

  testWidgets('no pack: no note button', (tester) async {
    await pump(tester, results: [_danae]);
    expect(find.text('Discovery and naming'), findsNothing);
  });

  testWidgets('pack: a note button only on the asteroid it names', (
    tester,
  ) async {
    await pump(tester, pack: _pack, results: [_danae, _unnamed]);
    expect(find.text('Discovery and naming'), findsOneWidget);
  });

  testWidgets('note: each text with its source, naming and meaning licensed', (
    tester,
  ) async {
    await pump(tester, pack: _pack, results: [_danae], note: _danaeNote);
    await openNote(tester);
    expect(find.text('(61) Danaë'), findsOneWidget);
    for (final text in [
      _danaeNote.discovery,
      'Source: JPL SBDB',
      _danaeNote.naming,
      'Source: Wikipedia, 61 Danaë',
      ' (from Wikipedia, shortened and edited by Astrodienst)',
      _danaeNote.meaning,
      'Source: Wikipedia, Danaë (given name)',
      ' (from Wikipedia)',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Licence: '), findsNWidgets(2));
    // The CC licence names are links.
    expect(
      find.ancestor(
        of: find.text('CC BY-SA 4.0'),
        matching: find.byType(InkWell),
      ),
      findsNWidgets(2),
    );
  });

  testWidgets('note: none in the pack', (tester) async {
    await pump(tester, pack: _pack, results: [_danae]);
    await openNote(tester);
    expect(
      find.text('The asteroid data pack has no note on this asteroid.'),
      findsOneWidget,
    );
  });

  testWidgets('note: fits at 2x on a phone', (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    await pumpAppWidget(
      tester,
      const AsteroidNoteDialog(number: 61, name: 'Danaë', note: _danaeNote),
      size: kMobile,
      isLight: true,
      textScale: 2.0,
    );
    await tester.pumpAndSettle();
    FlutterError.onError = previous;
    expect(errors, isEmpty);
    expect(find.text(_danaeNote.naming), findsOneWidget);
  });

  testWidgets('browse: the largest theme is built lazily, and fits at 2x', (
    tester,
  ) async {
    final big = AsteroidPack.parse(
      asteroidsTsv: [
        'number\tname\tthemes',
        for (var n = 5; n < 1505; n++) '$n\tAsteroid with a long name $n\tbig',
      ].join('\n'),
      themesTsv: 'key\tgroup\tlabel\ttitle\nbig\tPlaces\tCities\tCities\n',
    );
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    await pumpAppWidget(
      tester,
      AsteroidBrowser(pack: big, onPick: (_) {}),
      size: kMobile,
      isLight: true,
      textScale: 2.0,
    );
    await tester.pumpAndSettle();
    final built = find.byType(ListTile).evaluate().length;
    FlutterError.onError = previous;

    expect(errors, isEmpty);
    expect(find.text('1500 asteroids'), findsOneWidget);
    expect(built, lessThan(60));
  });
}
