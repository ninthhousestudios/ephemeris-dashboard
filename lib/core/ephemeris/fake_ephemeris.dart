// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'ephemeris.dart';
import 'result_types.dart';

class FakeEphemeris implements Ephemeris {
  CalcResult Function(double jdUt, int body, int flags)? onCalcUt;
  CalcResult Function(double jdEt, int body, int centerBody, int flags)?
  onCalcPctr;
  HouseResult Function(double jdUt, double geolat, double geolon, int hsys)?
  onHouses;
  HouseResult Function(
    double jdUt,
    int flags,
    double geolat,
    double geolon,
    int hsys,
  )?
  onHousesEx;
  double Function(
    double armc,
    double geolat,
    double eps,
    int hsys,
    double bodyLon,
    double bodyLat,
  )?
  onHousePos;
  double Function(
    double jdUt,
    int body,
    int flags,
    int method, {
    required double geolon,
    required double geolat,
    double geoalt,
    double atpress,
    double attemp,
    String? starName,
  })?
  onGauquelinSector;
  double Function(double jdUt)? onGetAyanamsaUt;
  AyanamsaResult Function(double jdUt, int flags)? onGetAyanamsaExUt;
  FixstarResult Function(String star, double jdUt, int flags)? onFixstar2Ut;
  double Function(double longitude, double jdUt, int flags)? onSolCrossUt;
  double Function(double longitude, double jdUt, int flags)? onMoonCrossUt;
  MoonNodeCrossResult Function(double jdUt, int flags)? onMoonCrossNodeUt;
  double Function(int body, double longitude, double jdUt, int flags, int dir)?
  onHelioCrossUt;
  SolarEclipseLocalResult Function(
    double jdStart,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt,
    bool backward,
  })?
  onSolEclipseWhenLoc;
  SolarEclipseGlobalResult Function(
    double jdStart,
    int flags, {
    int eclType,
    bool backward,
  })?
  onSolEclipseWhenGlob;
  SolarEclipseAttrResult Function(
    double jdUt,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt,
  })?
  onSolEclipseHow;
  EclipseWhereResult Function(double jdUt, int flags)? onSolEclipseWhere;
  LunarEclipseGlobalResult Function(
    double jdStart,
    int flags, {
    int eclType,
    bool backward,
  })?
  onLunEclipseWhen;
  LunarEclipseLocalResult Function(
    double jdStart,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt,
    bool backward,
  })?
  onLunEclipseWhenLoc;
  LunarEclipseAttrResult Function(
    double jdUt,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt,
  })?
  onLunEclipseHow;
  OccultGlobalResult Function(
    double jdStart,
    int body,
    int flags, {
    String? starName,
    int eclType,
    bool backward,
  })?
  onLunOccultWhenGlob;
  OccultLocalResult Function(
    double jdStart,
    int body,
    int flags, {
    String? starName,
    required double geolon,
    required double geolat,
    double geoalt,
    bool backward,
  })?
  onLunOccultWhenLoc;
  EclipseWhereResult Function(
    double jdUt,
    int body,
    int flags, {
    String? starName,
  })?
  onLunOccultWhere;
  RiseTransResult Function(
    double jdUt,
    int body, {
    String? starName,
    int epheflag,
    int rsmi,
    required double geolon,
    required double geolat,
    double geoalt,
    double atpress,
    double attemp,
  })?
  onRiseTrans;
  RiseTransResult Function(
    double jdUt,
    int body, {
    String? starName,
    int epheflag,
    int rsmi,
    required double geolon,
    required double geolat,
    double geoalt,
    double atpress,
    double attemp,
    required double horizonHeight,
  })?
  onRiseTransTrueHor;
  AzAltResult Function(
    double jdUt,
    int calcFlag, {
    required double geolon,
    required double geolat,
    double geoalt,
    double atpress,
    double attemp,
    required double bodyLon,
    required double bodyLat,
    double bodyDist,
  })?
  onAzAlt;
  AzAltRevResult Function(
    double jdUt,
    int calcFlag, {
    required double geolon,
    required double geolat,
    double geoalt,
    required double azimuth,
    required double altitude,
  })?
  onAzAltRev;
  CoTransResult Function(double lon, double lat, double dist, double eps)?
  onCotrans;
  double Function(double altitude, double atpress, double attemp, int calcFlag)?
  onRefrac;
  double Function(double jd)? onDeltat;
  double Function(double jd)? onTimeEqu;
  double Function(double jdUt)? onSidTime;
  double Function(double jdUt, double eps, double nut)? onSidTime0;
  double Function(double jdLmt, double geolon)? onLmtToLat;
  double Function(double jdLat, double geolon)? onLatToLmt;
  NodeApsResult Function(double jdUt, int body, int flags, int method)?
  onNodApsUt;
  OrbitalElementsResult Function(double jdEt, int body, int flags)?
  onGetOrbitalElements;
  OrbitDistanceResult Function(double jdEt, int body, int flags)?
  onOrbitMaxMinTrueDistance;
  PhenoResult Function(double jdUt, int body, int flags)? onPhenoUt;
  HeliacalResult Function(
    double jdStart, {
    required double geolon,
    required double geolat,
    double geoalt,
    required AtmoConditions atmo,
    required ObserverConditions observer,
    required String objectName,
    required int typeEvent,
    int flags,
  })?
  onHeliacalUt;

  @override
  CalcResult calcUt(double jdUt, int body, int flags) {
    if (onCalcUt == null) throw UnimplementedError('calcUt not scripted');
    return onCalcUt!(jdUt, body, flags);
  }

  @override
  CalcResult calcPctr(double jdEt, int body, int centerBody, int flags) {
    if (onCalcPctr == null) throw UnimplementedError('calcPctr not scripted');
    return onCalcPctr!(jdEt, body, centerBody, flags);
  }

  @override
  HouseResult houses(double jdUt, double geolat, double geolon, int hsys) {
    if (onHouses == null) throw UnimplementedError('houses not scripted');
    return onHouses!(jdUt, geolat, geolon, hsys);
  }

  @override
  HouseResult housesEx(
    double jdUt,
    int flags,
    double geolat,
    double geolon,
    int hsys,
  ) {
    if (onHousesEx == null) throw UnimplementedError('housesEx not scripted');
    return onHousesEx!(jdUt, flags, geolat, geolon, hsys);
  }

  @override
  double housePos(
    double armc,
    double geolat,
    double eps,
    int hsys,
    double bodyLon,
    double bodyLat, {
    double? sunDec,
  }) {
    if (onHousePos == null) throw UnimplementedError('housePos not scripted');
    return onHousePos!(armc, geolat, eps, hsys, bodyLon, bodyLat);
  }

  @override
  double gauquelinSector(
    double jdUt,
    int body,
    int flags,
    int method, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
    double atpress = 1013.25,
    double attemp = 15.0,
    String? starName,
  }) {
    if (onGauquelinSector == null) {
      throw UnimplementedError('gauquelinSector not scripted');
    }
    return onGauquelinSector!(
      jdUt,
      body,
      flags,
      method,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      atpress: atpress,
      attemp: attemp,
      starName: starName,
    );
  }

  @override
  double getAyanamsaUt(double jdUt) {
    if (onGetAyanamsaUt == null) {
      throw UnimplementedError('getAyanamsaUt not scripted');
    }
    return onGetAyanamsaUt!(jdUt);
  }

  @override
  AyanamsaResult getAyanamsaExUt(double jdUt, int flags) {
    if (onGetAyanamsaExUt == null) {
      throw UnimplementedError('getAyanamsaExUt not scripted');
    }
    return onGetAyanamsaExUt!(jdUt, flags);
  }

  @override
  FixstarResult fixstar2Ut(String star, double jdUt, int flags) {
    if (onFixstar2Ut == null) {
      throw UnimplementedError('fixstar2Ut not scripted');
    }
    return onFixstar2Ut!(star, jdUt, flags);
  }

  @override
  double solCrossUt(double longitude, double jdUt, int flags) {
    if (onSolCrossUt == null) {
      throw UnimplementedError('solCrossUt not scripted');
    }
    return onSolCrossUt!(longitude, jdUt, flags);
  }

  @override
  double moonCrossUt(double longitude, double jdUt, int flags) {
    if (onMoonCrossUt == null) {
      throw UnimplementedError('moonCrossUt not scripted');
    }
    return onMoonCrossUt!(longitude, jdUt, flags);
  }

  @override
  MoonNodeCrossResult moonCrossNodeUt(double jdUt, int flags) {
    if (onMoonCrossNodeUt == null) {
      throw UnimplementedError('moonCrossNodeUt not scripted');
    }
    return onMoonCrossNodeUt!(jdUt, flags);
  }

  @override
  double helioCrossUt(
    int body,
    double longitude,
    double jdUt,
    int flags,
    int dir,
  ) {
    if (onHelioCrossUt == null) {
      throw UnimplementedError('helioCrossUt not scripted');
    }
    return onHelioCrossUt!(body, longitude, jdUt, flags, dir);
  }

  @override
  SolarEclipseLocalResult solEclipseWhenLoc(
    double jdStart,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
    bool backward = false,
  }) {
    if (onSolEclipseWhenLoc == null) {
      throw UnimplementedError('solEclipseWhenLoc not scripted');
    }
    return onSolEclipseWhenLoc!(
      jdStart,
      flags,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      backward: backward,
    );
  }

  @override
  SolarEclipseGlobalResult solEclipseWhenGlob(
    double jdStart,
    int flags, {
    int eclType = 0,
    bool backward = false,
  }) {
    if (onSolEclipseWhenGlob == null) {
      throw UnimplementedError('solEclipseWhenGlob not scripted');
    }
    return onSolEclipseWhenGlob!(
      jdStart,
      flags,
      eclType: eclType,
      backward: backward,
    );
  }

  @override
  SolarEclipseAttrResult solEclipseHow(
    double jdUt,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
  }) {
    if (onSolEclipseHow == null) {
      throw UnimplementedError('solEclipseHow not scripted');
    }
    return onSolEclipseHow!(
      jdUt,
      flags,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
    );
  }

  @override
  EclipseWhereResult solEclipseWhere(double jdUt, int flags) {
    if (onSolEclipseWhere == null) {
      throw UnimplementedError('solEclipseWhere not scripted');
    }
    return onSolEclipseWhere!(jdUt, flags);
  }

  @override
  LunarEclipseGlobalResult lunEclipseWhen(
    double jdStart,
    int flags, {
    int eclType = 0,
    bool backward = false,
  }) {
    if (onLunEclipseWhen == null) {
      throw UnimplementedError('lunEclipseWhen not scripted');
    }
    return onLunEclipseWhen!(
      jdStart,
      flags,
      eclType: eclType,
      backward: backward,
    );
  }

  @override
  LunarEclipseLocalResult lunEclipseWhenLoc(
    double jdStart,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
    bool backward = false,
  }) {
    if (onLunEclipseWhenLoc == null) {
      throw UnimplementedError('lunEclipseWhenLoc not scripted');
    }
    return onLunEclipseWhenLoc!(
      jdStart,
      flags,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      backward: backward,
    );
  }

  @override
  LunarEclipseAttrResult lunEclipseHow(
    double jdUt,
    int flags, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
  }) {
    if (onLunEclipseHow == null) {
      throw UnimplementedError('lunEclipseHow not scripted');
    }
    return onLunEclipseHow!(
      jdUt,
      flags,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
    );
  }

  @override
  OccultGlobalResult lunOccultWhenGlob(
    double jdStart,
    int body,
    int flags, {
    String? starName,
    int eclType = 0,
    bool backward = false,
  }) {
    if (onLunOccultWhenGlob == null) {
      throw UnimplementedError('lunOccultWhenGlob not scripted');
    }
    return onLunOccultWhenGlob!(
      jdStart,
      body,
      flags,
      starName: starName,
      eclType: eclType,
      backward: backward,
    );
  }

  @override
  OccultLocalResult lunOccultWhenLoc(
    double jdStart,
    int body,
    int flags, {
    String? starName,
    required double geolon,
    required double geolat,
    double geoalt = 0,
    bool backward = false,
  }) {
    if (onLunOccultWhenLoc == null) {
      throw UnimplementedError('lunOccultWhenLoc not scripted');
    }
    return onLunOccultWhenLoc!(
      jdStart,
      body,
      flags,
      starName: starName,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      backward: backward,
    );
  }

  @override
  EclipseWhereResult lunOccultWhere(
    double jdUt,
    int body,
    int flags, {
    String? starName,
  }) {
    if (onLunOccultWhere == null) {
      throw UnimplementedError('lunOccultWhere not scripted');
    }
    return onLunOccultWhere!(jdUt, body, flags, starName: starName);
  }

  @override
  RiseTransResult riseTrans(
    double jdUt,
    int body, {
    String? starName,
    int epheflag = 4,
    int rsmi = 1,
    required double geolon,
    required double geolat,
    double geoalt = 0,
    double atpress = 1013.25,
    double attemp = 15.0,
  }) {
    if (onRiseTrans == null) {
      throw UnimplementedError('riseTrans not scripted');
    }
    return onRiseTrans!(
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
  }

  @override
  RiseTransResult riseTransTrueHor(
    double jdUt,
    int body, {
    String? starName,
    int epheflag = 4,
    int rsmi = 1,
    required double geolon,
    required double geolat,
    double geoalt = 0,
    double atpress = 1013.25,
    double attemp = 15.0,
    required double horizonHeight,
  }) {
    if (onRiseTransTrueHor == null) {
      throw UnimplementedError('riseTransTrueHor not scripted');
    }
    return onRiseTransTrueHor!(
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
      horizonHeight: horizonHeight,
    );
  }

  @override
  AzAltResult azAlt(
    double jdUt,
    int calcFlag, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
    double atpress = 1013.25,
    double attemp = 15.0,
    required double bodyLon,
    required double bodyLat,
    double bodyDist = 1.0,
  }) {
    if (onAzAlt == null) throw UnimplementedError('azAlt not scripted');
    return onAzAlt!(
      jdUt,
      calcFlag,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      atpress: atpress,
      attemp: attemp,
      bodyLon: bodyLon,
      bodyLat: bodyLat,
      bodyDist: bodyDist,
    );
  }

  @override
  AzAltRevResult azAltRev(
    double jdUt,
    int calcFlag, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
    required double azimuth,
    required double altitude,
  }) {
    if (onAzAltRev == null) throw UnimplementedError('azAltRev not scripted');
    return onAzAltRev!(
      jdUt,
      calcFlag,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      azimuth: azimuth,
      altitude: altitude,
    );
  }

  @override
  CoTransResult cotrans(double lon, double lat, double dist, double eps) {
    if (onCotrans == null) throw UnimplementedError('cotrans not scripted');
    return onCotrans!(lon, lat, dist, eps);
  }

  @override
  double refrac(double altitude, double atpress, double attemp, int calcFlag) {
    if (onRefrac == null) throw UnimplementedError('refrac not scripted');
    return onRefrac!(altitude, atpress, attemp, calcFlag);
  }

  @override
  double deltat(double jd) {
    if (onDeltat == null) throw UnimplementedError('deltat not scripted');
    return onDeltat!(jd);
  }

  @override
  double timeEqu(double jd) {
    if (onTimeEqu == null) throw UnimplementedError('timeEqu not scripted');
    return onTimeEqu!(jd);
  }

  @override
  double sidTime(double jdUt) {
    if (onSidTime == null) throw UnimplementedError('sidTime not scripted');
    return onSidTime!(jdUt);
  }

  @override
  double sidTime0(double jdUt, double eps, double nut) {
    if (onSidTime0 == null) throw UnimplementedError('sidTime0 not scripted');
    return onSidTime0!(jdUt, eps, nut);
  }

  @override
  double lmtToLat(double jdLmt, double geolon) {
    if (onLmtToLat == null) throw UnimplementedError('lmtToLat not scripted');
    return onLmtToLat!(jdLmt, geolon);
  }

  @override
  double latToLmt(double jdLat, double geolon) {
    if (onLatToLmt == null) throw UnimplementedError('latToLmt not scripted');
    return onLatToLmt!(jdLat, geolon);
  }

  @override
  NodeApsResult nodApsUt(double jdUt, int body, int flags, int method) {
    if (onNodApsUt == null) throw UnimplementedError('nodApsUt not scripted');
    return onNodApsUt!(jdUt, body, flags, method);
  }

  @override
  OrbitalElementsResult getOrbitalElements(double jdEt, int body, int flags) {
    if (onGetOrbitalElements == null) {
      throw UnimplementedError('getOrbitalElements not scripted');
    }
    return onGetOrbitalElements!(jdEt, body, flags);
  }

  @override
  OrbitDistanceResult orbitMaxMinTrueDistance(
    double jdEt,
    int body,
    int flags,
  ) {
    if (onOrbitMaxMinTrueDistance == null) {
      throw UnimplementedError('orbitMaxMinTrueDistance not scripted');
    }
    return onOrbitMaxMinTrueDistance!(jdEt, body, flags);
  }

  @override
  PhenoResult phenoUt(double jdUt, int body, int flags) {
    if (onPhenoUt == null) throw UnimplementedError('phenoUt not scripted');
    return onPhenoUt!(jdUt, body, flags);
  }

  @override
  HeliacalResult heliacalUt(
    double jdStart, {
    required double geolon,
    required double geolat,
    double geoalt = 0,
    required AtmoConditions atmo,
    required ObserverConditions observer,
    required String objectName,
    required int typeEvent,
    int flags = 0,
  }) {
    if (onHeliacalUt == null) {
      throw UnimplementedError('heliacalUt not scripted');
    }
    return onHeliacalUt!(
      jdStart,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      atmo: atmo,
      observer: observer,
      objectName: objectName,
      typeEvent: typeEvent,
      flags: flags,
    );
  }
}
