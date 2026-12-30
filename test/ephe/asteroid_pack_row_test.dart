// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_pack.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_pack_provider.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/core/ephe/manifest_provider.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';

import '../support/fake_downloader.dart';
import '../support/fake_manifest_source.dart';
import '../support/widget_fixtures.dart';

final _pack = AsteroidPack.parse(
  asteroidsTsv: 'number\tname\tthemes\n61\tDanaë\tmythgr\n',
  themesTsv: 'key\tgroup\tlabel\ttitle\nmythgr\tMythology\tGreek\tGreek\n',
);

void main() {
  late FakeDownloader downloader;

  Future<void> pump(
    WidgetTester tester,
    AsteroidPackStatus status, {
    bool offered = true,
  }) async {
    downloader = FakeDownloader();
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
      size: kDesktop,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...epheManagerOverrides,
        epheSeedProvider.overrideWithValue(
          const EpheBootstrap(
            bundledPath: null,
            managedPath: '/nonexistent/ephe',
            webFilenames: [],
            failures: [],
          ),
        ),
        downloaderProvider.overrideWithValue(downloader),
        manifestSourceProvider.overrideWithValue(
          FakeManifestSource(
            bundledText: manifestText(
              1,
              files: [
                if (offered)
                  {
                    'filename': 'asteroid_data.zip',
                    'family': 'asteroidData',
                    'displayName': 'Asteroid Names and Themes',
                    'url': 'https://example.org/asteroid_data.zip',
                    'sizeBytes': 3482779,
                    'sha256': 'b' * 64,
                  },
              ],
            ),
          ),
        ),
        asteroidPackStatusProvider.overrideWith((ref) async => status),
        asteroidPackProvider.overrideWith(
          (ref) async => status == AsteroidPackStatus.absent ? null : _pack,
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  Finder rowButton(String tooltip) => find.descendant(
    of: find.widgetWithText(ListTile, 'Asteroid Names and Themes'),
    matching: find.byTooltip(tooltip),
  );

  testWidgets('absent: download, then cancel', (tester) async {
    await pump(tester, AsteroidPackStatus.absent);
    expect(find.textContaining('Not installed · 3.3 MB'), findsOneWidget);
    expect(rowButton('Delete'), findsNothing);

    await tester.ensureVisible(rowButton('Download'));
    await tester.tap(rowButton('Download'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand'));
    // A running download spins, so it never settles.
    await tester.pump();
    await tester.pump();
    expect(downloader.requested.single.subdir, 'asteroids');
    expect(downloader.requested.single.sha256, 'b' * 64);

    await tester.tap(rowButton('Cancel'));
    await tester.pumpAndSettle();
    expect(downloader.transfers['asteroid_data.zip']!.isClosed, isTrue);
    expect(rowButton('Download'), findsOneWidget);
  });

  testWidgets('installed: names counted, delete offered, no update', (
    tester,
  ) async {
    await pump(tester, AsteroidPackStatus.installed);
    expect(find.text('1 named asteroids · 1 themes'), findsOneWidget);
    expect(rowButton('Delete'), findsOneWidget);
    expect(rowButton('Update'), findsNothing);
    expect(rowButton('Download'), findsNothing);
  });

  testWidgets('outdated: update offered', (tester) async {
    await pump(tester, AsteroidPackStatus.outdated);
    expect(find.textContaining('Update available'), findsOneWidget);
    await tester.ensureVisible(rowButton('Update'));
    await tester.tap(rowButton('Update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand'));
    // A running download spins, so it never settles.
    await tester.pump();
    await tester.pump();
    expect(downloader.filenames, ['asteroid_data.zip']);
  });

  testWidgets('neither offered nor installed: no row', (tester) async {
    await pump(tester, AsteroidPackStatus.absent, offered: false);
    expect(find.text('Asteroid Names'), findsNothing);
  });
}
