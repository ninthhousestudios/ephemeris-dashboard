// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:swisseph_rs/swisseph_rs.dart' show InvalidArgException;

/// True when Swiss Ephemeris would read [name] as a catalogue line number rather
/// than a star name: `swe_fixstar` treats a search term that starts with a digit
/// as "the Nth star in sefstars.txt" and silently returns whatever star sits on
/// that line (`62 Sgr` resolves to 80 UMa), with no error. Such a name can never
/// be looked up by name, so it must not become a search key. A leading-comma
/// nomenclature term (`,62Sgr`) is a different lookup and is safe.
bool isLineNumberStarName(String name) {
  final n = name.trim();
  return n.isNotEmpty && _isAsciiDigit(n.codeUnitAt(0));
}

/// The term that looks up the star with traditional name [tradName] and
/// nomenclature [nomen] *by name*: [tradName], unless it is digit-led (the
/// shipped sefstars.txt has ~70 such, e.g. `14And`), in which case the
/// nomenclature lookup `,nomen`.
String starLookupTerm(String tradName, String nomen) =>
    isLineNumberStarName(tradName) ? ',$nomen' : tradName;

/// [starLookupTerm] for a star name as the engine resolves it (`trad,nomen`,
/// e.g. `Aldebaran,alTau`), for re-looking-up an already-resolved star.
String resolvedStarLookupTerm(String resolved) {
  final comma = resolved.indexOf(',');
  if (comma < 0) return resolved.trim();
  return starLookupTerm(
    resolved.substring(0, comma).trim(),
    resolved.substring(comma + 1).trim(),
  );
}

/// Reject a star name the engine would silently misread as a catalogue line
/// number (see [isLineNumberStarName]). Line-number lookup has no use in this
/// app, so every star name crossing the Ephemeris seam goes through here and a
/// digit-led name fails loudly instead of returning another star's position
/// (swe-dashboard/122). Throws [InvalidArgException] so it surfaces wherever a
/// "star not found" engine error already does.
void checkStarName(String? name) {
  if (name == null || !isLineNumberStarName(name)) return;
  final nomen = ',${name.trim().replaceAll(' ', '')}';
  throw InvalidArgException(
    "Star names can't start with a digit — Swiss Ephemeris reads "
    "'${name.trim()}' as a catalogue line number. "
    'Use the nomenclature form $nomen or the star\'s full name.',
  );
}

bool _isAsciiDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;
