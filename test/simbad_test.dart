// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/simbad.dart';
import 'package:swe_dashboard/core/ephemeris/star_name.dart';

const _star = SimbadStar(
  names: ['Aldebaran'],
  nomenName: 'alfTau',
  hipId: 'HIP 21421',
  raHour: '04',
  raMinute: '35',
  raSec: '55.23907',
  decDegree: '+16',
  decMinute: '30',
  decSec: '33.4885',
  pmra: '63.45',
  pmde: '-188.94',
  radVel: '54.398',
  parallax: '48.94',
  magV: '0.86',
);

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// Live captures from the simbad.harvard.edu mirror, 2026-12. Do not hand-edit.
final _alfUmi = _fixture('simbad-alf-umi.txt');
final _m39 = _fixture('simbad-messier-39.txt');
final _notFound = _fixture('simbad-not-found.txt');

const _outageHtml = '<!doctype html>\n<title>Page unavailable — CDS</title>';

/// Answers each host from a fixed table, recording which hosts were tried.
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.responses);

  final Map<String, ResponseBody Function()> responses;
  final tried = <String>[];

  /// Hosts that accept the request and never answer.
  final hangs = <String>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final host = options.uri.host;
    tried.add(host);
    if (hangs.contains(host)) return Completer<ResponseBody>().future;
    final respond = responses[host];
    if (respond == null) throw const SocketException('connection refused');
    return respond();
  }

  @override
  void close({bool force = false}) {}
}

Matcher _simbadError(String text) =>
    isA<SimbadException>().having((e) => e.message, 'message', contains(text));

void main() {
  group('nomenToLongForm', () {
    test('Bayer designation', () {
      expect(nomenToLongForm('alfTau'), 'Alpha Tauri');
      expect(nomenToLongForm('betOri'), 'Beta Orionis');
      expect(nomenToLongForm('gamSgr'), 'Gamma Sagittarii');
      expect(nomenToLongForm('zetUMa'), 'Zeta Ursae Majoris');
    });

    test('Bayer with number', () {
      expect(nomenToLongForm('eps01Ori'), 'Epsilon Orionis 01');
    });

    test('Flamsteed designation', () {
      expect(nomenToLongForm('48Lib'), 'Librae48');
      expect(nomenToLongForm('61Cyg'), 'Cygni61');
    });

    test('HIP designation', () {
      expect(nomenToLongForm('HIP12345'), 'Hipparcos Catalogue 12345');
    });

    test('Messier object', () {
      expect(nomenToLongForm('M31'), 'Messier Object 31');
    });

    test('NGC catalogue', () {
      expect(nomenToLongForm('NGC1234'), 'New General Catalogue 1234');
    });

    test('leading comma stripped', () {
      expect(nomenToLongForm(',alfTau'), 'Alpha Tauri');
    });

    test('unknown passes through', () {
      expect(nomenToLongForm('Foobar'), 'Foobar');
    });

    test('mu. is not Messier', () {
      expect(nomenToLongForm('mu.Sgr'), 'Mu Sagittarii');
    });
  });

  group('validateEntry', () {
    test('good entry passes', () {
      const line = 'alfTau,alfTau,ICRS,4,35,55.2,16,30,33,62,-189,54,48,0.85\n';
      expect(validateEntry([line]), isTrue);
    });

    test('short entry fails', () {
      expect(validateEntry(['alfTau,alfTau,ICRS,4,35\n']), isFalse);
    });

    test('comments skip validation', () {
      expect(validateEntry(['# a comment\n']), isTrue);
    });
  });

  group('buildEntryLines', () {
    test('emits comment + nomen + long form + extra ids', () {
      final lines = buildEntryLines(_star);
      expect(lines.first, startsWith('#0# alfTau, Alpha Tauri'));
      expect(lines.first, contains('Aldebaran'));
      expect(lines.first, contains('HIP 21421'));
      // Every data line carries the same 14-field astrometry, differing only
      // in the first (search-key) field.
      expect(lines[1], startsWith('alfTau,alfTau,ICRS,'));
      expect(lines[2], startsWith('Alpha Tauri,alfTau,ICRS,'));
      expect(lines.any((l) => l.startsWith('Aldebaran,alfTau,ICRS,')), isTrue);
      expect(lines.any((l) => l.startsWith('HIP 21421,alfTau,ICRS,')), isTrue);
      expect(validateEntry(lines), isTrue);
    });

    test('custom names become their own search-key lines', () {
      final lines = buildEntryLines(_star, extraNames: ['My Star', '  ', 'x']);
      expect(lines.any((l) => l.startsWith('My Star,alfTau,ICRS,')), isTrue);
      expect(lines.any((l) => l.startsWith('x,alfTau,ICRS,')), isTrue);
      // Blank custom names are dropped.
      expect(lines.every((l) => !l.startsWith(',alfTau')), isTrue);
    });

    // Swiss Ephemeris reads a digit-led search term as a catalogue line number
    // (`62 Sgr` silently resolves to 80 UMa), so such names must never become
    // search keys (swe-dashboard/121).
    test('drops digit-led search keys, keeps the nomen in the data field', () {
      const flamsteed = SimbadStar(
        names: ['62 Sgr'],
        nomenName: '62Sgr',
        hipId: 'HIP 98688',
        raHour: '20',
        raMinute: '02',
        raSec: '39.48',
        decDegree: '-27',
        decMinute: '42',
        decSec: '35.44',
        pmra: '32.777',
        pmde: '14.300',
        radVel: '9.90',
        parallax: '7.2677',
        magV: '4.58',
      );
      final lines = buildEntryLines(flamsteed, extraNames: ['9 Lives', 'Ok']);
      final keys = [
        for (final l in lines)
          if (!l.startsWith('#')) l.split(',').first,
      ];
      expect(keys, ['Sagittarii62', 'HIP 98688', 'Ok']);
      expect(keys.where(isLineNumberStarName), isEmpty);
      // Still reachable by nomenclature (`,62Sgr`).
      expect(lines.skip(1).every((l) => l.contains(',62Sgr,ICRS,')), isTrue);
      expect(lines.first, contains('62 Sgr'));
      expect(validateEntry(lines), isTrue);
    });

    test('isLineNumberStarName', () {
      expect(isLineNumberStarName('62 Sgr'), isTrue);
      expect(isLineNumberStarName(' 48Lib'), isTrue);
      expect(isLineNumberStarName(',62Sgr'), isFalse);
      expect(isLineNumberStarName('HIP 98688'), isFalse);
      expect(isLineNumberStarName(''), isFalse);
    });
  });

  group('parseSimbadResponse', () {
    test('keeps every NAME identifier whole', () {
      final star = parseSimbadResponse(_alfUmi);
      expect(star.names, ['Lodestar', 'Polaris', 'North Star']);
    });

    test('finds every field by label', () {
      final star = parseSimbadResponse(_alfUmi);
      expect(star.nomenName, 'alfUMi');
      expect(star.hipId, 'HIP 11767');
      expect(
        [star.raHour, star.raMinute, star.raSec],
        ['02', '31', '49.09456'],
      );
      expect(
        [star.decDegree, star.decMinute, star.decSec],
        ['+89', '15', '50.7923'],
      );
      expect([star.pmra, star.pmde], ['44.48', '-11.85']);
      expect(star.parallax, '7.54');
      expect(star.radVel, '-16.42');
      expect(star.magV, '2.02');
    });

    test('shifted lines still parse', () {
      final shifted = _alfUmi.replaceFirst('\n', '\nextra banner line\n');
      expect(
        buildEntryLines(parseSimbadResponse(shifted)),
        buildEntryLines(parseSimbadResponse(_alfUmi)),
      );
    });

    test('one catalog line per SIMBAD name', () {
      final lines = buildEntryLines(parseSimbadResponse(_alfUmi));
      expect(
        [
          for (final l in lines)
            if (!l.startsWith('#')) l.split(',').first,
        ],
        [
          'alfUMi',
          'Alpha Ursae Minoris',
          'Lodestar',
          'Polaris',
          'North Star',
          'HIP 11767',
        ],
      );
      expect(validateEntry(lines), isTrue);
    });

    // An open cluster: no star-type marker, no NAME or HIP identifier, no V
    // magnitude. Its catalogue prefix must survive, and the title is its name.
    test('deep-sky object keeps its catalogue prefix and title', () {
      final star = parseSimbadResponse(_m39);
      expect(star.nomenName, 'NGC7092');
      expect(star.names, ['Messier 39']);
      expect(star.hipId, isNull);
      expect(star.decDegree, '+48');
      expect(star.magV, '0');
      final lines = buildEntryLines(star);
      expect(
        lines.first,
        '#0# NGC7092, New General Catalogue 7092, Messier 39\n',
      );
      expect(
        [for (final l in lines.skip(1)) l.split(',').first],
        ['NGC7092', 'New General Catalogue 7092', 'Messier 39'],
      );
    });

    test('main identifier markers', () {
      String nomen(String id) => parseSimbadResponse(
        _alfUmi.replaceFirst('Object * alf UMi', 'Object $id'),
      ).nomenName;
      expect(nomen('*  48 Lib'), '48Lib');
      expect(nomen('V* T CrB'), 'TCrB');
      expect(nomen('M  31'), 'M31');
    });

    test('an HTML page is an error', () {
      expect(
        () => parseSimbadResponse(_outageHtml),
        throwsA(_simbadError('HTML')),
      );
    });

    test('a SIMBAD error is not-found, with or without the banner', () {
      for (final body in [_notFound, 'C.D.S.  -  SIMBAD4\n\n$_notFound']) {
        expect(
          () => parseSimbadResponse(body),
          throwsA(isA<SimbadNotFoundException>()),
        );
      }
    });

    test('a missing or unknown field is an error', () {
      expect(
        () => parseSimbadResponse(_alfUmi.replaceFirst('Parallax:', 'X:')),
        throwsA(_simbadError('Parallax')),
      );
      expect(
        () => parseSimbadResponse(
          _alfUmi.replaceFirst('Radial Velocity: -16.42', 'Radial Velocity: ~'),
        ),
        throwsA(_simbadError('Radial Velocity')),
      );
    });

    test('names the catalogue format cannot hold are dropped', () {
      final lines = buildEntryLines(_star, extraNames: ['A, B', 'ALDE BARAN']);
      expect(
        [for (final l in lines.skip(1)) l.split(',').first],
        ['alfTau', 'Alpha Tauri', 'Aldebaran', 'HIP 21421'],
      );
    });
  });

  group('querySimbad mirrors', () {
    const cds = 'simbad.cds.unistra.fr';
    const idia = 'simbad.idia.ac.za';
    const harvard = 'simbad.harvard.edu';

    Future<(SimbadStar?, SimbadException?, List<String>)> query(
      Map<String, ResponseBody Function()> responses,
    ) async {
      final adapter = _ScriptedAdapter(responses);
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        return (await querySimbad('alf UMi', dio), null, adapter.tried);
      } on SimbadException catch (e) {
        return (null, e, adapter.tried);
      }
    }

    ResponseBody ok(String body) => ResponseBody.fromString(body, 200);

    test('a healthy CDS is not bypassed', () async {
      final (star, _, tried) = await query({cds: () => ok(_alfUmi)});
      expect(star?.nomenName, 'alfUMi');
      expect(tried, [cds]);
    });

    test('outage page, HTTP error and transport error all fall back', () async {
      for (final failing in <Map<String, ResponseBody Function()>>[
        {cds: () => ok(_outageHtml)},
        {cds: () => ResponseBody.fromString(_outageHtml, 404)},
        {},
      ]) {
        final (star, _, tried) = await query({
          ...failing,
          idia: () => ok(_alfUmi),
        });
        expect(star?.nomenName, 'alfUMi');
        expect(tried, [cds, idia]);
      }
    });

    test('Harvard is tried when CDS and IDIA are both down', () async {
      final (star, _, tried) = await query({harvard: () => ok(_alfUmi)});
      expect(star?.nomenName, 'alfUMi');
      expect(tried, [cds, idia, harvard]);
    });

    test('not-found is final', () async {
      final (_, error, tried) = await query({
        cds: () => ok(_notFound),
        idia: () => ok(_alfUmi),
      });
      expect(error, isA<SimbadNotFoundException>());
      expect(tried, [cds]);
    });

    testWidgets('a hung CDS falls back after the timeout', (tester) async {
      final adapter = _ScriptedAdapter({idia: () => ok(_alfUmi)})
        ..hangs.add(cds);
      final dio = Dio()..httpClientAdapter = adapter;
      SimbadStar? star;
      unawaited(querySimbad('alf UMi', dio).then((s) => star = s));
      await tester.pump(simbadTimeout - const Duration(seconds: 1));
      expect(adapter.tried, [cds]);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(adapter.tried, [cds, idia]);
      expect(star?.nomenName, 'alfUMi');
    });

    test('all down reports each', () async {
      final (_, error, _) = await query({
        cds: () => ok(_outageHtml),
        idia: () => ResponseBody.fromString('', 502),
        harvard: () => ResponseBody.fromString('', 503),
      });
      expect(error, isNot(isA<SimbadNotFoundException>()));
      expect(error, _simbadError('$cds: returned an HTML page'));
      expect(error, _simbadError('$idia: HTTP 502'));
      expect(error, _simbadError('$harvard: HTTP 503'));
    });
  });

  group('dedupEntries', () {
    test('drops data lines whose key already exists', () {
      const existing =
          'Aldebaran,alfTau,ICRS,04,35,55,16,30,33,63,-189,54,48,0.86\n';
      final lines = buildEntryLines(_star);
      final result = dedupEntries(existing, lines);
      expect(result.skipped, contains('Aldebaran'));
      expect(result.added, contains('alfTau'));
      expect(result.added, isNot(contains('Aldebaran')));
      // The comment header survives because some data lines were kept.
      expect(result.append.first, startsWith('#'));
    });

    test('a name differing only in case or spacing is a duplicate', () {
      const existing =
          'alde baran,alfTau,ICRS,04,35,55,16,30,33,63,-189,54,48,0.86\n';
      final result = dedupEntries(existing, buildEntryLines(_star));
      expect(result.skipped, ['Aldebaran']);
    });

    test('all-duplicate build yields empty append (no orphan comment)', () {
      final lines = buildEntryLines(_star);
      // Seed existing with every data line's key.
      final existing = lines.where((l) => !l.startsWith('#')).join();
      final result = dedupEntries(existing, lines);
      expect(result.added, isEmpty);
      expect(result.append, isEmpty);
    });
  });

  test('simbadUrl encodes spaces and requests ASCII', () {
    final url = simbadUrl(simbadMirrors.first, '62 Sagittarii');
    expect(url, contains('Ident=62+Sagittarii'));
    expect(url, contains('output.format=ASCII'));
  });

  group('simbadErrorLine', () {
    test('extracts the message from a SIMBAD not-found body', () {
      const body =
          "!! 'Reglus': No known catalog could be found\n query string: Reglus";
      expect(
        simbadErrorLine(body),
        "'Reglus': No known catalog could be found",
      );
    });

    test('returns null for a normal record', () {
      const body = 'C.D.S. - SIMBAD4\nObject alf Tau ---\n';
      expect(simbadErrorLine(body), isNull);
    });
  });

  group('levenshtein', () {
    test('single edits', () {
      expect(levenshtein('Reglus', 'Regulus'), 1); // one insertion
      expect(levenshtein('kitten', 'sitting'), 3);
      expect(levenshtein('Vega', 'Vega'), 0);
    });

    test('case-insensitive', () {
      expect(levenshtein('SPICA', 'spica'), 0);
    });
  });

  group('closestNames', () {
    const catalog = ['Regulus', 'Rigel', 'Aldebaran', 'Antares', 'Betelgeuse'];

    test('suggests the near miss, nearest first', () {
      expect(closestNames('Reglus', catalog), contains('Regulus'));
    });

    test('drops far-off and exact matches', () {
      // Exact match yields no suggestion (distance 0 excluded).
      expect(closestNames('Regulus', catalog), isNot(contains('Regulus')));
      // Nothing within 2 edits of a wildly different query.
      expect(closestNames('Zxqwv', catalog), isEmpty);
    });

    test('ignores queries shorter than 3 chars', () {
      expect(closestNames('Ri', catalog), isEmpty);
    });
  });
}
