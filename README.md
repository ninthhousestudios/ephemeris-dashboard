# Ephemeris Dashboard

A cross-platform GUI for the [Swiss Ephemeris](https://www.astro.com/swisseph/swephinfo_e.htm), built with Flutter and [swisseph_rs.dart](https://pub.dev/packages/swisseph_rs).

Every calculation the Swiss Ephemeris library can do, exposed through a tabbed interface with full control over input parameters and output formats. Pure astronomical values — no astrological interpretation.

## Features

- **18 calculation tabs** — Planets, Houses, Ayanamsa, Rise/Set, Eclipses, Stars, Crossings, Table, Dates, Coordinates, Nodes/Apsides, Heliacal, Phenomena, Differential, Planetocentric, Math, About
- **Planet positions** — Sun through Pluto, nodes, Lilith, Chiron, Pholus, Uranian bodies, and any asteroid by MPC number. Ecliptic, equatorial, or Cartesian coordinates with speed values.
- **Planetocentric** — View any body from any other body (e.g. Mars as seen from Jupiter) via `calcPctr`.
- **House cusps** — 24 house systems including Placidus, Koch, Equal, Whole Sign, Campanus, Regiomontanus, Gauquelin (36 sectors), and more.
- **Fixed stars** — 136-star catalog with common name and Bayer designation search. Magnitude, longitude, latitude, distance, and speeds.
- **Ayanamsa values** — 44 sidereal modes. Compare all in a sortable table.
- **Rise/Set times** — Rising, setting, upper/lower transit for any body.
- **Eclipses** — Solar and lunar eclipse search with circumstances.
- **Heliacal events** — First/last visibility of planets and stars.
- **Chart file import/export** — Reads and writes AAF, CHTK (Kala), JHD (Jagannatha Hora), QCK (Quick\*Chart), Astrolog, CSV, JSON, TOML formats.
- **Export** — Per-card clipboard copy, per-tab CSV/JSON export.
- **Context bar** — Date/time (with Julian Day), geographic coordinates, UTC offset, calendar system, ayanamsa, ephemeris source, house system.
- **Flag bar** — Composable Swiss Ephemeris calculation flags with auto-linking to context bar settings. Shows the computed `iflag` hex value.
- **4 themes** — Light, Dark, Cosmic, Forest with persistent preference.
- **Browser-style zoom** — Ctrl+=/- with responsive scaling, on top of the system font size.
- **Responsive layout** — Desktop, tablet, and mobile breakpoints.
- **Moshier fallback** — Works without ephemeris files using the built-in analytical ephemeris.

## Installation

### Linux

Download the Linux zip from [GitHub Releases](https://github.com/ninthhousestudios/ephemeris-dashboard/releases/latest), then:

```bash
unzip ephemeris-dashboard-linux-*.zip
cd ephemeris-dashboard-linux-*/
./ephemeris_dashboard
```

### macOS

Download from the [Mac App Store](https://apps.apple.com/us/app/ephemeris-dashboard/id6761415123?platform=mac), or get the `.dmg` from [GitHub Releases](https://github.com/ninthhousestudios/ephemeris-dashboard/releases/latest), open it, and drag **Ephemeris Dashboard** to your Applications folder. The DMG app is signed and notarized — no Gatekeeper warnings.

### Windows

Download the `Setup.exe` installer from [GitHub Releases](https://github.com/ninthhousestudios/ephemeris-dashboard/releases/latest) and run it.

### Android

Download from [Google Play](https://play.google.com/store/apps/details?id=studio.ninthhouse.ephemeris_dashboard) or grab the APK from [GitHub Releases](https://github.com/ninthhousestudios/ephemeris-dashboard/releases/latest) and sideload it.

### iOS

Download from the [App Store](https://apps.apple.com/us/app/ephemeris-dashboard/id6761415123). You can also build from source with Xcode.

### Web

Try it at [ninthhouse.studio/ephemeris-dashboard](https://ninthhouse.studio/ephemeris-dashboard/) or download the static files (the `web` zip) from [GitHub Releases](https://github.com/ninthhousestudios/ephemeris-dashboard/releases) and host on any web server. Edit `<base href="/">` in `index.html` if hosting at a subpath.


## Usage

1. Set your date, time, location, and options in the **context bar** at the top.
2. Configure calculation flags in the **flag bar** (coordinate system, speed, aberration, etc.).
4. Results appear as cards. Toggle between DMS, decimal, or raw format.
5. Copy individual cards or export the full tab as CSV/JSON.

## Ephemeris Sources

The Swiss Ephemeris supports three ephemeris modes:

| Mode | Accuracy | Files needed |
|------|----------|-------------|
| **Swiss Ephemeris** | Highest (sub-arcsecond) | `.se3` (or older `.se1`) data files |
| **JPL DE431** | Highest | JPL ephemeris file |
| **Moshier** | Good (0.1 arcsecond for modern dates) | None (built-in) |

The app ships with Swiss Ephemeris data files and uses them by default. On web they load in the background, so for the first moments the app uses Moshier and then switches. If no data files are found, the ephemeris selector shows a warning and the source is pinned to Moshier. Otherwise there is no silent fallback: a Swiss Ephemeris or JPL calculation whose file is missing or does not cover the date shows an error, and the file-in-use badge in the context bar turns to a warning.

## Running the tests

```bash
flutter test
```

`test/planets_series_parity_test.dart` checks the engine against stock Swiss Ephemeris 3 `swetest` on the `sepl_18.se3` the app ships.

## License

[AGPL-3.0](LICENSE) — required by the Swiss Ephemeris license terms.
