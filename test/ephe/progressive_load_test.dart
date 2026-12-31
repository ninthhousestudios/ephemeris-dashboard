// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/progressive_load.dart';

void main() {
  const files = ['sefstars.txt', 'sepl_18.se3', 'sepl_12.se3', 'sepl_24.se3'];

  /// Loads [names]; each file fails as many times as [failing] says.
  Future<(List<EpheBootstrap>, List<String>)> run(
    List<String> names,
    Map<String, int> failing,
  ) async {
    final left = {...failing};
    final attempts = <String>[];
    final states = await loadEpheFilesProgressively(
      directory: '/ephe',
      ordered: names,
      load: (name) async {
        attempts.add(name);
        final n = left[name] ?? 0;
        if (n > 0) {
          left[name] = n - 1;
          throw StateError('no connection');
        }
      },
    ).toList();
    return (states, attempts);
  }

  test('loads every file once when nothing fails', () async {
    final (states, attempts) = await run(files, {});
    expect(attempts, files);
    expect(states.last.webFilenames, files);
    expect([for (final s in states) s.loading], [true, true, true, false]);
    expect(states.last.stagingFailed, isFalse);
  });

  test('a failed file is reported, skipped, then retried', () async {
    final (states, attempts) = await run(files, {'sepl_18.se3': 1});
    expect(attempts, [...files, 'sepl_18.se3']);
    expect(states[1].failures.single.filename, 'sepl_18.se3');
    // Not done after the last file: the failed one is still to be retried.
    expect(
      [for (final s in states) s.loading],
      [...files.map((_) => true), false],
    );
    expect(states.last.webFilenames, unorderedEquals(files));
    expect(states.last.stagingFailed, isFalse);
  });

  test('a file that fails twice stays reported, the rest load', () async {
    final (states, attempts) = await run(files, {'sepl_18.se3': 9});
    expect(attempts.where((n) => n == 'sepl_18.se3'), hasLength(2));
    expect(states.last.webFilenames, [
      'sefstars.txt',
      'sepl_12.se3',
      'sepl_24.se3',
    ]);
    expect(states.last.failures.single.message, contains('no connection'));
    expect(states.last.hasEpheFiles, isTrue);
  });

  test('when every file fails there are no ephemeris files', () async {
    final (states, _) = await run(files, {for (final f in files) f: 9});
    expect(states.last.hasEpheFiles, isFalse);
    expect(states.last.failures, hasLength(files.length));
  });

  test('no files, no emissions', () async {
    final (states, _) = await run(const [], {});
    expect(states, isEmpty);
  });
}
