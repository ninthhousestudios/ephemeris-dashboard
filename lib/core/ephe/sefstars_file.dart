// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert' show LineSplitter;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Writing to `sefstars.txt` without breaking its prefix-order invariant. Port
/// of swisseph-rs' `make_swe_stars/sefstars_file.rs` (swisseph-rs/245).
///
/// C's legacy `swe_fixstar` (rise/set, occultations, heliacal, true-star
/// ayanamsas) returns the FIRST line whose name *starts with* the search
/// string, so a name must precede every longer name of a different star. This
/// app's own engine matches names exactly and never depends on that order; it
/// is kept because the ephemeris directory can be shared with C-based tools.

/// Records this close are one star, whatever their nomenclature keys.
const _sameStarArcsec = 60.0;

/// The key Swiss Ephemeris looks a star name up by: no spaces, lowercase.
String starNameKey(String name) => name.replaceAll(' ', '').toLowerCase();

bool isStarDataLine(String line) {
  final t = line.trim();
  return t.isNotEmpty && !t.startsWith('#');
}

/// A name that Swiss Ephemeris' legacy prefix match would resolve to the wrong
/// star: [short] is a strict prefix of the earlier name [long].
typedef PrefixViolation = ({int later, int earlier, String short, String long});

/// The contents of `sefstars.txt` after adding [lines] (each newline-terminated)
/// to [existing], reordered only if needed to restore the prefix order. When two
/// stars each own a prefix of the other's name no valid order exists, and the
/// plain append is returned.
String appendToSefstars(String existing, List<String> lines) {
  // Don't glue the first line onto a file lacking a trailing newline.
  final separator = existing.isEmpty || existing.endsWith('\n') ? '' : '\n';
  final appended = '$existing$separator${lines.join()}';
  return fixPrefixOrder(appended) ?? appended;
}

/// Prefix-order violations in [content], in file order.
@visibleForTesting
List<PrefixViolation> prefixOrderViolations(String content) =>
    _SefFile.parse(content).violations();

/// [content] reordered to have no prefix-order violations — unchanged when it
/// already has none, null when no valid order was found.
String? fixPrefixOrder(String content) {
  final file = _SefFile.parse(content);
  final moves = file.fixOrder();
  if (moves == null) return null;
  return moves == 0 ? content : file.render();
}

/// One star's run of consecutive same-nomenclature data lines, with the comment
/// lines that precede it, so that moving a star moves its comments too.
class _Unit {
  _Unit(this.nomen, this.lines, String firstData)
    : position = _linePosition(firstData) {
    addName(firstData);
  }

  final String nomen;
  final List<String> lines;
  final ({double ra, double dec})? position;
  final List<String> nameKeys = [];

  void addName(String dataLine) {
    final key = starNameKey(dataLine.split(',').first.trim());
    if (key.isNotEmpty) nameKeys.add(key);
  }

  bool sameStar(_Unit other) {
    if (nomen == other.nomen) return true;
    final a = position;
    final b = other.position;
    if (a == null || b == null) return false;
    final dRa = (a.ra - b.ra) * math.cos(a.dec * math.pi / 180);
    final dDec = a.dec - b.dec;
    return math.sqrt(dRa * dRa + dDec * dDec) * 3600 <= _sameStarArcsec;
  }
}

class _SefFile {
  _SefFile(this.prologue, this.units, this.epilogue);

  factory _SefFile.parse(String content) {
    var prologue = const <String>[];
    final units = <_Unit>[];
    var pending = <String>[];
    for (final line in const LineSplitter().convert(content)) {
      if (!isStarDataLine(line)) {
        pending.add(line);
        continue;
      }
      final fields = line.split(',');
      final nomen = fields.length > 1 ? fields[1].trim() : '';
      if (units.isNotEmpty && units.last.nomen == nomen) {
        units.last
          ..lines.addAll(pending)
          ..lines.add(line)
          ..addName(line);
      } else {
        if (units.isEmpty) {
          // The file header stays put; only the `#0#` star headers directly
          // above the first record belong to the first star.
          final split = pending.lastIndexWhere((l) => !l.startsWith('#0#')) + 1;
          prologue = pending.sublist(0, split);
          pending = pending.sublist(split);
        }
        units.add(_Unit(nomen, [...pending, line], line));
      }
      pending = [];
    }
    return _SefFile(prologue, units, pending);
  }

  final List<String> prologue;
  final List<_Unit> units;
  final List<String> epilogue;

  String render() => [
    ...prologue,
    for (final unit in units) ...unit.lines,
    ...epilogue,
  ].map((line) => '$line\n').join();

  List<PrefixViolation> violations() {
    // Sorted by key, the names a key is a prefix of form one contiguous run
    // starting at the key itself.
    final index =
        <({String key, int unit})>[
          for (final (u, unit) in units.indexed)
            for (final key in unit.nameKeys) (key: key, unit: u),
        ]..sort((a, b) {
          final byKey = a.key.compareTo(b.key);
          return byKey != 0 ? byKey : a.unit.compareTo(b.unit);
        });

    final out = <PrefixViolation>[];
    for (var i = 0; i < index.length; i++) {
      final (key: short, unit: later) = index[i];
      // Every lookup returns the first of exact duplicates, so only a key's
      // first occurrence matters.
      if (i > 0 && index[i - 1].key == short) continue;
      ({String key, int unit})? hit;
      for (var j = i + 1; j < index.length; j++) {
        final candidate = index[j];
        if (!candidate.key.startsWith(short)) break;
        if (candidate.key.length > short.length &&
            candidate.unit < (hit?.unit ?? later) &&
            !units[candidate.unit].sameStar(units[later])) {
          hit = candidate;
        }
      }
      if (hit != null) {
        out.add((later: later, earlier: hit.unit, short: short, long: hit.key));
      }
    }
    out.sort((a, b) {
      final byLater = a.later.compareTo(b.later);
      return byLater != 0 ? byLater : a.earlier.compareTo(b.earlier);
    });
    return out;
  }

  /// Move the later star of each violation to just before the earlier one until
  /// none remain. A move can expose stars it jumped over, which later passes
  /// fix. Returns the number of moves, or null if the order did not converge.
  int? fixOrder() {
    final limit = units.length * 2;
    var moves = 0;
    while (true) {
      final found = violations();
      if (found.isEmpty) return moves;
      if (moves >= limit) return null;
      final v = found.first;
      units.insert(v.earlier, units.removeAt(v.later));
      moves++;
    }
  }
}

/// ICRS position in degrees from a data line, or null if it has none.
({double ra, double dec})? _linePosition(String line) {
  final fields = [for (final f in line.split(',')) f.trim()];
  if (fields.length < 9) return null;
  final n = [for (final f in fields.sublist(3, 9)) double.tryParse(f)];
  if (n case [
    final raH?,
    final raM?,
    final raS?,
    final decD?,
    final decM?,
    final decS?,
  ]) {
    final dec = decD.abs() + decM / 60 + decS / 3600;
    return (
      ra: (raH + raM / 60 + raS / 3600) * 15,
      dec: fields[6].startsWith('-') ? -dec : dec,
    );
  }
  return null;
}
