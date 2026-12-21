// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'tab_definitions.dart';
import 'tab_descriptor.dart';
import '../core/display_format.dart';
import '../tabs/ayanamsa/ayanamsa_provider.dart';
import '../tabs/ayanamsa/ayanamsa_tab.dart';
import '../tabs/config/config_tab.dart';
import '../tabs/coordinates/coordinates_provider.dart';
import '../tabs/coordinates/coordinates_tab.dart';
import '../tabs/crossings/crossings_provider.dart';
import '../tabs/crossings/crossings_tab.dart';
import '../tabs/dates/dates_tab.dart';
import '../tabs/differential/differential_provider.dart';
import '../tabs/differential/differential_tab.dart';
import '../tabs/eclipses/eclipses_provider.dart';
import '../tabs/eclipses/eclipses_tab.dart';
import '../tabs/heliacal/heliacal_provider.dart';
import '../tabs/heliacal/heliacal_tab.dart';
import '../tabs/houses/houses_provider.dart';
import '../tabs/houses/houses_tab.dart';
import '../tabs/jpl_horizons/horizons_tab_providers.dart';
import '../tabs/jpl_horizons/jpl_horizons_tab.dart';
import '../tabs/math/math_tab.dart';
import '../tabs/nodes_apsides/nodes_apsides_provider.dart';
import '../tabs/nodes_apsides/nodes_apsides_tab.dart';
import '../tabs/other_bodies/other_bodies_provider.dart';
import '../tabs/other_bodies/other_bodies_tab.dart';
import '../tabs/phenomena/phenomena_provider.dart';
import '../tabs/phenomena/phenomena_tab.dart';
import '../tabs/planetocentric/planetocentric_provider.dart';
import '../tabs/planetocentric/planetocentric_tab.dart';
import '../tabs/planets/planets_provider.dart';
import '../tabs/planets/planets_tab.dart';
import '../tabs/rise_set/rise_set_provider.dart';
import '../tabs/rise_set/rise_set_tab.dart';
import '../tabs/stars/stars_provider.dart';
import '../tabs/stars/stars_tab.dart';
import '../widgets/ephe_manager/ephe_manager_tabs.dart';

final List<TabDescriptor> tabRegistry = [
  TabDescriptor(
    tab: AppTab.planets,
    content: () => const PlanetsTab(),
    flagBarTrailing: () => const PlanetsFormatTrailing(),
    settings: [
      planetsFormatProvider.notifier,
      planetsShowHousePosProvider.notifier,
      planetsShowHorizontalProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.houses,
    content: () => const HousesTab(),
    flagBarTrailing: () => const HousesFormatTrailing(),
    settings: [housesFormatProvider.notifier],
  ),
  TabDescriptor(
    tab: AppTab.ayanamsa,
    content: () => const AyanamsaTab(),
    settings: [
      ayanamsaFormatProvider.notifier,
      selectedAyanamsasProvider.notifier,
      ayanamsaCompareModeProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.riseSet,
    content: () => const RiseSetTab(),
    settings: [
      riseSetTargetsProvider.notifier,
      riseSetAtpressProvider.notifier,
      riseSetAttempProvider.notifier,
      riseSetModifiersProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.eclipses,
    content: () => const EclipsesTab(),
    settings: [
      eclipseTypeProvider.notifier,
      eclipseScopeProvider.notifier,
      eclipseFilterProvider.notifier,
      eclipseCountProvider.notifier,
      occultTargetKindProvider.notifier,
      occultStarProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.otherBodies,
    content: () => const OtherBodiesTab(),
    flagBarTrailing: () => const OtherBodiesFormatTrailing(),
    settings: [
      otherBodiesFormatProvider.notifier,
      otherBodiesShowHousePosProvider.notifier,
      otherBodiesShowHorizontalProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.stars,
    content: () => const StarsTab(),
    settings: [
      selectedStarsProvider.notifier,
      starsFormatProvider.notifier,
      starsShowHousePosProvider.notifier,
      starsShowHorizontalProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.crossings,
    content: () => const CrossingsTab(),
    settings: [
      crossingTypeProvider.notifier,
      crossingLonProvider.notifier,
      crossingDirProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.dates,
    content: () => const DatesTab(),
    // Its series settings only.
    settings: const [],
  ),
  TabDescriptor(
    tab: AppTab.coordinates,
    content: () => const CoordinatesTab(),
    settings: [coordFormatProvider.notifier],
  ),
  TabDescriptor(
    tab: AppTab.nodesApsides,
    content: () => const NodesApsidesTab(),
    settings: [nodesMethodProvider.notifier, nodesFormatProvider.notifier],
  ),
  TabDescriptor(
    tab: AppTab.heliacal,
    content: () => const HeliacalTab(),
    settings: [
      heliacalTargetsProvider.notifier,
      heliacalEventTypeProvider.notifier,
      heliacalPressureProvider.notifier,
      heliacalTemperatureProvider.notifier,
      heliacalHumidityProvider.notifier,
      heliacalExtinctionProvider.notifier,
      heliacalObserverAgeProvider.notifier,
      heliacalSnellenRatioProvider.notifier,
      heliacalMonoNoBinoProvider.notifier,
      heliacalMagnificationProvider.notifier,
      heliacalApertureProvider.notifier,
      heliacalTransmissionProvider.notifier,
    ],
  ),
  TabDescriptor(
    tab: AppTab.phenomena,
    content: () => const PhenomenaTab(),
    settings: [phenomenaFormatProvider.notifier],
  ),
  TabDescriptor(
    tab: AppTab.differential,
    content: () => const DifferentialTab(),
    settings: [diffFormatProvider.notifier],
  ),
  TabDescriptor(
    tab: AppTab.planetocentric,
    content: () => const PlanetoCentricTab(),
    flagBarTrailing: () => const PlanetoCentricFormatTrailing(),
    settings: [planetocentricFormatProvider.notifier],
  ),
  TabDescriptor(tab: AppTab.math, content: () => const MathTab()),
  TabDescriptor(tab: AppTab.config, content: () => const ConfigTab()),
  TabDescriptor(
    tab: AppTab.ephemerisManager,
    content: () => const EphemerisManagerTabs(),
  ),
  TabDescriptor(
    tab: AppTab.jplHorizons,
    content: () => const JplHorizonsTab(),
    settings: [horizonsTabProvider.notifier],
  ),
];

final Map<AppTab, TabDescriptor> tabDescriptorMap = {
  for (final d in tabRegistry) d.tab: d,
};
