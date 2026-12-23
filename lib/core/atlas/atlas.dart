// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ephe/dir_provider.dart';
import 'atlas_store.dart';

/// One city in the bundled gazetteer.
///
/// Geocoding data © GeoNames (CC BY 4.0). The [tz] IANA zone is retained from
/// the source and links the Context's derived UTC offset.
class LocationHit {
  const LocationHit({
    required this.name,
    required this.admin1,
    required this.country,
    required this.lat,
    required this.lon,
    required this.tz,
  });

  final String name;
  final String admin1;
  final String country;
  final double lat;
  final double lon;
  final String tz;

  /// Disambiguated display string, e.g. "Springfield, Illinois, United States".
  String get label =>
      admin1.isEmpty ? '$name, $country' : '$name, $admin1, $country';
}

/// A city and its great-circle distance from the place asked about.
typedef NearestCity = ({LocationHit city, double km});

/// Searchable gazetteer over a fixed set of cities.
abstract interface class Atlas {
  /// Cities matching [query], name-prefix matches first, then substring —
  /// each group already in descending-population order. Capped at [limit].
  List<LocationHit> search(String query, {int limit});

  /// The city closest to the coordinates (degrees), or null when none is within
  /// [maxKm].
  NearestCity? nearest(double lat, double lon, {required double maxKm});
}

/// In-memory atlas backed by the bundled TSV, pre-sorted by population so a
/// query is a single linear scan with no re-ranking.
class InMemoryAtlas implements Atlas {
  InMemoryAtlas._(this._entries, this._names);

  final List<LocationHit> _entries;
  // Lowercased names, parallel to [_entries] — precomputed so a keystroke
  // never re-lowercases the whole gazetteer.
  final List<String> _names;

  /// Parse the bundled `cities.tsv` (columns:
  /// name, admin1, country, lat, lon, population, tz).
  factory InMemoryAtlas.parse(String tsv) {
    final entries = <LocationHit>[];
    final names = <String>[];
    // Split on CRLF or LF: a Windows checkout (core.autocrlf=true) rewrites
    // the bundled asset to CRLF, which would otherwise leave a trailing \r on
    // the last column (tz) and break the timezone lookup (swe-dashboard/119).
    for (final line in tsv.split(RegExp(r'\r?\n'))) {
      if (line.isEmpty) continue;
      final f = line.split('\t');
      if (f.length < 7) continue;
      final lat = double.tryParse(f[3]);
      final lon = double.tryParse(f[4]);
      if (lat == null || lon == null) continue;
      entries.add(
        LocationHit(
          name: f[0],
          admin1: f[1],
          country: f[2],
          lat: lat,
          lon: lon,
          tz: f[6],
        ),
      );
      names.add(f[0].toLowerCase());
    }
    return InMemoryAtlas._(entries, names);
  }

  @override
  List<LocationHit> search(String query, {int limit = 50}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final prefix = <LocationHit>[];
    final contains = <LocationHit>[];
    for (var i = 0; i < _entries.length; i++) {
      final n = _names[i];
      if (n.startsWith(q)) {
        prefix.add(_entries[i]);
        if (prefix.length >= limit) break;
      } else if (n.contains(q) && contains.length < limit) {
        contains.add(_entries[i]);
      }
    }
    for (final c in contains) {
      if (prefix.length >= limit) break;
      prefix.add(c);
    }
    return prefix;
  }

  static const double _earthRadiusKm = 6371;
  static const double _radPerDeg = math.pi / 180;

  @override
  NearestCity? nearest(double lat, double lon, {required double maxKm}) {
    LocationHit? best;
    var bestKm = maxKm;
    final cosLat = math.cos(lat * _radPerDeg);
    for (final c in _entries) {
      // The latitude difference alone is a lower bound on the distance, which
      // rules out nearly every city without any trigonometry.
      final dLat = (c.lat - lat) * _radPerDeg;
      if (dLat.abs() * _earthRadiusKm > bestKm) continue;
      // Haversine. sin² has period 180°, so ±180° longitude needs no unwrapping.
      final sLat = math.sin(dLat / 2);
      final sLon = math.sin((c.lon - lon) * _radPerDeg / 2);
      final h =
          sLat * sLat + cosLat * math.cos(c.lat * _radPerDeg) * sLon * sLon;
      final km = 2 * _earthRadiusKm * math.asin(math.min(1, math.sqrt(h)));
      if (km > bestKm || (km == bestKm && best != null)) continue;
      best = c;
      bestKm = km;
    }
    return best == null ? null : (city: best, km: bestKm);
  }
}

/// Loads the gazetteer once, preferring a higher-coverage tier the user has
/// downloaded into `<ephe-root>/atlas/` over the bundled cities5000. On web
/// (no managed filesystem) this is always the bundle.
///
/// Not reactive to the filesystem: the ephemeris manager invalidates this
/// provider when an atlas tier is downloaded or deleted.
final atlasProvider = FutureProvider<Atlas>((ref) async {
  final dir = ref.watch(resolvedEphePathProvider);
  if (dir != null) {
    final installed = await loadInstalledAtlasTsv(dir);
    if (installed != null) return InMemoryAtlas.parse(installed);
  }
  final tsv = await rootBundle.loadString('assets/atlas/cities.tsv');
  return InMemoryAtlas.parse(tsv);
});
