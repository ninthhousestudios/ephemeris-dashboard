// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert' show LineSplitter;
import 'dart:io';

import 'sefstars_file.dart';

/// Bringing an installed `sefstars.txt` up to date without losing the stars its
/// user added (swe-dashboard/140).
///
/// Nothing marks a line as the user's: Add Stars and hand edits write into the
/// same file we ship. So ownership is decided by elimination — a line we have
/// ever shipped is ours and may be replaced; every other line is the user's and
/// survives. "Ever shipped" is the bundled catalogue plus [retiredLinesAsset],
/// which is why a line dropped from the bundled file must be added there.

/// Every line an earlier release shipped that the bundled catalogue no longer
/// has. Maintained by `tool/update_star_catalog.dart`.
const retiredLinesAsset = 'assets/star_catalog/retired-lines.txt';

/// [bundled] plus the user's own lines from [existing].
///
/// Where both define a name, the user's line wins: their charts already depend
/// on it. It takes the bundled line's place if it is the same star, so lookups
/// by designation (first line wins) see the edit too; otherwise the bundled
/// line gives up the name. A shipped line the user deleted comes back, since a
/// deletion cannot be told from a line their older file never had.
String mergeStarCatalog({
  required String bundled,
  required String existing,
  required String retired,
}) {
  const splitter = LineSplitter();
  final bundledLines = splitter.convert(bundled);
  final shipped = <String>{
    for (final line in bundledLines) line.trimRight(),
    for (final line in splitter.convert(retired)) line.trimRight(),
  };

  final bundledNomens = <String, String>{};
  for (final line in bundledLines.where(isStarDataLine)) {
    bundledNomens.putIfAbsent(_lineKey(line), () => _nomen(line));
  }

  // The user's lines, each run of comments kept with the data line below it.
  final replacements = <String, List<String>>{};
  final claimedKeys = <String>{};
  final additions = <String>[];
  var comments = <String>[];
  for (final raw in splitter.convert(existing)) {
    final line = raw.trimRight();
    if (line.isEmpty || shipped.contains(line)) continue;
    if (!isStarDataLine(line)) {
      comments.add(line);
      continue;
    }
    final key = _lineKey(line);
    final firstClaim = claimedKeys.add(key);
    if (firstClaim && bundledNomens[key] == _nomen(line)) {
      replacements[key] = [...comments, line];
    } else {
      additions.addAll([...comments, line]);
    }
    comments = [];
  }
  additions.addAll(comments);
  if (claimedKeys.isEmpty && additions.isEmpty) return bundled;

  final merged = StringBuffer();
  for (final line in bundledLines) {
    final key = isStarDataLine(line) ? _lineKey(line) : null;
    if (key == null || !claimedKeys.contains(key)) {
      merged.writeln(line);
    } else {
      // Removed once written: a later bundled duplicate of the name is dropped.
      replacements.remove(key)?.forEach(merged.writeln);
    }
  }
  return appendToSefstars(merged.toString(), [
    for (final line in additions) '$line\n',
  ]);
}

/// Update `sefstars.txt` in the app's own [dir]. Returns whether it was
/// rewritten. A missing file is created from [bundled].
///
/// A symlink is left alone: its target belongs to some other program, and only
/// an explicit Add Stars may write through it.
bool updateStarCatalogFile(
  String dir, {
  required String bundled,
  required String retired,
}) {
  final path = '$dir/sefstars.txt';
  if (FileSystemEntity.isLinkSync(path)) return false;
  final file = File(path);
  final existing = file.existsSync() ? file.readAsStringSync() : '';
  final merged = mergeStarCatalog(
    bundled: bundled,
    existing: existing,
    retired: retired,
  );
  if (merged == existing) return false;
  writeStarCatalog(file, merged);
  return true;
}

/// Replace [file] with [contents] through a temp file, so a failed write can't
/// truncate the catalogue. Writes through a symlink rather than replacing it.
void writeStarCatalog(File file, String contents) {
  final target = file.existsSync()
      ? file.resolveSymbolicLinksSync()
      : file.path;
  File('$target.tmp')
    ..writeAsStringSync(contents, flush: true)
    ..renameSync(target);
}

String _nomen(String line) {
  final fields = line.split(',');
  return fields.length > 1 ? fields[1].trim() : '';
}

/// What a line is looked up by: its name, or `,designation` if it has none.
String _lineKey(String line) {
  final name = starNameKey(line.split(',').first.trim());
  return name.isEmpty ? ',${_nomen(line)}' : name;
}
