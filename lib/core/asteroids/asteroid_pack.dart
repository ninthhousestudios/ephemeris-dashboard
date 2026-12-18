// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

/// The asteroid data pack (`asteroid_data.zip`, Swiss Ephemeris `asteroids/`):
/// names and theme lists of every named asteroid, plus discovery and naming
/// notes. Pure: parsing only, no file system, so it is testable anywhere and
/// runs in a background isolate. Format: the pack's own `README.md`.
///
/// The tables are tab-separated with no quoting. A CSV reader would be wrong:
/// some naming texts begin with a literal double quote.

/// One theme list, e.g. `mythgr` "Greek/Roman myth".
@immutable
class AsteroidTheme {
  const AsteroidTheme({
    required this.key,
    required this.group,
    required this.label,
    required this.title,
  });

  final String key;

  /// Mythology, Orbits, People, Places or Nature.
  final String group;

  /// Short, e.g. "Greek/Roman myth".
  final String label;

  /// Long, e.g. "Asteroids named from Greek and Roman mythology".
  final String title;
}

/// One search result.
typedef AsteroidHit = ({int number, String name});

/// Names and themes, loaded whenever the pack is installed. The naming texts
/// are not here: see [readAsteroidNote].
///
/// The pack's `year_from`/`year_to` are deliberately not kept: they describe
/// the long asteroid files, not the short ones the app downloads.
class AsteroidPack {
  AsteroidPack._(this.names, this.themes, this._members)
    : _numbers = List.unmodifiable(names.keys.toList()..sort()),
      _folded = {
        for (final MapEntry(:key, :value) in names.entries)
          key: foldForSearch(value),
      };

  /// Name by asteroid number.
  final Map<int, String> names;

  /// In the pack's order (grouped).
  final List<AsteroidTheme> themes;

  final Map<String, List<int>> _members;
  final List<int> _numbers;
  final Map<int, String> _folded;

  /// Numbers of the asteroids in theme [key], ascending. Empty for an unknown
  /// key.
  List<int> membersOf(String key) => _members[key] ?? const [];

  /// Asteroids whose name or number matches [query], ignoring case and accents
  /// (`danae` finds Danaë). An exact match comes first, then prefix matches,
  /// then names containing the query; each group by number. A leading `#` or
  /// `(` is ignored, so `#433` and `(433)` find Eros.
  List<AsteroidHit> search(String query, {int limit = 50}) {
    final q = foldForSearch(
      query.trim().replaceFirst(RegExp(r'^[#(]'), ''),
    ).replaceFirst(RegExp(r'\)$'), '').trim();
    if (q.isEmpty || limit <= 0) return const [];
    final exact = <int>[];
    final prefix = <int>[];
    final contains = <int>[];
    for (final n in _numbers) {
      final name = _folded[n] ?? '';
      final number = '$n';
      if (name == q || number == q) {
        exact.add(n);
      } else if (name.startsWith(q) || number.startsWith(q)) {
        if (prefix.length < limit) prefix.add(n);
      } else if (contains.length < limit && name.contains(q)) {
        contains.add(n);
      }
    }
    return [
      for (final n in [...exact, ...prefix, ...contains].take(limit))
        (number: n, name: names[n] ?? '#$n'),
    ];
  }

  /// Reads `asteroids.tsv` and `themes.tsv` from the zip [bytes]. Throws
  /// [FormatException] when either is missing or has no usable rows.
  factory AsteroidPack.fromZip(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    return AsteroidPack.parse(
      asteroidsTsv: _entryText(archive, 'asteroids.tsv'),
      themesTsv: _entryText(archive, 'themes.tsv'),
    );
  }

  factory AsteroidPack.parse({
    required String asteroidsTsv,
    required String themesTsv,
  }) {
    final names = <int, String>{};
    final members = <String, List<int>>{};
    final asteroids = PackTable.parse(asteroidsTsv);
    for (final row in asteroids.rows) {
      final number = int.tryParse(asteroids.cell(row, 'number'));
      final name = asteroids.cell(row, 'name');
      if (number == null || name.isEmpty) continue;
      names[number] = name;
      for (final key in asteroids.cell(row, 'themes').split(',')) {
        final k = key.trim();
        if (k.isNotEmpty) (members[k] ??= []).add(number);
      }
    }
    if (names.isEmpty) {
      throw const FormatException('asteroids.tsv has no asteroids');
    }
    final themeTable = PackTable.parse(themesTsv);
    final themes = [
      for (final row in themeTable.rows)
        if (themeTable.cell(row, 'key') case final key when key.isNotEmpty)
          AsteroidTheme(
            key: key,
            group: themeTable.cell(row, 'group'),
            label: themeTable.cell(row, 'label'),
            title: themeTable.cell(row, 'title'),
          ),
    ];
    for (final list in members.values) {
      list.sort();
    }
    return AsteroidPack._(Map.unmodifiable(names), List.unmodifiable(themes), {
      for (final MapEntry(:key, :value) in members.entries)
        key: List.unmodifiable(value),
    });
  }
}

/// What the pack says about one asteroid. Each text must be shown with its
/// source, and a naming text is under the licence in [namingLicence], not the
/// Swiss Ephemeris one.
@immutable
class AsteroidNote {
  const AsteroidNote({
    required this.number,
    required this.name,
    this.discovery = '',
    this.discoverySource = '',
    this.naming = '',
    this.namingSource = '',
    this.namingLicence = '',
    this.meaning = '',
    this.meaningSource = '',
  });

  final int number;
  final String name;
  final String discovery;
  final String discoverySource;
  final String naming;
  final String namingSource;

  /// `MPC`, `CC-BY-4.0`, `CC-BY-SA-4.0`, `JPL` or `SE`.
  final String namingLicence;
  final String meaning;
  final String meaningSource;
}

/// The note on asteroid [number], from the zip [bytes], or null when the pack
/// has none. Decompresses `naming.tsv` (8 MB) and `discovery.tsv`, so it is
/// done when a note is asked for, not when the pack is loaded.
AsteroidNote? readAsteroidNote(Uint8List bytes, int number) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final naming = _rowFor(_entryText(archive, 'naming.tsv'), number);
  final discovery = _rowFor(_entryText(archive, 'discovery.tsv'), number);
  if (naming == null && discovery == null) return null;
  String n(String column) => naming?.$1.cell(naming.$2, column) ?? '';
  String d(String column) => discovery?.$1.cell(discovery.$2, column) ?? '';
  final name = n('name');
  return AsteroidNote(
    number: number,
    name: name.isNotEmpty ? name : d('name'),
    discovery: d('discovery'),
    discoverySource: d('source'),
    naming: n('naming'),
    namingSource: n('source'),
    namingLicence: n('licence'),
    meaning: n('meaning'),
    meaningSource: n('meaning_source'),
  );
}

/// The row keyed [number] in [tsv], found without splitting every line.
(PackTable, List<String>)? _rowFor(String tsv, int number) {
  final table = PackTable.parse(tsv, onlyKey: '$number');
  return table.rows.isEmpty ? null : (table, table.rows.first);
}

String _entryText(Archive archive, String basename) {
  for (final f in archive.files) {
    if (!f.isFile) continue;
    final name = f.name.split('/').last;
    if (name == basename) return utf8.decode(f.content);
  }
  throw FormatException('pack has no $basename');
}

/// One of the pack's tables: `#` comment lines, then a header line naming the
/// columns, then one tab-separated row per line. Columns are looked up by name,
/// so a column added later does not shift the others, and a short row reads as
/// empty strings.
class PackTable {
  PackTable._(this._columns, this.rows);

  final Map<String, int> _columns;
  final List<List<String>> rows;

  /// With [onlyKey], keeps only rows whose first column is [onlyKey].
  factory PackTable.parse(String tsv, {String? onlyKey}) {
    Map<String, int>? columns;
    final rows = <List<String>>[];
    final keyPrefix = onlyKey == null ? null : '$onlyKey\t';
    for (final line in const LineSplitter().convert(tsv)) {
      if (line.isEmpty || line.startsWith('#')) continue;
      if (columns == null) {
        final header = line.split('\t');
        columns = {for (var i = 0; i < header.length; i++) header[i].trim(): i};
        continue;
      }
      if (keyPrefix != null && !line.startsWith(keyPrefix)) continue;
      rows.add(line.split('\t'));
    }
    return PackTable._(columns ?? const {}, rows);
  }

  /// The cell of [row] in [column]; empty when either is absent.
  String cell(List<String> row, String column) {
    final i = _columns[column];
    return i == null || i >= row.length ? '' : row[i];
  }
}

/// [s] lower-cased with accents removed, for matching what a user types
/// against a name: `Danaë` → `danae`, `Šteins` → `steins`.
String foldForSearch(String s) {
  final out = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    out.write(_fold[ch] ?? ch);
  }
  return out.toString();
}

/// Covers every non-ASCII letter in the pack's names (and the rest of Latin-1
/// and Latin Extended-A), so the fold needs no Unicode normalisation library.
const _fold = <String, String>{
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', //
  'ă': 'a', 'ą': 'a', 'æ': 'ae',
  'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'ċ': 'c', 'č': 'c',
  'ď': 'd', 'đ': 'd', 'ð': 'd',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e', //
  'ę': 'e', 'ě': 'e',
  'ĝ': 'g', 'ğ': 'g', 'ġ': 'g', 'ģ': 'g',
  'ĥ': 'h', 'ħ': 'h',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ĩ': 'i', 'ī': 'i', 'ĭ': 'i', //
  'į': 'i', 'ı': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ĺ': 'l', 'ļ': 'l', 'ľ': 'l', 'ŀ': 'l', 'ł': 'l',
  'ñ': 'n', 'ń': 'n', 'ņ': 'n', 'ň': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', //
  'ŏ': 'o', 'ő': 'o', 'œ': 'oe',
  'ŕ': 'r', 'ŗ': 'r', 'ř': 'r',
  'ś': 's', 'ŝ': 's', 'ş': 's', 'š': 's', 'ș': 's', 'ß': 'ss',
  'ţ': 't', 'ť': 't', 'ŧ': 't', 'ț': 't', 'ṭ': 't', 'þ': 'th',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ũ': 'u', 'ū': 'u', 'ŭ': 'u', //
  'ů': 'u', 'ű': 'u', 'ų': 'u',
  'ŵ': 'w',
  'ý': 'y', 'ÿ': 'y', 'ŷ': 'y',
  'ź': 'z', 'ż': 'z', 'ž': 'z',
  '’': "'", '‘': "'",
};
