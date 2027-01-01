// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'scanner.dart';
import 'types.dart';

/// Copies [source], a file the user picked, into the ephemeris directory [dir]
/// as the missing [file]. Throws a [FileSystemException] if that fails.
typedef DropInEpheFile =
    Future<void> Function(String dir, EpheFile file, File source);

/// The one way to copy a picked file into the ephemeris directory. Once it is
/// there, the app is told that the files changed.
final dropInEpheFileProvider = Provider<DropInEpheFile>((ref) {
  // Two copies to one temporary name would let the first rename a file the
  // second is still writing.
  final copying = <String>{};
  return (dir, file, source) async {
    final path = '$dir/${file.relativePath}';
    if (!copying.add(path)) {
      throw FileSystemException('Already being copied', path);
    }
    try {
      await _copyThenRename(source, File(path));
    } finally {
      copying.remove(path);
    }
    ref.read(epheFilesChangedProvider)();
  };
});

/// Under another name until complete, so a copy cut short never counts as
/// installed. Not `.part`: the scanner lists that as a download to resume.
Future<void> _copyThenRename(File source, File target) async {
  await target.parent.create(recursive: true);
  final temp = File('${target.path}.copy');
  try {
    // One left by a crash may be read-only, as the picked file was.
    if (temp.existsSync()) await temp.delete();
    await source.copy(temp.path);
    await temp.rename(target.path);
  } catch (_) {
    try {
      if (temp.existsSync()) await temp.delete();
    } on FileSystemException catch (e) {
      // The caller needs the first error, not this one.
      debugPrint('[ephe] could not remove ${temp.path}: $e');
    }
    rethrow;
  }
}
