// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ephemeris/runner.dart';
import 'scanner.dart';
import 'types.dart';

/// Deletes [files], each with its `.part`, from the ephemeris directory [dir].
/// Returns what could not be deleted, by filename.
typedef DeleteEpheFiles =
    Map<String, FileSystemException> Function(String dir, List<EpheFile> files);

/// The one way to delete ephemeris files. The engine is made to let go of them
/// first, because Windows does not delete a file that is memory-mapped, and is
/// told afterwards, whatever failed, that the files changed.
///
/// Synchronous throughout: a Calculation in between would map them again.
final deleteEpheFilesProvider = Provider<DeleteEpheFiles>(
  (ref) => (dir, files) {
    final failed = <String, FileSystemException>{};
    ref.read(ephemerisRunnerProvider).releaseFiles();
    try {
      for (final f in files) {
        try {
          _deleteWithPart('$dir/${f.relativePath}');
        } on FileSystemException catch (e) {
          failed[f.filename] = e;
        }
      }
    } finally {
      ref.read(epheFilesChangedProvider)();
    }
    return failed;
  },
);

void _deleteWithPart(String path) {
  for (final file in [File(path), File('$path.part')]) {
    if (file.existsSync()) file.deleteSync();
  }
}
