// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/foundation.dart' show debugPrint;

import 'bootstrap.dart';

/// Loads the files [ordered] into [directory] one at a time through [load],
/// emitting the growing [EpheBootstrap].
///
/// A file that fails to load is reported in [EpheBootstrap.failures] and does
/// not stop the others. After the last file, each failed one is tried once
/// more; its failure is dropped if that works. [EpheBootstrap.loading] is true
/// until the last emission.
///
/// Emits after each of the first few files, so Swiss Ephemeris for the current
/// era appears fast, then after every sixth, because each emission restarts the
/// scan and reopens the engine. A failure and the end of the list always emit.
///
/// Apart from `staging_web.dart` so that it can be tested off the web.
Stream<EpheBootstrap> loadEpheFilesProgressively({
  required String directory,
  required List<String> ordered,
  required Future<void> Function(String name) load,
}) async* {
  final loaded = <String>[];
  final failures = <String, StagingFailure>{};

  Future<void> attempt(String name) async {
    try {
      await load(name);
      loaded.add(name);
      failures.remove(name);
    } catch (e) {
      failures[name] = StagingFailure('load $name', '$e', filename: name);
    }
  }

  EpheBootstrap snapshot({required bool loading}) => EpheBootstrap(
    // With nothing loaded there is no directory to speak of: Moshier mode.
    bundledPath: loaded.isEmpty ? null : directory,
    managedPath: null,
    webFilenames: List.unmodifiable(loaded),
    failures: List.unmodifiable(failures.values),
    loading: loading,
  );

  for (final (i, name) in ordered.indexed) {
    await attempt(name);
    final isLast = i == ordered.length - 1;
    if (i < 6 || i % 6 == 5 || isLast || failures.containsKey(name)) {
      yield snapshot(loading: !isLast || failures.isNotEmpty);
    }
  }
  final retries = failures.keys.toList();
  for (final (i, name) in retries.indexed) {
    await attempt(name);
    if (failures[name] case final failure?) {
      debugPrint('[ephe] staging failure — $failure');
    }
    yield snapshot(loading: i < retries.length - 1);
  }
}
