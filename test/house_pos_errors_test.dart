// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// A body the house system cannot place shows `—`; any other failure shows its
/// error (swe-dashboard/177).
@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/core/ephemeris/ephemeris.dart';
import 'package:swe_dashboard/core/ephemeris/fake_ephemeris.dart';
import 'package:swe_dashboard/core/ephemeris/rust_eph.dart';
import 'package:swe_dashboard/core/export_service.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';
import 'package:swe_dashboard/widgets/house_fields.dart';

final _moment = Moment(ut: 2460000.25, deltaT: 0);
const _fmt = DisplayFormat.decimal;
const _message = 'no declination';

CalcResult _calc(double longitude, int flags) => CalcResult(
  longitude: longitude,
  latitude: 1,
  distance: 1,
  longitudeSpeed: 0,
  latitudeSpeed: 0,
  distanceSpeed: 0,
  returnFlag: flags,
);

/// Everything works except what a test breaks.
FakeEphemeris _fake() => FakeEphemeris()
  ..onCalcUt = ((_, body, flags) => _calc(100, flags))
  ..onFixstar2Ut = ((star, _, flags) => FixstarResult(
    starName: 'Aldebaran,alTau',
    longitude: 70,
    latitude: -5,
    distance: 1,
    longitudeSpeed: 0,
    latitudeSpeed: 0,
    distanceSpeed: 0,
    returnFlag: flags,
  ))
  ..onHouses = ((_, _, _, _) => const HouseResult(
    cusps: [0, 1, 2],
    ascmc: [10, 20, 30, 40],
    returnFlag: 0,
  ))
  ..onHousePos = (_, _, _, _, _, _) => 3.5;

List<ExportRow> _planets(
  Ephemeris eph, {
  List<int> bodies = const [seMars],
  int hsys = hsysPlacidus,
}) => planetsToExportRows(
  computePlanets(
    eph: eph,
    moment: _moment,
    iflag: seFlgSwiEph,
    origin: Origin.geocentric,
    bodies: bodies,
    getName: (body) => 'Body $body',
    geolon: 13.41,
    geolat: 52.52,
    geoalt: 0,
    includeHousePos: true,
    hsys: hsys,
  ),
  _fmt,
);

List<ExportRow> _otherBodies(Ephemeris eph) => otherBodiesToExportRows(
  computeOtherBodies(
    eph: eph,
    moment: _moment,
    iflag: seFlgSwiEph,
    origin: Origin.geocentric,
    bodies: const [seChiron],
    getName: (body) => 'Body $body',
    includeHousePos: true,
  ),
  _fmt,
);

List<ExportRow> _stars(Ephemeris eph) => starToExportRows(
  computeStars(
    eph: eph,
    moment: _moment,
    iflag: seFlgSwiEph,
    origin: Origin.geocentric,
    searchTerms: const ['Aldebaran'],
    getMagnitude: (_) => 1,
    includeHousePos: true,
  ),
  _fmt,
);

Map<String, String> _fields(ExportRow row) => {
  for (final (label, value) in row.fields) label: value,
};

void main() {
  late RustEph engine;

  setUp(() {
    engine = RustEph(
      const rs.EphemerisConfig(
        ephemerisSource: rs.EphemerisSource.swiss,
        ephePath: 'assets/ephe',
      ),
    );
  });
  tearDown(() => engine.close());

  test(
    'Koch cannot place Mars here: the engine wrapper gives NaN, shown as —',
    () {
      final [sun, mars] = _planets(
        engine,
        bodies: const [seSun, seMars],
        hsys: hsysKoch,
      ).map(_fields).toList();
      expect(int.tryParse(sun['House']!), isNotNull);
      expect(mars['House'], '—');
      expect(mars['House Pos'], '—');
    },
  );

  test('Sunshine without a Sun declination throws, not NaN', () {
    expect(
      () => engine.housePos(77.76, 52.52, 23.44, hsysSunshineTreindl, 100, 1),
      throwsA(isA<SweException>()),
    );
  });

  final tabs = <String, List<ExportRow> Function(Ephemeris)>{
    'Planets': _planets,
    'Other Bodies': _otherBodies,
    'Stars': _stars,
  };
  for (final MapEntry(key: tab, value: compute) in tabs.entries) {
    test('$tab: a failed placement shows the error, the rest survives', () {
      final eph = _fake()
        ..onHousePos = (_, _, _, _, _, _) =>
            throw const InvalidArgException(_message);
      final fields = _fields(compute(eph).single);
      expect(fields['House'], 'Error: $_message');
      expect(fields['House Pos'], 'Error');
      expect(fields, isNot(contains('Error')));
      expect(fields, contains('Dist (km)'));
    });

    test('$tab: failed house inputs show the error too', () {
      final eph = _fake()
        ..onHouses = (_, _, _, _) => throw const InvalidArgException(_message);
      expect(_fields(compute(eph).single)['House'], 'Error: $_message');
    });
  }

  test('the card shows the same text', () {
    List<String> values(String? error) => [
      for (final f in houseResultFields(double.nan, error, _fmt)) f.value,
    ];
    expect(values(_message), ['Error: $_message', 'Error']);
    expect(values(null), ['—', '—']);
  });
}
