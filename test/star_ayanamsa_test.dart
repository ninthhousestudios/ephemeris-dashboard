// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// User-defined ayanamshas anchored to a star (swe-dashboard/144), on the real
/// engine with the ephemeris files this app ships.
///
/// The reference method is Alois Treindl's (swisseph mailing list, 2026-12-16):
/// take the star's tropical longitude with SEFLG_NONUT, subtract the target,
/// and set that as SE_SIDM_USER at that very instant, again for every date.
@Tags(['integration'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/ayanamsa_catalog.dart';
import 'package:swe_dashboard/core/calc_context.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/calculation/obliquity.dart';
import 'package:swe_dashboard/core/calculation/run_tab_calc.dart';
import 'package:swe_dashboard/core/calculation/series_settings.dart';
import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/core/ephemeris/fake_ephemeris.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/ephemeris/star_anchor.dart';
import 'package:swe_dashboard/core/flag_provider.dart';
import 'package:swe_dashboard/core/output_clock.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/core/swe_utils.dart';
import 'package:swe_dashboard/core/user_ayanamsa.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/tabs/ayanamsa/ayanamsa_provider.dart';
import 'package:swe_dashboard/tabs/coordinates/coordinates_provider.dart';
import 'package:swe_dashboard/tabs/crossings/crossings_provider.dart';
import 'package:swe_dashboard/tabs/dates/dates_provider.dart';
import 'package:swe_dashboard/tabs/differential/differential_provider.dart';
import 'package:swe_dashboard/tabs/eclipses/eclipses_provider.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_provider.dart';
import 'package:swe_dashboard/tabs/houses/houses_provider.dart';
import 'package:swe_dashboard/tabs/phenomena/phenomena_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_provider.dart';

const _base = AppliedGlobals(
  ephePath: 'assets/ephe',
  epheSource: EpheSource.swissEph,
  sidMode: null,
  userAyanT0: 0,
  userAyanValue: 0,
  topo: null,
  jplFile: null,
);

const _spica = StarAnchor(star: 'Spica', longitude: 180);
const _regulus = StarAnchor(star: 'Regulus', longitude: 120);
const _alrescha = StarAnchor(star: 'Al Rescha', longitude: 359.98333);

const _j2000 = 2451545.0;
const _siderealFlags = seFlgSwiEph | seFlgSpeed | seFlgSidereal;

double _arc(double a, double b) => ((a - b + 540) % 360 - 180).abs();

void main() {
  late EphemerisRunner runner;

  setUp(() {
    runner = EphemerisRunner();
    addTearDown(runner.close);
  });

  double ayanamsa(StarAnchor anchor, double jd) {
    runner.applyAt(_base.withStarAnchor(anchor, flags: 0), jd);
    return runner.eph.getAyanamsaUt(jd);
  }

  /// Without nutation, as the mailing-list values are. The app shows every
  /// ayanamsha with nutation, which is what the engine reports by default.
  double meanAyanamsa(StarAnchor anchor, double jd) {
    runner.applyAt(_base.withStarAnchor(anchor, flags: 0), jd);
    return runner.eph.getAyanamsaExUt(jd, seFlgSwiEph | seFlgNoNut).ayanamsa;
  }

  group('ayanamsha value', () {
    test('Spica at 180° is the built-in True Citra, 1900-2100', () {
      final citra = _base.withSidMode(seSidmTrueCitra);
      // Stepped off the year, so that every season's aberration is sampled.
      for (var jd = 2415020.5; jd < 2488070; jd += 1500.3) {
        runner.apply(citra);
        final builtIn = runner.eph.getAyanamsaUt(jd);
        final builtInSun = runner.eph.calcUt(jd, seSun, _siderealFlags);
        expect(_arc(ayanamsa(_spica, jd), builtIn) * 3600, lessThan(0.0001));
        // A nutated position too, not only the ayanamsha itself.
        final sun = runner.eph.calcUt(jd, seSun, _siderealFlags);
        expect(
          _arc(sun.longitude, builtInSun.longitude) * 3600,
          lessThan(0.0001),
        );
      }
    });

    // The published values are rounded to 6 decimals and their JDs to 5, so
    // 6e-7° (0.002") is agreement to the last printed digit.
    for (final (chart, jd, regulus, alrescha) in const [
      ('Jung', 2406096.28766, 28.094332, 27.655031),
      ('Regensburg', 2433347.84375, 29.141975, 28.693960),
      ('Manhattan', 2446518.12014, 29.642322, 29.197405),
      ('Paris', 2446595.06250, 29.638571, 29.202250),
    ]) {
      test('mailing-list reference values: $chart', () {
        expect(meanAyanamsa(_regulus, jd), closeTo(regulus, 6e-7));
        expect(meanAyanamsa(_alrescha, jd), closeTo(alrescha, 6e-7));
      });
    }

    test('the star stands at its longitude, whatever is left out of its '
        'apparent position', () {
      for (final flag in [0, seFlgTruePos, seFlgNoAberr, seFlgNoGdefl]) {
        final globals = AppliedGlobals(
          ephePath: _base.ephePath,
          epheSource: _base.epheSource,
          sidMode: seSidmUser,
          userAyanT0: 0,
          userAyanValue: 0,
          starAnchor: _regulus,
          starAnchorFlags: flag,
          topo: null,
          jplFile: null,
        );
        runner.applyAt(globals, _j2000);
        final star = runner.eph.fixstar2Ut(
          'Regulus',
          _j2000,
          _siderealFlags | flag,
        );
        expect(_arc(star.longitude, 120) * 3600, lessThan(0.0001));
      }
    });

    test('an unknown star throws', () {
      const anchor = StarAnchor(star: 'No Such Star', longitude: 0);
      expect(
        () => runner.applyAt(_base.withStarAnchor(anchor, flags: 0), _j2000),
        throwsA(isA<SweException>()),
      );
    });

    test('the engine cannot be configured from an unresolved anchor', () {
      expect(
        () => runner.apply(_base.withStarAnchor(_spica, flags: 0)),
        throwsStateError,
      );
    });

    test('work that reads only ΔT needs neither a Moment nor a star that can '
        'be found', () {
      runner.apply(_base);
      final deltaT = runner.eph.deltat(_j2000);
      const unknown = StarAnchor(star: 'No Such Star', longitude: 0);
      for (final anchor in [_spica, unknown]) {
        runner.applyForDeltaT(_base.withStarAnchor(anchor, flags: 0));
        expect(runner.eph.deltat(_j2000), deltaT);
      }
    });

    test('configuring for ΔT keeps an ayanamsha that needs no Moment', () {
      final citra = _base.withSidMode(seSidmTrueCitra);
      runner.apply(citra);
      final expected = runner.eph.getAyanamsaUt(_j2000);
      runner.apply(_base);
      runner.applyForDeltaT(citra);
      expect(runner.eph.getAyanamsaUt(_j2000), expected);
    });
  });

  group('crossings', () {
    final globals = _base.withStarAnchor(_regulus, flags: 0);
    void anchorAt(double jd) => runner.applyAt(globals, jd);

    double cross(
      CrossingType type,
      double startJd, {
      int dir = 1,
      int body = seSaturn,
      double target = 100,
    }) {
      anchorAt(startJd);
      return computeCrossing(
        eph: runner.eph,
        swe: SweUtils(runner),
        jdUt: startJd,
        iflag: _siderealFlags,
        type: type,
        longitude: target,
        helioBody: body,
        dir: dir,
        helioBodyName: 'body',
        view: ClockView.ut,
        anchorAt: anchorAt,
      ).crossingJd;
    }

    // Tolerance: 0.01", ten times the engine's own crossing precision.
    const toleranceArcsec = 0.01;

    for (final (name, type, body, period) in const [
      ('Sun', CrossingType.sunCross, seSun, 365.0),
      ('Moon', CrossingType.moonCross, seMoon, 27.0),
      ('helio Mercury', CrossingType.helioCross, seMercury, 88.0),
      ('helio Mars', CrossingType.helioCross, seMars, 687.0),
      ('helio Saturn', CrossingType.helioCross, seSaturn, 10759.0),
      ('helio Pluto', CrossingType.helioCross, sePluto, 90560.0),
    ]) {
      final flags =
          _siderealFlags | (type == CrossingType.helioCross ? seFlgHelCtr : 0);

      // Pluto is near 250° at J2000, so its crossings there stay inside the
      // bundled files in both directions.
      final target = body == sePluto ? 250.0 : 100.0;

      for (final dir in [1, -1]) {
        test('$name, dir $dir: the body is on the target in the zodiac '
            'anchored at the crossing', () {
          final jd = cross(type, _j2000, dir: dir, body: body, target: target);
          expect(jd, dir == 1 ? greaterThan(_j2000) : lessThan(_j2000));
          expect((jd - _j2000).abs(), lessThan(period * 1.2));
          anchorAt(jd);
          final lon = runner.eph.calcUt(jd, body, flags).longitude;
          expect(_arc(lon, target) * 3600, lessThan(toleranceArcsec));
        });
      }

      test('$name: one event, whichever Moment the search starts from', () {
        final event = cross(type, _j2000, body: body, target: target);
        for (final fraction in [0.002, 0.05, 0.2]) {
          final offset = period * fraction;
          expect(
            cross(type, event - offset, body: body, target: target),
            closeTo(event, 2e-6),
            reason: 'forward from $offset days before',
          );
          expect(
            cross(type, event + offset, dir: -1, body: body, target: target),
            closeTo(event, 2e-6),
            reason: 'backward from $offset days after',
          );
        }
      });
    }

    test('the starting anchor alone would have been visibly wrong', () {
      final settled = cross(
        CrossingType.helioCross,
        _j2000,
        body: sePluto,
        target: 250,
      );
      anchorAt(_j2000);
      final unsettled = runner.eph.helioCrossUt(
        sePluto,
        250,
        _j2000,
        _siderealFlags,
        1,
      );
      expect((settled - unsettled).abs(), greaterThan(0.01));
    });

    for (final dir in [1, -1]) {
      test('Moon node, dir $dir: longitude is in the zodiac of the event', () {
        anchorAt(_j2000);
        final r = computeCrossing(
          eph: runner.eph,
          swe: SweUtils(runner),
          jdUt: _j2000,
          iflag: _siderealFlags,
          type: CrossingType.moonNode,
          longitude: 0,
          helioBody: seMars,
          dir: dir,
          helioBodyName: 'Mars',
          view: ClockView.ut,
          anchorAt: anchorAt,
        );
        anchorAt(r.crossingJd);
        final moon = runner.eph.calcUt(r.crossingJd, seMoon, _siderealFlags);
        expect(moon.latitude, closeTo(0, 1e-5));
        expect(
          _arc(r.crossingLongitude!, moon.longitude) * 3600,
          lessThan(0.001),
        );
        anchorAt(_j2000);
        final stale = runner.eph.calcUt(r.crossingJd, seMoon, _siderealFlags);
        expect(
          _arc(r.crossingLongitude!, stale.longitude) * 3600,
          greaterThan(0.01),
          reason: 'the starting anchor gives a different longitude',
        );
      });
    }

    test('a search that never settles is an error', () {
      var anchorings = 0;
      final fake = FakeEphemeris()
        ..onSolCrossUt = (lon, start, flags) =>
            _j2000 + 100 + (anchorings.isEven ? 0 : 1);
      expect(
        () => computeCrossing(
          eph: fake,
          swe: SweUtils(runner),
          jdUt: _j2000,
          iflag: 0,
          type: CrossingType.sunCross,
          longitude: 0,
          helioBody: seMars,
          dir: 1,
          helioBodyName: 'Mars',
          view: ClockView.ut,
          anchorAt: (_) => anchorings++,
        ),
        throwsA(isA<NoConvergenceException>()),
      );
      expect(anchorings, 20);
    });
  });

  group('through the app', () {
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          epheSeedProvider.overrideWithValue(
            const EpheBootstrap(
              bundledPath: 'assets/ephe',
              managedPath: null,
              webFilenames: [],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(contextBarProvider.notifier)
        ..setEpheSource(EpheSource.swissEph)
        ..setJd(_j2000)
        ..setZodiacRef(ZodiacRef.sidereal);
    });

    test('the container runs on the files, not on Moshier', () {
      expect(
        container.read(appliedGlobalsProvider).epheSource,
        EpheSource.swissEph,
      );
    });

    int select(StarAnchor star) {
      final id = container.read(userAyanamsasProvider.notifier).add(star: star);
      container.read(contextBarProvider.notifier).selectUserAyanamsa(id);
      return id;
    }

    /// Sidereal Sun, as any tab computes a position.
    Provider<CalcOutcome<double>> sun() => Provider(
      (ref) => runTabCalc(
        ref,
        compute: (eph, m) =>
            eph.calcUt(m.ut, seSun, ref.read(flagBarProvider).iflag).longitude,
      ),
    );

    test('the Context selection drives calculations on other tabs', () {
      container.read(contextBarProvider.notifier).setAyanamsa(seSidmTrueCitra);
      final citra = (container.read(sun()) as CalcOk<double>).value;
      select(_spica);
      expect(container.read(effectiveContextProvider).ayanamsa, ayanamsaUserId);
      final star = (container.read(sun()) as CalcOk<double>).value;
      expect(_arc(star, citra) * 3600, lessThan(0.0001));
    });

    test('editing the entry moves the calculation', () {
      final id = select(_spica);
      final before = (container.read(sun()) as CalcOk<double>).value;
      container
          .read(userAyanamsasProvider.notifier)
          .update(id, star: const StarAnchor(star: 'Spica', longitude: 181));
      final after = (container.read(sun()) as CalcOk<double>).value;
      expect(after - before, closeTo(1, 1e-6));
    });

    test('an unknown star is an error, not another zodiac', () {
      select(const StarAnchor(star: 'No Such Star', longitude: 0));
      final outcome = container.read(sun());
      expect(
        outcome,
        isA<CalcError<double>>().having(
          (e) => e.message,
          'message',
          contains('not found'),
        ),
      );
      final rows = switch (container.read(ayanamsaResultsProvider)) {
        CalcOk(:final value) => value,
        CalcError(:final message) => fail(message),
      };
      expect(rows.first.error, isNull, reason: 'Lahiri is unaffected');
      expect(rows.last.error, contains('not found'));
      expect(container.read(crossingResultProvider), isA<CalcError<Object?>>());
    });

    test('tabs that read no sidereal position compute despite an unknown '
        'star, single and series', () {
      final single = <String, ProviderListenable<CalcOutcome<Object?>>>{
        'dates': datesResultProvider,
        'riseSet': riseSetResultProvider,
        'eclipses': eclipseResultsProvider,
        'heliacal': heliacalResultProvider,
        'phenomena': phenomenaResultsProvider,
        'azAlt': azAltResultProvider,
        'coTrans': coTransResultProvider,
        'refrac': refracResultProvider,
        'obliquity': contextObliquityProvider,
      };
      final series = {
        AppTab.dates: datesSeriesProvider,
        AppTab.riseSet: riseSetSeriesProvider,
        AppTab.phenomena: phenomenaSeriesProvider,
      };
      select(const StarAnchor(star: 'No Such Star', longitude: 0));
      for (final MapEntry(:key, :value) in single.entries) {
        expect(container.read(value), isA<CalcOk<Object?>>(), reason: key);
      }
      void enableSeries(AppTab tab) {
        container.read(seriesSettingsProvider(tab.name).notifier).state =
            const SeriesSettings(enabled: true, stepValue: 40, rowCount: 3);
        container.read(seriesRunRequestProvider(tab.name).notifier).state++;
      }

      for (final MapEntry(key: tab, value: provider) in series.entries) {
        enableSeries(tab);
        final rows = container.read(
          provider as ProviderListenable<List<(Moment, CalcOutcome<Object?>)>>,
        );
        expect(rows, hasLength(3), reason: tab.name);
        for (final (_, outcome) in rows) {
          expect(outcome, isA<CalcOk<Object?>>(), reason: tab.name);
        }
      }

      // A tab that does read one reports the star, in both modes.
      expect(container.read(diffResultProvider), isA<CalcError<DiffResult>>());
      expect(container.read(planetsResultsProvider), isA<CalcError<Object?>>());
      expect(
        container.read(housesResultProvider),
        isA<CalcError<HousesCalcResult>>().having(
          (e) => e.message,
          'message',
          contains('not found'),
        ),
      );
      enableSeries(AppTab.houses);
      final houseRows = container.read(housesSeriesProvider);
      expect(houseRows, hasLength(3));
      for (final (_, outcome) in houseRows) {
        expect(outcome, isA<CalcError<HousesCalcResult>>());
      }
      enableSeries(AppTab.differential);
      final rows = container.read(diffSeriesProvider);
      expect(rows, hasLength(3));
      for (final (_, outcome) in rows) {
        expect(outcome, isA<CalcError<DiffResult>>());
      }
    });

    test('what those tabs show does not depend on the ayanamsha', () {
      List<double> values() {
        final pheno =
            (container.read(phenomenaResultsProvider)
                    as CalcOk<List<PhenomenaResult>>)
                .value;
        final rise =
            (container.read(riseSetResultProvider)
                    as CalcOk<List<RiseSetGroupResult>>)
                .value
                .single
                .result;
        return [
          for (final p in pheno) ...[p.phaseAngle, p.phase, p.elongation],
          rise.riseJd!,
          rise.setJd!,
        ];
      }

      container.read(contextBarProvider.notifier).setAyanamsa(seSidmTrueCitra);
      final citra = values();
      select(const StarAnchor(star: 'No Such Star', longitude: 0));
      expect(values(), citra);
    });

    test('a star name is checked against the catalogue', () {
      final errorFor = container.read(starNameErrorProvider);
      for (final good in ['Spica', 'alfVir', ',alfVir']) {
        expect(errorFor(good), isNull, reason: good);
      }
      for (final bad in ['alVir', ',alVir', 'No Such Star', '12']) {
        expect(errorFor(bad), contains(bad), reason: bad);
      }
    });

    test('the Ayanamsa tab lists it with its value', () {
      container.read(userAyanamsasProvider.notifier).add(star: _regulus);
      final rows =
          (container.read(ayanamsaResultsProvider)
                  as CalcOk<List<AyanamsaCalcResult>>)
              .value;
      expect(rows.last.star, _regulus);
      expect(rows.last.value, closeTo(ayanamsa(_regulus, _j2000), 1e-9));
    });

    for (final flag in [seFlgTruePos, seFlgNoAberr, seFlgNoGdefl]) {
      test('its value there is the one the charts use, flag $flag', () {
        double tabValue() =>
            (container.read(ayanamsaResultsProvider)
                    as CalcOk<List<AyanamsaCalcResult>>)
                .value
                .last
                .value;

        final id = container
            .read(userAyanamsasProvider.notifier)
            .add(star: _spica);
        final unflagged = tabValue();
        container.read(flagBarProvider.notifier).setFlag(flag, true);
        // The Context's own ayanamsha is Lahiri here, not the star's.
        final flagged = tabValue();
        expect(flagged, isNot(closeTo(unflagged, 1e-7)));

        container.read(contextBarProvider.notifier).selectUserAyanamsa(id);
        final chart = container.read(
          Provider(
            (ref) =>
                runTabCalc(ref, compute: (eph, m) => eph.getAyanamsaUt(m.ut)),
          ),
        );
        expect(flagged, closeTo((chart as CalcOk<double>).value, 1e-10));
        expect(tabValue(), closeTo(flagged, 1e-10));
      });
    }

    test('a series anchors every row at its own Moment', () {
      select(_regulus);
      final series = Provider(
        (ref) => runTabCalcSeries(
          ref,
          compute: (eph, m) => eph
              .calcUt(m.ut, seSun, ref.read(flagBarProvider).iflag)
              .longitude,
          settings: const SeriesSettings(
            enabled: true,
            stepValue: 40,
            rowCount: 8,
          ),
        ),
      );
      final rows = container.read(series);
      expect(rows, hasLength(8));
      for (final (moment, outcome) in rows) {
        container.read(contextBarProvider.notifier).setJd(moment.ut);
        final single = (container.read(sun()) as CalcOk<double>).value;
        expect((outcome as CalcOk<double>).value, closeTo(single, 1e-10));
      }
    });

    test('so does the Ayanamsa tab series', () {
      container.read(userAyanamsasProvider.notifier).add(star: _regulus);
      final settings = container.read(
        seriesSettingsProvider(AppTab.ayanamsa.name).notifier,
      );
      settings.state = const SeriesSettings(
        enabled: true,
        stepValue: 40,
        rowCount: 5,
      );
      container
          .read(seriesRunRequestProvider(AppTab.ayanamsa.name).notifier)
          .state++;
      final rows = container.read(ayanamsaSeriesProvider);
      expect(rows, hasLength(5));
      for (final (moment, outcome) in rows) {
        final value =
            (outcome as CalcOk<List<AyanamsaCalcResult>>).value.last.value;
        expect(value, closeTo(ayanamsa(_regulus, moment.ut), 1e-9));
      }
    });

    test("Differential's own date is the date the star is anchored at", () {
      select(_regulus);
      const other = _j2000 + 10000;
      container.read(diffOverrideJdProvider.notifier).state = other;
      final overridden =
          (container.read(diffResultProvider) as CalcOk<DiffResult>).value;
      container.read(diffOverrideJdProvider.notifier).state = null;
      container.read(contextBarProvider.notifier).setJd(other);
      final direct =
          (container.read(diffResultProvider) as CalcOk<DiffResult>).value;
      expect(overridden.lonA, closeTo(direct.lonA, 1e-10));
    });

    test(
      "Dates computes at its own date, and follows the Context without one",
      () {
        double jd() =>
            (container.read(datesResultProvider) as CalcOk<DatesResult>)
                .value
                .jdUt;
        container.read(datesOverrideJdProvider.notifier).state = _j2000 + 10000;
        expect(jd(), _j2000 + 10000);
        container.read(datesOverrideJdProvider.notifier).state = null;
        expect(jd(), _j2000);
      },
    );

    test('the crossing the tab reports agrees with a chart cast for it', () {
      select(_regulus);
      container.read(crossingLonProvider.notifier).state = 100;
      final result =
          (container.read(crossingResultProvider) as CalcOk<CrossingResult>)
              .value;
      container.read(contextBarProvider.notifier).setJd(result.crossingJd);
      final lon = (container.read(sun()) as CalcOk<double>).value;
      expect(_arc(lon, 100) * 3600, lessThan(0.01));
    });

    test('ΔT-only readers work on an unresolvable star', () {
      select(const StarAnchor(star: 'No Such Star', longitude: 0));
      expect(container.read(contextSweProvider).deltat(_j2000), isPositive);
    });
  });
}
