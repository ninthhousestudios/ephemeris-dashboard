# Changelog

## [Unreleased]

### Changed

- **Planets and Other Bodies:** Results update faster, because Dist (rel) is now calculated only when you export or show it. In a series it starts deselected; select it under Quantities to add the column. If you have changed a tab's series settings before, your selection there is kept

## [3.0.0] — 2026-12-30

Ephemeris Dashboard 3 runs Swiss Ephemeris 3.

**Results for historical dates change.** Swiss Ephemeris 3 uses a newer default model of ΔT (Stephenson et al. 2020) and a newer tidal acceleration (DE441). For a time given in UT, every position before 1962 moves, the Moon most: by about 1″ at most after 1700, about 10″ in the early 1600s, up to about 2′ between 700 BCE and 1600, up to about 26′ around 3000 BCE, and up to about 73′ near 5400 BCE, where the included files begin. To get close to the 2.2 values, open Advanced in the context bar's options and choose Stephenson et al. 2016 for ΔT and −25.8 ″/cy² for the tidal acceleration

### Added

- **Astronomical models:** An Advanced button in the context bar's options opens pickers for the ΔT, precession (long- and short-term), nutation, frame bias, sidereal time and JPL Horizons approximation models. Each starts at "Default", which follows Swiss Ephemeris; a choice you make is remembered. The panel names the model actually in effect at the current date and says when a setting does not apply, and the button counts the models that are not at their default
- **JPL Horizons approximation:** A checkbox in the same panel brings body positions close to those of the JPL Horizons system. It needs the JPL ephemeris source and a tropical zodiac, and is grayed out with the reason otherwise
- **ΔT override and tidal acceleration:** Two optional number fields in the same panel. A ΔT in seconds replaces the ΔT model; a tidal acceleration in ″/cy² adjusts the model's ΔT. Left empty, Swiss Ephemeris decides, as before
- **Asteroid names and themes:** An optional download (about 3.5 MB, not on web) names some 26,000 asteroids. On Other Bodies you can then find an asteroid by name or number, browse asteroids by theme, and read how one was discovered and named. Picking one downloads its ephemeris file if it is missing
- **Star-based ayanamsas:** A user-defined ayanamsa can hold a star of your choice at a fixed sidereal longitude, instead of a value at a reference date
- **Settings are remembered:** Body selections and each tab's options now survive a restart. A reset button in the app bar returns the current tab to its defaults, with an undo, and a closed section shows a dot when something inside is changed
- **Missing files offered where you need them:** An error caused by a missing ephemeris file now has a button that downloads the file
- **Ephemeris file updates:** The Ephemeris Manager marks installed files that have a newer published version and can replace them, one at a time or in bulk. Nothing is replaced unless you ask
- **Swiss Ephemeris 3 files (.se3):** The Ephemeris Manager lists and downloads them. Each holds the planets, the Moon and the main asteroids for 600 years; they cover years -12999 to 16997. The older .se1 files are in a collapsed section at the bottom of the page, which can also delete the ones no longer used
- More Swiss Ephemeris files to download, covering years -13000 to 17000 (main asteroids -7800 to 8400)
- **Nearest city:** When you type a latitude or longitude yourself, the context bar names the nearest city within 100 km and can link its time zone. It warns when the linked time zone looks wrong for the new place
- House Pos on the result cards has a tooltip saying what it measures

### Changed

- **Series:** A series is now calculated when you press Calculate, not on every change. Until then its first row is shown as a live preview, so you can set up bodies, options and quantities without waiting. Quantities have All and None buttons
- **Downloads in the background:** Downloads continue when you leave the Ephemeris Manager, and can be cancelled one by one or all at once
- **Star catalogue:** The catalogue is updated to the Swiss Ephemeris 3 names and merged into the installed copy at launch. Stars you added are kept
- **Add Stars:** Uses mirrors when SIMBAD itself is unavailable, and reads star names in full
- **System font size:** The app now follows the font size set in your system settings, and its own zoom applies on top of that. The two together stop at 200%
- **The app now ships .se3 files** instead of .se1, for the same years (-5400 to 5400). An update adds them next to the .se1 files the app installed before, which it then no longer reads. Years for which you have .se1 files of your own are left alone, and the manager recommends the .se3 there
- App updates no longer overwrite ephemeris files you downloaded or imported (Android, iOS, macOS)
- **Download list from the web:** The manager fetches its list of downloadable files when you open it, so files can be added or fixed without an app update. Offline it uses the last known list. Downloads are checked against a SHA-256, except numbered asteroids beyond the named ones, for which none is published
- Downloaded Swiss Ephemeris files are now the 2026 generation based on JPL DE441.
- **Swiss Ephemeris 3 engine:** swisseph_rs 0.3.2 → 0.7.0 (Swiss Ephemeris 3.02.01). Results shift slightly from SE2: positions by up to ~0.13″ (Moon), and speeds more noticeably — SE3 changed its speed computation (e.g. Pluto distance speed by ~6e-5 AU/day). Results before 1962 also move with the new ΔT model (see the top of this release), and Placidus cusp speeds, topocentric (WGS84), some ayanamsas, and eclipse / rise-set / node / heliacal details follow SE3 (the optimum time of a heliacal event by up to ~90 s, some events by a day)
- **No silent Moshier fallback:** A Swiss Ephemeris or JPL calculation whose file is missing or does not cover the date now shows an error instead of quietly answering from Moshier, so the selected ephemeris source is always the one that produced the result. With no Swiss Ephemeris files installed at all, the source is still pinned to Moshier, as before
- **File-in-use badge warns:** The context-bar badge turns to a warning when no installed Swiss file covers the current date, or no JPL file is installed, and its tooltip says results will be errors
- Heliacal events at high latitude (|lat| ≳ 66°) are reported as an error row by the SE3 engine
- Android build toolchain: Gradle 9.5, AGP 9.3.1 with built-in Kotlin, Kotlin 2.4.20; file_picker 13, file_saver 0.7

### Removed

- **macOS 10.15 (Catalina) and 11 (Big Sur)** are no longer supported. The app now needs macOS 12 or later

### Fixed

- **Web:** Swiss Ephemeris is now the default, as on the other platforms. The app switched itself to Moshier while its files were loading, and remembered that. If you want Moshier on web, choose it once more
- **Ephemeris files that fail to load:** The badge showing the file in use now says so, with the reason, when that is why the current date has no file or the app is on Moshier. On web it no longer suggests installing a file, which is not possible there
- **Ephemeris source kept:** An empty or unreadable ephemeris directory, such as one on a drive that is not mounted, no longer switches the app to Moshier for good. The chosen source stays selected, is marked unavailable, and works again once the files are back
- **JPL file kept:** If the chosen JPL file is missing while another one is installed, the app no longer switches to the other one for good. The chosen file stays selected, is marked unavailable, and is used again once it is back
- **Damaged ephemeris files:** One damaged file no longer makes every calculation fail. Only the dates or bodies that need it do, and where the error shows it names the file and offers it again if it can be downloaded. The Ephemeris Manager marks such files as corrupt
- **Damaged JPL files:** With a damaged JPL file selected, the context bar and the error now name the file and say it is damaged. If no JPL file has been chosen, a sound one is used before a damaged one
- **Interrupted downloads:** When a server cannot continue a partial download, or the file has been updated since, the app starts the file again. It could end up with a damaged file, or report a SHA-256 mismatch. Files without a published SHA-256 always start again
- **Cancelled downloads:** A file asked for again right after its download was cancelled is now downloaded. The request could be ignored without a message
- **Interrupted drop-ins:** When copying a file you dropped in is cut short, for example by a full disk, the incomplete file is no longer left in the ephemeris directory as if it were installed
- **Star search:** Suggestions now appear as soon as `sefstars.txt` is downloaded, added or found by Rescan. They stayed empty until a restart
- **Sidereal house cusps:** With a sidereal zodiac, the Houses tab, its series and its export now give sidereal cusps and angles. They were tropical whatever the zodiac. The tab also follows the equinox setting: Mean Equinox of Date now applies to the cusps
- **Sidereal house positions:** With a sidereal zodiac, House and House Position on Planets, Other Bodies and Stars now count sidereal signs in the Whole Sign and Equal/1=Aries systems. They counted tropical signs, which could give the wrong house. Other house systems were not affected
- **Sunshine house positions:** House and House Position on Planets, Other Bodies and Stars now work in both Sunshine house systems. They always showed "—"
- **Equal (MC) houses:** Choosing Equal (MC) gave equal houses from the Ascendant. It now gives equal houses from the MC, previously listed as "Equal (MC, desc)". If you had the old Equal (MC) selected, the app now shows Equal (Asc), and your results do not change
- When a house position cannot be calculated, House on Planets, Other Bodies and Stars now shows the error. "—" now only means that the house system has no place for the body, as Koch does for circumpolar bodies
- **Whole Sign cusps in the sidereal projections:** Under Ecliptic of t0 and Solar System Plane, Whole Sign cusps now start at sidereal sign boundaries. They were several degrees off
- **Differential and Dates:** A custom date stays in the date fields after you switch tabs. Typing a JD updates the date and time, and changing the calendar updates a custom date. Differential also reads and shows its date on the context's calendar; it always used Gregorian
- **Differential:** With Equatorial or XYZ selected, it showed right ascensions or X coordinates as longitudes. It now always compares ecliptic longitudes
- **Settings from 1.0:** A Radians, J2000 or No Nut flag switched on in 1.0 is no longer restored. The app has no control for them anymore, so they stayed on, and Radians made positions wrong
- **Stars:** House position is no longer shown for the heliocentric and barycentric origins, where it has no meaning. Planets and Other Bodies already left it out
- **Windows:** Upgrading removes the ephemeris files that came with the old version from the program folder, so files you delete in the Ephemeris Manager stay deleted
- **Planetocentric:** A body that cannot be calculated shows its error instead of NaN, and no longer makes the whole tab fail
- On a phone at high zoom, the context bar's dropdowns are no longer squeezed by their labels
- Changing the latitude or longitude by hand now clears the city name. Moving through those fields without editing no longer rounds the coordinates, and an invalid or out-of-range entry is rejected instead of becoming 0
- Android: the Ephemeris Manager no longer offers a custom directory. Android does not let the app read ephemeris files from other folders, so choosing one never worked properly; a previously chosen one is ignored and the app's own directory is used
- iOS: the Ephemeris Manager no longer offers a custom directory either, because the app cannot keep its access to a folder outside its own. A previously chosen one is ignored and the app's own directory is used
- The Ephemeris Manager no longer goes blank when the ephemeris directory cannot be read; it shows the error and lets you choose another directory
- macOS: a custom ephemeris directory keeps working after the app is restarted. One chosen in an earlier version has to be chosen once more
- A file export that cannot be written now reports the failure, instead of saving to a folder you did not choose
- DE440 downloads again; its old address was gone
- Downloaded ephemeris files can be deleted again on Android, iOS and macOS
- **Windows:** Ephemeris files in use can be deleted. Deleting a selected asteroid's file or any .se3 file failed with "Access is denied"
- In a custom ephemeris directory, the files that also ship with the app can now be deleted. They are protected only in the app's own directory, where the next launch would put them back
- A long asteroid file (such as `se00433.se1`) is no longer marked "Update available" because it differs from the short one
- A partial download that is no longer in the download list says so, instead of offering a Resume that did nothing
- Downloaded or deleted ephemeris files take effect at once, instead of after the next settings change or restart
- JPL files show the date range the file really covers (DE406e: -5410 to 5409)
- Swiss Ephemeris files before year 0 were listed as starting a year late, so year -600 and similar dates wrongly showed "No Swiss file"
- The six comet files (67P, NEOWISE, Halley, ʻOumuamua, Hale-Bopp, West) download again; their old host had removed them
- **Stars whose name starts with a number:** Swiss Ephemeris reads a star name beginning with a digit (e.g. "62 Sgr") as a line number in the star catalogue, and silently returned a different star ("62 Sgr" gave 80 UMa). Picking such a star from star search now looks it up by its catalogue designation. Add Star no longer creates digit-led search names and declines such custom names with an explanation; the star stays searchable by its long form ("Sagittarii62") or HIP number
- **True Sidereal:** 62 Sagittarii, the edge star closing Sagittarius, uses the same catalogue entry (`,cSgr`) as the rest of the Ephemeris Dashboard family. Positions are unchanged; sets saved earlier keep working

### Internal

- Exact parity test against stock SE3 `swetest` on the shipped `sepl_18.se3`

## [2.2.0] — 2026-09-13

### Added

- **City search:** Type a place name in the context bar to set the location, from a bundled GeoNames gazetteer (cities with population ≥ 5000); fills in coordinates and time zone
- **UTC offset from the city's time zone:** Selecting a city links its IANA zone; the offset re-derives as the date changes, with a verify-this warning for dates where it may be wrong (pre-1970, LMT, DST gaps)
- **Larger city atlases:** Optional downloadable tiers on desktop and mobile — population ≥ 1000 (~171k places) or ≥ 500 (~236k places). The largest installed tier replaces the bundled list; web stays on the bundle
- **Relocation mode:** A "Keep instant" toggle holds the moment (JD) fixed when the city changes and re-derives the local clock — the relocation chart. Off by default: a city change keeps the wall-clock time and recomputes the moment
- **Disc Top for Rise/Set:** An explicit option alongside Disc Center and Disc Bottom

### Fixed

- Crash when toggling relocation mode
- Arrow-key navigation in the city search dropdown
- Windows: "not in database" time zones on the bundled atlas (CRLF parsing)
- Build 2.2.0+7 (2026-10-24): context bar picks its layout by measured fit rather than device width, fixing overflow on tablets; iOS deployment target raised to 15.0

## [2.1.1] — 2026-08-23

### Fixed

- **Android connectivity:** Ephemeris file downloads, the JPL Horizons tab, and SIMBAD star search all failed to connect in release builds (missing INTERNET permission)

## [2.1.0] — 2026-08-22

### Added

- **Sign names:** Longitudes name their zodiac sign, with tropical, Aditya, and Human Design (gate/line/color/tone/base) schemes
- **True sidereal ayanamsa:** A 13-sign, constellation-based sidereal zodiac (Vondrák 2011 precession) with its own sign names and editable boundary-star sets
- **Stars in the ephemeris manager:** Search SIMBAD by name and add stars to the fixed-star catalogue, with "did you mean?" suggestions
- **JPL Horizons tab:** Query NASA/JPL Horizons for observer, vector, and orbital-element ephemerides and SPK files, with a parsed table view and CSV export
- Planets: geocentric Earth shown as the anti-Sun point under the Human Design scheme
- Dates: LMT/LAT wall-clock readings in the Local Time card
- Crossings: backward search for Sun, Moon, and nodes
- Windows installer (Inno Setup)

### Fixed

- Export: real save dialog on Linux; macOS saves no longer fail silently
- Ephemeris manager scans on a background isolate, so the tab paints instantly
- Desktop tab switches no longer wait 300 ms
- Context time field resyncs after the time picker
- New stars resolve immediately after being added

## [2.0.0] — 2026-07-28

### Changed

- **Engine:** Rust-based swisseph_rs (engine 0.1.8, Dart package 0.2.9) replaces the C FFI swisseph package; engine configuration is per instance, not process-wide
- **No Calculate button:** Results are live — changing the moment, the place, or any flag recomputes every figure on screen, across all sixteen calculation tabs

### Added

- **Series:** Repeat any calculation over a stepped range of moments (seconds through years), shown as a grid or table and exportable. Monthly and yearly steps walk the civil calendar instead of drifting
- **Ephemeris file manager:** Browse, download, and manage Swiss Ephemeris `.se1` files for extended date ranges, and see which file a result came from
- **Richer context:** Sidereal and tropical zodiacs with user-defined ayanamsas; geocentric, topocentric, heliocentric, and barycentric origins; house systems, calendars, time scales, and projections — with the flags they imply locked and managed for you
- **Chart import:** Kala, Jagannatha Hora, Astrolog, Solar Fire, AAF, or plain JSON, CSV, or TOML — date, time, and place load straight into the context
- **Export:** Copy or save results from any tab
- **Display:** Light and dark themes, per-body selection, configurable coordinate formatting, and a layout that stays usable at any zoom level
- Web: ephemeris files load progressively instead of blocking the first frame

## [1.0.0] — 2026-03-30

Initial release. Cross-platform Swiss Ephemeris GUI via swisseph.dart.

### Features

- **18 calculation tabs:** Planets, Houses, Ayanamsa, Rise/Set, Eclipses, Stars, Crossings, Table, Dates, Coordinates, Nodes/Apsides, Heliacal, Phenomena, Differential, Planetocentric, Math, Config
- **Context bar:** Date/time input (with Julian Day display), geographic location, calendar system (Julian/Gregorian), ayanamsa selection, ephemeris source, house system
- **Flag bar:** Full Swiss Ephemeris calculation flags with auto-managed flags (sidereal, topocentric, heliocentric, barycentric, ephemeris source locked by context bar)
- **Explicit Calculate button:** Calculations run on demand, not on every state change
- **Chart file import/export:** 8 formats — AAF (AstroDienst), CHTK (Kala), JHD (Jagannatha Hora), QCK (Quick\*Chart), Astrolog, CSV, JSON, TOML
- **Export:** Per-card clipboard copy, per-tab CSV/JSON export
- **4 themes:** Dark, Light, Cosmic, Forest with persistent preference
- **Browser-style zoom:** Ctrl+=/- with responsive scaling across all UI elements
- **Responsive layout:** Desktop, tablet, and mobile breakpoints
- **Moshier fallback:** App works without .se1 ephemeris files using the built-in Moshier analytical ephemeris, with a warning label on the ephemeris selector

### Platforms

- Linux, macOS, Windows (desktop)
- Android, iOS (mobile)
- Web (WASM + Moshier mode)

### Dependencies

- Flutter 3.x (SDK ^3.11.1)
- swisseph ^0.4.3 (Swiss Ephemeris Dart FFI bindings)
- flutter_riverpod ^2.6.1 (state management)
