// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// What the app does when the files in the ephemeris directory come and go
/// under it (swe-dashboard/185, /189).
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/widgets/context_bar/ephe_source_selector.dart';
import 'package:swe_dashboard/widgets/context_bar/jpl_file_selector.dart';
import 'package:swe_dashboard/widgets/star_search_field.dart';

import '../support/widget_fixtures.dart';

Override _seed(String path) => epheSeedProvider.overrideWithValue(
  EpheBootstrap(
    bundledPath: path,
    managedPath: path,
    webFilenames: const [],
    failures: const [],
  ),
);

EphemerisScan _scanOf(List<String> names) => EphemerisScan(
  [
    for (final name in names)
      parseEpheFilename(
        name,
        484065,
      )!.copyWith(status: EpheFileStatus.installed),
  ],
  DateTime.utc(2026),
  '/drive/ephe',
);

void main() {
  group('the chosen Ephemeris Source', () {
    late EphemerisScan Function() scan;

    Future<ProviderContainer> pump(WidgetTester tester) async {
      await pumpAppWidget(
        tester,
        const EpheSourceSelector(),
        size: kDesktop,
        isLight: true,
        overrides: [
          _seed('/drive/ephe'),
          ephemerisScanProvider.overrideWith((ref) async => scan()),
        ],
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(EpheSourceSelector)),
      );
    }

    final unavailable = find.textContaining('Unavailable');

    for (final (name, broken) in <(String, EphemerisScan Function())>[
      ('empty', () => _scanOf(const [])),
      (
        'unreadable',
        () => throw const FileSystemException('Listing failed', '/drive/ephe'),
      ),
    ]) {
      testWidgets('outlives an $name directory', (tester) async {
        scan = () => _scanOf(['sepl_18.se3']);
        final container = await pump(tester);
        container
            .read(contextBarProvider.notifier)
            .setEpheSource(EpheSource.swissEph);
        await tester.pumpAndSettle();
        expect(unavailable, findsNothing);

        Future<void> rescan(EphemerisScan Function() next) async {
          scan = next;
          container.read(epheFilesChangedProvider)();
          await tester.pumpAndSettle();
        }

        void expectChosen() {
          expect(
            container.read(contextBarProvider).epheSource,
            EpheSource.swissEph,
          );
          expect(
            container.read(sharedPrefsProvider).getString(epheSourcePrefKey),
            EpheSource.swissEph.name,
          );
          expect(find.text(EpheSource.swissEph.label), findsOneWidget);
        }

        await rescan(broken);
        expectChosen();
        expect(unavailable, findsOneWidget);
        final whileBroken = container.read(appliedGlobalsProvider);

        await rescan(() => _scanOf(['sepl_18.se3']));
        expectChosen();
        expect(unavailable, findsNothing);
        // A new config is what makes the engine open the files again.
        final after = container.read(appliedGlobalsProvider);
        expect(after.epheSource, EpheSource.swissEph);
        expect(after, isNot(whileBroken));
      });
    }

    testWidgets('can be changed to Moshier while unavailable', (tester) async {
      scan = () => _scanOf(const []);
      final container = await pump(tester);
      await tester.tap(find.text(EpheSource.swissEph.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(EpheSource.moshier.label).last);
      await tester.pumpAndSettle();
      expect(container.read(contextBarProvider).epheSource, EpheSource.moshier);
      expect(unavailable, findsNothing);
    });
  });

  group('the chosen JPL file', () {
    late List<String> installed;

    Future<ProviderContainer> pump(WidgetTester tester) async {
      await pumpAppWidget(
        tester,
        const JplFileSelector(),
        size: kDesktop,
        isLight: true,
        overrides: [
          _seed('/drive/ephe'),
          ephemerisScanProvider.overrideWith((ref) async => _scanOf(installed)),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(JplFileSelector)),
      );
      container.read(contextBarProvider.notifier).setEpheSource(EpheSource.jpl);
      await tester.pumpAndSettle();
      return container;
    }

    final unavailable = find.textContaining('Unavailable');

    String? stored(ProviderContainer container) =>
        container.read(sharedPrefsProvider).getString('ctx_jpl_filename');

    testWidgets('outlives a directory with another JPL file', (tester) async {
      installed = ['de440.eph', 'de441.eph'];
      final container = await pump(tester);
      container.read(contextBarProvider.notifier).setJplFilename('de441.eph');
      await tester.pumpAndSettle();
      expect(unavailable, findsNothing);

      Future<void> rescan(List<String> next) async {
        installed = next;
        container.read(epheFilesChangedProvider)();
        await tester.pumpAndSettle();
      }

      void expectChosen() {
        expect(container.read(contextBarProvider).jplFilename, 'de441.eph');
        expect(stored(container), 'de441.eph');
        expect(container.read(appliedGlobalsProvider).jplFile, 'de441.eph');
        expect(find.text('de441.eph'), findsOneWidget);
      }

      await rescan(['de440.eph']);
      expectChosen();
      expect(unavailable, findsOneWidget);
      final whileMissing = container.read(appliedGlobalsProvider);

      await rescan(['de440.eph', 'de441.eph']);
      expectChosen();
      expect(unavailable, findsNothing);
      // A new config is what makes the engine open the file again.
      expect(container.read(appliedGlobalsProvider), isNot(whileMissing));
    });

    testWidgets('can be changed while unavailable', (tester) async {
      installed = ['de440.eph'];
      final container = await pump(tester);
      container.read(contextBarProvider.notifier).setJplFilename('de441.eph');
      await tester.pumpAndSettle();
      await tester.tap(find.text('de441.eph'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('de440.eph').last);
      await tester.pumpAndSettle();
      expect(container.read(contextBarProvider).jplFilename, 'de440.eph');
      expect(stored(container), 'de440.eph');
      expect(unavailable, findsNothing);
    });

    testWidgets('when there is none, is the one the engine uses', (
      tester,
    ) async {
      // Not in name order: a directory listing comes in any order.
      installed = ['de441.eph', 'de440.eph'];
      final container = await pump(tester);
      expect(container.read(contextBarProvider).jplFilename, isNull);
      expect(stored(container), isNull);
      expect(container.read(appliedGlobalsProvider).jplFile, 'de440.eph');
      expect(find.text('de440.eph'), findsOneWidget);
      expect(unavailable, findsNothing);
    });
  });

  testWidgets('star suggestions follow sefstars.txt', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ephe_dir_changes');
    addTearDown(() => dir.deleteSync(recursive: true));
    await pumpAppWidget(
      tester,
      StarSearchField(onSelect: (_) {}),
      size: kDesktop,
      isLight: true,
      overrides: [
        _seed(dir.path),
        ephemerisScanProvider.overrideWith((ref) async => _scanOf(const [])),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StarSearchField)),
    );
    await tester.enterText(find.byType(TextField), 'Spi');
    await tester.pumpAndSettle();
    expect(find.text('Spica'), findsNothing);

    File('${dir.path}/sefstars.txt').writeAsStringSync('Spica,alVir,ICRS\n');
    // What a finished download, a drop-in and Rescan all call.
    container.read(epheFilesChangedProvider)();
    await tester.pumpAndSettle();
    expect(find.text('Spica'), findsOneWidget);
  });
}
