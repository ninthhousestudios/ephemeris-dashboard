// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The definition of an ayanamsha by a star: [star] always stands at sidereal
/// [longitude].
///
/// Not an ayanamsha value. The value follows the star's proper motion and
/// aberration, so it exists only for a Moment; `EphemerisRunner.applyAt`
/// resolves it (swe-dashboard/144).
class StarAnchor {
  const StarAnchor({required this.star, required this.longitude});

  /// Search term for the engine's star lookup: a name, or `,nomenclature`.
  final String star;

  /// Sidereal longitude the star is held at, degrees.
  final double longitude;

  /// The definition in words, e.g. `Spica at 180°`.
  String get description {
    // Whole degrees read as "180", not Dart's "180.0".
    final degrees = longitude == longitude.truncateToDouble()
        ? longitude.toStringAsFixed(0)
        : '$longitude';
    return '$star at $degrees°';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StarAnchor && star == other.star && longitude == other.longitude;

  @override
  int get hashCode => Object.hash(star, longitude);
}
