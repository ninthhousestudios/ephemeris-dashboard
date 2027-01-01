// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/body_catalog.dart';
import 'package:swe_dashboard/core/ephe/catalog.dart';
import 'package:swe_dashboard/core/ephe/manifest.dart';
import 'package:swe_dashboard/core/ephe_assets.dart';
import 'package:swe_dashboard/core/ephe/types.dart';

final _hash = 'a' * 64;

Map<String, Object?> _entry([Map<String, Object?> changes = const {}]) => {
  'filename': 'sepl_54.se1',
  'family': 'planets',
  'url': 'https://example.org/sepl_54.se1',
  'sizeBytes': 10,
  'sha256': _hash,
  'startYear': 5400,
  'endYear': 6000,
  ...changes,
};

EphemerisManifest _parse(
  List<Object?> files, {
  Object? schema = kManifestSchema,
  String template = 'https://example.org/{subdir}/{filename}',
}) => EphemerisManifest.parse(
  jsonEncode({
    'schema': schema,
    'revision': 7,
    'asteroidUrlTemplate': template,
    'files': files,
  }),
);

void main() {
  test('reads an entry', () {
    final m = _parse([_entry()]);
    expect(m.revision, 7);
    expect(m.skipped, isEmpty);
    final e = m.entryFor('sepl_54.se1')!;
    expect(e.family, BodyFamily.planets);
    expect((e.startYear, e.endYear), (5400, 6000));
    expect(e.toDownloadSpec().sha256, _hash);
  });

  group('skips an entry', () {
    final bad = <String, Map<String, Object?>>{
      'with an http url': {'url': 'http://example.org/sepl_54.se1'},
      'with a file url': {'url': 'file:///etc/passwd'},
      'with credentials in the url': {'url': 'https://example.org@evil.test/x'},
      'with an option-like url': {'url': '--config=/tmp/x'},
      'that climbs out of the directory': {'filename': '../sepl_54.se1'},
      'with an absolute filename': {'filename': '/tmp/sepl_54.se1'},
      'that is not an ephemeris filename': {'filename': '.version'},
      'whose filename is of another family': {'family': 'moon'},
      'with a subdir climbing out': {'subdir': '../..'},
      'with an unexpected subdir': {'subdir': 'atlas'},
      'without a sha256': {'sha256': null},
      'with a malformed sha256': {'sha256': 'A' * 64},
      'without a size': {'sizeBytes': null},
      'of a family this version does not know': {
        'family': 'se4',
        'filename': 'sepl_54.se4',
      },
      'of family unknown': {'family': 'unknown', 'filename': 'readme.txt'},
    };
    for (final MapEntry(key: name, value: changes) in bad.entries) {
      test(name, () {
        final good = _entry({'filename': 'sepl_60.se1'});
        final m = _parse([_entry(changes), good]);
        expect(m.skipped, hasLength(1));
        expect(m.entries.map((e) => e.filename), ['sepl_60.se1']);
      });
    }

    test('that repeats a filename', () {
      final m = _parse([
        _entry(),
        _entry({'url': 'https://elsewhere.org/x'}),
      ]);
      expect(m.entries.single.url, 'https://example.org/sepl_54.se1');
      expect(m.skipped, hasLength(1));
    });
  });

  test('rejects another schema and text that is no manifest', () {
    expect(() => _parse([], schema: 2), throwsFormatException);
    expect(
      () => EphemerisManifest.parse('<html></html>'),
      throwsFormatException,
    );
    expect(() => EphemerisManifest.parse('[]'), throwsFormatException);
  });

  group('asteroids beyond the list', () {
    test('come from the url template, without a hash', () {
      final m = _parse([]);
      final e = m.entryFor('s136199s.se1')!;
      expect(e.url, 'https://example.org/ast136/s136199s.se1');
      expect(e.subdir, 'ast136');
      expect(e.sha256, isNull);
      expect(m.asteroidEntryFor(4), isNull);
    });

    test('are found by their exact filename only', () {
      final m = _parse([
        _entry({
          'filename': 'se00433s.se1',
          'family': 'numberedAsteroid',
          'subdir': 'ast0',
        }),
      ]);
      expect(m.entryFor('se00433s.se1'), isNotNull);
      // The long files: listed short one, and one from the template.
      expect(m.entryFor('se00433.se1'), isNull);
      expect(m.entryFor('se00005.se1'), isNull);
      expect(m.entryFor('se433s.se1'), isNull);
    });

    test('a listed one wins over the template', () {
      final m = _parse([
        _entry({
          'filename': 'se00433s.se1',
          'family': 'numberedAsteroid',
          'subdir': 'ast0',
          'url': 'https://example.org/eros',
        }),
      ]);
      expect(m.asteroidEntryFor(433)!.url, 'https://example.org/eros');
    });

    test('are not offered through an unsafe template', () {
      for (final t in [
        'http://example.org/{subdir}/{filename}',
        'https://x.org',
      ]) {
        expect(_parse([], template: t).asteroidEntryFor(433), isNull);
      }
    });

    test('comets do not come from the url template', () {
      expect(_parse([]).entryFor(asteroidFilenameFor(999044)), isNull);
    });
  });

  group('asteroid data pack', () {
    Map<String, Object?> pack([Map<String, Object?> changes = const {}]) =>
        _entry({
          'filename': 'asteroid_data.zip',
          'family': 'asteroidData',
          'url': 'https://example.org/asteroid_data.zip',
          'startYear': 0,
          'endYear': 0,
          ...changes,
        });

    test('lands in asteroids/ whether or not the entry says so', () {
      for (final e in [
        pack(),
        pack({'subdir': 'asteroids'}),
      ]) {
        final m = _parse([e]);
        expect(m.skipped, isEmpty);
        expect(m.entryFor('asteroid_data.zip')?.subdir, 'asteroids');
        expect(
          m.entryFor('asteroid_data.zip')?.toDownloadSpec().sniffEphePayload,
          isFalse,
        );
      }
    });

    test('is skipped under another subdir or another name', () {
      expect(
        _parse([
          pack({'subdir': 'ast0'}),
        ]).skipped,
        hasLength(1),
      );
      expect(
        _parse([
          pack({'subdir': ''}),
        ]).skipped,
        hasLength(1),
      );
      expect(
        _parse([
          pack({'filename': 'other.zip'}),
        ]).skipped,
        hasLength(1),
      );
    });

    test('carries its item count when the manifest gives a positive int', () {
      CatalogEntry? read(Map<String, Object?> changes) =>
          _parse([pack(changes)]).entryFor('asteroid_data.zip');
      expect(read({'itemCount': 26664})?.itemCount, 26664);
      expect(read({})?.itemCount, isNull);
      // Display-only: a bad count is dropped, the entry is still offered.
      for (final bad in <Object?>[0, -3, 2.5, '26664', null, true]) {
        final e = read({'itemCount': bad});
        expect(e, isNotNull, reason: '$bad');
        expect(e?.itemCount, isNull, reason: '$bad');
      }
    });
  });

  group('bundled snapshot', () {
    final m = EphemerisManifest.parse(
      File(kBundledManifestAsset).readAsStringSync(),
    );

    test('is read whole, asteroid data pack included', () {
      expect(m.skipped, isEmpty);
      final pack = m.entryFor(asteroidDataFilename)!;
      expect(pack.family, BodyFamily.asteroidData);
      expect(pack.subdir, asteroidDataSubdir);
      expect(pack.sha256, isNotNull);
      expect(pack.itemCount, isPositive);
    });

    test('offers every .se3 this app ships, as shipped', () {
      for (final name in bundledEpheFileNames()) {
        if (!name.endsWith('.se3')) continue;
        final e = m.entryFor(name);
        expect(e?.family, BodyFamily.se3);
        final bytes = File('assets/ephe/$name').readAsBytesSync();
        expect(sha256.convert(bytes).toString(), e!.sha256, reason: name);
      }
      expect({
        for (final f in Directory('assets/ephe').listSync())
          f.uri.pathSegments.last,
      }, bundledEpheFileNames());
    });

    test('offers every moon and named asteroid the app has a chip for', () {
      for (final group in planetaryMoonGroups) {
        for (final moon in group.moons) {
          final e = m.entryFor('sepm${moon.bodyId}.se1');
          expect(e?.displayName, moon.name);
        }
      }
      for (final mpc in BodyCatalog.namedAsteroids.keys) {
        // 1–4 are in the seas chunks, not in files of their own.
        if (mpc < 5) continue;
        expect(m.asteroidEntryFor(mpc)?.sha256, isNotNull, reason: '$mpc');
      }
    });

    test('offers every comet the app has a chip for, under its name', () {
      for (final MapEntry(key: mpc, value: name)
          in BodyCatalog.namedComets.entries) {
        final e = m.asteroidEntryFor(mpc);
        expect(e?.displayName, name);
        expect(e?.subdir, 'ast999');
        expect(e?.sha256, isNotNull, reason: name);
      }
    });

    test('offers all bundled chunks and the JPL files', () {
      for (final f in Directory('assets/ephe').listSync()) {
        final name = f.uri.pathSegments.last;
        expect(m.entryFor(name), isNotNull, reason: name);
      }
      expect(
        m.entries
            .where((e) => e.family == BodyFamily.jpl)
            .map((e) => e.filename),
        containsAll(['de200.eph', 'de406e.eph', 'de440.eph', 'de441.eph']),
      );
    });
  });
}
