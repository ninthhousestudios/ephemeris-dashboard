// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

// The editable draft for the JPL Horizons tab. Flat mutable-by-copyWith UI
// state; `build()` assembles the immutable core `HorizonsRequest`. Keeping the
// draft separate from the request means field editing never has to reach into
// the sealed option variants (per ADR-0003, the draft is free-to-edit UI state,
// the request is the artifact only Run produces).

import '../../core/context_state.dart';
import '../../core/horizons/horizons_request.dart';
import '../../core/horizons/horizons_types.dart';
import '../../core/pref_field.dart';

/// How the observing centre is chosen in the UI.
enum CenterMode { geocentric, heliocentric, ssb, topocentric, custom }

/// Whether the time domain is a uniform range or an explicit list.
enum TimeMode { range, list }

class HorizonsDraft {
  const HorizonsDraft({
    this.ephemType = EphemType.observer,
    this.target = '',
    this.centerMode = CenterMode.geocentric,
    this.customCenter = '',
    this.topoBodyId = '399',
    this.coordType = CoordType.geodetic,
    this.siteCoord = '',
    this.timeMode = TimeMode.range,
    this.startTime = '',
    this.stopTime = '',
    this.stepSize = '',
    this.tlistText = '',
    this.tlistType = TimeListType.calendar,
    this.timeScale = TimeScale.ut,
    this.calendarFormat = CalendarFormat.calendar,
    this.refSystem = RefSystem.icrf,
    this.quantities = const <int>{},
    this.extraQuantitiesText = '',
    this.angleFormat = AngleFormat.hoursMinutesSeconds,
    this.apparent = ApparentType.airless,
    this.rangeUnits = RangeUnits.au,
    this.suppressRangeRate = false,
    this.skipDaylight = false,
    this.riseTransitSetOnly = false,
    this.elevCut = '',
    this.airmass = '',
    this.lhaCutoff = '',
    this.angRateCutoff = '',
    this.solarElong = '',
    this.timeZone = '',
    this.vectorTable = VectorTable.table3,
    this.vectorCorrection = VectorCorrection.none,
    this.vectorOutUnits = OutUnits.kmSeconds,
    this.vectorRefPlane = RefPlane.ecliptic,
    this.vectorLabels = true,
    this.vectorDeltaT = false,
    this.elementOutUnits = OutUnits.auDays,
    this.elementRefPlane = RefPlane.ecliptic,
    this.elementLabels = true,
    this.tpType = PeriapsisTimeType.absolute,
    this.approachTableType = ApproachTableType.standard,
    this.csvFormat = true,
    this.objData = true,
    this.extraPrecision = false,
    this.rawOverridesText = '',
  });

  final EphemType ephemType;
  final String target;

  final CenterMode centerMode;
  final String customCenter;
  final String topoBodyId;
  final CoordType coordType;
  final String siteCoord;

  final TimeMode timeMode;
  final String startTime;
  final String stopTime;
  final String stepSize;
  final String tlistText;
  final TimeListType tlistType;
  final TimeScale timeScale;
  final CalendarFormat calendarFormat;
  final RefSystem refSystem;

  // OBSERVER
  /// Catalogued QUANTITIES codes, driven by the checkbox grid
  /// ([observerQuantities]).
  final Set<int> quantities;

  /// Free-text escape hatch for codes not in the catalogue: comma/space
  /// separated integers, merged with [quantities] when the request is built.
  final String extraQuantitiesText;
  final AngleFormat angleFormat;
  final ApparentType apparent;
  final RangeUnits rangeUnits;
  final bool suppressRangeRate;
  final bool skipDaylight;

  // OBSERVER output filters — empty string leaves the parameter unset.
  final bool riseTransitSetOnly;
  final String elevCut;
  final String airmass;
  final String lhaCutoff;
  final String angRateCutoff;
  final String solarElong;
  final String timeZone;

  // VECTORS
  final VectorTable vectorTable;
  final VectorCorrection vectorCorrection;
  final OutUnits vectorOutUnits;
  final RefPlane vectorRefPlane;
  final bool vectorLabels;
  final bool vectorDeltaT;

  // ELEMENTS
  final OutUnits elementOutUnits;
  final RefPlane elementRefPlane;
  final bool elementLabels;
  final PeriapsisTimeType tpType;

  // APPROACH
  final ApproachTableType approachTableType;

  // Output
  final bool csvFormat;
  final bool objData;
  final bool extraPrecision;

  /// Raw `KEY=VALUE` overrides, one per line, merged over the built params.
  final String rawOverridesText;

  HorizonsDraft copyWith({
    EphemType? ephemType,
    String? target,
    CenterMode? centerMode,
    String? customCenter,
    String? topoBodyId,
    CoordType? coordType,
    String? siteCoord,
    TimeMode? timeMode,
    String? startTime,
    String? stopTime,
    String? stepSize,
    String? tlistText,
    TimeListType? tlistType,
    TimeScale? timeScale,
    CalendarFormat? calendarFormat,
    RefSystem? refSystem,
    Set<int>? quantities,
    String? extraQuantitiesText,
    AngleFormat? angleFormat,
    ApparentType? apparent,
    RangeUnits? rangeUnits,
    bool? suppressRangeRate,
    bool? skipDaylight,
    bool? riseTransitSetOnly,
    String? elevCut,
    String? airmass,
    String? lhaCutoff,
    String? angRateCutoff,
    String? solarElong,
    String? timeZone,
    VectorTable? vectorTable,
    VectorCorrection? vectorCorrection,
    OutUnits? vectorOutUnits,
    RefPlane? vectorRefPlane,
    bool? vectorLabels,
    bool? vectorDeltaT,
    OutUnits? elementOutUnits,
    RefPlane? elementRefPlane,
    bool? elementLabels,
    PeriapsisTimeType? tpType,
    ApproachTableType? approachTableType,
    bool? csvFormat,
    bool? objData,
    bool? extraPrecision,
    String? rawOverridesText,
  }) {
    return HorizonsDraft(
      ephemType: ephemType ?? this.ephemType,
      target: target ?? this.target,
      centerMode: centerMode ?? this.centerMode,
      customCenter: customCenter ?? this.customCenter,
      topoBodyId: topoBodyId ?? this.topoBodyId,
      coordType: coordType ?? this.coordType,
      siteCoord: siteCoord ?? this.siteCoord,
      timeMode: timeMode ?? this.timeMode,
      startTime: startTime ?? this.startTime,
      stopTime: stopTime ?? this.stopTime,
      stepSize: stepSize ?? this.stepSize,
      tlistText: tlistText ?? this.tlistText,
      tlistType: tlistType ?? this.tlistType,
      timeScale: timeScale ?? this.timeScale,
      calendarFormat: calendarFormat ?? this.calendarFormat,
      refSystem: refSystem ?? this.refSystem,
      quantities: quantities ?? this.quantities,
      extraQuantitiesText: extraQuantitiesText ?? this.extraQuantitiesText,
      angleFormat: angleFormat ?? this.angleFormat,
      apparent: apparent ?? this.apparent,
      rangeUnits: rangeUnits ?? this.rangeUnits,
      suppressRangeRate: suppressRangeRate ?? this.suppressRangeRate,
      skipDaylight: skipDaylight ?? this.skipDaylight,
      riseTransitSetOnly: riseTransitSetOnly ?? this.riseTransitSetOnly,
      elevCut: elevCut ?? this.elevCut,
      airmass: airmass ?? this.airmass,
      lhaCutoff: lhaCutoff ?? this.lhaCutoff,
      angRateCutoff: angRateCutoff ?? this.angRateCutoff,
      solarElong: solarElong ?? this.solarElong,
      timeZone: timeZone ?? this.timeZone,
      vectorTable: vectorTable ?? this.vectorTable,
      vectorCorrection: vectorCorrection ?? this.vectorCorrection,
      vectorOutUnits: vectorOutUnits ?? this.vectorOutUnits,
      vectorRefPlane: vectorRefPlane ?? this.vectorRefPlane,
      vectorLabels: vectorLabels ?? this.vectorLabels,
      vectorDeltaT: vectorDeltaT ?? this.vectorDeltaT,
      elementOutUnits: elementOutUnits ?? this.elementOutUnits,
      elementRefPlane: elementRefPlane ?? this.elementRefPlane,
      elementLabels: elementLabels ?? this.elementLabels,
      tpType: tpType ?? this.tpType,
      approachTableType: approachTableType ?? this.approachTableType,
      csvFormat: csvFormat ?? this.csvFormat,
      objData: objData ?? this.objData,
      extraPrecision: extraPrecision ?? this.extraPrecision,
      rawOverridesText: rawOverridesText ?? this.rawOverridesText,
    );
  }

  /// Pre-fill the query from the app Context: the Moment (JD, canonical UT1) as
  /// a single-epoch TLIST, the observer location as an Earth site (SITE_COORD is
  /// East-longitude, latitude in degrees, altitude in km — the Swiss/Horizons
  /// convention the Context already stores), and the center *mirrors the Context
  /// Origin* — geocentric stays geocentric, only a topocentric Context becomes a
  /// topocentric site. The site fields are filled regardless so switching to
  /// topocentric afterwards keeps them. Target is left untouched — mapping a
  /// BodySelection to a Horizons COMMAND id is a later slice.
  HorizonsDraft loadedFrom(ContextBarState ctx) {
    final altKm = ctx.altitude / 1000.0;
    final centerMode = switch (ctx.origin) {
      Origin.geocentric => CenterMode.geocentric,
      Origin.topocentric => CenterMode.topocentric,
      Origin.heliocentric => CenterMode.heliocentric,
      Origin.barycentric => CenterMode.ssb,
    };
    return copyWith(
      timeMode: TimeMode.list,
      // Bare JD number + TLIST_TYPE=JD; Horizons rejects a 'JD' prefix in TLIST.
      tlistText: '${ctx.jdUt}',
      tlistType: TimeListType.jd,
      timeScale: TimeScale.ut,
      centerMode: centerMode,
      coordType: CoordType.geodetic,
      topoBodyId: '399',
      siteCoord: '${ctx.longitude},${ctx.latitude},$altKm',
    );
  }

  /// Assemble the immutable request. Called by Run.
  HorizonsRequest build() {
    return HorizonsRequest(
      target: HorizonsTarget(target.trim()),
      center: _buildCenter(),
      time: _buildTime(),
      options: _buildOptions(),
      timeScale: timeScale,
      calendarFormat: calendarFormat,
      refSystem: refSystem,
      output: CommonOutput(
        csvFormat: csvFormat,
        objData: objData,
        extraPrecision: extraPrecision,
      ),
      rawOverrides: _parseOverrides(),
    );
  }

  ObserverCenter _buildCenter() => switch (centerMode) {
    CenterMode.geocentric => const CoordinateCenter('500@399'),
    CenterMode.heliocentric => const CoordinateCenter('500@10'),
    CenterMode.ssb => const CoordinateCenter('@0'),
    CenterMode.custom => CoordinateCenter(customCenter.trim()),
    CenterMode.topocentric => TopocentricCenter(
      bodyId: topoBodyId.trim().isEmpty ? '399' : topoBodyId.trim(),
      coordType: coordType,
      siteCoord: siteCoord.trim(),
    ),
  };

  HorizonsTimeSpec _buildTime() => switch (timeMode) {
    TimeMode.range => TimeRange(
      start: startTime.trim(),
      stop: stopTime.trim(),
      step: stepSize.trim(),
    ),
    TimeMode.list => TimeList(_splitLines(tlistText), type: tlistType),
  };

  EphemOptions _buildOptions() => switch (ephemType) {
    EphemType.observer => ObserverOptions(
      quantities: {...quantities, ..._parseQuantities(extraQuantitiesText)},
      angleFormat: angleFormat,
      apparent: apparent,
      rangeUnits: rangeUnits,
      suppressRangeRate: suppressRangeRate,
      skipDaylight: skipDaylight,
      riseTransitSetOnly: riseTransitSetOnly,
      elevationCutDegrees: _parseDouble(elevCut),
      airmass: _parseDouble(airmass),
      lhaCutoff: _parseDouble(lhaCutoff),
      angRateCutoff: _parseDouble(angRateCutoff),
      solarElong: _blankToNull(solarElong),
      timeZone: _blankToNull(timeZone),
    ),
    EphemType.vectors => VectorOptions(
      table: vectorTable,
      correction: vectorCorrection,
      outUnits: vectorOutUnits,
      refPlane: vectorRefPlane,
      vecLabels: vectorLabels,
      vecDeltaT: vectorDeltaT,
    ),
    EphemType.elements => ElementOptions(
      outUnits: elementOutUnits,
      refPlane: elementRefPlane,
      elmLabels: elementLabels,
      tpType: tpType,
    ),
    EphemType.spk => const SpkOptions(),
    EphemType.approach => ApproachOptions(tableType: approachTableType),
  };

  static double? _parseDouble(String text) => double.tryParse(text.trim());

  static String? _blankToNull(String text) =>
      text.trim().isEmpty ? null : text.trim();

  Set<int> _parseQuantities(String text) {
    final codes = <int>{};
    for (final token in text.split(RegExp(r'[,\s]+'))) {
      final n = int.tryParse(token.trim());
      if (n != null) codes.add(n);
    }
    return codes;
  }

  List<String> _splitLines(String text) => text
      .split(RegExp(r'[\n,]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Map<String, String> _parseOverrides() {
    final map = <String, String>{};
    for (final line in rawOverridesText.split('\n')) {
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      final value = line.substring(eq + 1).trim();
      if (key.isNotEmpty) map[key] = value;
    }
    return map;
  }
}

/// The persisted fields of the draft. Epochs (start, stop and the time list) are
/// left out, like the Context Moment: a query set up last month should not come
/// back asking for last month.
final horizonsDraftPrefFields = <PrefField<HorizonsDraft>>[
  TypedPrefField(
    key: 'horizons_ephem_type',
    getter: (s) => s.ephemType,
    setter: (s, v) => s.copyWith(ephemType: v),
    codec: const EnumPrefCodec(EphemType.values),
  ),
  TypedPrefField(
    key: 'horizons_target',
    getter: (s) => s.target,
    setter: (s, v) => s.copyWith(target: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_center_mode',
    getter: (s) => s.centerMode,
    setter: (s, v) => s.copyWith(centerMode: v),
    codec: const EnumPrefCodec(CenterMode.values),
  ),
  TypedPrefField(
    key: 'horizons_custom_center',
    getter: (s) => s.customCenter,
    setter: (s, v) => s.copyWith(customCenter: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_topo_body_id',
    getter: (s) => s.topoBodyId,
    setter: (s, v) => s.copyWith(topoBodyId: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_coord_type',
    getter: (s) => s.coordType,
    setter: (s, v) => s.copyWith(coordType: v),
    codec: const EnumPrefCodec(CoordType.values),
  ),
  TypedPrefField(
    key: 'horizons_site_coord',
    getter: (s) => s.siteCoord,
    setter: (s, v) => s.copyWith(siteCoord: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_time_mode',
    getter: (s) => s.timeMode,
    setter: (s, v) => s.copyWith(timeMode: v),
    codec: const EnumPrefCodec(TimeMode.values),
  ),
  TypedPrefField(
    key: 'horizons_step_size',
    getter: (s) => s.stepSize,
    setter: (s, v) => s.copyWith(stepSize: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_tlist_type',
    getter: (s) => s.tlistType,
    setter: (s, v) => s.copyWith(tlistType: v),
    codec: const EnumPrefCodec(TimeListType.values),
  ),
  TypedPrefField(
    key: 'horizons_time_scale',
    getter: (s) => s.timeScale,
    setter: (s, v) => s.copyWith(timeScale: v),
    codec: const EnumPrefCodec(TimeScale.values),
  ),
  TypedPrefField(
    key: 'horizons_calendar_format',
    getter: (s) => s.calendarFormat,
    setter: (s, v) => s.copyWith(calendarFormat: v),
    codec: const EnumPrefCodec(CalendarFormat.values),
  ),
  TypedPrefField(
    key: 'horizons_ref_system',
    getter: (s) => s.refSystem,
    setter: (s, v) => s.copyWith(refSystem: v),
    codec: const EnumPrefCodec(RefSystem.values),
  ),
  TypedPrefField(
    key: 'horizons_quantities',
    getter: (s) => s.quantities,
    setter: (s, v) => s.copyWith(quantities: v),
    codec: intSetPref,
  ),
  TypedPrefField(
    key: 'horizons_extra_quantities_text',
    getter: (s) => s.extraQuantitiesText,
    setter: (s, v) => s.copyWith(extraQuantitiesText: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_angle_format',
    getter: (s) => s.angleFormat,
    setter: (s, v) => s.copyWith(angleFormat: v),
    codec: const EnumPrefCodec(AngleFormat.values),
  ),
  TypedPrefField(
    key: 'horizons_apparent',
    getter: (s) => s.apparent,
    setter: (s, v) => s.copyWith(apparent: v),
    codec: const EnumPrefCodec(ApparentType.values),
  ),
  TypedPrefField(
    key: 'horizons_range_units',
    getter: (s) => s.rangeUnits,
    setter: (s, v) => s.copyWith(rangeUnits: v),
    codec: const EnumPrefCodec(RangeUnits.values),
  ),
  TypedPrefField(
    key: 'horizons_suppress_range_rate',
    getter: (s) => s.suppressRangeRate,
    setter: (s, v) => s.copyWith(suppressRangeRate: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_skip_daylight',
    getter: (s) => s.skipDaylight,
    setter: (s, v) => s.copyWith(skipDaylight: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_rise_transit_set_only',
    getter: (s) => s.riseTransitSetOnly,
    setter: (s, v) => s.copyWith(riseTransitSetOnly: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_elev_cut',
    getter: (s) => s.elevCut,
    setter: (s, v) => s.copyWith(elevCut: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_airmass',
    getter: (s) => s.airmass,
    setter: (s, v) => s.copyWith(airmass: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_lha_cutoff',
    getter: (s) => s.lhaCutoff,
    setter: (s, v) => s.copyWith(lhaCutoff: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_ang_rate_cutoff',
    getter: (s) => s.angRateCutoff,
    setter: (s, v) => s.copyWith(angRateCutoff: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_solar_elong',
    getter: (s) => s.solarElong,
    setter: (s, v) => s.copyWith(solarElong: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_time_zone',
    getter: (s) => s.timeZone,
    setter: (s, v) => s.copyWith(timeZone: v),
    codec: stringPref,
  ),
  TypedPrefField(
    key: 'horizons_vector_table',
    getter: (s) => s.vectorTable,
    setter: (s, v) => s.copyWith(vectorTable: v),
    codec: const EnumPrefCodec(VectorTable.values),
  ),
  TypedPrefField(
    key: 'horizons_vector_correction',
    getter: (s) => s.vectorCorrection,
    setter: (s, v) => s.copyWith(vectorCorrection: v),
    codec: const EnumPrefCodec(VectorCorrection.values),
  ),
  TypedPrefField(
    key: 'horizons_vector_out_units',
    getter: (s) => s.vectorOutUnits,
    setter: (s, v) => s.copyWith(vectorOutUnits: v),
    codec: const EnumPrefCodec(OutUnits.values),
  ),
  TypedPrefField(
    key: 'horizons_vector_ref_plane',
    getter: (s) => s.vectorRefPlane,
    setter: (s, v) => s.copyWith(vectorRefPlane: v),
    codec: const EnumPrefCodec(RefPlane.values),
  ),
  TypedPrefField(
    key: 'horizons_vector_labels',
    getter: (s) => s.vectorLabels,
    setter: (s, v) => s.copyWith(vectorLabels: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_vector_delta_t',
    getter: (s) => s.vectorDeltaT,
    setter: (s, v) => s.copyWith(vectorDeltaT: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_element_out_units',
    getter: (s) => s.elementOutUnits,
    setter: (s, v) => s.copyWith(elementOutUnits: v),
    codec: const EnumPrefCodec(OutUnits.values),
  ),
  TypedPrefField(
    key: 'horizons_element_ref_plane',
    getter: (s) => s.elementRefPlane,
    setter: (s, v) => s.copyWith(elementRefPlane: v),
    codec: const EnumPrefCodec(RefPlane.values),
  ),
  TypedPrefField(
    key: 'horizons_element_labels',
    getter: (s) => s.elementLabels,
    setter: (s, v) => s.copyWith(elementLabels: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_tp_type',
    getter: (s) => s.tpType,
    setter: (s, v) => s.copyWith(tpType: v),
    codec: const EnumPrefCodec(PeriapsisTimeType.values),
  ),
  TypedPrefField(
    key: 'horizons_approach_table_type',
    getter: (s) => s.approachTableType,
    setter: (s, v) => s.copyWith(approachTableType: v),
    codec: const EnumPrefCodec(ApproachTableType.values),
  ),
  TypedPrefField(
    key: 'horizons_csv_format',
    getter: (s) => s.csvFormat,
    setter: (s, v) => s.copyWith(csvFormat: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_obj_data',
    getter: (s) => s.objData,
    setter: (s, v) => s.copyWith(objData: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_extra_precision',
    getter: (s) => s.extraPrecision,
    setter: (s, v) => s.copyWith(extraPrecision: v),
    codec: boolPref,
  ),
  TypedPrefField(
    key: 'horizons_raw_overrides_text',
    getter: (s) => s.rawOverridesText,
    setter: (s, v) => s.copyWith(rawOverridesText: v),
    codec: stringPref,
  ),
];
