// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_licences.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_pack.dart';
import 'package:swe_dashboard/core/asteroids/asteroid_pack_store.dart';
import 'package:swe_dashboard/core/body_catalog.dart';
import 'package:swe_dashboard/core/ephe/catalog.dart';
import 'package:swe_dashboard/core/swe_constants.dart';

// Shaped like the real pack: comment block, header, then rows. Includes an
// empty themes column, non-ASCII names, and a column order the parser must not
// assume.
const _asteroids = '''
# Swiss Ephemeris asteroid data: named asteroids
# Version 2026-12-07
number\tname\tlist\tthemes\tcomputed_by\tyear_from\tyear_to
1\tCeres\tC\tmythgr\tNASA JPL\t-7800\t8400
61\tDanaë\tD\tmythgr\tAstrodienst from astorb.dat\t-3000\t3000
433\tEros\tE\tmythgr,nea\tNASA JPL\t-3000\t3000
2867\tŠteins\tS\t\tAstrodienst from astorb.dat\t-3000\t3000
4330\tVivaldi\tV\tart\tAstrodienst from astorb.dat\t-3000\t3000
20312\tDanahy\tD\t\tAstrodienst from astorb.dat\t-3000\t3000
135991\tDanarmstrong\tD\t\tAstrodienst from astorb.dat
''';

const _themes = '''
# Swiss Ephemeris asteroid data: theme lists
key\tgroup\tlabel\ttitle\tcount
mythgr\tMythology\tGreek/Roman myth\tAsteroids named from Greek and Roman mythology\t3
nea\tOrbits\tNear-Earth asteroids\tNear-Earth asteroids\t1
art\tPeople\tArt\tAsteroids named after artists\t1
''';

const _naming = '''
# The naming texts are NOT covered by the Swiss Ephemeris license
# "comment" lines may hold quotes too
number\tname\tnaming\tsource\tlicence\tmeaning\tmeaning_source
433\tEros\tGreek god of love.\tWikipedia, 433 Eros\tCC-BY-SA-4.0\t\t
4911\tRosenzweig\t"Pioneers of the Zone", Jack and Marcelle Rosenzweig.\tMPC 34632 (1999-05-04)\tMPC\t\t
''';

const _discovery = '''
# Swiss Ephemeris asteroid data: discovery notes
number\tname\tdiscovery\tsource
433\tEros\tDiscovered 1898 Aug. 13 by G. Witt at Berlin.\tJPL SBDB
''';

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    final bytes = utf8.encode(value);
    archive.addFile(ArchiveFile('asteroid_data/$key', bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

final _fullZip = _zip({
  'asteroids.tsv': _asteroids,
  'themes.tsv': _themes,
  'naming.tsv': _naming,
  'discovery.tsv': _discovery,
  'README.md': '# readme',
});

AsteroidPack _pack() =>
    AsteroidPack.parse(asteroidsTsv: _asteroids, themesTsv: _themes);

void main() {
  group('parser', () {
    test('skips comments and reads by header, keeping non-ASCII names', () {
      final p = _pack();
      expect(p.names.length, 7);
      expect(p.names[61], 'Danaë');
      expect(p.names[2867], 'Šteins');
      expect(p.names[135991], 'Danarmstrong'); // short row still read
    });

    test('empty themes column gives no membership', () {
      final p = _pack();
      expect(p.membersOf('mythgr'), [1, 61, 433]);
      expect(p.membersOf('nea'), [433]);
      expect(p.membersOf('art'), [4330]);
      expect(p.membersOf('nope'), isEmpty);
    });

    test('themes in file order with labels', () {
      final p = _pack();
      expect(p.themes.map((t) => t.key), ['mythgr', 'nea', 'art']);
      expect(p.themes.first.group, 'Mythology');
      expect(p.themes.first.label, 'Greek/Roman myth');
    });

    test('table: empty columns read as empty, unknown columns too', () {
      final t = PackTable.parse(_asteroids);
      final row = t.rows.firstWhere((r) => r.first == '2867');
      expect(t.cell(row, 'themes'), '');
      expect(t.cell(row, 'no_such_column'), '');
    });

    test('a leading double quote is text, not CSV quoting', () {
      final t = PackTable.parse(_naming);
      final row = t.rows.firstWhere((r) => r.first == '4911');
      expect(
        t.cell(row, 'naming'),
        '"Pioneers of the Zone", Jack and Marcelle Rosenzweig.',
      );
      expect(t.cell(row, 'source'), 'MPC 34632 (1999-05-04)');
      expect(t.cell(row, 'licence'), 'MPC');
    });

    test('CRLF line endings', () {
      final p = AsteroidPack.parse(
        asteroidsTsv: _asteroids.replaceAll('\n', '\r\n'),
        themesTsv: _themes.replaceAll('\n', '\r\n'),
      );
      expect(p.names[433], 'Eros');
      expect(p.membersOf('nea'), [433]);
    });

    test('a table with no asteroids is rejected', () {
      expect(
        () => AsteroidPack.parse(asteroidsTsv: '# only\n', themesTsv: _themes),
        throwsFormatException,
      );
    });
  });

  group('search', () {
    test('ignores case and accents', () {
      expect(_pack().search('danae').first, (number: 61, name: 'Danaë'));
      expect(_pack().search('STEINS').single.number, 2867);
      expect(foldForSearch('Danaë'), 'danae');
    });

    test('exact, then prefix, then substring', () {
      final hits = _pack().search('dana').map((h) => h.number).toList();
      expect(hits, [61, 20312, 135991]);
      final eros = _pack().search('eros').map((h) => h.number).toList();
      expect(eros.first, 433);
    });

    test('by number: exact first, then numbers that start with it', () {
      expect(_pack().search('433').map((h) => h.number), [433, 4330]);
      expect(_pack().search('#433').first.number, 433);
      expect(_pack().search('(433)').first.number, 433);
    });

    test('empty query or limit gives nothing; limit caps', () {
      expect(_pack().search('  '), isEmpty);
      expect(_pack().search('a', limit: 0), isEmpty);
      expect(_pack().search('a', limit: 2), hasLength(2));
    });
  });

  group('zip', () {
    test('reads names and themes from a zip with a folder', () {
      final p = AsteroidPack.fromZip(_fullZip);
      expect(p.names[433], 'Eros');
      expect(p.themes, hasLength(3));
    });

    test('a note joins naming and discovery', () {
      final n = readAsteroidNote(_fullZip, 433)!;
      expect(n.name, 'Eros');
      expect(n.naming, 'Greek god of love.');
      expect(n.namingLicence, 'CC-BY-SA-4.0');
      expect(n.discovery, startsWith('Discovered 1898'));
      expect(n.discoverySource, 'JPL SBDB');
      expect(readAsteroidNote(_fullZip, 99999), isNull);
    });

    test('a zip without the tables is rejected', () {
      expect(
        () => AsteroidPack.fromZip(_zip({'README.md': 'x'})),
        throwsFormatException,
      );
    });
  });

  group('store', () {
    late Directory tmp;
    late File pack;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('asteroid_pack_test_');
      Directory('${tmp.path}/$asteroidDataSubdir').createSync();
      pack = File('${tmp.path}/$asteroidDataSubdir/$asteroidDataFilename');
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('absent pack: null, no error', () async {
      expect(await loadAsteroidPack(tmp.path), isNull);
      expect(await loadAsteroidNote(tmp.path, 433), isNull);
      expect(await installedAsteroidPackSha256(tmp.path), isNull);
    });

    test('corrupt pack: null, no error', () async {
      pack.writeAsBytesSync([1, 2, 3, 4]);
      expect(await loadAsteroidPack(tmp.path), isNull);
      expect(await loadAsteroidNote(tmp.path, 433), isNull);
    });

    test(
      'installed pack loads; deleted while running, notes go quiet',
      () async {
        pack.writeAsBytesSync(_fullZip);
        final loaded = await loadAsteroidPack(tmp.path);
        expect(loaded?.names[433], 'Eros');
        expect(await installedAsteroidPackSha256(tmp.path), hasLength(64));

        File('${pack.path}.part').writeAsBytesSync([0]);
        expect(await deleteAsteroidPack(tmp.path), isTrue);
        expect(pack.existsSync(), isFalse);
        expect(File('${pack.path}.part').existsSync(), isFalse);
        expect(await loadAsteroidNote(tmp.path, 433), isNull);
        // What was read stays usable.
        expect(loaded?.search('eros').first.number, 433);
        expect(await deleteAsteroidPack(tmp.path), isFalse);
      },
    );
  });

  group('names', () {
    final names = _pack().names;

    test('the pack names an asteroid the app does not', () {
      expect(
        BodyCatalog.labelFor(seAstOffset + 61, asteroidNames: names),
        'Danaë',
      );
    });

    test('without the pack, #<number>', () {
      expect(BodyCatalog.labelFor(seAstOffset + 61), '#61');
    });

    test("the app's own names win", () {
      expect(
        BodyCatalog.labelFor(seAstOffset + 1, asteroidNames: {1: 'Other'}),
        'Ceres',
      );
      expect(BodyCatalog.labelFor(seSun, asteroidNames: names), 'Sun');
    });
  });

  test('naming licences: CC ones link, every code says whose it is', () {
    expect(namingLicence('CC-BY-4.0').url, ccBy4Url);
    expect(namingLicence('CC-BY-SA-4.0').url, ccBySa4Url);
    expect(namingLicence('CC-BY-SA-4.0').note, contains('Astrodienst'));
    expect(namingLicence('MPC').name, 'Minor Planet Center');
    expect(namingLicence('MPC').url, isNull);
    expect(namingLicence('JPL').name, contains('JPL'));
    expect(namingLicence('SE').note, contains('Astrodienst'));
    expect(namingLicence('XYZ').name, 'XYZ');
    expect(meaningLicence.url, ccBySa4Url);
  });
}
