// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// An off-default value for every `persistedState` in `lib/`. The source scan in
/// `test/persisted_state_test.dart` fails on one that is missing.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/core/output_clock.dart';
import 'package:swe_dashboard/core/persisted_state.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/ayanamsa/ayanamsa_provider.dart';
import 'package:swe_dashboard/tabs/coordinates/coordinates_provider.dart';
import 'package:swe_dashboard/tabs/crossings/crossings_provider.dart';
import 'package:swe_dashboard/tabs/differential/differential_provider.dart';
import 'package:swe_dashboard/tabs/eclipses/eclipses_provider.dart';
import 'package:swe_dashboard/tabs/heliacal/heliacal_provider.dart';
import 'package:swe_dashboard/tabs/houses/houses_provider.dart';
import 'package:swe_dashboard/tabs/nodes_apsides/nodes_apsides_provider.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/phenomena/phenomena_provider.dart';
import 'package:swe_dashboard/tabs/planetocentric/planetocentric_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_provider.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';

/// One setting and an off-default value for it.
class PersistedCase<T extends Object> {
  const PersistedCase(this.provider, this.value);

  final PersistedProvider<T> provider;
  final T value;

  T read(ProviderContainer c) => c.read(provider);
  void set(ProviderContainer c) => c.read(provider.notifier).state = value;
}

final persistedCases = <String, PersistedCase<Object>>{
  'planetsFormatProvider': PersistedCase(
    planetsFormatProvider,
    DisplayFormat.decimal,
  ),
  'outputClockProvider': PersistedCase(outputClockProvider, OutputClock.lmt),
  'planetsShowHousePosProvider': PersistedCase(
    planetsShowHousePosProvider,
    true,
  ),
  'planetsShowHorizontalProvider': PersistedCase(
    planetsShowHorizontalProvider,
    true,
  ),
  'housesFormatProvider': PersistedCase(
    housesFormatProvider,
    DisplayFormat.decimal,
  ),
  'nodesMethodProvider': PersistedCase(nodesMethodProvider, seNodBitOscu),
  'nodesFormatProvider': PersistedCase(
    nodesFormatProvider,
    DisplayFormat.decimal,
  ),
  'heliacalTargetsProvider': PersistedCase(heliacalTargetsProvider, const [
    'Mars',
    'Sirius',
  ]),
  'heliacalEventTypeProvider': PersistedCase(
    heliacalEventTypeProvider,
    seMorningLast,
  ),
  'heliacalPressureProvider': PersistedCase(heliacalPressureProvider, 900.5),
  'heliacalTemperatureProvider': PersistedCase(
    heliacalTemperatureProvider,
    -4.0,
  ),
  'heliacalHumidityProvider': PersistedCase(heliacalHumidityProvider, 71.0),
  'heliacalExtinctionProvider': PersistedCase(heliacalExtinctionProvider, 0.31),
  'heliacalObserverAgeProvider': PersistedCase(
    heliacalObserverAgeProvider,
    62.0,
  ),
  'heliacalSnellenRatioProvider': PersistedCase(
    heliacalSnellenRatioProvider,
    1.4,
  ),
  'heliacalMonoNoBinoProvider': PersistedCase(heliacalMonoNoBinoProvider, 0.0),
  'heliacalMagnificationProvider': PersistedCase(
    heliacalMagnificationProvider,
    40.0,
  ),
  'heliacalApertureProvider': PersistedCase(heliacalApertureProvider, 80.0),
  'heliacalTransmissionProvider': PersistedCase(
    heliacalTransmissionProvider,
    0.8,
  ),
  'phenomenaFormatProvider': PersistedCase(
    phenomenaFormatProvider,
    DisplayFormat.dms,
  ),
  'planetocentricFormatProvider': PersistedCase(
    planetocentricFormatProvider,
    DisplayFormat.decimal,
  ),
  'otherBodiesShowHousePosProvider': PersistedCase(
    otherBodiesShowHousePosProvider,
    true,
  ),
  'otherBodiesShowHorizontalProvider': PersistedCase(
    otherBodiesShowHorizontalProvider,
    true,
  ),
  'otherBodiesFormatProvider': PersistedCase(
    otherBodiesFormatProvider,
    DisplayFormat.decimal,
  ),
  'diffFormatProvider': PersistedCase(
    diffFormatProvider,
    DisplayFormat.decimal,
  ),
  'crossingTypeProvider': PersistedCase(
    crossingTypeProvider,
    CrossingType.moonNode,
  ),
  'crossingLonProvider': PersistedCase(crossingLonProvider, 123.5),
  'crossingDirProvider': PersistedCase(crossingDirProvider, -1),
  'eclipseTypeProvider': PersistedCase(eclipseTypeProvider, EclipseType.lunar),
  'eclipseScopeProvider': PersistedCase(
    eclipseScopeProvider,
    EclipseScope.local,
  ),
  'eclipseFilterProvider': PersistedCase(eclipseFilterProvider, seEclTotal),
  'eclipseCountProvider': PersistedCase(eclipseCountProvider, 10),
  'occultTargetKindProvider': PersistedCase(
    occultTargetKindProvider,
    OccultTarget.star,
  ),
  'occultStarProvider': PersistedCase(occultStarProvider, 'Regulus'),
  'riseSetTargetsProvider': PersistedCase(riseSetTargetsProvider, const [
    RiseSetTarget.star('Sirius'),
    RiseSetTarget.body(seMoon),
    RiseSetTarget.star('4'),
  ]),
  'riseSetAtpressProvider': PersistedCase(riseSetAtpressProvider, 850.0),
  'riseSetAttempProvider': PersistedCase(riseSetAttempProvider, 3.5),
  'riseSetModifiersProvider': PersistedCase(
    riseSetModifiersProvider,
    const RiseSetModifiers(
      disc: DiscReference.bottom,
      noRefraction: true,
      hinduRising: true,
      twilight: TwilightMode.nautical,
    ),
  ),
  'selectedStarsProvider': PersistedCase(selectedStarsProvider, const [
    'Sirius',
    ',alLeo',
  ]),
  'starsFormatProvider': PersistedCase(
    starsFormatProvider,
    DisplayFormat.decimal,
  ),
  'starsShowHousePosProvider': PersistedCase(starsShowHousePosProvider, true),
  'starsShowHorizontalProvider': PersistedCase(
    starsShowHorizontalProvider,
    true,
  ),
  'ayanamsaFormatProvider': PersistedCase(
    ayanamsaFormatProvider,
    DisplayFormat.decimal,
  ),
  'selectedAyanamsasProvider': PersistedCase(selectedAyanamsasProvider, const [
    3,
    0,
  ]),
  'ayanamsaCompareModeProvider': PersistedCase(
    ayanamsaCompareModeProvider,
    true,
  ),
  'coordFormatProvider': PersistedCase(
    coordFormatProvider,
    DisplayFormat.decimal,
  ),
};

/// Modifiers have no value equality; compare what they hold.
Object comparable(Object value) => value is RiseSetModifiers
    ? (value.disc, value.noRefraction, value.hinduRising, value.twilight)
    : value;
