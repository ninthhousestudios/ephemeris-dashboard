// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// House cusps and angles follow the Context's zodiac (swe-dashboard/171).
///
/// The reference values are from the C Swiss Ephemeris 3 `swetest`:
/// `swetest -bj2460000.25 -ut -p0 -house13.41,52.52,<sys> -fPl -eswe` plus the
/// option named on each case.
@Tags(['integration'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calculation/series_settings.dart';
import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/tabs/houses/houses_provider.dart';

const _jd = 2460000.25;
const _lahiri = 1;
const _placidus = 0x50;
const _wholeSign = 0x57;

/// Cusps 1-6 (7-12 are opposite), then Asc, MC, ARMC, Vertex, Eq Asc.
typedef _Reference = List<double>;

const _Reference _tropical = [
  171.4833156, 194.0388503, 223.0220518, 258.7459668, 295.7857167, //
  326.8180010, 171.4833156, 78.7459668, 77.7631596, 340.2903598, 166.7002489,
];
const _Reference _tropicalNoNut = [
  171.4847769, 194.0408852, 223.0243316, 258.7479691, 295.7871382, //
  326.8193323, 171.4847769, 78.7479691, 77.7655197, 340.2953225, 166.7030086,
];
const _Reference _sid1 = [
  147.3054105, 169.8609452, 198.8441468, 234.5680618, 271.6078117, //
  302.6400960, 147.3054105, 54.5680618, 77.7631596, 316.1124548, 142.5223438,
];
const _Reference _sid1NoNut = [
  147.3042996, 169.8604079, 198.8438542, 234.5674917, 271.6066608, //
  302.6388549, 147.3042996, 54.5674917, 77.7655197, 316.1148451, 142.5225312,
];
const _Reference _sid27 = [
  147.3176390, 169.8731737, 198.8563753, 234.5802903, 271.6200402, //
  302.6523244, 147.3176390, 54.5802903, 77.7631596, 316.1246833, 142.5345723,
];

/// Whole signs are cut at the sidereal sign, not shifted tropical ones.
const _Reference _sid1WholeSign = [
  120, 150, 180, 210, 240, 270, //
  147.3054105, 54.5680618, 77.7631596, 316.1124548, 142.5223438,
];

// The projections measure from their own equinox, the engine's ARMC included.
const _Reference _sidt01 = [
  147.3057703, 169.8600366, 198.8432369, 234.5688328, 271.6102338, //
  302.6418989, 147.3057703, 54.5688328, 77.7649804, 316.1085706, 142.5218321,
];
const _Reference _sidsp1 = [
  148.1237610, 170.3962670, 199.0469210, 234.4999308, 271.6871436, //
  303.0836413, 148.1237610, 54.4999308, 73.9170720, 314.0164703, 141.9715027,
];

void main() {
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
      ..setJd(_jd)
      ..setLatitude(52.52)
      ..setLongitude(13.41);
    container.read(selectedHouseSystemProvider.notifier).state = _placidus;
  });

  void sidereal(int ayanamsa) {
    container.read(contextBarProvider.notifier)
      ..setZodiacRef(ZodiacRef.sidereal)
      ..setAyanamsa(ayanamsa);
  }

  HousesCalcResult result() => switch (container.read(housesResultProvider)) {
    CalcOk(:final value) => value,
    CalcError(:final message) => fail(message),
  };

  void expectMatches(HousesCalcResult r, _Reference reference) {
    final actual = [...r.cusps.sublist(1, 7), ...r.ascmc.take(5)];
    for (var i = 0; i < reference.length; i++) {
      expect(actual[i], closeTo(reference[i], 1e-6), reason: 'value $i');
    }
  }

  test('tropical', () => expectMatches(result(), _tropical));

  test('Lahiri (-sid1), leaving ARMC alone', () {
    sidereal(_lahiri);
    expectMatches(result(), _sid1);
    expect(_sid1[8], _tropical[8]);
  });

  test('True Citra (-sid27), a star ayanamsha', () {
    sidereal(seSidmTrueCitra);
    expectMatches(result(), _sid27);
  });

  test('Whole Sign cusps are sidereal sign boundaries', () {
    container.read(selectedHouseSystemProvider.notifier).state = _wholeSign;
    sidereal(_lahiri);
    expectMatches(result(), _sid1WholeSign);
  });

  test('mean equinox of date (-nonut)', () {
    container
        .read(contextBarProvider.notifier)
        .setEqRef(EqRef.meanEquinoxOfDate);
    expectMatches(result(), _tropicalNoNut);
    sidereal(_lahiri);
    expectMatches(result(), _sid1NoNut);
  });

  test('sidereal projections (-sidt01, -sidsp1)', () {
    sidereal(_lahiri);
    final context = container.read(contextBarProvider.notifier)
      ..setSiderealProjection(SiderealProjection.eclipticT0);
    expectMatches(result(), _sidt01);
    context.setSiderealProjection(SiderealProjection.solarSystemPlane);
    expectMatches(result(), _sidsp1);
  });

  test('Whole Sign cusps stay on sign boundaries in the projections', () {
    container.read(selectedHouseSystemProvider.notifier).state = _wholeSign;
    sidereal(_lahiri);
    final context = container.read(contextBarProvider.notifier);
    for (final (projection, reference) in [
      (SiderealProjection.eclipticT0, _sidt01),
      (SiderealProjection.solarSystemPlane, _sidsp1),
    ]) {
      context.setSiderealProjection(projection);
      expectMatches(result(), [
        ..._sid1WholeSign.take(6),
        ...reference.skip(6),
      ]);
    }
  });

  test('the series and the export give the sidereal values', () {
    sidereal(_lahiri);
    container.read(seriesSettingsProvider(AppTab.houses.name).notifier).state =
        const SeriesSettings(enabled: true);
    final (_, first) = container.read(housesSeriesProvider).first;
    expectMatches((first as CalcOk<HousesCalcResult>).value, _sid1);

    final rows = housesToExportRows(result(), DisplayFormat.decimal);
    expect(rows.first.fields.first.$2, startsWith('147.3054'));
    expect(rows[1].fields.first.$2, startsWith('147.3054'));
  });
}
