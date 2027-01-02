// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// `Dist (rel)` needs `orbitMaxMinTrueDistance`, which costs many times
/// the rest of a body's calculation. It is called only for a card export or a
/// series that shows the quantity (swe-dashboard/197).
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/calculation/body_position.dart';
import 'package:swe_dashboard/core/body_selection.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/calculation/series_settings.dart';
import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/ephemeris.dart';
import 'package:swe_dashboard/core/ephemeris/fake_ephemeris.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';
import 'package:swe_dashboard/core/export_service.dart';
import 'package:swe_dashboard/core/flag_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_tab.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_tab.dart';

import 'support/widget_fixtures.dart';

const _jd = 2461041.5;
const _bodies = [seMars, seJupiter];

/// The real engine, counting the calls in question.
class _CountingEph extends RustEph {
  int orbitCalls = 0;

  @override
  OrbitDistanceResult orbitMaxMinTrueDistance(
    double jdEt,
    int body,
    int flags,
  ) {
    orbitCalls++;
    return super.orbitMaxMinTrueDistance(jdEt, body, flags);
  }
}

class _CountingRunner extends EphemerisRunner {
  final _CountingEph counting = _CountingEph();

  @override
  RustEph get eph => counting;

  @override
  void apply(AppliedGlobals globals) =>
      counting.reconfigure(globals.toEphemerisConfig());

  @override
  void close() {
    counting.close();
    super.close();
  }
}

typedef _Tab = ({
  String id,
  BodySelection selection,
  Widget tab,
  Widget trailing,
  Object? Function(ProviderContainer) card,
  List<List<ExportRow>> Function(ProviderContainer) series,
  List<ExportRow> Function(Ephemeris, {required bool include}) compute,
});

final List<_Tab> _tabs = [
  (
    id: 'planets',
    selection: BodySelection.planetsBodies,
    tab: const PlanetsTab(),
    trailing: const PlanetsFormatTrailing(),
    card: (c) => c.read(planetsResultsProvider),
    series: (c) => [
      for (final (_, o) in c.read(planetsSeriesProvider))
        planetsToExportRows(
          (o as CalcOk<List<BodyResult>>).value,
          DisplayFormat.dms,
        ),
    ],
    compute: (eph, {required include}) => planetsToExportRows(
      computePlanets(
        eph: eph,
        moment: Moment.fromUt(_jd, eph),
        iflag: 0,
        origin: Origin.geocentric,
        bodies: _bodies,
        getName: (b) => '$b',
        geolon: 0,
        geolat: 0,
        geoalt: 0,
        includeRelDist: include,
      ),
      DisplayFormat.dms,
    ),
  ),
  (
    id: 'otherBodies',
    selection: BodySelection.otherBodies,
    tab: const OtherBodiesTab(),
    trailing: const OtherBodiesFormatTrailing(),
    card: (c) => c.read(otherBodiesResultsProvider),
    series: (c) => [
      for (final (_, o) in c.read(otherBodiesSeriesProvider))
        otherBodiesToExportRows(
          (o as CalcOk<List<BodyResult>>).value,
          DisplayFormat.dms,
        ),
    ],
    compute: (eph, {required include}) => otherBodiesToExportRows(
      computeOtherBodies(
        eph: eph,
        moment: Moment.fromUt(_jd, eph),
        iflag: 0,
        origin: Origin.geocentric,
        bodies: _bodies,
        getName: (b) => '$b',
        includeRelDist: include,
      ),
      DisplayFormat.dms,
    ),
  ),
];

List<String> _relValues(List<ExportRow> rows) => [
  for (final row in rows)
    for (final (label, value) in row.fields)
      if (label == relativeDistanceLabel) value,
];

/// The values as the tabs have always calculated them, straight from the
/// engine.
List<String> _expected(ProviderContainer c, Ephemeris eph, double jdUt) {
  final iflag = c.read(flagBarProvider).iflag;
  final moment = Moment.fromUt(jdUt, eph);
  return [
    for (final b in _bodies)
      formatRelativeDistance(
        eph.calcUt(moment.ut, b, iflag | seFlgSpeed).distance,
        eph.orbitMaxMinTrueDistance(moment.et, b, iflag).minDist,
        DisplayFormat.dms,
      ),
  ];
}

void main() {
  late _CountingRunner runner;

  Future<ProviderContainer> open(
    _Tab tab, {
    Map<String, Object> stored = const {},
  }) async {
    SharedPreferences.setMockInitialValues(stored);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
        ephemerisRunnerProvider.overrideWith((ref) {
          runner = _CountingRunner();
          ref.onDispose(runner.close);
          return runner;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.read(contextBarProvider.notifier)
      ..setEpheSource(EpheSource.moshier)
      ..setJd(_jd);
    container.read(bodySelectionProvider(tab.selection).notifier).setAll({
      ..._bodies,
    });
    return container;
  }

  void run(ProviderContainer c, String tabId) {
    requestSeriesRun(c.read, tabId);
    c.read(seriesCalculatingProvider(tabId).notifier).state = false;
  }

  Future<void> pump(WidgetTester tester, ProviderContainer c, Widget child) {
    tester.view
      ..physicalSize = const Size(4000, 2000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }

  for (final tab in _tabs) {
    group(tab.id, () {
      test('the compute asks for the orbit only when told to', () {
        var calls = 0;
        final fake = FakeEphemeris()
          ..onDeltat = ((_) => 0)
          ..onCalcUt = ((_, _, _) => const CalcResult(
            longitude: 10,
            latitude: 1,
            distance: 2,
            longitudeSpeed: 1,
            latitudeSpeed: 0,
            distanceSpeed: 0,
            returnFlag: 0,
          ))
          ..onOrbitMaxMinTrueDistance = (_, _, _) {
            calls++;
            return const OrbitDistanceResult(
              maxDist: 3,
              minDist: 1,
              trueDist: 2,
            );
          };

        expect(_relValues(tab.compute(fake, include: false)), ['', '']);
        expect(calls, 0);
        expect(_relValues(tab.compute(fake, include: true)), [
          '500.000',
          '500.000',
        ]);
        expect(calls, 2);
      });

      test('a card recompute makes no orbit call', () async {
        final c = await open(tab);
        final first = tab.card(c);
        c.read(contextBarProvider.notifier).setJd(_jd + 1);
        expect(tab.card(c), isNot(same(first)));
        expect(runner.counting.orbitCalls, 0);
      });

      testWidgets('a card export has the values, also after a change', (
        tester,
      ) async {
        String? copied;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        List<String> column() {
          final lines = copied!.trim().split('\n');
          final i = lines.first.split('\t').indexOf(relativeDistanceLabel);
          return [for (final l in lines.skip(1)) l.split('\t')[i]];
        }

        final c = await open(tab);
        await pump(tester, c, tab.trailing);
        expect(runner.counting.orbitCalls, 0);

        for (final jd in [_jd, _jd + 100]) {
          c.read(contextBarProvider.notifier).setJd(jd);
          await tester.pumpAndSettle();
          final before = runner.counting.orbitCalls;
          await tester.tap(find.byIcon(Icons.file_download));
          await tester.pumpAndSettle();
          expect(runner.counting.orbitCalls - before, _bodies.length);
          expect(column(), _expected(c, runner.counting, jd));
        }
      });

      test('a series calculates it only while it is selected', () async {
        final c = await open(tab);
        final settings = c.read(seriesSettingsProvider(tab.id).notifier)
          ..setEnabled(true)
          ..setRowCount(3);
        run(c, tab.id);
        expect(tab.series(c), hasLength(3));
        expect(runner.counting.orbitCalls, 0);

        settings.setLabelsVisible([relativeDistanceLabel], true);
        run(c, tab.id);
        final steps = tab.series(c);
        expect(runner.counting.orbitCalls, 3 * _bodies.length);
        for (final (i, rows) in steps.indexed) {
          expect(_relValues(rows), _expected(c, runner.counting, _jd + i));
        }
      });

      testWidgets('its button starts deselected and can be selected', (
        tester,
      ) async {
        final c = await open(tab);
        c.read(seriesSettingsProvider(tab.id).notifier).setEnabled(true);
        await pump(tester, c, tab.tab);
        await tester.pumpAndSettle();

        final chip = find.widgetWithText(FilterChip, relativeDistanceLabel);
        expect(tester.widget<FilterChip>(chip).selected, isFalse);
        expect(find.textContaining(relativeDistanceLabel), findsOneWidget);
        expect(runner.counting.orbitCalls, 0);

        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
        expect(runner.counting.orbitCalls, _bodies.length);
      });

      test(
        'a stored selection is kept, and a reset gives the default',
        () async {
          final c = await open(
            tab,
            stored: {'series_${tab.id}_hidden_labels': <String>[]},
          );
          bool shown() => c
              .read(seriesSettingsProvider(tab.id))
              .showsLabel(relativeDistanceLabel);
          expect(shown(), isTrue);
          c.read(seriesSettingsProvider(tab.id).notifier).reset();
          expect(shown(), isFalse);
        },
      );
    });
  }
}
