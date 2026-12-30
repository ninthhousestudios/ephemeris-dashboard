// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/swe_constants.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/flag_masks.dart';
import '../../core/calculation/moment.dart';
import '../../core/calculation/run_tab_calc.dart';
import '../../core/context_provider.dart';
import '../../core/ephemeris/ephemeris.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/jd_utils.dart';
import '../../core/output_clock.dart';
import '../../core/persisted_state.dart';
import '../../core/pref_field.dart';
import '../../core/swe_utils.dart';
import '../../layout/tab_definitions.dart';

// ── rsmi type flags ───────────────────────────────────────────────────────────

const int rsCalcRise = 1;
const int rsCalcSet = 2;
const int rsCalcMtransit = 4;
const int rsCalcItransit = 8;

// ── Modifier model ────────────────────────────────────────────────────────────
//
// The rsmi bitmask is derived from an explicit, non-contradictory model rather
// than edited bit-by-bit. Several Swiss Ephemeris bits overlap in meaning —
// Hindu Rising is a composite that subsumes Disc Center + No Refraction — so a
// raw bitmask lets two chips light inconsistently or contradict each other
// (e.g. Disc Bottom + Hindu Rising, which forces Disc Center). Modelling the
// intent and computing the bits in one place makes those states unrepresentable.

/// Which point on the body's disc a rise/set is referenced to. Mutually
/// exclusive; [upperLimb] is the Swiss Ephemeris default (no bit set).
enum DiscReference { upperLimb, center, bottom }

/// Twilight reference for rise/set. Mutually exclusive. Applies to the Sun only;
/// Swiss Ephemeris ignores it for other bodies.
enum TwilightMode { none, civil, nautical, astronomical }

/// The rise/set modifier options. Immutable; the raw `rsmi` bitmask is a derived
/// view ([rsmi]), never stored.
class RiseSetModifiers {
  const RiseSetModifiers({
    this.disc = DiscReference.upperLimb,
    this.noRefraction = false,
    this.hinduRising = false,
    this.twilight = TwilightMode.none,
  });

  final DiscReference disc;
  final bool noRefraction;
  final bool hinduRising;
  final TwilightMode twilight;

  RiseSetModifiers copyWith({
    DiscReference? disc,
    bool? noRefraction,
    bool? hinduRising,
    TwilightMode? twilight,
  }) => RiseSetModifiers(
    disc: disc ?? this.disc,
    noRefraction: noRefraction ?? this.noRefraction,
    hinduRising: hinduRising ?? this.hinduRising,
    twilight: twilight ?? this.twilight,
  );

  /// The Swiss Ephemeris `rsmi` modifier bits (event-type bits excluded). Hindu
  /// Rising already OR's in Disc Center + No Refraction, so the union is exact.
  int get rsmi {
    var m = 0;
    switch (disc) {
      case DiscReference.center:
        m |= seBitDiscCenter;
      case DiscReference.bottom:
        m |= seBitDiscBottom;
      case DiscReference.upperLimb:
        break;
    }
    if (noRefraction) m |= seBitNoRefraction;
    if (hinduRising) m |= seBitHinduRising;
    switch (twilight) {
      case TwilightMode.civil:
        m |= seBitCivilTwilight;
      case TwilightMode.nautical:
        m |= seBitNauticTwilight;
      case TwilightMode.astronomical:
        m |= seBitAstroTwilight;
      case TwilightMode.none:
        break;
    }
    return m;
  }
}

/// Stored as one JSON object, by option name. An option that no longer reads
/// falls back to its default on its own.
class RiseSetModifiersPrefCodec extends PrefCodec<RiseSetModifiers> {
  const RiseSetModifiersPrefCodec();

  @override
  void write(SharedPreferences prefs, String key, RiseSetModifiers value) =>
      prefs.setString(
        key,
        jsonEncode({
          'disc': value.disc.name,
          'noRefraction': value.noRefraction,
          'hinduRising': value.hinduRising,
          'twilight': value.twilight.name,
        }),
      );

  @override
  RiseSetModifiers? read(SharedPreferences prefs, String key) {
    final json = readJsonPref(prefs, key);
    if (json is! Map<String, Object?>) return null;
    return const RiseSetModifiers().copyWith(
      disc: enumByName(DiscReference.values, json['disc']),
      noRefraction: json['noRefraction'] == true,
      hinduRising: json['hinduRising'] == true,
      twilight: enumByName(TwilightMode.values, json['twilight']),
    );
  }
}

// ── State providers ───────────────────────────────────────────────────────────

/// One rise/set/transit target: a body or a fixed star.
class RiseSetTarget {
  const RiseSetTarget.body(this.bodyId) : starName = null;
  const RiseSetTarget.star(this.starName) : bodyId = seSun;

  /// The Sun for a star. The engine ignores it there, but the ephemeris file it
  /// names is still the one a star's rise/set reads (for the Earth), so a
  /// failed target's download can be worked out from this either way.
  final int bodyId;
  final String? starName;

  bool get isStar => starName != null;

  String get label => isStar ? starName! : _bodyName(bodyId);

  @override
  bool operator ==(Object other) =>
      other is RiseSetTarget &&
      other.bodyId == bodyId &&
      other.starName == starName;

  @override
  int get hashCode => Object.hash(bodyId, starName);
}

const Map<int, String> _bodyNames = {
  seSun: 'Sun',
  seMoon: 'Moon',
  seMercury: 'Mercury',
  seVenus: 'Venus',
  seMars: 'Mars',
  seJupiter: 'Jupiter',
  seSaturn: 'Saturn',
  seUranus: 'Uranus',
  seNeptune: 'Neptune',
  sePluto: 'Pluto',
};

String _bodyName(int bodyId) => _bodyNames[bodyId] ?? 'Body $bodyId';

/// A body is stored as its id, a star as `*name`. No star name can read as a
/// body, whatever it is.
String _encodeTarget(RiseSetTarget t) => switch (t.starName) {
  final String name => '*$name',
  null => '${t.bodyId}',
};

RiseSetTarget? _decodeTarget(String raw) {
  if (raw.startsWith('*')) {
    final name = raw.substring(1);
    return name.trim().isEmpty ? null : RiseSetTarget.star(name);
  }
  final id = int.tryParse(raw);
  return id != null && _bodyNames.containsKey(id)
      ? RiseSetTarget.body(id)
      : null;
}

const riseSetTargetsPref = ListPrefCodec<RiseSetTarget>(
  encode: _encodeTarget,
  decode: _decodeTarget,
);

/// Active rise/set targets (bodies and/or stars), each computed and shown as
/// its own result group.
final riseSetTargetsProvider = persistedState<List<RiseSetTarget>>(
  key: 'riseSet_targets',
  codec: riseSetTargetsPref,
  initial: [const RiseSetTarget.body(seSun)],
);

/// Atmospheric pressure (hPa).
final riseSetAtpressProvider = persistedState<double>(
  key: 'riseSet_pressure',
  codec: doublePref,
  initial: 1013.25,
);

/// Atmospheric temperature (°C).
final riseSetAttempProvider = persistedState<double>(
  key: 'riseSet_temperature',
  codec: doublePref,
  initial: 15.0,
);

/// Active rise/set modifier options (disc reference, refraction, Hindu Rising,
/// twilight). The `rsmi` bitmask is derived; event-type bits are added per call.
final riseSetModifiersProvider = persistedState<RiseSetModifiers>(
  key: 'riseSet_modifiers',
  codec: const RiseSetModifiersPrefCodec(),
  initial: const RiseSetModifiers(),
);

// ── Result model ──────────────────────────────────────────────────────────────

/// Rise/set/transit results for one body.
class RiseSetResult {
  const RiseSetResult({
    this.riseJd,
    this.setJd,
    this.upperTransitJd,
    this.lowerTransitJd,
    this.riseError,
    this.setError,
    this.upperTransitError,
    this.lowerTransitError,
  });

  final double? riseJd;
  final double? setJd;
  final double? upperTransitJd;
  final double? lowerTransitJd;
  final String? riseError;
  final String? setError;
  final String? upperTransitError;
  final String? lowerTransitError;

  bool get hasError =>
      riseError != null ||
      setError != null ||
      upperTransitError != null ||
      lowerTransitError != null;
}

// ── Computation ───────────────────────────────────────────────────────────────

/// The start-of-day JD (in UT) of the LOCAL calendar day that [jdUt] falls in,
/// given [utcOffsetHours]. Anchoring the search on local midnight keeps all four
/// events (rise, set, both transits) on the same local day. NOTE: [utcOffset] is
/// a *compute* input here, not just display — shifting it moves which day's
/// events are found (lesson 019f9071). The series steps this per Moment.
double localMidnightStart(double jdUt, double utcOffsetHours) {
  final offsetDays = utcOffsetHours / 24.0;
  return (jdUt + offsetDays + 0.5).floorToDouble() - 0.5 - offsetDays;
}

/// One rise/set/transit event: a single `riseTrans` call wrapped so a
/// per-event `SweException` becomes an error string instead of failing the
/// batch. Returns (jd) on success; (error) otherwise.
///
/// "No event" is an *exception*, not a sentinel time: swisseph_rs raises
/// `CircumpolarBodyException` on the C `-2` return and throws on every other
/// negative code, so the returned time is only written on success. A JD of 0.0
/// is therefore a real (if absurd) result here, not an "unset" marker — unlike
/// the eclipse arrays, which do use 0.0 that way and get `_nonZero`. The one
/// value that cannot be trusted is a non-finite time, which no calendar can
/// render; it becomes a per-event error like any other engine failure.
({double? jd, String? error}) _event(
  Ephemeris eph, {
  required double jdUt,
  required int body,
  required int rsmi,
  required int epheflag,
  required double geolon,
  required double geolat,
  required double geoalt,
  required double atpress,
  required double attemp,
  String? starName,
}) {
  try {
    final r = eph.riseTrans(
      jdUt,
      body,
      starName: starName,
      epheflag: epheflag,
      rsmi: rsmi,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      atpress: atpress,
      attemp: attemp,
    );
    final t = r.transitTime;
    if (!t.isFinite) {
      return (jd: null, error: 'Engine returned a non-finite time ($t).');
    }
    return (jd: t, error: null);
  } catch (e) {
    return (jd: null, error: e.toString());
  }
}

/// Rise/set/transit result for one target, paired with the target itself.
class RiseSetGroupResult {
  const RiseSetGroupResult({required this.target, required this.result});

  final RiseSetTarget target;
  final RiseSetResult result;
}

RiseSetResult _computeOne(
  Ephemeris eph, {
  required RiseSetTarget target,
  required double jdUt,
  required int modifiers,
  required int epheflag,
  required double geolon,
  required double geolat,
  required double geoalt,
  required double atpress,
  required double attemp,
}) {
  ({double? jd, String? error}) run(int rsmi) => _event(
    eph,
    jdUt: jdUt,
    body: target.bodyId,
    starName: target.starName,
    rsmi: rsmi | modifiers,
    epheflag: epheflag,
    geolon: geolon,
    geolat: geolat,
    geoalt: geoalt,
    atpress: atpress,
    attemp: attemp,
  );

  final rise = run(rsCalcRise);
  final set = run(rsCalcSet);
  final upper = run(rsCalcMtransit);
  final lower = run(rsCalcItransit);

  return RiseSetResult(
    riseJd: rise.jd,
    riseError: rise.error,
    setJd: set.jd,
    setError: set.error,
    upperTransitJd: upper.jd,
    upperTransitError: upper.error,
    lowerTransitJd: lower.jd,
    lowerTransitError: lower.error,
  );
}

final _riseSetCalcProvider = Provider<CalcOutcome<List<RiseSetGroupResult>>>((
  ref,
) {
  final ctx = ref.watch(contextBarProvider);
  final flags = ref.watch(flagBarProvider);
  final targets = ref.watch(riseSetTargetsProvider);
  final atpress = ref.watch(riseSetAtpressProvider);
  final attemp = ref.watch(riseSetAttempProvider);
  final modifiers = ref.watch(riseSetModifiersProvider);

  // Start from local midnight (in UT) so all four events land on the same
  // local calendar day.
  final jdUt = localMidnightStart(ctx.jdUt, ctx.utcOffset);
  final geolon = ctx.longitude;
  final geolat = ctx.latitude;
  final geoalt = ctx.altitude;
  // riseTrans uses the basic ephe flag (no speed, no extras needed).
  final epheflag = epheSourceFlag(flags.iflag);

  return runTabCalc(
    ref,
    readsSidereal: false,
    compute: (eph, _) {
      return [
        for (final target in targets)
          RiseSetGroupResult(
            target: target,
            result: _computeOne(
              eph,
              target: target,
              jdUt: jdUt,
              modifiers: modifiers.rsmi,
              epheflag: epheflag,
              geolon: geolon,
              geolat: geolat,
              geoalt: geoalt,
              atpress: atpress,
              attemp: attemp,
            ),
          ),
      ];
    },
  );
});

/// Rise/set/transit result provider.
final riseSetResultProvider = Provider<CalcOutcome<List<RiseSetGroupResult>>>((
  ref,
) {
  return ref.watch(_riseSetCalcProvider);
});

// ── Series ──────────────────────────────────────────────────────────────────

/// Per-step rise/set compute for series mode: single target (the first
/// selected), stepped over the series Moments. Every Context-derived input is
/// captured here, outside the closure; only the per-step [Moment] varies inside,
/// so the search window follows the step (not the Context) — the local-midnight
/// snap keys off `moment.ut`, honouring the "Moment comes from the series step"
/// invariant while still using the Context's UTC offset as a compute input.
RiseSetResult Function(Ephemeris, Moment) _riseSetSeriesCompute(Ref ref) {
  final ctx = ref.watch(
    contextBarProvider.select(
      (c) => (
        utcOffset: c.utcOffset,
        longitude: c.longitude,
        latitude: c.latitude,
        altitude: c.altitude,
      ),
    ),
  );
  final flags = ref.watch(flagBarProvider);
  final targets = ref.watch(riseSetTargetsProvider);
  final atpress = ref.watch(riseSetAtpressProvider);
  final attemp = ref.watch(riseSetAttempProvider);
  final rsmi = ref.watch(riseSetModifiersProvider).rsmi;
  final utcOffset = ctx.utcOffset;
  final geolon = ctx.longitude;
  final geolat = ctx.latitude;
  final geoalt = ctx.altitude;
  final epheflag = epheSourceFlag(flags.iflag);
  final target = targets.isEmpty ? null : targets.first;

  return (eph, moment) {
    if (target == null) return const RiseSetResult();
    return _computeOne(
      eph,
      target: target,
      jdUt: localMidnightStart(moment.ut, utcOffset),
      modifiers: rsmi,
      epheflag: epheflag,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      atpress: atpress,
      attemp: attemp,
    );
  };
}

/// The single target series mode follows (the first selected), or null when
/// nothing is selected. Exposed so the tab can name it above the grid.
final riseSetSeriesTargetProvider = Provider<RiseSetTarget?>((ref) {
  final targets = ref.watch(riseSetTargetsProvider);
  return targets.isEmpty ? null : targets.first;
});

/// Rise/set series: one row per stepped day for the single series target.
final riseSetSeriesProvider =
    Provider<List<(Moment, CalcOutcome<RiseSetResult>)>>((ref) {
      return seriesSteps(
        ref,
        AppTab.riseSet.name,
        readsSidereal: false,
        compute: () => _riseSetSeriesCompute(ref),
      );
    });

/// Series projection: one row, columns Rise/Set/Upper/Lower as civil times.
/// A per-event error (e.g. polar day/night) fills its own cell, leaving the
/// others intact.
List<ExportRow> riseSetSeriesToExportRows(
  RiseSetResult r,
  String Function(double? jd, String? error) cell,
) {
  return [
    ExportRow(
      header: '',
      fields: [
        ('Rise', cell(r.riseJd, r.riseError)),
        ('Set', cell(r.setJd, r.setError)),
        ('Upper Transit', cell(r.upperTransitJd, r.upperTransitError)),
        ('Lower Transit', cell(r.lowerTransitJd, r.lowerTransitError)),
      ],
    ),
  ];
}

// ── Export ────────────────────────────────────────────────────────────────────

/// The Date/Time render for one event, on the selected [view].
///
/// The single renderer for both the on-screen card and the export, so the two
/// cannot drift apart again (swe-dashboard/82). A missing event is an em-dash,
/// and so is a non-finite JD: [formatJdDateTime] has no calendar for one and
/// would fall through to its `toStringAsFixed` escape hatch, printing the
/// literal `NaN` (swe-dashboard/88). A JD of 0.0 is *not* special-cased — it is
/// a real instant here, not a sentinel (see [_event]).
String formatRiseSetEventTime(
  SweUtils swe,
  double? jd,
  ClockView view, {
  bool showLabel = true,
}) => jd != null && jd.isFinite
    ? formatJdDateTime(swe, jd, view: view, showLabel: showLabel)
    : '—';

/// Card export. Event times render through [formatRiseSetEventTime] on the same
/// [ClockView] the screen uses, so an export matches what was on screen under a
/// non-default scale, calendar or output clock.
List<ExportRow> riseSetToExportRows(
  List<RiseSetGroupResult> groups,
  SweUtils swe,
  ClockView view,
) {
  String dtStr(double? jd) => formatRiseSetEventTime(swe, jd, view);
  (String, String) jdRow(double? jd) {
    final f = jdScaleField(swe, jd, scale: view.scale);
    return (f.label, f.value);
  }

  return [
    for (final group in groups) ...[
      ExportRow(
        header: '${group.target.label} — Rise',
        fields: [
          jdRow(group.result.riseJd),
          ('Date/Time', dtStr(group.result.riseJd)),
          if (group.result.riseError != null)
            ('Error', group.result.riseError!),
        ],
      ),
      ExportRow(
        header: '${group.target.label} — Set',
        fields: [
          jdRow(group.result.setJd),
          ('Date/Time', dtStr(group.result.setJd)),
          if (group.result.setError != null) ('Error', group.result.setError!),
        ],
      ),
      ExportRow(
        header: '${group.target.label} — Upper Transit',
        fields: [
          jdRow(group.result.upperTransitJd),
          ('Date/Time', dtStr(group.result.upperTransitJd)),
          if (group.result.upperTransitError != null)
            ('Error', group.result.upperTransitError!),
        ],
      ),
      ExportRow(
        header: '${group.target.label} — Lower Transit',
        fields: [
          jdRow(group.result.lowerTransitJd),
          ('Date/Time', dtStr(group.result.lowerTransitJd)),
          if (group.result.lowerTransitError != null)
            ('Error', group.result.lowerTransitError!),
        ],
      ),
    ],
  ];
}
