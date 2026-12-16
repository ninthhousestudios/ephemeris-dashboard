// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'filename_parser.dart';
import 'se3_blocks.dart';
import 'types.dart';

/// Put those of the bundled files [names] into [dir] that belong there, through
/// [write]. Runs on every launch, so it must leave a directory alone that is
/// already right.
///
/// Two rules keep an app update from taking the user's own files away:
///  - A file that exists is never written again, whatever it holds.
///  - An `.se3` is added only if every `.se1` chunk of its block is one the app
///    itself put there ([isAppFile], by SHA-256). The engine ignores the `.se1`
///    chunks of a block that has an `.se3`, so adding one next to an imported
///    file would silently retire it. The Ephemeris Manager recommends the
///    `.se3` there instead.
Future<void> seedEpheFiles(
  String dir,
  Iterable<String> names, {
  required Future<void> Function(String name, File target) write,
  required Future<bool> Function(String sha256) isAppFile,
}) async {
  for (final name in names) {
    final target = File(p.join(dir, name));
    if (target.existsSync()) continue;
    final parsed = parseEpheFilename(name, 0);
    if (parsed != null &&
        parsed.family == BodyFamily.se3 &&
        await _hasForeignSe1(dir, parsed.startYear, isAppFile)) {
      continue;
    }
    // Under another name until complete: a file cut short by a crash would
    // otherwise count as existing, and stay broken for good.
    final temp = File('${target.path}.seed');
    await write(name, temp);
    await temp.rename(target.path);
  }
}

Future<bool> _hasForeignSe1(
  String dir,
  int block,
  Future<bool> Function(String sha256) isAppFile,
) async {
  for (final entity in Directory(dir).listSync()) {
    if (entity is! File) continue;
    final parsed = parseEpheFilename(p.basename(entity.path), 0);
    if (parsed == null || parsed.startYear != block) continue;
    if (!se1ChunkFamilies.contains(parsed.family)) continue;
    final digest = await sha256.bind(entity.openRead()).first;
    if (!await isAppFile(digest.toString())) return true;
  }
  return false;
}
