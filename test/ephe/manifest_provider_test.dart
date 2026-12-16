// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/manifest_provider.dart';

import '../support/fake_manifest_source.dart';

/// Wait for the load and the refresh that follows it.
Future<ManifestState> _settle(ManifestNotifier n) async {
  await pumpEventQueue();
  final s = n.state.value!;
  expect(s.refreshing, isFalse);
  return s;
}

void main() {
  test('a newer published manifest is adopted and saved', () async {
    final source = FakeManifestSource(
      bundledText: manifestText(1),
      fetchText: manifestText(2),
    );
    final n = ManifestNotifier(source);
    addTearDown(n.dispose);
    final s = await _settle(n);
    expect(s.manifest.revision, 2);
    expect(s.error, isNull);
    expect(source.cachedText, manifestText(2));
  });

  test('offline: the saved manifest, when newer than the bundled', () async {
    final n = ManifestNotifier(
      FakeManifestSource(
        bundledText: manifestText(1),
        cachedText: manifestText(2),
      ),
    );
    addTearDown(n.dispose);
    final s = await _settle(n);
    expect(s.manifest.revision, 2);
    expect(s.error, isNotNull);
  });

  test('offline after an app update: the bundled one, when newer', () async {
    final n = ManifestNotifier(
      FakeManifestSource(
        bundledText: manifestText(3),
        cachedText: manifestText(2),
      ),
    );
    addTearDown(n.dispose);
    expect((await _settle(n)).manifest.revision, 3);
  });

  test('an unreadable saved manifest falls back to the bundled', () async {
    final n = ManifestNotifier(
      FakeManifestSource(bundledText: manifestText(1), cachedText: '{"sch'),
    );
    addTearDown(n.dispose);
    expect((await _settle(n)).manifest.revision, 1);
  });

  test('an unusable or older published manifest changes nothing', () async {
    for (final text in [
      '<html>rate limited</html>',
      jsonEncode({'schema': 99, 'revision': 9, 'files': <Object>[]}),
      manifestText(1),
    ]) {
      final source = FakeManifestSource(
        bundledText: manifestText(2),
        fetchText: text,
      );
      final n = ManifestNotifier(source);
      expect((await _settle(n)).manifest.revision, 2);
      expect(source.cachedText, isNull);
      n.dispose();
    }
  });

  test(
    'a manifest that drops a file leaves the installed copy alone',
    () async {
      final dir = Directory.systemTemp.createTempSync('manifest_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final installed = File('${dir.path}/sepl_54.se1')
        ..writeAsBytesSync([1, 2, 3]);
      final before = installed.lastModifiedSync();
      final n = ManifestNotifier(
        FakeManifestSource(
          bundledText: manifestText(1, files: [manifestEntry('sepl_54.se1')]),
          fetchText: manifestText(2),
        ),
      );
      addTearDown(n.dispose);
      expect((await _settle(n)).manifest.entryFor('sepl_54.se1'), isNull);
      expect(dir.listSync(), hasLength(1));
      expect(installed.readAsBytesSync(), [1, 2, 3]);
      expect(installed.lastModifiedSync(), before);
    },
  );
}
