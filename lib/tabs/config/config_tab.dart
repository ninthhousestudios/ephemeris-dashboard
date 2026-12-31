// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/asteroids/asteroid_licences.dart';
import '../../core/swe_utils_provider.dart';

/// The `swisseph_rs` release this app is built with, and the Swiss Ephemeris
/// release that corresponds to. The package exposes neither at runtime;
/// `test/versions_test.dart` checks the first against pubspec.lock.
const swissephRsVersion = '0.6.0';
const swissEphemerisVersion = '3.02.00';

class ConfigTab extends ConsumerWidget {
  const ConfigTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── About card ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('About', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Ephemeris Dashboard is a Flutter GUI for the Swiss Ephemeris. '
                    'It provides pure astronomical calculations with no '
                    'interpretation.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'All calculations use the Swiss Ephemeris via the '
                    'swisseph_rs Dart/Rust package.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── License card ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('License', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Copyright \u00a9 2026 Ninth House Studios',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ephemeris Dashboard is free software licensed under the '
                    'GNU Affero General Public License v3.0 (AGPL-3.0).',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This program is free software: you can redistribute it '
                    'and/or modify it under the terms of the GNU Affero '
                    'General Public License as published by the Free Software '
                    'Foundation, either version 3 of the License, or (at your '
                    'option) any later version.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This program is distributed in the hope that it will be '
                    'useful, but WITHOUT ANY WARRANTY; without even the '
                    'implied warranty of MERCHANTABILITY or FITNESS FOR A '
                    'PARTICULAR PURPOSE. See the GNU Affero General Public '
                    'License for more details.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'If you interact with this software over a network, '
                    'you are entitled to receive the complete source code. '
                    'See the Source Code section below.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Divider(height: 24),
                  Text(
                    'The Swiss Ephemeris C library is '
                    'Copyright \u00a9 1997\u20132021 Astrodienst AG, '
                    'licensed under AGPL-3.0.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'City search data \u00a9 GeoNames, licensed under '
                    'CC BY 4.0.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _launchRow(
                    theme,
                    Icons.open_in_new,
                    'GeoNames',
                    'https://www.geonames.org/',
                    'https://www.geonames.org/',
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(height: 8),
                    Text(
                      asteroidPackNotice,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _launchRow(
                      theme,
                      Icons.open_in_new,
                      'CC BY 4.0',
                      ccBy4Url,
                      ccBy4Url,
                    ),
                    _launchRow(
                      theme,
                      Icons.open_in_new,
                      'CC BY-SA 4.0',
                      ccBySa4Url,
                      ccBySa4Url,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── Bugs and Feature Requests card ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bugs and Feature Requests',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Found something wrong, or want a calculation the app '
                    'does not do yet? Get in touch — by email, or by '
                    'filing an issue on GitHub.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  _launchRow(
                    theme,
                    Icons.mail_outline,
                    'Email',
                    'josh@ninthhouse.studio',
                    'mailto:josh@ninthhouse.studio',
                  ),
                  const SizedBox(height: 8),
                  _launchRow(
                    theme,
                    Icons.bug_report_outlined,
                    'File an issue on GitHub',
                    'https://github.com/ninthhousestudios/ephemeris-dashboard/issues',
                    'https://github.com/ninthhousestudios/ephemeris-dashboard/issues',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── Source Code card ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Source Code', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'The complete source code for this application and its '
                    'dependencies is available at:',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  _repoLink(
                    theme,
                    'Ephemeris Dashboard',
                    'https://github.com/ninthhousestudios/ephemeris-dashboard',
                  ),
                  const SizedBox(height: 8),
                  _repoLink(
                    theme,
                    'swisseph_rs.dart (Dart bindings)',
                    'https://github.com/ninthhousestudios/swisseph_rs.dart',
                  ),
                  const SizedBox(height: 8),
                  _repoLink(
                    theme,
                    'swisseph-rs (Rust engine)',
                    'https://github.com/ninthhousestudios/swisseph-rs',
                  ),
                  const SizedBox(height: 8),
                  _repoLink(
                    theme,
                    'Swiss Ephemeris (original C library)',
                    'https://github.com/aloistr/swisseph',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── Library info card ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Swiss Ephemeris Library',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  _infoRow(theme, 'Swiss Ephemeris', swissEphemerisVersion),
                  const SizedBox(height: 4),
                  _infoRow(
                    theme,
                    'Engine (Rust)',
                    ref.watch(sweProvider).version(),
                  ),
                  const SizedBox(height: 4),
                  _infoRow(theme, 'Dart Package', swissephRsVersion),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── v3 release notes ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('New in v3', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _bullet(
                    theme,
                    'Swiss Ephemeris 3. The app now runs on Swiss Ephemeris 3 '
                    'and ships its new .se3 data files. Results shift '
                    'slightly for modern dates, and speeds a little more.',
                  ),
                  _bullet(
                    theme,
                    'Historical dates move. Swiss Ephemeris 3 has a newer '
                    'model of ΔT, so every position before 1962 changes for a '
                    'time given in UT, the Moon most: about 1″ at most '
                    'after 1700, up to about 2′ between 700 BCE and 1600, and '
                    'more before that, up to about 73′ near 5400 BCE. To get '
                    'close to the v2.2 values, open Advanced in the context '
                    'bar and choose Stephenson et al. 2016 for ΔT '
                    'and −25.8 for the tidal acceleration.',
                  ),
                  _bullet(
                    theme,
                    'No silent fallback. If the file for the ephemeris you '
                    'selected is missing or does not cover the date, you now '
                    'get an error, not a less precise Moshier result. Where a '
                    'file is missing, a button downloads it.',
                  ),
                  _bullet(
                    theme,
                    'Astronomical models. Advanced, in the context bar, lets '
                    'you choose the models for ΔT, precession, nutation, '
                    'frame bias and sidereal time, enter your own ΔT, or '
                    'approximate JPL Horizons.',
                  ),
                  _bullet(
                    theme,
                    'Asteroids by name. An optional download names some '
                    '26,000 asteroids. Search them by name, browse them by '
                    'theme, and read how each was discovered and named. Not '
                    'available on web.',
                  ),
                  _bullet(
                    theme,
                    'Star-based ayanamsas. Define an ayanamsa by holding a '
                    'star of your choice at a fixed sidereal longitude.',
                  ),
                  _bullet(
                    theme,
                    'Sidereal houses. With a sidereal zodiac, the Houses tab '
                    'now gives sidereal cusps and angles; they used to be '
                    'tropical. Whole Sign house positions now count sidereal '
                    'signs.',
                  ),
                  _bullet(
                    theme,
                    'Equal (MC) houses. Equal (MC) now counts from the MC; it '
                    'used to count from the Ascendant. If you had it '
                    'selected, the app switches to Equal (Asc) and your '
                    'results stay the same.',
                  ),
                  _bullet(
                    theme,
                    'Series on request. A series is calculated when you press '
                    'Calculate. Until then its first row is shown as a live '
                    'preview.',
                  ),
                  _bullet(
                    theme,
                    'Your settings stay. Body selections and tab options are '
                    'kept when you restart. A reset button returns a tab to '
                    'its defaults.',
                  ),
                  _bullet(
                    theme,
                    'Ephemeris Manager. The list of files updates without an '
                    'app update, installed files can be updated, and '
                    'downloads continue while you use other tabs.',
                  ),
                  _bullet(
                    theme,
                    'Nearest city. Type coordinates and the app names the '
                    'nearest city and offers its time zone.',
                  ),
                  _bullet(
                    theme,
                    'macOS 12 or later. Catalina (10.15) and Big Sur (11) are '
                    'no longer supported.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── v2.2 release notes ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('New in v2.2', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _bullet(
                    theme,
                    'City search. Type a place name in the context bar to set '
                    'the location — the app ships a GeoNames gazetteer of '
                    'cities (population ≥ 5000) and fills in the '
                    'coordinates and time zone for you.',
                  ),
                  _bullet(
                    theme,
                    'Larger city atlases. On desktop and mobile you can '
                    'optionally download higher-coverage tiers — cities down '
                    'to population 1000 (~171k places) or 500 (~236k places) — '
                    'for finer location coverage. The largest installed tier '
                    'replaces the bundled list; web stays on the bundle.',
                  ),
                  _bullet(
                    theme,
                    'Relocation mode. A "Keep instant" toggle by the location '
                    'fields holds the moment (JD) fixed when you change city, '
                    're-deriving the local clock for the new place — the '
                    'relocation chart, where cusps and angles move across '
                    'cities at one instant while body longitudes stay put. Off '
                    'by default, a city select keeps the entered wall-clock '
                    'time and recomputes the moment.',
                  ),
                  _bullet(
                    theme,
                    'Disc Top for Rise/Set. An explicit "Disc Top" option now '
                    'sits alongside Disc Center and Disc Bottom, so the default '
                    'upper-limb disc reference is visible and selectable rather '
                    'than implied.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── v2.1 release notes ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('New in v2.1', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _bullet(
                    theme,
                    'Sign names. Longitudes now name their zodiac sign, with '
                    'tropical and Aditya naming schemes.',
                  ),
                  _bullet(
                    theme,
                    'True sidereal ayanamsa. A 13-sign, constellation-based '
                    'sidereal zodiac, with its own constellational sign names.',
                  ),
                  _bullet(
                    theme,
                    'Stars in the ephemeris manager. Search SIMBAD by name and '
                    'add new stars to the fixed-star catalogue.',
                  ),
                  _bullet(
                    theme,
                    'JPL Horizons tab. Query NASA/JPL Horizons directly for '
                    'observer, vector, and orbital-element ephemerides and SPK '
                    'files, with a parsed table view and CSV export.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── v2 release notes ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('New in v2', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _bullet(
                    theme,
                    'No Calculate button. Results are now live: change the '
                    'moment, the place, or any flag and every figure on '
                    'screen recomputes immediately, across all sixteen '
                    'calculation tabs.',
                  ),
                  _bullet(
                    theme,
                    'Series. Repeat any of the sixteen calculations over a '
                    'stepped range of moments — seconds through years — and '
                    'read it as a grid or a table, or export it. Monthly and '
                    'yearly steps walk the civil calendar, so a series holds '
                    'its date instead of drifting off it.',
                  ),
                  _bullet(
                    theme,
                    'Ephemeris file manager. Browse, download, and manage '
                    'Swiss Ephemeris data files (.se3) for extended date '
                    'ranges and precision, and see which file a result '
                    'actually came from.',
                  ),
                  _bullet(
                    theme,
                    'A richer context. Sidereal and tropical zodiacs with '
                    'user-defined ayanamsas, geocentric, topocentric, '
                    'heliocentric, and barycentric origins, house systems, '
                    'calendars, time scales, and projections — with the '
                    'flags they imply locked and managed for you.',
                  ),
                  _bullet(
                    theme,
                    'Chart import. Open a chart from Kala, Jagannatha Hora, '
                    'Astrolog, Solar Fire, AAF, or a plain JSON, CSV, or '
                    'TOML file, and the date, time, and place load straight '
                    'into the context.',
                  ),
                  _bullet(theme, 'Export. Copy or save results from any tab.'),
                  _bullet(
                    theme,
                    'Display. Light and dark themes, per-body selection, '
                    'configurable coordinate formatting, and a layout that '
                    'stays usable at any zoom level.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A bullet for the release-notes list. The marker is a plain `Text` in a
  /// `Row` rather than an indented `SizedBox` so it reflows with the text at
  /// any zoom level.
  Widget _bullet(ThemeData theme, String text) {
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: style),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }

  Widget _repoLink(ThemeData theme, String label, String url) =>
      _launchRow(theme, Icons.open_in_new, label, url, url);

  Widget _launchRow(
    ThemeData theme,
    IconData icon,
    String label,
    String subtitle,
    String url,
  ) {
    return InkWell(
      onTap: () =>
          launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(ThemeData theme, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: SelectableText(value, style: theme.textTheme.bodyMedium),
        ),
      ],
    );
  }
}
