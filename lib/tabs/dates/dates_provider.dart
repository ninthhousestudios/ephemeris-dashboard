// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/moment.dart';
import '../../core/calculation/obliquity.dart';
import '../../core/calculation/run_tab_calc.dart';
import '../../core/calendar.dart';
import '../../core/context_provider.dart';
import '../../core/ephemeris/ephemeris.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/jd_utils.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/swe_utils.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/result_card.dart';
import '../../widgets/result_section.dart';

/// Optional override JD — when non-null, use this instead of the context bar JD.
final datesOverrideJdProvider = StateProvider<double?>((ref) => null);

// ── Result ───────────────────────────────────────────────────────────────────

/// All date/time conversion results for the current context JD.
class DatesResult {
  const DatesResult({
    required this.jdUt,
    required this.revjulYear,
    required this.revjulMonth,
    required this.revjulDay,
    required this.revjulHour,
    required this.dayOfWeekIndex,
    required this.deltaT,
    required this.siderealTime,
    required this.equationOfTime,
    required this.lmtToLat,
    required this.latToLmt,
    required this.lmtClockJd,
    required this.latClockJd,
    this.lmtClock,
    this.latClock,
    required this.trueObliquity,
    required this.meanObliquity,
    required this.nutationLongitude,
    required this.nutationObliquity,
    this.revjulError,
    this.deltaTError,
    this.siderealTimeError,
    this.equationOfTimeError,
    this.lmtToLatError,
    this.latToLmtError,
    this.eclNutError,
  });

  final double jdUt;

  // Calendar (from revjul)
  final int revjulYear;
  final int revjulMonth;
  final int revjulDay;
  final double revjulHour;

  /// Day of week from swe.dayOfWeek: 0=Mon, 1=Tue, ..., 6=Sun.
  final int dayOfWeekIndex;

  /// Delta-T in seconds (swe.deltat returns days, we multiply by 86400).
  final double deltaT;

  /// Greenwich Mean Sidereal Time in hours (from swe.sidTime).
  final double siderealTime;

  /// Equation of time in days (from swe.timeEqu). Display as minutes.
  final double equationOfTime;

  /// LMT→LAT: JD result from swe.lmtToLat.
  final double lmtToLat;

  /// LAT→LMT: JD result from swe.latToLmt.
  final double latToLmt;

  /// LMT wall-clock JD of the shown Moment: UT + longitude/15h (= /360 days).
  final double lmtClockJd;

  /// LAT wall-clock JD of the shown Moment: LMT + equation of time.
  final double latClockJd;

  /// LMT wall-clock civil reading of the shown Moment, on the Context Calendar.
  /// Null when [lmtClockJd] falls outside the civil-representable range.
  final Civil? lmtClock;

  /// LAT wall-clock civil reading of the shown Moment, on the Context Calendar.
  /// Null when the equation of time was unavailable or [latClockJd] is not
  /// civil-representable.
  final Civil? latClock;

  /// True obliquity of the ecliptic in degrees (SE_ECL_NUT xx[0]).
  final double trueObliquity;

  /// Mean obliquity of the ecliptic in degrees (SE_ECL_NUT xx[1]).
  final double meanObliquity;

  /// Nutation in longitude in degrees (SE_ECL_NUT xx[2]).
  final double nutationLongitude;

  /// Nutation in obliquity in degrees (SE_ECL_NUT xx[3]).
  final double nutationObliquity;

  // Per-field errors (null = success)
  final String? revjulError;
  final String? deltaTError;
  final String? siderealTimeError;
  final String? equationOfTimeError;
  final String? lmtToLatError;
  final String? latToLmtError;
  final String? eclNutError;

  /// JD ET = JD UT + deltaT (in days).
  double get jdEt => jdUt + deltaT / 86400.0;

  /// Day of week name.
  String get dayOfWeekName {
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    if (dayOfWeekIndex < 0 || dayOfWeekIndex > 6) return '?';
    return names[dayOfWeekIndex];
  }

  /// Equation of time in minutes (raw value is in days).
  double get equationOfTimeMinutes => equationOfTime * 1440.0;

  /// The hour component split into hours, minutes, seconds.
  ({int h, int m, double s}) get revjulTime {
    final hr = revjulHour.abs();
    final hours = hr.truncate();
    final mf = (hr - hours) * 60;
    final mins = mf.truncate();
    final secs = (mf - mins) * 60;
    return (h: hours, m: mins, s: secs);
  }
}

// ── Provider ─────────────────────────────────────────────────────────────────

/// Pure compute step: all date/time conversions for one JD. `revjul` and
/// `dayOfWeek` are untraced calendar utilities (called on [swe]); the rest go
/// through the traced [eph]. Every call is wrapped so a per-field failure
/// becomes an error string in the result rather than aborting the batch.
DatesResult computeDates(
  Ephemeris eph,
  SweUtils swe, {
  required double jdUt,
  required double geolon,
  required int iflag,
  required Calendar calendar,
}) {
  int revYear = 0, revMonth = 0, revDay = 0;
  double revHour = 0;
  String? revjulError;
  try {
    // On the Context's calendar, not revjul's Gregorian default. One Moment
    // must not read as two different civil dates depending on which surface is
    // showing it — this card sits under a context bar rendering the same JD.
    final r = swe.revjul(jdUt, gregorian: calendar.isGregorianForJd(jdUt));
    revYear = r.year;
    revMonth = r.month;
    revDay = r.day;
    revHour = r.hour;
  } on SweException catch (e) {
    revjulError = e.message;
  } catch (e) {
    revjulError = e.toString();
  }

  // -1, not 0: on failure the field must read as unknown, not as Monday. This
  // is the one calendar field with no error string of its own, so the sentinel
  // is what carries "unavailable" to the display (dayOfWeekName renders '?').
  int dayOfWeekIndex = -1;
  try {
    dayOfWeekIndex = swe.dayOfWeek(jdUt);
  } catch (_) {
    // Sentinel already set; a failed weekday is shown as '?' rather than
    // collapsing the whole Calendar section into an error row.
  }

  double deltaT = 0;
  String? deltaTError;
  try {
    deltaT = eph.deltat(jdUt) * 86400.0;
  } catch (e) {
    deltaTError = e.toString();
  }

  double siderealTime = 0;
  String? siderealTimeError;
  try {
    siderealTime = eph.sidTime(jdUt);
  } catch (e) {
    siderealTimeError = e.toString();
  }

  double equationOfTime = 0;
  String? equationOfTimeError;
  try {
    equationOfTime = eph.timeEqu(jdUt);
  } catch (e) {
    equationOfTimeError = e.toString();
  }

  // LMT/LAT wall-clock readings of the shown Moment — the same local solar
  // clocks the OutputClock companion shows, rendered here as civil times.
  // LMT = UT + longitude/15h (= /360 days); LAT = LMT + equation of time.
  // Rendered on the Context Calendar so this card reads like the others; null
  // when the JD leaves the civil-representable range. LAT stays null when the
  // equation of time failed, so it never silently collapses onto LMT.
  final jdUtils = JdUtils(swe);
  final lmtClockJd = jdUt + geolon / 360.0;
  final latClockJd = lmtClockJd + equationOfTime;
  Civil? lmtClock;
  Civil? latClock;
  try {
    lmtClock = jdUtils.civilFieldsOn(lmtClockJd, calendar);
  } catch (_) {
    // Leave null: the field renders a placeholder rather than a bad time.
  }
  if (equationOfTimeError == null) {
    try {
      latClock = jdUtils.civilFieldsOn(latClockJd, calendar);
    } catch (_) {
      // Leave null.
    }
  }

  double lmtToLatVal = 0;
  String? lmtToLatError;
  double latToLmtVal = 0;
  String? latToLmtError;
  try {
    lmtToLatVal = eph.lmtToLat(jdUt, geolon);
  } catch (e) {
    lmtToLatError = e.toString();
  }
  try {
    latToLmtVal = eph.latToLmt(jdUt, geolon);
  } catch (e) {
    latToLmtError = e.toString();
  }

  // Obliquity & nutation come from the SE_ECL_NUT pseudo-body (swetest -p o/n).
  double trueObliquity = 0, meanObliquity = 0;
  double nutationLongitude = 0, nutationObliquity = 0;
  String? eclNutError;
  try {
    final r = computeObliquityNutation(eph, jdUt, iflag);
    trueObliquity = r.trueObliquity;
    meanObliquity = r.meanObliquity;
    nutationLongitude = r.nutationLongitude;
    nutationObliquity = r.nutationObliquity;
  } catch (e) {
    eclNutError = e.toString();
  }

  return DatesResult(
    jdUt: jdUt,
    revjulYear: revYear,
    revjulMonth: revMonth,
    revjulDay: revDay,
    revjulHour: revHour,
    dayOfWeekIndex: dayOfWeekIndex,
    deltaT: deltaT,
    siderealTime: siderealTime,
    equationOfTime: equationOfTime,
    lmtToLat: lmtToLatVal,
    latToLmt: latToLmtVal,
    lmtClockJd: lmtClockJd,
    latClockJd: latClockJd,
    lmtClock: lmtClock,
    latClock: latClock,
    trueObliquity: trueObliquity,
    meanObliquity: meanObliquity,
    nutationLongitude: nutationLongitude,
    nutationObliquity: nutationObliquity,
    revjulError: revjulError,
    deltaTError: deltaTError,
    siderealTimeError: siderealTimeError,
    equationOfTimeError: equationOfTimeError,
    lmtToLatError: lmtToLatError,
    latToLmtError: latToLmtError,
    eclNutError: eclNutError,
  );
}

DatesResult Function(Ephemeris, Moment) _datesCompute(
  Ref ref, {
  double? overrideJd,
}) {
  final ctx = ref.watch(
    contextBarProvider.select(
      (c) => (longitude: c.longitude, calendar: c.calendar),
    ),
  );
  final flags = ref.watch(flagBarProvider);
  final swe = ref.read(sweProvider);
  return (eph, moment) => computeDates(
    eph,
    swe,
    jdUt: overrideJd ?? moment.ut,
    geolon: ctx.longitude,
    iflag: flags.iflag,
    calendar: ctx.calendar,
  );
}

final _datesCalcProvider = Provider<CalcOutcome<DatesResult>>((ref) {
  final overrideJd = ref.watch(datesOverrideJdProvider);
  return runTabCalc(
    ref,
    readsSidereal: false,
    compute: _datesCompute(ref, overrideJd: overrideJd),
  );
});

final datesResultProvider = Provider<CalcOutcome<DatesResult>>((ref) {
  return ref.watch(_datesCalcProvider);
});

final datesSeriesProvider = Provider<List<(Moment, CalcOutcome<DatesResult>)>>((
  ref,
) {
  return seriesSteps(
    ref,
    AppTab.dates.name,
    readsSidereal: false,
    compute: () => _datesCompute(ref),
  );
});

// ── Card sections (the single label/value source) ─────────────────────────────

/// The Result as card sections — the one encoding of this tab's labels and
/// formatters. The cards render these; [datesToExportRows] projects the same
/// list. Per-field errors therefore reach the export too: before this was
/// shared, a failed sub-call exported its zero-initialised number as data
/// (swe-dashboard/91).
List<ResultSection> datesSections(DatesResult r, Calendar calendar) {
  final t = r.revjulTime;
  final timeStr =
      '${t.h.toString().padLeft(2, '0')}:'
      '${t.m.toString().padLeft(2, '0')}:'
      '${t.s.toStringAsFixed(2).padLeft(5, '0')}';

  return [
    ResultSection(
      title: 'Calendar',
      // Names the calendar it was read on: under Auto the answer changes at the
      // 1582 reform, so "revjul(JD UT)" alone left the reader to guess which of
      // two civil dates this is.
      subtitle: 'revjul(JD UT) — ${calendar.label}',
      fields: r.revjulError != null
          ? [_err('Error', r.revjulError!)]
          : [
              ResultField(
                label: 'Year',
                value: r.revjulYear.toString(),
                rawValue: r.revjulYear.toDouble(),
              ),
              ResultField(
                label: 'Month',
                value: _monthName(r.revjulMonth),
                rawValue: r.revjulMonth.toDouble(),
              ),
              ResultField(
                label: 'Day',
                value: r.revjulDay.toString(),
                rawValue: r.revjulDay.toDouble(),
              ),
              ResultField(
                label: 'Time (UT)',
                value: timeStr,
                rawValue: r.revjulHour,
              ),
              ResultField(
                label: 'Day of Week',
                value: r.dayOfWeekName,
                rawValue: double.nan,
              ),
            ],
    ),
    ResultSection(
      title: 'Julian Day',
      subtitle: 'JD UT and ET',
      fields: [
        ResultField(
          label: 'JD UT',
          value: r.jdUt.toStringAsFixed(8),
          rawValue: r.jdUt,
        ),
        ResultField(
          label: 'JD ET',
          value: r.jdEt.toStringAsFixed(8),
          rawValue: r.jdEt,
        ),
      ],
    ),
    ResultSection(
      title: 'Time',
      subtitle: 'Delta-T · Sidereal · Equation of Time',
      fields: [
        if (r.deltaTError != null)
          _err('Delta-T Error', r.deltaTError!)
        else
          ResultField(
            label: 'Delta-T (s)',
            value: r.deltaT.toStringAsFixed(3),
            rawValue: r.deltaT,
          ),
        if (r.siderealTimeError != null)
          _err('GMST Error', r.siderealTimeError!)
        else
          ResultField(
            // Sexagesimal, so the unit is spelled out rather than the bare
            // "(h)" the export used for its decimal hours.
            label: 'Sidereal Time (h:m:s)',
            value: _formatHours(r.siderealTime),
            rawValue: r.siderealTime,
          ),
        if (r.equationOfTimeError != null)
          _err('EqT Error', r.equationOfTimeError!)
        else
          ResultField(
            label: 'Equation of Time (min)',
            value: r.equationOfTimeMinutes.toStringAsFixed(4),
            rawValue: r.equationOfTimeMinutes,
          ),
      ],
    ),
    ResultSection(
      title: 'Local Time',
      subtitle: 'LMT / LAT clock (by longitude) · LMT ↔ LAT (JD)',
      fields: [
        // The wall-clock readings of the shown Moment, on the Context Calendar.
        ResultField(
          label: 'LMT (clock)',
          value: r.lmtClock != null ? _fmtCivil(r.lmtClock!) : '—',
          rawValue: r.lmtClockJd,
        ),
        if (r.equationOfTimeError != null)
          _err('LAT (clock) Error', r.equationOfTimeError!)
        else
          ResultField(
            label: 'LAT (clock)',
            value: r.latClock != null ? _fmtCivil(r.latClock!) : '—',
            rawValue: r.latClockJd,
          ),
        if (r.lmtToLatError != null)
          _err('LMT→LAT Error', r.lmtToLatError!)
        else
          // Named for the clock each result lands on, not the Context Scale:
          // LMT and LAT are local solar clocks derived from UT (LMT = UT +
          // longitude/15h), so a ΔT shift onto TT would be meaningless here —
          // these are not the same kind of quantity as a JD UT/ET.
          ResultField(
            label: 'LMT→LAT (JD LAT)',
            value: r.lmtToLat.toStringAsFixed(8),
            rawValue: r.lmtToLat,
          ),
        if (r.latToLmtError != null)
          _err('LAT→LMT Error', r.latToLmtError!)
        else
          ResultField(
            label: 'LAT→LMT (JD LMT)',
            value: r.latToLmt.toStringAsFixed(8),
            rawValue: r.latToLmt,
          ),
      ],
    ),
    ResultSection(
      title: 'Obliquity & Nutation',
      subtitle: 'SE_ECL_NUT (swetest -p o/n)',
      fields: r.eclNutError != null
          ? [_err('Error', r.eclNutError!)]
          : [
              ResultField(
                label: 'True Obliquity (°)',
                value: r.trueObliquity.toStringAsFixed(8),
                rawValue: r.trueObliquity,
              ),
              ResultField(
                label: 'Mean Obliquity (°)',
                value: r.meanObliquity.toStringAsFixed(8),
                rawValue: r.meanObliquity,
              ),
              ResultField(
                label: 'Nutation in Longitude (°)',
                value: r.nutationLongitude.toStringAsFixed(8),
                rawValue: r.nutationLongitude,
              ),
              ResultField(
                label: 'Nutation in Obliquity (°)',
                value: r.nutationObliquity.toStringAsFixed(8),
                rawValue: r.nutationObliquity,
              ),
            ],
    ),
  ];
}

ResultField _err(String label, String message) =>
    ResultField(label: label, value: message, rawValue: double.nan);

String _p2(int n) => n.toString().padLeft(2, '0');

/// A civil clock reading as `YYYY-MM-DD HH:MM:SS`. The date is shown in full
/// because LMT/LAT can differ from UT by up to ±12h and cross midnight.
String _fmtCivil(Civil c) =>
    '${c.year}-${_p2(c.month)}-${_p2(c.day)} '
    '${_p2(c.hour)}:${_p2(c.minute)}:${_p2(c.second)}';

String _monthName(int month) {
  const names = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  if (month < 1 || month > 12) return month.toString();
  return '${names[month]} ($month)';
}

String _formatHours(double hours) {
  final h = hours.truncate();
  final m = ((hours - h) * 60).truncate();
  final s = ((hours - h) * 3600 - m * 60);
  return '${h.toString().padLeft(2, '0')}:'
      '${m.toString().padLeft(2, '0')}:'
      '${s.toStringAsFixed(2).padLeft(5, '0')}';
}

// ── Export ───────────────────────────────────────────────────────────────────

/// Convert a DatesResult to exportable rows, one per card section.
List<ExportRow> datesToExportRows(DatesResult r, Calendar calendar) =>
    sectionsToExportRows(datesSections(r, calendar));
