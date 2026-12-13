// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import 'pref_field.dart';

const Object _sentinel = Object();

/// The user-settable fields of [AstroModelSettings].
enum AstroModelField {
  deltaT('Delta T'),
  precLongterm('Long-term precession'),
  precShortterm('Short-term precession'),
  nutation('Nutation'),
  bias('Frame bias'),
  siderealTime('Sidereal time'),
  jplhoraMode('JPL Horizons approximation'),
  deltaTUserdefSeconds('Delta T override'),
  tidalAcceleration('Tidal acceleration');

  const AstroModelField(this.label);

  final String label;
}

/// The Astronomical Models the Context asks the engine for.
///
/// Every field is nullable, and null means *Default*: follow whatever
/// swisseph_rs currently ships, so a package upgrade that moves a default
/// reaches users who never chose. A non-null value is an explicit, pinned
/// choice, even when it equals today's default (swe-dashboard/124).
class AstroModelSettings {
  const AstroModelSettings({
    this.deltaT,
    this.precLongterm,
    this.precShortterm,
    this.nutation,
    this.bias,
    this.siderealTime,
    this.jplhoraMode,
    this.deltaTUserdefSeconds,
    this.tidalAcceleration,
  });

  final rs.DeltaTModel? deltaT;
  final rs.PrecessionModel? precLongterm;
  final rs.PrecessionModel? precShortterm;
  final rs.NutationModel? nutation;
  final rs.BiasModel? bias;
  final rs.SiderealTimeModel? siderealTime;
  final rs.JplHoraMode? jplhoraMode;

  /// A fixed ΔT in seconds, replacing every ΔT model. Null uses the model.
  final double? deltaTUserdefSeconds;

  /// Tidal acceleration of the Moon in arcsec/century². Null lets the engine
  /// derive it from the Ephemeris Source.
  final double? tidalAcceleration;

  /// The package's own defaults: the single source of truth for what Default
  /// resolves to.
  static const _defaults = rs.AstroModels();

  /// The complete model set the engine computes with, Defaults filled in.
  rs.AstroModels get resolved => rs.AstroModels(
    deltaT: deltaT ?? _defaults.deltaT,
    precLongterm: precLongterm ?? _defaults.precLongterm,
    precShortterm: precShortterm ?? _defaults.precShortterm,
    nutation: nutation ?? _defaults.nutation,
    bias: bias ?? _defaults.bias,
    siderealTime: siderealTime ?? _defaults.siderealTime,
    jplhoraMode: jplhoraMode ?? _defaults.jplhoraMode,
    jplhorMode: _defaults.jplhorMode,
  );

  /// [deltaTUserdefSeconds] in days, the engine's unit.
  double? get deltaTUserdefDays => switch (deltaTUserdefSeconds) {
    final seconds? => seconds / 86400.0,
    null => null,
  };

  /// The fields whose pinned value differs from the package default. The two
  /// numeric overrides have no default value to equal, so setting one counts.
  List<AstroModelField> get pinnedNonDefault {
    final r = resolved;
    return [
      if (r.deltaT != _defaults.deltaT) AstroModelField.deltaT,
      if (r.precLongterm != _defaults.precLongterm)
        AstroModelField.precLongterm,
      if (r.precShortterm != _defaults.precShortterm)
        AstroModelField.precShortterm,
      if (r.nutation != _defaults.nutation) AstroModelField.nutation,
      if (r.bias != _defaults.bias) AstroModelField.bias,
      if (r.siderealTime != _defaults.siderealTime)
        AstroModelField.siderealTime,
      if (r.jplhoraMode != _defaults.jplhoraMode) AstroModelField.jplhoraMode,
      if (deltaTUserdefSeconds != null) AstroModelField.deltaTUserdefSeconds,
      if (tidalAcceleration != null) AstroModelField.tidalAcceleration,
    ];
  }

  /// Passing null resets a field to Default; omitting it keeps the value.
  AstroModelSettings copyWith({
    Object? deltaT = _sentinel,
    Object? precLongterm = _sentinel,
    Object? precShortterm = _sentinel,
    Object? nutation = _sentinel,
    Object? bias = _sentinel,
    Object? siderealTime = _sentinel,
    Object? jplhoraMode = _sentinel,
    Object? deltaTUserdefSeconds = _sentinel,
    Object? tidalAcceleration = _sentinel,
  }) {
    T? pick<T>(Object? next, T? current) =>
        identical(next, _sentinel) ? current : next as T?;
    return AstroModelSettings(
      deltaT: pick(deltaT, this.deltaT),
      precLongterm: pick(precLongterm, this.precLongterm),
      precShortterm: pick(precShortterm, this.precShortterm),
      nutation: pick(nutation, this.nutation),
      bias: pick(bias, this.bias),
      siderealTime: pick(siderealTime, this.siderealTime),
      jplhoraMode: pick(jplhoraMode, this.jplhoraMode),
      deltaTUserdefSeconds: pick(
        deltaTUserdefSeconds,
        this.deltaTUserdefSeconds,
      ),
      tidalAcceleration: pick(tidalAcceleration, this.tidalAcceleration),
    );
  }

  /// Pinned fields only, enums by name. Non-finite numbers are not JSON and
  /// not settings, so they are left out.
  Map<String, Object> toJson() => {
    'deltaT': ?deltaT?.name,
    'precLongterm': ?precLongterm?.name,
    'precShortterm': ?precShortterm?.name,
    'nutation': ?nutation?.name,
    'bias': ?bias?.name,
    'siderealTime': ?siderealTime?.name,
    'jplhoraMode': ?jplhoraMode?.name,
    'deltaTUserdefSeconds': ?_finite(deltaTUserdefSeconds),
    'tidalAcceleration': ?_finite(tidalAcceleration),
  };

  /// Never throws: a field that is missing, mistyped or names a model that no
  /// longer exists decodes to Default, independently of the other fields.
  static AstroModelSettings fromJson(
    Map<String, Object?> json,
  ) => AstroModelSettings(
    deltaT: _byName(rs.DeltaTModel.values, json['deltaT']),
    precLongterm: _byName(rs.PrecessionModel.values, json['precLongterm']),
    precShortterm: _byName(rs.PrecessionModel.values, json['precShortterm']),
    nutation: _byName(rs.NutationModel.values, json['nutation']),
    bias: _byName(rs.BiasModel.values, json['bias']),
    siderealTime: _byName(rs.SiderealTimeModel.values, json['siderealTime']),
    jplhoraMode: _byName(rs.JplHoraMode.values, json['jplhoraMode']),
    deltaTUserdefSeconds: _finite(json['deltaTUserdefSeconds']),
    tidalAcceleration: _finite(json['tidalAcceleration']),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AstroModelSettings &&
          deltaT == other.deltaT &&
          precLongterm == other.precLongterm &&
          precShortterm == other.precShortterm &&
          nutation == other.nutation &&
          bias == other.bias &&
          siderealTime == other.siderealTime &&
          jplhoraMode == other.jplhoraMode &&
          deltaTUserdefSeconds == other.deltaTUserdefSeconds &&
          tidalAcceleration == other.tidalAcceleration;

  @override
  int get hashCode => Object.hash(
    deltaT,
    precLongterm,
    precShortterm,
    nutation,
    bias,
    siderealTime,
    jplhoraMode,
    deltaTUserdefSeconds,
    tidalAcceleration,
  );
}

E? _byName<E extends Enum>(List<E> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}

double? _finite(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

/// [AstroModelSettings] as one JSON object of its pinned fields.
class AstroModelSettingsPrefCodec extends PrefCodec<AstroModelSettings> {
  const AstroModelSettingsPrefCodec();

  @override
  void write(SharedPreferences prefs, String key, AstroModelSettings value) =>
      prefs.setString(key, jsonEncode(value.toJson()));

  @override
  AstroModelSettings? read(SharedPreferences prefs, String key) {
    final raw = prefs.getString(key);
    if (raw == null) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null; // Not JSON at all: treat as nothing stored.
    }
    return decoded is Map<String, Object?>
        ? AstroModelSettings.fromJson(decoded)
        : null;
  }
}

// --------------- Label catalog ---------------
//
// Exhaustive switches on purpose: a model added by a package upgrade is a
// compile error here rather than an unlabelled choice.

extension DeltaTModelLabel on rs.DeltaTModel {
  String get label => switch (this) {
    rs.DeltaTModel.stephensonMorrison1984 => 'Stephenson & Morrison 1984',
    rs.DeltaTModel.stephenson1997 => 'Stephenson 1997',
    rs.DeltaTModel.stephensonMorrison2004 => 'Stephenson & Morrison 2004',
    rs.DeltaTModel.espenakMeeus2006 => 'Espenak & Meeus 2006',
    rs.DeltaTModel.stephensonEtc2016 => 'Stephenson et al. 2016',
    rs.DeltaTModel.stephensonEtc2020 => 'Stephenson et al. 2020',
  };
}

extension PrecessionModelLabel on rs.PrecessionModel {
  String get label => switch (this) {
    rs.PrecessionModel.iau1976 => 'IAU 1976',
    rs.PrecessionModel.laskar1986 => 'Laskar 1986',
    rs.PrecessionModel.willEpsLask => 'Williams 1994 / Laskar obliquity',
    rs.PrecessionModel.williams1994 => 'Williams 1994',
    rs.PrecessionModel.simon1994 => 'Simon et al. 1994',
    rs.PrecessionModel.iau2000 => 'IAU 2000',
    rs.PrecessionModel.bretagnon2003 => 'Bretagnon et al. 2003',
    rs.PrecessionModel.iau2006 => 'IAU 2006',
    rs.PrecessionModel.vondrak2011 => 'Vondrák et al. 2011',
    rs.PrecessionModel.owen1990 => 'Owen 1990',
    rs.PrecessionModel.newcomb => 'Newcomb',
    rs.PrecessionModel.vondrakOwen => 'Vondrák 2011 / Owen 1990',
  };
}

extension NutationModelLabel on rs.NutationModel {
  String get label => switch (this) {
    rs.NutationModel.iau1980 => 'IAU 1980',
    rs.NutationModel.iauCorr1987 => 'IAU 1980 (Herring 1987 corrections)',
    rs.NutationModel.iau2000A => 'IAU 2000A',
    rs.NutationModel.iau2000B => 'IAU 2000B',
    rs.NutationModel.woolard => 'Woolard 1953',
  };
}

extension BiasModelLabel on rs.BiasModel {
  String get label => switch (this) {
    rs.BiasModel.none => 'None',
    rs.BiasModel.iau2000 => 'IAU 2000',
    rs.BiasModel.iau2006 => 'IAU 2006',
  };
}

extension SiderealTimeModelLabel on rs.SiderealTimeModel {
  String get label => switch (this) {
    rs.SiderealTimeModel.iau1976 => 'IAU 1976',
    rs.SiderealTimeModel.iau2006 => 'IAU 2006',
    rs.SiderealTimeModel.iersConv2010 => 'IERS Conventions 2010',
    rs.SiderealTimeModel.longterm => 'Long-term',
  };
}

extension JplHoraModeLabel on rs.JplHoraMode {
  String get label => switch (this) {
    rs.JplHoraMode.v1 => 'Version 1',
    rs.JplHoraMode.v2 => 'Version 2',
    rs.JplHoraMode.v3 => 'Version 3',
  };
}
