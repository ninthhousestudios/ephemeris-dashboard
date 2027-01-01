// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Comparing an installed JPL file with the published one, from its row in the
/// Ephemeris Manager (swe-dashboard/192).
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/manifest_provider.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/verify.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';
import 'package:swe_dashboard/widgets/ephe_manager/file_row.dart';

import '../support/fake_manifest_source.dart';
import '../support/jpl_file.dart';
import '../support/widget_fixtures.dart';

const _name = 'de441.eph';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('verify_test_'));
  tearDown(() => dir.deleteSync(recursive: true));

  final sound = jplFileBytes();
  final published = sha256.convert(sound).toString();

  String write(String name, List<int> bytes) =>
      (File('${dir.path}/$name')..writeAsBytesSync(bytes)).path;

  /// Damage in the coefficients, which no header check sees.
  Uint8List damaged() => Uint8List.fromList(sound)..[sound.length - 9] ^= 1;

  group('the notifier', () {
    late VerificationsNotifier notifier;
    late List<Map<String, Verification>> states;
    setUp(() {
      notifier = VerificationsNotifier();
      states = [];
      notifier.addListener(states.add);
    });

    test('tells a match from damaged data', () async {
      final good = write(_name, sound);
      final bad = write('de440.eph', damaged());
      await Future.wait([
        notifier.verify(good, sha256: published),
        notifier.verify(bad, sha256: published),
      ]);
      expect(states.last, {
        good: isA<VerifyMatch>(),
        bad: isA<VerifyMismatch>(),
      });
      notifier.dispose();
    });

    test('a file that is gone is an error', () async {
      final path = '${dir.path}/$_name';
      await notifier.verify(path, sha256: published);
      expect(states.last, {path: isA<VerifyError>()});
      notifier.dispose();
    });

    for (final (how, stop) in [
      ('cancel', (VerificationsNotifier n, String path) => n.cancel(path)),
      ('dispose', (VerificationsNotifier n, String path) => n.dispose()),
    ]) {
      test('$how stops it part way, with no result', () async {
        final path = write(_name, Uint8List(64 << 20));
        var stopped = false;
        notifier.addListener((s) {
          if (stopped) return;
          if (s[path] case VerifyRunning(:final progress) when progress > 0) {
            stopped = true;
            // Not from in here: a notifier cannot be disposed by a listener.
            scheduleMicrotask(() => stop(notifier, path));
          }
        });
        await notifier.verify(path, sha256: published);
        expect(stopped, isTrue);
        final seen = states.expand((s) => s.values);
        expect(seen, everyElement(isA<VerifyRunning>()));
        final last = seen.last as VerifyRunning;
        expect(last.progress, lessThan(1));
        if (how == 'cancel') {
          expect(states.last, isEmpty);
          notifier.dispose();
        }
      });
    }

    test('can be started again at once after cancel', () async {
      final path = write(_name, sound);
      final first = notifier.verify(path, sha256: published);
      notifier.cancel(path);
      await Future.wait([first, notifier.verify(path, sha256: published)]);
      expect(states.last, {path: isA<VerifyMatch>()});
      notifier.dispose();
    });
  });

  group('the row', () {
    late ProviderContainer container;

    Future<void> pump(WidgetTester tester, {Size size = kDesktop}) async {
      final scan = (await tester.runAsync(
        () => scanEphemerisDirectory(dir.path),
      ))!;
      await pumpAppWidget(
        tester,
        const EphemerisManagerScreen(),
        size: size,
        isLight: true,
        hostInScrollView: true,
        overrides: [
          epheSeedProvider.overrideWithValue(
            EpheBootstrap(
              bundledPath: dir.path,
              managedPath: dir.path,
              webFilenames: const [],
              failures: const [],
            ),
          ),
          manifestSourceProvider.overrideWithValue(
            FakeManifestSource(
              bundledText: manifestText(
                1,
                files: [
                  {...manifestEntry(_name, sha256: published), 'family': 'jpl'},
                ],
              ),
            ),
          ),
          ephemerisScanProvider.overrideWith((ref) async => scan),
        ],
      );
      container = ProviderScope.containerOf(
        tester.element(find.byType(EphemerisManagerScreen)),
      );
      await tester.pumpAndSettle();
    }

    Finder inRow(String text, {String name = _name}) => find.descendant(
      of: find.widgetWithText(EpheFileRow, name),
      matching: find.textContaining(text),
    );

    Verification? current() =>
        container.read(verificationsProvider)['${dir.path}/$_name'];

    Future<void> verify(WidgetTester tester) async {
      await tester.ensureVisible(inRow('Verify'));
      await tester.runAsync(() async {
        await tester.tap(inRow('Verify'));
        while (current() is VerifyRunning) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      await tester.pumpAndSettle();
    }

    for (final size in [kDesktop, kMobile]) {
      testWidgets('shows a match ($size)', (tester) async {
        write(_name, sound);
        await pump(tester, size: size);
        await verify(tester);
        expect(inRow('Matches the published file'), findsOneWidget);
      });

      testWidgets('shows a mismatch and changes nothing else ($size)', (
        tester,
      ) async {
        write(_name, damaged());
        await pump(tester, size: size);
        container.read(contextBarProvider.notifier)
          ..setEpheSource(EpheSource.jpl)
          ..setJplFilename(_name);
        await tester.pumpAndSettle();
        await verify(tester);
        expect(inRow('Differs from the published file'), findsOneWidget);
        expect(inRow('may be damaged, or a different build'), findsOneWidget);
        expect(inRow('Installed'), findsOneWidget);
        expect(container.read(installedJplFilesProvider), [_name]);
        final chosen = container.read(contextBarProvider);
        expect(chosen.epheSource, EpheSource.jpl);
        expect(chosen.jplFilename, _name);
      });
    }

    testWidgets('shows an error for a file deleted since the scan', (
      tester,
    ) async {
      final path = write(_name, sound);
      await pump(tester);
      File(path).deleteSync();
      await verify(tester);
      expect(inRow('Could not be verified'), findsOneWidget);
    });

    testWidgets('offers Cancel and no Delete while it runs', (tester) async {
      write(_name, sound);
      await pump(tester);
      await tester.ensureVisible(inRow('Verify'));
      // Outside runAsync the other isolate's answer does not arrive.
      await tester.tap(inRow('Verify'));
      await tester.pump();
      expect(inRow('Verifying'), findsOneWidget);
      final row = tester.widget<EpheFileRow>(
        find.widgetWithText(EpheFileRow, _name),
      );
      expect(row.onDelete, isNull);
      await tester.tap(inRow('Cancel'));
      await tester.pumpAndSettle();
      expect(current(), isNull);
      expect(inRow('Verifying'), findsNothing);
      expect(inRow('Verify'), findsOneWidget);
    });

    testWidgets('drops the result on a rescan', (tester) async {
      write(_name, sound);
      await pump(tester);
      await verify(tester);
      expect(current(), isA<VerifyMatch>());
      // What a replaced or deleted file, and the Rescan button, lead to.
      container.read(epheFilesChangedProvider)();
      await tester.pumpAndSettle();
      expect(current(), isNull);
      expect(inRow('Matches'), findsNothing);
    });

    testWidgets('is not offered for a file the manifest does not list', (
      tester,
    ) async {
      write(_name, sound);
      write('de440.eph', sound);
      await pump(tester);
      expect(inRow('Verify'), findsOneWidget);
      expect(inRow('Installed', name: 'de440.eph'), findsOneWidget);
      expect(inRow('Verify', name: 'de440.eph'), findsNothing);
    });
  });
}
