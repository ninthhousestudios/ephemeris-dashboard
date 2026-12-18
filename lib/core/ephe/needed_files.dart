// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Which ephemeris file a failed Calculation was missing, worked out from what
/// was asked for — the body, the Moment, the Ephemeris Source — rather than
/// from the engine's message. Pure, so the choice is unit-tested without the
/// engine; whether the file is actually absent and downloadable is the
/// caller's question (`missingDownloadsProvider`).
library;

import '../context_state.dart' show EpheSource;
import '../swe_constants.dart';
import 'catalog.dart';
import 'filename_parser.dart';

/// The `.se3` file whose 600-year block holds [jdUt]: planets, Moon and the
/// main asteroids (Chiron, Pholus, Ceres–Vesta) in one file.
///
/// Blocks start at multiples of 600 proleptic Gregorian years (the calendar
/// [parseEpheFilename] reads the names in): `sepl_18.se3` is 1800–2400,
/// `seplm06.se3` is −600–0, `seplm132.se3` is −13200–−12600. Null for a
/// Moment that could not be computed (a NaN UT).
String? se3FilenameFor(double jdUt) {
  if (!jdUt.isFinite) return null;
  final year = gregorianYearOf(jdUt);
  final start = (year / 600).floor() * 600;
  final hundreds = (start.abs() ~/ 100).toString().padLeft(2, '0');
  return start >= 0 ? 'sepl_$hundreds.se3' : 'seplm$hundreds.se3';
}

/// The file computing [body] at [jdUt] from [source] reads, or null when it
/// reads none that could be downloaded.
///
/// - numbered asteroids (and comets) read their own file whatever the source;
///   MPC 1–4 are in the `.se3`;
/// - planetary moons read their `sat/` file whatever the source;
/// - Chiron, Pholus and Ceres–Vesta read the `.se3` whatever the source —
///   neither Moshier nor a JPL file has them;
/// - the planets, the Moon and the bodies derived from it read the `.se3`
///   under Swiss only: Moshier needs no file, and under JPL the one file is
///   the JPL file ([neededJplFile]), whose absence fails every body;
/// - the mean node and mean apogee, and the fictitious bodies, read nothing.
String? neededFileForBody(int body, double jdUt, EpheSource source) {
  if (body >= seAstOffset) {
    final mpc = body - seAstOffset;
    if (mpc < 1) return null;
    return mpc < 5 ? se3FilenameFor(jdUt) : asteroidFilenameFor(mpc);
  }
  if (body > sePlmoonOffset) return 'sepm$body.se1';
  if (body >= seChiron && body <= seVesta) return se3FilenameFor(jdUt);
  final readsPlanetFile =
      (body >= seSun && body <= seIntpPerg) &&
      body != seMeanNode &&
      body != seMeanApog;
  return readsPlanetFile && source == EpheSource.swissEph
      ? se3FilenameFor(jdUt)
      : null;
}

/// The JPL file the engine needs before it can compute anything, or null when
/// the source is not JPL.
String? neededJplFile(EpheSource source, String? jplFile) =>
    source == EpheSource.jpl ? jplFile : null;

/// The files a Calculation that failed as a whole (no body to blame) was
/// missing: the JPL file under JPL, the `.se3` for [jdUt] under Swiss. Nothing
/// under Moshier, where only a body's own file can be missing and the body is
/// not known here.
Set<String> neededFilesForCalculation(
  double jdUt,
  EpheSource source,
  String? jplFile,
) => switch (source) {
  EpheSource.jpl => {?jplFile},
  EpheSource.swissEph => {?se3FilenameFor(jdUt)},
  EpheSource.moshier => const {},
};
