// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import 'ephemeris/result_types.dart';
import 'ephemeris/runner.dart';
import 'ephemeris/star_name.dart';

/// Dashboard-owned facade over the untraced SwissEph utility surface.
///
/// These are pure functions / metadata lookups that tabs currently call
/// directly on the SwissEph instance from sweProvider. The facade preserves
/// the same call names, backed by swisseph_rs. Tab call sites switch to this
/// at cutover (S4).
class SweUtils {
  SweUtils(this._runner);

  final EphemerisRunner _runner;

  rs.Ephemeris get _engine => _runner.eph.engine;

  String getPlanetName(int body) {
    return _engine.getPlanetName(rs.Body.fromRawId(body));
  }

  DateResult revjul(double jd, {bool gregorian = true}) {
    final cal = gregorian ? rs.CalendarType.gregorian : rs.CalendarType.julian;
    final r = rs.revjul(jd, cal);
    return DateResult(year: r.year, month: r.month, day: r.day, hour: r.hour);
  }

  double julday(
    int year,
    int month,
    int day,
    double hour, {
    bool gregorian = true,
  }) {
    final cal = gregorian ? rs.CalendarType.gregorian : rs.CalendarType.julian;
    return rs.julday(year, month, day, hour, cal).value;
  }

  int dayOfWeek(double jd) {
    return rs.dayOfWeek(jd);
  }

  double degnorm(double x) {
    return rs.normalizeDegrees(x);
  }

  String houseName(int hsys) {
    final system = rs.HouseSystem.fromCharCode(hsys);
    if (system == null) return '';
    return rs.houseName(system);
  }

  double radNorm(double x) {
    var result = x % (2 * 3.14159265358979323846);
    if (result < 0) result += 2 * 3.14159265358979323846;
    return result;
  }

  double degMidp(double x1, double x0) {
    var d = degnorm(x1 - x0);
    if (d >= 180) d -= 360;
    return degnorm(x0 + d / 2);
  }

  double radMidp(double x1, double x0) {
    const twoPi = 2 * 3.14159265358979323846;
    var d = (x1 - x0) % twoPi;
    if (d < 0) d += twoPi;
    if (d >= 3.14159265358979323846) d -= twoPi;
    return radNorm(x0 + d / 2);
  }

  SplitDegResult splitDeg(double degrees, int roundFlag) {
    final r = rs.splitDegrees(degrees, rs.SplitDegFlags(roundFlag));
    return SplitDegResult(
      degrees: r.degrees,
      minutes: r.minutes,
      seconds: r.seconds,
      secondsFraction: r.secondFraction,
      sign: r.sign,
    );
  }

  String version() => rs.engineVersion;

  double deltat(double jd) => _engine.deltaT(rs.JdUt1(jd));

  /// UTC civil components → Julian Day on both scales (`swe_utc_to_jd`). Leap
  /// seconds are handled by the engine, so this is the correct entry path for a
  /// UTC time. May throw [rs.SweException] for a value the engine rejects.
  ({double ut1, double tt}) utcToJd(
    int year,
    int month,
    int day,
    int hour,
    int minute,
    double second, {
    bool gregorian = true,
  }) {
    final cal = gregorian ? rs.CalendarType.gregorian : rs.CalendarType.julian;
    final r = _engine.utcToJd(
      rs.UtcComponents(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
      ),
      cal,
    );
    return (ut1: r.ut1.value, tt: r.tt.value);
  }

  /// UT1 Julian Day → UTC civil components (`swe_jdut1_to_utc`), the inverse of
  /// [utcToJd].
  ({int year, int month, int day, int hour, int minute, double second})
  jdUt1ToUtc(double jd, {bool gregorian = true}) {
    final cal = gregorian ? rs.CalendarType.gregorian : rs.CalendarType.julian;
    final c = _engine.jdut1ToUtc(rs.JdUt1(jd), cal);
    return (
      year: c.year,
      month: c.month,
      day: c.day,
      hour: c.hour,
      minute: c.minute,
      second: c.second,
    );
  }

  /// Equation of time in days (LAT − LMT) at the given UT Julian Day.
  double timeEqu(double jd) => _engine.timeEqu(jd);

  rs.FixstarMagResult fixstar2Mag(String star) {
    checkStarName(star);
    return _engine.fixstar2Mag(star);
  }
}
