// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/seeding.dart';
import 'package:swe_dashboard/core/ephe/staging_io.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('seeding_'));
  tearDown(() => dir.deleteSync(recursive: true));

  void put(String name, String text) =>
      File('${dir.path}/$name').writeAsStringSync(text);
  String read(String name) => File('${dir.path}/$name').readAsStringSync();
  Set<String> names() => {
    for (final e in dir.listSync()) e.uri.pathSegments.last,
  };

  final appHash = sha256.convert('app'.codeUnits).toString();
  Future<void> seed(List<String> bundled) => seedEpheFiles(
    dir.path,
    bundled,
    write: (name, target) => target.writeAsString('bundled'),
    isAppFile: (hash) async => hash == appHash,
  );

  test('fills an empty directory', () async {
    await seed(['sefstars.txt', 'sepl_18.se3']);
    expect(names(), {'sefstars.txt', 'sepl_18.se3'});
  });

  test('never overwrites, even when an old version marker is left', () async {
    put('.version', '0.4.3');
    put('sepl_18.se3', 'user');
    put('sefstars.txt', 'user');
    await seed(['sefstars.txt', 'sepl_18.se3']);
    expect(read('sepl_18.se3'), 'user');
    expect(read('sefstars.txt'), 'user');
  });

  test(
    'adds an .se3 next to .se1 files the app shipped, and keeps them',
    () async {
      put('sepl_18.se1', 'app');
      put('semo_18.se1', 'app');
      await seed(['sepl_18.se3']);
      expect(names(), {'sepl_18.se1', 'semo_18.se1', 'sepl_18.se3'});
    },
  );

  test('one foreign .se1 keeps the .se3 out of its block only', () async {
    put('sepl_18.se1', 'app');
    put('semo_18.se1', 'imported');
    put('sepl_12.se1', 'app');
    await seed(['sepl_12.se3', 'sepl_18.se3', 'seplm18.se3']);
    expect(names(), {
      'sepl_18.se1',
      'semo_18.se1',
      'sepl_12.se1',
      'sepl_12.se3',
      'seplm18.se3',
    });
  });

  test('files an older version left in the bundle are not seeded', () async {
    final bundle = Directory.systemTemp.createTempSync('bundle_');
    addTearDown(() => bundle.deleteSync(recursive: true));
    for (final name in ['sefstars.txt', 'sepl_18.se3', 'sepl_18.se1']) {
      File('${bundle.path}/$name').writeAsStringSync('bundled');
    }
    await seedFromBundle(bundle.path, dir.path);
    expect(names(), {'sefstars.txt', 'sepl_18.se3'});
  });

  test('a write that fails leaves no file behind under its name', () async {
    await expectLater(
      seedEpheFiles(
        dir.path,
        ['sepl_18.se3'],
        write: (name, target) async {
          await target.writeAsString('trunc');
          throw const FileSystemException('disk full');
        },
        isAppFile: (_) async => true,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(names(), isNot(contains('sepl_18.se3')));
    await seed(['sepl_18.se3']);
    expect(read('sepl_18.se3'), 'bundled');
  });
}
