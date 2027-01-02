// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import '../context_state.dart';
import '../swe_constants.dart';
import 'applied_globals.dart';
import 'ephe_stand_in.dart';
import 'rust_eph.dart';

class EphemerisRunner {
  EphemerisRunner() : _eph = RustEph();

  final RustEph _eph;
  AppliedGlobals? _last;

  /// In use while files of [_last] are damaged.
  EpheStandIn? _standIn;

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

  /// Configure the engine for work that reads no sidereal position, such as ΔT.
  ///
  /// Needs no instant: an ayanamsha anchored to a star is left out instead of
  /// resolved. Any other stays in, so that a following [applyAt] with the same
  /// [globals] has nothing to reconfigure.
  void applyForDeltaT(AppliedGlobals globals) =>
      apply(globals.starAnchor == null ? globals : globals.withoutSidereal);

  static int _sourceFlag(EpheSource source) => switch (source) {
    EpheSource.swissEph => seFlgSwiEph,
    EpheSource.jpl => seFlgJplEph,
    EpheSource.moshier => seFlgMosEph,
  };

  /// Configure the engine for [globals]. Files the engine refuses as damaged
  /// are left out, so only what needs them fails.
  ///
  /// Throws [StateError] on an ayanamsha anchored to a star, so the app calls
  /// [applyAt] or [applyForDeltaT] instead.
  @visibleForTesting
  void apply(AppliedGlobals globals) {
    if (_last == globals) return;
    final known = _standIn;
    if (known != null && known.covers(globals)) {
      _eph.reconfigure(known.adapt(globals).toEphemerisConfig());
    } else {
      final standIn = _reconfigure(globals);
      known?.dispose();
      _standIn = standIn;
    }
    _last = globals;
  }

  /// Returns the stand-in it took, or null when no file is damaged.
  EpheStandIn? _reconfigure(AppliedGlobals globals) {
    try {
      _eph.reconfigure(globals.toEphemerisConfig());
      return null;
    } on rs.SweException catch (e) {
      // A file that cannot be opened is reported as not found.
      if (e is! rs.FileFormatException && e is! rs.FileNotFoundException) {
        rethrow;
      }
      final standIn = EpheStandIn.forDamageIn(globals);
      if (standIn == null) rethrow;
      try {
        _eph.reconfigure(standIn.adapt(globals).toEphemerisConfig());
        return standIn;
      } catch (_) {
        standIn.dispose();
        rethrow;
      }
    }
  }

  /// Make the engine close every ephemeris file, until the next [apply].
  ///
  /// Takes a configuration without a directory: with one, the engine opens the
  /// main-asteroid files and every `.se3` whatever the Ephemeris Source.
  void releaseFiles() {
    _eph.reconfigure(const rs.EphemerisConfig());
    _last = null;
    _standIn?.dispose();
    _standIn = null;
  }

  RustEph get eph => _eph;

  void close() {
    _eph.close();
    _standIn?.dispose();
    _standIn = null;
  }
}

final ephemerisRunnerProvider = Provider<EphemerisRunner>((ref) {
  final runner = EphemerisRunner();
  ref.onDispose(() => runner.close());
  return runner;
});
