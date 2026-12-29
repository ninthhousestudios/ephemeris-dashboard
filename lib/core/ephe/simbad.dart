// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async' show TimeoutException;
import 'dart:convert' show LineSplitter;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ephemeris/star_name.dart';
import 'sefstars_file.dart';

/// Dart port of swisseph-rs' `make-swe-stars` binary: query SIMBAD for a fixed
/// star, parse its ASCII record, and generate `sefstars.txt` catalog lines.
///
/// The catalog format is `search_key,nomenclature,ICRS,<astrometry…>,mag`. One
/// star yields several lines that share the astrometry but differ in the first
/// field (the search key): the nomenclature designation, the long form, the
/// traditional names, the HIP id, and any user-supplied custom names. Every
/// first field is independently searchable in the app's star search fields.

/// `sim-id` endpoints in the order tried: CDS, then its official mirrors at
/// IDIA (South Africa) and Harvard. IDIA goes first because Harvard has been
/// seen to accept connections and never answer, which costs a full
/// [simbadTimeout].
const simbadMirrors = [
  'https://simbad.cds.unistra.fr/simbad/sim-id',
  'https://simbad.idia.ac.za/simbad/sim-id',
  'https://simbad.harvard.edu/simbad/sim-id',
];

/// How long one mirror may take in total before the next is tried.
const simbadTimeout = Duration(seconds: 10);

/// Number of comma-separated fields a valid catalog data line must have.
const expectedFieldCount = 14;

/// A parsed SIMBAD record — the raw string fields that feed a catalog entry.
class SimbadStar {
  const SimbadStar({
    required this.names,
    required this.nomenName,
    required this.hipId,
    required this.raHour,
    required this.raMinute,
    required this.raSec,
    required this.decDegree,
    required this.decMinute,
    required this.decSec,
    required this.pmra,
    required this.pmde,
    required this.radVel,
    required this.parallax,
    required this.magV,
  });

  /// Every `NAME ...` identifier, whole and in SIMBAD order ("North Star", not
  /// "North"). For an object without any, the record's title line, which echoes
  /// the query ("Messier 39").
  final List<String> names;

  /// Main identifier, compacted: `* alf UMi` → `alfUMi`.
  final String nomenName;

  /// `HIP nnnn`, or null when SIMBAD lists no Hipparcos identifier.
  final String? hipId;
  final String raHour;
  final String raMinute;
  final String raSec;
  final String decDegree;
  final String decMinute;
  final String decSec;
  final String pmra;
  final String pmde;
  final String radVel;
  final String parallax;

  /// V magnitude; `0` when SIMBAD has none.
  final String magV;
}

/// Thrown when a SIMBAD query fails or its response cannot be parsed.
class SimbadException implements Exception {
  const SimbadException(this.message);
  final String message;
  @override
  String toString() => 'SimbadException: $message';
}

/// Thrown when SIMBAD explicitly reports the identifier is unknown (its `!!`
/// error line), as opposed to a network failure or an unreadable record. The
/// UI treats this as a name problem and offers spelling suggestions.
class SimbadNotFoundException extends SimbadException {
  const SimbadNotFoundException(super.message);
}

/// If [text] is a SIMBAD error response — a line beginning with `!!`, which is
/// how SIMBAD reports an unknown identifier (over HTTP 200) — return that
/// line's message; otherwise null.
String? simbadErrorLine(String text) {
  for (final line in const LineSplitter().convert(text)) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('!!')) {
      return trimmed.substring(2).trim();
    }
  }
  return null;
}

String simbadUrl(String base, String name) {
  final encoded = name.replaceAll(' ', '+');
  return '$base?Ident=$encoded&NbIdent=1&Radius=2&Radius.unit=arcmin'
      '&submit=submit%20id&output.format=ASCII';
}

/// Query SIMBAD for [name] and parse the ASCII record into a [SimbadStar].
///
/// Moves on to the next of [simbadMirrors] only when one is not answering as
/// SIMBAD: a transport error (including an HTTP error status or a timeout) or
/// a body that is not SIMBAD's. Anything SIMBAD itself says is final, so an
/// unknown identifier is not retried.
Future<SimbadStar> querySimbad(String name, Dio dio) async {
  final failures = <String>[];
  for (final base in simbadMirrors) {
    final host = Uri.parse(base).host;
    final cancel = CancelToken();
    final String body;
    try {
      final resp = await dio
          .get<String>(
            simbadUrl(base, name),
            options: Options(responseType: ResponseType.plain),
            cancelToken: cancel,
          )
          .timeout(simbadTimeout);
      body = resp.data ?? '';
    } on TimeoutException {
      cancel.cancel();
      failures.add('$host: no answer in ${simbadTimeout.inSeconds} s');
      continue;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      failures.add(
        '$host: ${status == null ? e.message ?? e.type.name : 'HTTP $status'}',
      );
      continue;
    }
    if (_isSimbadResponse(body)) return parseSimbadResponse(body);
    failures.add('$host: ${_notSimbadMessage(body)}');
  }
  throw SimbadException('No SIMBAD server answered — ${failures.join('; ')}');
}

const _recordHeader = 'C.D.S.';

String _firstLine(String text) => const LineSplitter()
    .convert(text)
    .map((l) => l.trim())
    .firstWhere((l) => l.isNotEmpty, orElse: () => '');

/// Whether [text] came from SIMBAD rather than, say, an HTML outage page. A
/// record opens with the `C.D.S.` banner, but the unknown-identifier reply is a
/// bare `!!` line without it.
bool _isSimbadResponse(String text) {
  final first = _firstLine(text);
  return first.startsWith(_recordHeader) || first.startsWith('!!');
}

String _notSimbadMessage(String text) => _firstLine(text).startsWith('<')
    ? 'returned an HTML page instead of a star record'
    : 'returned something other than a star record';

/// Parse a SIMBAD ASCII (`output.format=ASCII`) record. Every field is located
/// by its label, never by line number. Throws [SimbadNotFoundException] for
/// SIMBAD's own error reply, and [SimbadException] when [text] is not a SIMBAD
/// record or lacks a field a catalog entry needs. Port of swisseph-rs'
/// `make_swe_stars/simbad.rs`.
SimbadStar parseSimbadResponse(String text) {
  if (!_isSimbadResponse(text)) {
    throw SimbadException('SIMBAD ${_notSimbadMessage(text)}');
  }
  final error = simbadErrorLine(text);
  if (error != null) throw SimbadNotFoundException(error);

  final lines = const LineSplitter().convert(text);
  final icrs = _labeledNumbers(lines, 'Coordinates(ICRS', 6);
  final motion = _labeledNumbers(lines, 'Proper motions:', 2);
  final parallax = _labeledNumbers(lines, 'Parallax:', 1);
  final radVel = _labeledNumbers(lines, 'Radial Velocity:', 1);
  const fluxV = 'Flux V';
  final hasMagV = lines.any((l) => l.startsWith(fluxV));

  final idents = _identifiers(lines);
  final names = _identsWithPrefix(idents, 'NAME ').toList();
  final title = _titleLine(lines);
  final hip = _identsWithPrefix(idents, 'HIP ').firstOrNull;

  return SimbadStar(
    names: names.isEmpty && title != null ? [title] : names,
    nomenName: _mainId(lines),
    hipId: hip == null ? null : 'HIP $hip',
    raHour: icrs[0],
    raMinute: icrs[1],
    raSec: icrs[2],
    decDegree: icrs[3],
    decMinute: icrs[4],
    decSec: icrs[5],
    pmra: motion[0],
    pmde: motion[1],
    radVel: radVel.single,
    parallax: parallax.single,
    magV: hasMagV ? _labeledNumbers(lines, fluxV, 1).single : '0',
  );
}

final _whitespace = RegExp(r'\s+');

/// The first [count] values after the `:` on the line starting with [label],
/// each required to be a number (SIMBAD writes `~` for unknown).
List<String> _labeledNumbers(List<String> lines, String label, int count) {
  final field = label.replaceAll(':', '');
  final line = lines.where((l) => l.startsWith(label)).firstOrNull;
  if (line == null) {
    throw SimbadException("The SIMBAD record has no '$field' line.");
  }
  final values = line
      .substring(line.indexOf(':') + 1)
      .trim()
      .split(_whitespace)
      .take(count)
      .toList();
  if (values.length < count || values.any((v) => double.tryParse(v) == null)) {
    throw SimbadException(
      "The SIMBAD record has no usable '$field' value: '${line.trim()}'",
    );
  }
  return values;
}

/// The compact nomenclature key from SIMBAD's
/// `Object <MAIN_ID>  ---  <type>  ---  ...` line. A leading star-type marker
/// (`*`, `V*`, `**`) is dropped, so a Bayer or variable star collapses to
/// `alfTau` / `TCrB`; a catalogue object keeps its prefix, so `NGC 7092`
/// becomes `NGC7092`, which [nomenToLongForm] expands.
String _mainId(List<String> lines) {
  const label = 'Object ';
  final line = lines.where((l) => l.startsWith(label)).firstOrNull;
  final tokens = (line ?? label)
      .substring(label.length)
      .split('  ---')
      .first
      .trim()
      .split(_whitespace);
  final designation = tokens.length > 1 && tokens.first.endsWith('*')
      ? tokens.skip(1)
      : tokens;
  final nomen = designation.join();
  if (nomen.isEmpty) {
    throw const SimbadException('The SIMBAD record has no main identifier.');
  }
  return nomen;
}

/// The record's title: the line underlined with dashes.
String? _titleLine(List<String> lines) {
  final underline = lines.indexWhere(RegExp(r'^-+\s*$').hasMatch);
  if (underline < 1) return null;
  final title = lines[underline - 1].trim();
  return title.isEmpty ? null : title;
}

/// The `Identifiers (n):` section up to the next blank line, split on runs of
/// two or more spaces: SIMBAD pads identifiers into fixed columns, while one
/// identifier's own words are single-spaced.
List<String> _identifiers(List<String> lines) {
  final start = lines.indexWhere((l) => l.startsWith('Identifiers ('));
  if (start < 0) {
    throw const SimbadException(
      "The SIMBAD record has no 'Identifiers' section.",
    );
  }
  return [
    for (final line
        in lines
            .skip(start + 1)
            .skipWhile((l) => l.trim().isEmpty)
            .takeWhile((l) => l.trim().isNotEmpty))
      for (final ident in line.split('  '))
        if (ident.trim().isNotEmpty) ident.trim(),
  ];
}

Iterable<String> _identsWithPrefix(List<String> idents, String prefix) => idents
    .where((id) => id.startsWith(prefix))
    .map((id) => id.substring(prefix.length).trim());

/// Build the `sefstars.txt` lines for [star]. The first line is a `#0#` comment
/// header; the rest are catalog data lines, one per search key. [extraNames]
/// are user-supplied names to also register as search keys. Every line ends in
/// a newline. Port of `build_entry_lines`, plus the [extraNames] hook.
///
/// Search keys that start with a digit (a Flamsteed nomen like `62Sgr`, a
/// SIMBAD name like `62 Sgr`) are dropped — see [isLineNumberStarName]. The
/// star stays reachable by its nomenclature field (`,62Sgr`) and long form
/// (`Sagittarii62`); the comment header still lists every identifier. So are
/// keys containing a comma, which would shift every field after them, and keys
/// the engine cannot tell from an earlier one (see [starNameKey]).
List<String> buildEntryLines(
  SimbadStar star, {
  List<String> extraNames = const [],
}) {
  final nomen = star.nomenName;
  final longForm = nomenToLongForm(nomen);
  final dataFields =
      '$nomen,ICRS,${star.raHour},${star.raMinute},${star.raSec},'
      '${star.decDegree},${star.decMinute},${star.decSec},'
      '${star.pmra},${star.pmde},${star.radVel},${star.parallax},${star.magV}';

  final identifiers = [nomen, longForm, ...star.names, ?star.hipId];
  final seen = <String>{};
  return <String>[
    '#0# ${identifiers.join(', ')}\n',
    for (final key in [
      ...identifiers,
      for (final name in extraNames) name.trim(),
    ])
      if (key.isNotEmpty &&
          !key.contains(',') &&
          !isLineNumberStarName(key) &&
          seen.add(starNameKey(key)))
        '$key,$dataFields\n',
  ];
}

/// True when every non-comment line in [lines] has at least
/// [expectedFieldCount] comma-separated fields. Port of `validate_entry`.
bool validateEntry(List<String> lines) {
  for (final line in lines) {
    if (line.startsWith('#')) continue;
    if (line.trim().split(',').length < expectedFieldCount) return false;
  }
  return true;
}

/// Result of reconciling freshly-built entry lines against existing catalog
/// contents: [append] is what to write (comment header + kept data lines, or
/// empty when every key already exists), [added]/[skipped] are the first-field
/// search keys accepted and rejected as duplicates.
typedef DedupResult = ({
  List<String> append,
  List<String> added,
  List<String> skipped,
});

/// Drop any data line in [entryLines] whose search key (first field) already
/// appears in [existingContents], compared as the engine does ([starNameKey]):
/// a name differing only in case or spacing is never reached, since the first
/// line wins. The comment header is only emitted when at
/// least one data line survives.
DedupResult dedupEntries(String existingContents, List<String> entryLines) {
  final existing = <String>{};
  for (final line in const LineSplitter().convert(existingContents)) {
    if (!isStarDataLine(line)) continue;
    final key = starNameKey(line.split(',').first.trim());
    if (key.isNotEmpty) existing.add(key);
  }

  final comments = <String>[];
  final keptData = <String>[];
  final added = <String>[];
  final skipped = <String>[];
  for (final line in entryLines) {
    if (line.startsWith('#')) {
      comments.add(line);
      continue;
    }
    final first = line.split(',').first.trim();
    if (!existing.add(starNameKey(first))) {
      skipped.add(first);
    } else {
      keptData.add(line);
      added.add(first);
    }
  }

  return (
    append: keptData.isEmpty ? const <String>[] : [...comments, ...keptData],
    added: added,
    skipped: skipped,
  );
}

/// Provider for the SIMBAD HTTP client. Separate from the ephemeris downloader
/// so the two don't share timeouts (SIMBAD is a small text fetch).
final simbadDioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  ref.onDispose(dio.close);
  return dio;
});

String? greekToLong(String abbr) => switch (abbr) {
  'alf' => 'Alpha',
  'bet' => 'Beta',
  'gam' || 'g' => 'Gamma',
  'del' || 'd' => 'Delta',
  'eps' => 'Epsilon',
  'zet' => 'Zeta',
  'eta' => 'Eta',
  'tet' => 'Theta',
  'iot' => 'Iota',
  'kap' => 'Kappa',
  'lam' => 'Lambda',
  'mu.' => 'Mu',
  'nu.' => 'Nu',
  'ksi' => 'Xi',
  'omi' => 'Omicron',
  'pi.' => 'Pi',
  'rho' => 'Rho',
  'sig' => 'Sigma',
  'tau' => 'Tau',
  'ups' => 'Upsilon',
  'phi' => 'Phi',
  'chi' => 'Chi',
  'psi' => 'Psi',
  'ome' => 'Omega',
  _ => null,
};

String? constellationToLong(String abbr) => switch (abbr) {
  'Ari' => 'Arietis',
  'Tau' => 'Tauri',
  'Gem' => 'Geminorum',
  'Cnc' => 'Cancri',
  'Leo' => 'Leonis',
  'Vir' => 'Virginis',
  'Lib' => 'Librae',
  'Sco' => 'Scorpii',
  'Oph' => 'Ophiuci',
  'Sgr' => 'Sagittarii',
  'Cap' => 'Capricorni',
  'Aqr' => 'Aquarii',
  'And' => 'Andromedae',
  'Ant' => 'Antliae',
  'Aps' => 'Apodis',
  'Ara' => 'Arae',
  'Psc' => 'Piscium',
  'Eri' => 'Eridani',
  'Cae' => 'Caeli',
  'Cam' => 'Camelopardalis',
  'Cas' => 'Cassiopeiae',
  'Cen' => 'Centauri',
  'Cep' => 'Cephei',
  'UMa' => 'Ursae Majoris',
  'UMi' => 'Ursae Minoris',
  'Aql' => 'Aquilae',
  'Hyd' => 'Hydrae',
  'Sct' => 'Scuti',
  'Sex' => 'Sextantis',
  'Sge' => 'Sagittae',
  'Boo' => 'Bootis',
  'Dra' => 'Draconis',
  'Del' => 'Delphini',
  'Dor' => 'Doradus',
  'Equ' => 'Equulei',
  'For' => 'Fornacis',
  'Cyg' => 'Cygni',
  'Gru' => 'Gruis',
  'Ori' => 'Orionis',
  'Cet' => 'Ceti',
  'Cha' => 'Chamaeleontis',
  'Cir' => 'Circini',
  'Col' => 'Columbae',
  'Com' => 'Comae Berenices',
  'CrB' => 'Coronae Borealis',
  'CrA' => 'Coronae Australis',
  'TCrB' => 'TCoronae Borealis',
  'Crt' => 'Crateris',
  'Cru' => 'Crucis',
  'Crv' => 'Corvi',
  'CVn' => 'Canum Venaticorum',
  'CMa' => 'Canis Majoris',
  'CMi' => 'Canis Minoris',
  'Aur' => 'Aurigae',
  'Car' => 'Carinae',
  'Lyr' => 'Lyrae',
  'Lep' => 'Leporis',
  'Men' => 'Mensae',
  'Mic' => 'Microscopii',
  'Mon' => 'Monocerotis',
  'Mus' => 'Muscae',
  'Nor' => 'Normae',
  'Oct' => 'Octantis',
  'Ind' => 'Indi',
  'Pav' => 'Pavonis',
  'Peg' => 'Pegasi',
  'Phe' => 'Phoenicis',
  'LMi' => 'Leonis Minoris',
  'Lup' => 'Lupi',
  'Lyn' => 'Lyncis',
  'Ser' => 'Serpentis',
  'Tel' => 'Telescopii',
  'TrA' => 'Trianguli Australis',
  'Tri' => 'Trianguli',
  'Tuc' => 'Tucanae',
  'Her' => 'Herculis',
  'Hor' => 'Horologii',
  'Hya' => 'Hydrae',
  'Hyi' => 'Hydri',
  'Lac' => 'Lacertae',
  'Per' => 'Persei',
  'Pic' => 'Pictoris',
  'PsA' => 'Piscis Austrini',
  'Pup' => 'Puppis',
  'Pyx' => 'Pyxidis',
  'Ret' => 'Reticuli',
  'Scl' => 'Sculptoris',
  'Vel' => 'Velorum',
  'Vol' => 'Volantis',
  'Vul' => 'Vulpeculae',
  'VC' => 'Virgo Cluster',
  'M' => 'Messier Object',
  'NGC' => 'New General Catalogue',
  'HIP' => 'Hipparcos Catalogue',
  'HR' => 'Bright Star Catalogue',
  'HD' => 'Henry Draper Catalogue',
  _ => null,
};

/// Expand a compact nomenclature designation (Bayer/Flamsteed/HIP/Messier/NGC)
/// to its long human-readable form. Passes unknown forms through unchanged.
/// Port of `nomen_to_long_form`.
String nomenToLongForm(String rawNomen) {
  final nomen = rawNomen.startsWith(',') ? rawNomen.substring(1) : rawNomen;

  // Flamsteed: starts with digits, e.g. "48Lib".
  if (nomen.isNotEmpty && _isAsciiDigit(nomen.codeUnitAt(0))) {
    var split = nomen.length;
    for (var i = 0; i < nomen.length; i++) {
      if (!_isAsciiDigit(nomen.codeUnitAt(i))) {
        split = i;
        break;
      }
    }
    final number = nomen.substring(0, split);
    final constellation = nomen.substring(split);
    final long = constellationToLong(constellation);
    if (long != null) return '$long$number';
    return nomen;
  }

  // Special catalogue prefixes: NGC, HIP, HR, HD, VC.
  for (final prefix in const ['NGC', 'HIP', 'HR', 'HD', 'VC']) {
    if (nomen.startsWith(prefix)) {
      final long = constellationToLong(prefix);
      if (long != null) {
        final rest = nomen.substring(prefix.length).trim();
        return rest.isEmpty ? long : '$long $rest';
      }
    }
  }

  // Messier: starts with M but not "mu.".
  if (nomen.startsWith('M') && !nomen.startsWith('mu.')) {
    final long = constellationToLong('M');
    if (long != null) return '$long ${nomen.substring(1).trim()}';
  }

  // Bayer: 3-char greek + constellation, optionally with a numeric suffix on
  // the greek, e.g. "alfTau", "eps01Ori".
  if (nomen.length >= 4) {
    final greekAbbr = nomen.substring(0, 3);
    final remainder = nomen.substring(3);

    var numEnd = remainder.length;
    for (var i = 0; i < remainder.length; i++) {
      if (!_isAsciiDigit(remainder.codeUnitAt(i))) {
        numEnd = i;
        break;
      }
    }
    final number = remainder.substring(0, numEnd);
    final constellation = remainder.substring(numEnd);

    final lowerOrDot = greekAbbr
        .split('')
        .every(
          (c) => c == '.' || (c.toLowerCase() == c && c.toUpperCase() != c),
        );
    if (lowerOrDot) {
      final greekLong = greekToLong(greekAbbr);
      final constLong = constellationToLong(constellation);
      if (greekLong != null && constLong != null) {
        return number.isEmpty
            ? '$greekLong $constLong'
            : '$greekLong $constLong $number';
      }
    }
  }

  return nomen;
}

bool _isAsciiDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

/// Classic Levenshtein edit distance (insert/delete/substitute each cost 1),
/// case-insensitive. Used to suggest catalog names for a misspelled query.
int levenshtein(String a, String b) {
  final s = a.toLowerCase();
  final t = b.toLowerCase();
  if (s == t) return 0;
  if (s.isEmpty) return t.length;
  if (t.isEmpty) return s.length;

  var prev = List<int>.generate(t.length + 1, (i) => i);
  var curr = List<int>.filled(t.length + 1, 0);
  for (var i = 0; i < s.length; i++) {
    curr[0] = i + 1;
    for (var j = 0; j < t.length; j++) {
      final cost = s.codeUnitAt(i) == t.codeUnitAt(j) ? 0 : 1;
      final insertion = curr[j] + 1;
      final deletion = prev[j + 1] + 1;
      final substitution = prev[j] + cost;
      var best = insertion < deletion ? insertion : deletion;
      if (substitution < best) best = substitution;
      curr[j + 1] = best;
    }
    final tmp = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[t.length];
}

/// Candidate names within [maxDistance] edits of [query], nearest first,
/// de-duplicated (case-insensitively) and capped at [limit]. Kept free of any
/// catalog type so it stays in core: callers pass the candidate name strings.
List<String> closestNames(
  String query,
  Iterable<String> candidates, {
  int maxDistance = 2,
  int limit = 3,
}) {
  final q = query.trim();
  if (q.length < 3) return const [];

  final scored = <({String name, int dist})>[];
  final seen = <String>{};
  for (final candidate in candidates) {
    final name = candidate.trim();
    if (name.isEmpty) continue;
    // A length gap larger than maxDistance can't be bridged in that many edits,
    // so prune before the O(n*m) distance computation.
    if ((name.length - q.length).abs() > maxDistance) continue;
    if (!seen.add(name.toLowerCase())) continue;
    final d = levenshtein(q, name);
    if (d > 0 && d <= maxDistance) scored.add((name: name, dist: d));
  }
  scored.sort((a, b) => a.dist.compareTo(b.dist));
  return [for (final s in scored.take(limit)) s.name];
}
