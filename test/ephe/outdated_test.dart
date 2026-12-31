// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/manifest.dart';
import 'package:swe_dashboard/core/ephe/outdated.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';

import '../support/fake_manifest_source.dart';

const _asteroid = 'test/fixtures/se90377s.se1';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('outdated_test_'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// A file the scan accepts, which has no checksum for the data that [tail]
  /// replaces the end of.
  List<int> write(String name, String tail) {
    final bytes = File(
      name.contains('sepl') ? 'assets/ephe/sepl_18.se3' : _asteroid,
    ).readAsBytesSync();
    bytes.setAll(bytes.length - tail.length, tail.codeUnits);
    File('${dir.path}/$name').writeAsBytesSync(bytes);
    return bytes;
  }

  test('flags files that differ in size or only in content', () async {
    final same = write('sepl_00.se1', 'same');
    final other = write('sepl_06.se1', 'longer than published');
    write('sepl_12.se1', 'old!');
    write('sepl_18.se1', 'not in the manifest');
    final manifest = EphemerisManifest.parse(
      manifestText(
        1,
        files: [
          manifestEntry(
            'sepl_00.se1',
            sizeBytes: same.length,
            sha256: sha256.convert(same).toString(),
          ),
          manifestEntry('sepl_06.se1', sizeBytes: other.length - 1),
          manifestEntry('sepl_12.se1', sizeBytes: same.length),
        ],
      ),
    );
    final scan = await scanEphemerisDirectory(dir.path);
    expect(await findOutdatedFiles(scan, manifest.entryFor), {
      'sepl_06.se1',
      'sepl_12.se1',
    });
  });

  test("never flags sefstars.txt, which holds the user's stars", () async {
    File('${dir.path}/sefstars.txt').writeAsStringSync('mine');
    final manifest = EphemerisManifest.parse(
      manifestText(
        1,
        files: [
          {...manifestEntry('sefstars.txt'), 'family': 'fixedStars'},
        ],
      ),
    );
    expect(manifest.entries, hasLength(1));
    final scan = await scanEphemerisDirectory(dir.path);
    expect(await findOutdatedFiles(scan, manifest.entryFor), isEmpty);
  });

  test('does not compare a long asteroid file with the short one', () async {
    Directory('${dir.path}/ast0').createSync();
    write('ast0/se00433.se1', 'long');
    final manifest = EphemerisManifest.parse(
      manifestText(
        1,
        files: [
          {
            ...manifestEntry('se00433s.se1'),
            'family': 'numberedAsteroid',
            'subdir': 'ast0',
          },
        ],
      ),
    );
    expect(manifest.entries, hasLength(1));
    final scan = await scanEphemerisDirectory(dir.path);
    expect(scan.files.single.status, EpheFileStatus.installed);
    expect(await findOutdatedFiles(scan, manifest.entryFor), isEmpty);
  });

  test('an interrupted update lists the installed file only', () async {
    write('sepl_18.se1', 'whole');
    File('${dir.path}/sepl_18.se1.part').writeAsBytesSync([1]);
    File('${dir.path}/sepl_24.se1.part').writeAsBytesSync([1]);
    final scan = await scanEphemerisDirectory(dir.path);
    expect(
      {for (final f in scan.files) f.filename: f.status},
      {
        'sepl_18.se1': EpheFileStatus.installed,
        'sepl_24.se1': EpheFileStatus.partial,
      },
    );
  });

  test('a JPL file gets its range from its own header', () async {
    for (final (name, order) in [
      ('de440.eph', Endian.little),
      ('de406e.eph', Endian.big),
    ]) {
      final span = ByteData(24)
        ..setFloat64(0, 2287184.5, order)
        ..setFloat64(8, 2688976.5, order)
        ..setFloat64(16, 32, order);
      File(
        '${dir.path}/$name',
      ).writeAsBytesSync([...Uint8List(2652), ...span.buffer.asUint8List()]);
    }
    File('${dir.path}/de431.eph').writeAsBytesSync(Uint8List(5000));
    final scan = await scanEphemerisDirectory(dir.path);
    final byName = {for (final f in scan.files) f.filename: f};
    for (final name in ['de440.eph', 'de406e.eph']) {
      final f = byName[name]!;
      expect((f.startJd, f.endJd), (2287184.5, 2688976.5));
      expect((f.startYear, f.endYear), (1549, 2650));
    }
    expect(byName['de431.eph']!.endJd, 0);
  });
}
