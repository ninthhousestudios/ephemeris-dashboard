// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import '../context_state.dart';
import '../swe_constants.dart';
import 'applied_globals.dart';
import 'rust_eph.dart';

class EphemerisRunner {
  EphemerisRunner() : _eph = RustEph();

  final RustEph _eph;
  AppliedGlobals? _last;

  /// Configure the engine for a calculation at [jdUt].
  ///
  /// Same as [apply] unless the ayanamsha is anchored to a star. Then the
  /// star's tropical longitude at [jdUt] gives the value, and the engine is
  /// configured with that value at that instant, so the configuration is right
  /// for [jdUt] only. A failed star lookup throws; there is no fallback zodiac.
  void applyAt(AppliedGlobals globals, double jdUt) {
    final anchor = globals.starAnchor;
    if (anchor == null) return apply(globals);

    final tropical = globals.withoutSidereal;
    // The star's tropical place does not depend on the sidereal mode, so an
    // engine that differs only in that is used as it stands.
    if (_last?.withoutSidereal != tropical) apply(tropical);
    final starLon = _eph
        .fixstar2Ut(
          anchor.star,
          jdUt,
          _sourceFlag(globals.epheSource) |
              seFlgNoNut |
              (globals.starAnchorFlags & starAnchorFlagMask),
        )
        .longitude;
    if (!starLon.isFinite) {
      throw InvalidArgException(
        "No position for the ayanamsha's star '${anchor.star}'",
      );
    }
    // Dart's % is never negative for a positive divisor.
    apply(globals.anchoredAt(jdUt, (starLon - anchor.longitude) % 360));
  }

  static int _sourceFlag(EpheSource source) => switch (source) {
    EpheSource.swissEph => seFlgSwiEph,
    EpheSource.jpl => seFlgJplEph,
    EpheSource.moshier => seFlgMosEph,
  };

  void apply(AppliedGlobals globals) {
    if (_last != globals) {
      _eph.reconfigure(globals.toEphemerisConfig());
      _last = globals;
    }
  }

  /// Make the engine close every ephemeris file, until the next [apply].
  ///
  /// Takes a configuration without a directory: with one, the engine opens the
  /// main-asteroid files and every `.se3` whatever the Ephemeris Source.
  void releaseFiles() {
    _eph.reconfigure(const rs.EphemerisConfig());
    _last = null;
  }

  RustEph get eph => _eph;

  void close() => _eph.close();
}

final ephemerisRunnerProvider = Provider<EphemerisRunner>((ref) {
  final runner = EphemerisRunner();
  ref.onDispose(() => runner.close());
  return runner;
});
