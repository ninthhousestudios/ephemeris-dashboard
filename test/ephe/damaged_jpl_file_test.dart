// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// A damaged JPL file is marked as such, named where it is chosen, and fails
/// Calculations only while JPL is the Ephemeris Source (swe-dashboard/191).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/jpl_header.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_tab.dart';
import 'package:swe_dashboard/widgets/context_bar/ephe_source_selector.dart';
import 'package:swe_dashboard/widgets/context_bar/file_in_use_indicator.dart';
import 'package:swe_dashboard/widgets/context_bar/jpl_file_selector.dart';

import '../support/jpl_file.dart';
import '../support/widget_fixtures.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('damaged_jpl_test_'));
  tearDown(() => dir.deleteSync(recursive: true));

  void install(String name, {bool damaged = false}) {
    final bytes = jplFileBytes();
    File(
      '${dir.path}/$name',
    ).writeAsBytesSync(damaged ? bytes.sublist(0, bytes.length - 1) : bytes);
  }

  Map<String, EpheFileStatus> statuses(EphemerisScan scan) => {
    for (final f in scan.files) f.filename: f.status,
  };

  test('the scan marks it corrupt', () async {
    install('de440.eph');
    install('de441.eph', damaged: true);
    File('${dir.path}/de431.eph').writeAsBytesSync(Uint8List(5000));
    expect(statuses(await scanEphemerisDirectory(dir.path)), {
      'de440.eph': EpheFileStatus.installed,
      'de441.eph': EpheFileStatus.corrupt,
      'de431.eph': EpheFileStatus.corrupt,
    });
  });

  test('the header check agrees with the engine', () {
    final file = File('${dir.path}/de441.eph');
    var sound = 0;
    void check(String what, List<int> bytes) {
      file.writeAsBytesSync(bytes);
      var refused = false;
      final engine = RustEph();
      try {
        engine.reconfigure(
          AppliedGlobals(
            ephePath: dir.path,
            epheSource: EpheSource.jpl,
            sidMode: null,
            userAyanT0: 0,
            userAyanValue: 0,
            topo: null,
            jplFile: 'de441.eph',
          ).toEphemerisConfig(),
        );
      } on Exception {
        refused = true;
      } finally {
        engine.close();
      }
      if (!refused) sound++;
      expect(readJplSpan(file) == null, refused, reason: what);
    }

    for (final order in [Endian.little, Endian.big]) {
      final original = jplFileBytes(order);
      check('$order intact', original);
      expect(sound, 1, reason: 'or this test shows nothing');
      check('$order one record more', [...original, ...Uint8List(8144)]);
      expect(sound, 2);
      for (final length in [0, 300, 2660, 2700, original.length - 1]) {
        check('$order cut to $length', original.sublist(0, length));
      }
      for (var at = jplSpanOffset; at < 2860; at++) {
        for (final mask in [0x01, 0x80, 0xFF]) {
          check('$order byte $at ^ $mask', [...original]..[at] ^= mask);
        }
      }
      // Table entries: absent bodies, and counts out of range.
      for (var entry = 0; entry < 40; entry++) {
        for (final value in [0, -1, 1, 19, 1001, 0x7FFFFFFF]) {
          final data = Uint8List.fromList(original);
          ByteData.sublistView(
            data,
          ).setInt32(jplTableOffset + 4 * entry, value, order);
          check('$order entry $entry = $value', data);
        }
      }
      sound = 0;
    }
  });

  group('the app', () {
    late ProviderContainer container;

    Future<void> pump(WidgetTester tester, {String? chosen}) async {
      final scan = (await tester.runAsync(
        () => scanEphemerisDirectory(dir.path),
      ))!;
      await pumpAppWidget(
        tester,
        const Column(
          children: [
            EpheSourceSelector(),
            JplFileSelector(),
            FileInUseIndicator(),
            PlanetsTab(),
          ],
        ),
        size: kDesktop,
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
          ephemerisScanProvider.overrideWith((ref) async => scan),
        ],
      );
      container = ProviderScope.containerOf(
        tester.element(find.byType(JplFileSelector)),
      );
      final context = container.read(contextBarProvider.notifier);
      context.setEpheSource(EpheSource.jpl);
      if (chosen != null) context.setJplFilename(chosen);
      await tester.pumpAndSettle();
    }

    String badgeTooltip(WidgetTester tester) => tester
        .widget<Tooltip>(
          find.descendant(
            of: find.byType(FileInUseIndicator),
            matching: find.byType(Tooltip),
          ),
        )
        .message!;

    void expectNamedAsDamaged(WidgetTester tester) {
      expect(
        find.descendant(
          of: find.byType(JplFileSelector),
          matching: find.text('de441.eph'),
        ),
        findsOneWidget,
      );
      expect(find.text('Unavailable: file is damaged'), findsOneWidget);
      expect(badgeTooltip(tester), contains('de441.eph is damaged'));
      expect(container.read(planetsResultsProvider), isA<CalcError<Object?>>());
      expect(
        find.descendant(
          of: find.byType(PlanetsTab),
          matching: find.text('de441.eph is damaged'),
        ),
        findsOneWidget,
      );
    }

    for (final others in [
      <String>[],
      ['de440.eph'],
    ]) {
      testWidgets('names the chosen file, beside $others', (tester) async {
        others.forEach(install);
        install('de441.eph', damaged: true);
        await pump(tester, chosen: 'de441.eph');
        expectNamedAsDamaged(tester);
        final context = container.read(contextBarProvider);
        expect(context.epheSource, EpheSource.jpl);
        expect(context.jplFilename, 'de441.eph');
        expect(
          container.read(sharedPrefsProvider).getString('ctx_jpl_filename'),
          'de441.eph',
        );
      });
    }

    testWidgets('names the only file when none is chosen', (tester) async {
      install('de441.eph', damaged: true);
      await pump(tester);
      expectNamedAsDamaged(tester);
      expect(container.read(contextBarProvider).jplFilename, isNull);
    });

    testWidgets('uses a sound file when none is chosen', (tester) async {
      install('de440.eph', damaged: true);
      install('de441.eph');
      await pump(tester);
      expect(container.read(appliedGlobalsProvider).jplFile, 'de441.eph');
      expect(find.textContaining('damaged'), findsNothing);
    });

    testWidgets('calculates from the other sources', (tester) async {
      File('assets/ephe/sepl_18.se3').copySync('${dir.path}/sepl_18.se3');
      install('de441.eph', damaged: true);
      await pump(tester, chosen: 'de441.eph');
      for (final source in [EpheSource.swissEph, EpheSource.moshier]) {
        container.read(contextBarProvider.notifier).setEpheSource(source);
        await tester.pumpAndSettle();
        final outcome = container.read(planetsResultsProvider);
        expect(outcome, isA<CalcOk<List<BodyResult>>>());
        final planets = (outcome as CalcOk<List<BodyResult>>).value;
        expect(planets, isNotEmpty);
        for (final planet in planets) {
          expect(planet.position.longitude, inInclusiveRange(0, 360));
        }
        expect(find.textContaining('damaged'), findsNothing);
      }
    });
  });
}
