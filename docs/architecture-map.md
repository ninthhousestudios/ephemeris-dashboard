# Architecture Map

Living reference for agents planning tasks. Read this first; do targeted
`sutra_read` on specific symbols, not broad exploration sweeps.

Last updated: 2027-01-02 (swe-dashboard/200: Planets, Other Bodies and Stars
calculate through one module, `core/calculation/body_position.dart`. Cards and
exports are still written per tab).

Earlier (swe-dashboard/197: Planets and Other Bodies calculate
`Dist (rel)` only for a card export, through `*ExportResultsProvider`, or for a
series that shows it; series mode hides it by default. Hidden, its export field
is present but empty, because the picker takes its chips from the rows).

Earlier (swe-dashboard/170: a star that cannot be found fails
only the tabs that read a sidereal position; see "Star-anchored ayanamshas").

Earlier (swe-dashboard/167: series computes watch only the
Context fields they use).

Earlier (swe-dashboard/166: a full series is computed on
request, with a live one-row preview until then; see ADR-0004).

Earlier (swe-dashboard/144: user-defined ayanamshas can be
anchored to a star; see "Star-anchored ayanamshas" below).

Earlier (swe-dashboard/157: a hand-edited Lat/Lon clears the
city, and the nearest city is shown with an offer to link its zone; see "City
atlas" below).

Earlier (swe-dashboard/158: a tab can be reset to its
defaults, and a closed section is marked when it holds a changed setting; see
"Persisted tab state" below).

Earlier (swe-dashboard/128: body selections and tab options
survive a restart; see "Persisted tab state" below).

Earlier (swe-dashboard/152: a failed Calculation offers the
missing ephemeris file where the error shows; see "Missing-file downloads"
below).

Earlier (swe-dashboard/149: discovery and naming notes on
Other Bodies asteroid cards, with source and licence; see "Asteroid data pack"
below).

Earlier (swe-dashboard/148: the Other Bodies tab offers the
pack, searches and browses it, and fetches a picked asteroid's file).

Earlier (swe-dashboard/147: the optional asteroid data pack
— names, themes, notes — loaded in core; asteroid names in cards, chips and
exports come from it).

Earlier (swe-dashboard/146: downloads are app-wide state in
core, not the manager screen's. See "Downloads" below).

Earlier (swe-dashboard/141: the download list is a published manifest, not
code. See "Download manifest" below).

Earlier (swe-dashboard/112: the Context UTC offset is now a
*derived* projection of a linked IANA time zone — `ContextBarState.timeZoneId`
+ `lib/core/timezone_offset.dart` resolver + `contextTzStatusProvider`. See
"Context subsystem" and "Derived UTC offset" below).

Earlier (swe-dashboard/85: Body Selection module in core —
`BodySelection` registry + `BodyCatalog` replace the tab-provider imports that
made core downstream of `lib/tabs/`. See "Body Selection" below).

Earlier (swe-dashboard/75: time-scale entry {UT1, TT, UTC} on
the civil time input. `TimeScale` enum on `ContextBarState` (persisted,
advisory — never in a compute); `JdUtils.civilToJdUt`/`jdUtToCivil` own the
scale-aware civil↔JD mapping, `SweUtils.utcToJd`/`jdUt1ToUtc` expose the
engine's date surface, `TimeScaleSelector` in the OPTIONS grid).

Earlier (swe-dashboard/69: horizontal coordinates (azimuth,
altitude, zenith, meridian distance) added to all three body tabs — card toggle
+ series quantity. Shared `horizontalCoordsOf` kernel helper + `horizontal_fields`
widget; `HousePosControls` renamed to `BodyDisplayControls` and now hosts both
the house-position and horizontal toggles).

## Provider graph (data flow)

```
ephemerisRunnerProvider (EphemerisRunner)
     │  owns RustEph (stateless rs.Ephemeris, per-instance config)
     │  apply(globals) diffs and calls reconfigure(config) if changed
     │  tabs receive the adapter as eph param (typed Ephemeris)
     │
effectiveContextProvider (EffectiveContext)
     │  merges contextBarState + flagBarState
     │  ← contextBarProvider + flagBarProvider
     │
appliedGlobalsProvider (AppliedGlobals)
     │  from effectiveContext + resolvedEphePath
     │  equatable cache key; toEphemerisConfig() builds rs.EphemerisConfig
```

## Calculation kernel (lib/core/calculation/)

| File | Key types | Role |
|------|-----------|------|
| `calc_outcome.dart` | `CalcOutcome<T>`, `CalcOk<T>`, `CalcError<T>` | Sealed result type. No "not run" variant — per ADR-0001, a tab's result provider is always a projection of the current Context. |
| `moment.dart` | `Moment` | An instant in both time scales: `ut` (canonical) and `et` (via engine ΔT, derived on first access so UT-only calculations pay nothing). `deltaT` is stored, not computed as `et - ut`, which loses precision at JD magnitudes. |
| `series_spec.dart` | `StepUnit`, `SeriesSpec`, `seriesSoftRowCap` (500), `seriesHardRowCap` (2000) | Start Moment + step value/unit + row count → `utAt(index)`. `effectiveRowCount` clamps to the hard cap; `warning` is the user-visible soft/hard-cap message. `StepUnit.advanceFrom` owns the step arithmetic: seconds–weeks are a fixed span of days, months/years step the civil calendar. `StepUnit.acceptsStepValue` is the single gate on step-value input (rejects zero, non-finite, and fractional values on calendar units) — `advanceFrom` must stay total and cannot refuse, so every input path has to ask. |
| `calendar_step.dart` | `addCalendarMonths`, `daysInMonth` | Calendar arithmetic on a Julian Day, in pure Dart integer JDN math (no engine, so series unit tests need no native library). Preserves the time of day and clamps the day of month (31 Jan + 1 month = 28/29 Feb). Clamping is deliberate and is *not* swetest's rule — swetest rolls "31 February" over to 2 March. The goal is the capability, not swetest's exact output. Honours a `Calendar` (Julian/Gregorian variants of the JDN math); under `Calendar.auto` a step re-derives the calendar per resulting date, so a monthly series crosses the Oct 1582 reform gap the way swetest does. |
| `calendar.dart` | `Calendar` (auto/gregorian/julian) | Pure enum: which calendar civil dates read/render on. View-layer only — the Moment (JD) stays canonical. `isGregorianForCivil`/`isGregorianForJd` drive the two conversion directions; `auto` matches swetest (Julian before 15 Oct 1582, gap dates read Julian). Threaded into `JdUtils` (civil entry/display) and `calendar_step` (series stepping); Context-owned via `ContextBarState.calendar`. |
| `flag_masks.dart` | `epheMask`, `epheSourceFlag`, `eclipticFlag`, `tropicalEclipticFlag`, `frameOfDateFlag`, `isFrameOfDate`, `equinoxShiftMask`, `isEquinoxOfDate` | The iflag vocabulary, in one place (swe-dashboard/80). `epheSourceFlag` is the argument the engine's bare-ephemeris-flag functions want (riseTrans, the eclipse searches, `heliacalUt`) — `iflag & 0xF` was the wrong spelling, since 8 is `SEFLG_HELCTR`. `eclipticFlag` strips XYZ/equatorial and keeps sidereal, for longitude-only quantities (Differential, true-sidereal edge stars); `tropicalEclipticFlag` strips sidereal/XYZ/**equatorial** (the last is essential: without it, Equatorial-mode RA/Dec reaches `SE_ECL2HOR`); `frameOfDateFlag` also strips J2000/no-nut, and is the contract of everything that combines a body position with an Earth-orientation quantity of the Moment. |
| `body_position.dart` | `BodyPositions` (`body`, `at`), `BodyPosition`, `BodyResult`, `PositionLookup` | Everything Planets, Other Bodies and Stars calculate for a body at one Moment (swe-dashboard/200). Construct one `BodyPositions` per Moment: it applies the origin rule and computes the shared inputs (GMST, `HousePlacer`) once. `body(number, name)` looks up with `calcUt` and turns an engine failure into an error row; `at(lookup)` takes any `(flag) → CalcResult`, which is how Stars plugs in `fixstar2Ut` by resolved name. The result is a `BodyPosition` that does not know which body it is: `BodyResult` (Planets, Other Bodies) adds number and name, `StarResult` adds search term, resolved name and magnitude. The Human Design Earth stays in Planets, name resolution in Stars. Tests: `test/body_position_test.dart`. |
| `horizontal_coords.dart` | `HorizontalCoords`, `horizontalCoordsOf`, `meridianRaOf`, `horizontalExportRows` | The `swe_azalt` (ecl→hor) recipe behind the Ephemeris seam (swe-dashboard/69), used by `BodyPositions`. Az/true+apparent altitude/zenith distance from `azAlt`, meridian distance from GMST + RA. Fed a tropical ecliptic-of-date position via `frameOfDateFlag`; `meridianRaOf` re-reads the RA of date when the Context frame is not (the *displayed* RA/Dec deliberately stays in the Context frame). Returns `HorizontalCoords.nan` on any engine error. `hasValue` (azimuth non-NaN) is the single gate every consumer uses. Card fields via `lib/widgets/horizontal_fields.dart`. |
| `house_pos.dart` | `HousePosInputs`, `housePosInputs`, `housePosOf`, `houseNumberOf`, `housePositionDegrees` | The `swe_house_pos` recipe (swetest `-fGgj`, swe-dashboard/58) behind the Ephemeris seam, used by `BodyPositions`. ARMC from a `houses` call, obliquity from `SE_ECL_NUT`, body position via `frameOfDateFlag` (`swe_house_pos` is handle-free and tropical, and its ARMC is of date). Exception (swe-dashboard/172): in a sidereal Context, Whole Sign and Equal/1=Aries houses are the sidereal signs, so they are counted from the sidereal Ascendant's sign (or 0° Aries) with a sidereal body position, without `swe_house_pos`. Callers take the body position with `HousePosInputs.bodyFlag`. `houseNumberOf` = `j.floor()`, `housePositionDegrees` = `(j-1)*30`. |
| `series_table.dart` | `SeriesStep`, `SeriesColumn`, `SeriesTableRow`, `SeriesTable`, `buildSeriesTable`, `seriesFieldLabels` | Folds `List<(Moment, CalcOutcome<List<ExportRow>>)>` into a grid. Column identity is the pair `(ExportRow.header, field label)`; the column set is the union across steps in first-appearance order, so an errored step or a body that drops out leaves a hole in its row instead of shifting columns. `hiddenLabels` filters by field label (the quantity picker is per-quantity, not per-body). Pure — no widgets, no engine. |
| `series_settings.dart` | `SeriesSettings` | Per-tab series-mode state: `enabled`, step value/unit, row count, and the *hidden* label set (stored as hidden so a quantity added later appears switched on; only `Dist (rel)` starts hidden). No start Moment — the Context owns it. |
| `series_settings_provider.dart` | `SeriesSettingsNotifier`, `seriesSettingsProvider` (family, keyed by `TabDescriptor.id`) | Owns and persists one tab's settings. The step-value rules live here, not in the widget: `setStepValue` refuses a value the unit rejects, `setStepUnit` snaps via `StepUnit.snapStepValue` and returns what it took. Keyed by a plain String so `lib/core` stays free of `lib/layout`. Also holds the per-tab run request (`requestSeriesRun`, `seriesRunRequestProvider`) and the one-frame "Calculating…" flag (`seriesCalculatingProvider`). |
| `run_tab_calc.dart` | `runTabCalc<T>`, `runTabCalcWithOverrides<T>`, `runTabCalcSeries<T>`, `seriesSteps<T>`, `seriesStepsWithOverrides<T>`, `computeSeries<T>` | Free function (not a provider factory): apply globals → execute compute lambda → envelope in `CalcOutcome`. Synchronous. The compute lambda takes `(Ephemeris, Moment)`; the pointwise Moment is built from `effectiveContextProvider.jdUt`, so tabs no longer read the Context JD themselves. Per-item errors (e.g. one bad body in a list) are caught inside the lambda, `runTabCalc` only catches catastrophic `SweException`. `runTabCalcSeries` takes `SeriesSettings` (the shape) and builds the start Moment from the Context itself, so a tab cannot supply a start; it applies `AppliedGlobals` **once, outside the step loop** (they are Context-derived, not Moment-derived) and returns `List<(Moment, CalcOutcome<T>)>` — one outcome per step, so a failing step does not kill the series. `computeSeries` is the Riverpod-free loop, for tests. `seriesSteps` is the whole of a tab's series provider: it gates on the tab's `enabled` setting and delegates to `runTabCalcSeries`: every row on the evaluation that follows a run request, the first row alone on any other (ADR-0004). It watches every setting except the layout, which must not discard a computed series. Its `compute` is a *factory* (`() => _xCompute(ref)`), so a disabled series subscribes to nothing but its settings. |

**Migrated to the kernel:** `planets`, `differential`, `phenomena`,
`planetocentric`, `nodes_apsides`, `stars`, `crossings`, `coordinates`,
`houses`, `rise_set`, `eclipses`, `dates`, `ayanamsa`,
`heliacal`.
Each has a pure `compute*` function + `_*CalcProvider` (via `runTabCalc`) →
`*ResultsProvider` (`CalcOutcome<T>`).
Watches `contextBarProvider` + `flagBarProvider` directly; no
`effectiveContextProvider` gate. Shared
`safeGetName` helper in `lib/core/body_utils.dart` (was duplicated in 4
provider files).

**Per-mode overrides (`runTabCalcWithOverrides` / `runTabCalcSeriesWithOverrides`):**
`ayanamsa` needs a per-mode sidereal config override around each
`getAyanamsaUt`. Uses `AppliedGlobals.withSidMode()` to build per-mode config,
then the `reconfigure` callback to swap the engine config per iteration. No
save/restore — each reconfigure is independent. This is the sanctioned seam
that keeps `lib/tabs/` off `runner.dart` (rule `tabs-use-kernel-not-runner`);
the series variant added for the multi-user-defined feature carries the same
hook through the step loop.

User-defined ayanamshas live in **core**, not in the tab
(`lib/core/user_ayanamsa.dart`: `userAyanamsasProvider` → `UserAyanamsaNotifier`,
entries keyed by a stable int id, each with an optional name). One list serves
both surfaces (swe-dashboard/96): the Ayanamsa tab adds/edits/removes entries
inline and compares them all, while the context bar's Ayanamsa dropdown lists
them as selectable modes and its "Add user-defined…" dialog appends to the same
list. The Context stores only the *choice* (`ContextBarState.userAyanId`);
`effectiveContextProvider` resolves it against the list into the t0 / value /
`jdisut` an `AppliedGlobals` needs, so editing an entry moves every chart using
it. Removing the selected entry goes back through
`ContextBarNotifier.reconcileUserAyanamsa`, which re-points or clears the
selection so it can never dangle. The list persists under its own key
(`userAyanamsasPrefKey`, JSON) via `PersistenceService.saveValue/loadValue`.

**Star-anchored ayanamshas (swe-dashboard/144).** A `UserAyanamsa` with a `star`
(`StarAnchor`: star + sidereal longitude, `lib/core/ephemeris/star_anchor.dart`)
has no value until a Moment is given. `AppliedGlobals.starAnchor` carries it
unresolved; `EphemerisRunner.applyAt(globals, jdUt)` looks the star up and
configures SE_SIDM_USER at that instant. `toEphemerisConfig` throws on an
unresolved anchor, so forgetting `applyAt` cannot compute in another zodiac.
Consequences:

- `runTabCalc` anchors at its Moment, and `runTabCalcSeries` again at every step.
  A tab computing at a date of its own passes `overrideJdUt` (Differential,
  Dates).
- A tab whose results do not depend on the ayanamsha passes
  `readsSidereal: false` to `runTabCalc`/`seriesSteps` and is then never
  anchored, so an unresolvable star does not break it: Dates, Rise/Set,
  Eclipses, Heliacal, Phenomena, Coordinates.
- `starNameErrorProvider` refuses a star the catalogue does not have before the
  dialog or the tab editor saves it.
- The `WithOverrides` variants do not anchor the base globals; `reconfigure`
  takes the instant. The Ayanamsa tab therefore survives a bad star in the
  Context and reports a bad entry as an error row.
- Crossings re-anchor at the time found and search again until it settles
  (`_settleCrossing`), so an event has one time whatever the starting Moment.
- Code that only reads ΔT calls `EphemerisRunner.applyForDeltaT(globals)`, which
  leaves the anchor out. `apply` is for the runner and its tests
  (`@visibleForTesting`).

The value matches the engine's own star modes, but the *speeds* do not quite:
SE_SIDM_USER does not know the star moves, a difference below 0.4"/day.

**Deliberate non-kernel tabs:** `math` is a JUSTIFIED EXCEPTION — a stateless
calculator over user-typed inputs; pure math (`degnorm`/`splitDeg`/…)
touching no Applied Globals, so no kernel/`CalcOutcome` (swe-dashboard/14).
`config` calculates nothing and has no provider of its own.

Richer result shapes among the search / multi-call tabs:
- `dates` and `rise_set` embed **per-field** error strings in their result
  type (all sub-calls run inside one compute lambda; a per-field `SweException`
  becomes an error string, never aborts the batch). `dates` also watches a
  per-tab `datesOverrideJdProvider` and captures `swe` for the
  `revjul`/`dayOfWeek` calendar utilities.
- `eclipses` (count-loop) keeps its loop inside the compute lambda.
- `formatJdDateTime` in `lib/core/jd_utils.dart` is the single JD→date-string
  formatter (parameterized: `view` (ClockView) / seconds / showLabel /
  emptyPlaceholder / fallbackDigits); it replaced 6 near-duplicate copies across
  eclipses, heliacal, and crossings, plus rise_set's `formattedWithLocal`. UT is
  always the base render; the companion clock is shown in parentheses when it
  differs (with its own date only when it crosses midnight vs UT).
- `output_clock.dart` | `OutputClock` (standard/lmt/lat), `ClockView`.
  Pure leaf: which companion clock is shown alongside UT. UT is canonical;
  the clock only shifts the *displayed* instant (LMT = ut + longitude/15h,
  LAT = LMT + equationOfTime via `SweUtils.timeEqu`, matching swetest -lmt/-lat).
  Global `outputClockProvider` + derived `clockViewProvider` (bundles clock +
  Context longitude + utcOffset) live in `display_format.dart`; the `ClockSelector`
  dropdown sits in the context-bar OPTIONS grid. View-layer only, like Calendar.
- `sign_names.dart` | `SignScheme` (none/zodiac/aditya/trueSidereal/userDefined),
  `UserSignSet` (12 names) + `UserSignSetNotifier`/`userSignSetsProvider` (mirrors
  `userAyanamsasProvider`), `SignNameSelection` + `signNameSelectionProvider`
  (persisted; reconciles to Zodiac when its user set is removed), and the pure
  `signPlacement(lon, scheme, set, binning)` → `(name, inSign)?` behind
  `signNameFor`, `inSignLongitudeFor` and
  `inSignField(lon, coordValue, scheme, set, fmt, binning)` → `(label, value)?` —
  the one primitive each ecliptic-longitude card/export splices in after its
  Longitude field. `effectiveSchemeFor(sel, ctx)` reconciles the selection
  against the Context (Aditya⇒tropical, True Sidereal⇒sidereal+True-Sidereal-
  ayanamsha, else Zodiac); `resolvedSignNamesProvider` bundles the reconciled
  scheme + resolved user set + True Sidereal `binning` for tabs to watch.
  `SignNameSelector` dropdown sits in the context-bar OPTIONS grid. Pure
  `lon mod 30` display for the equal-sign schemes, no engine calls
  (swe-dashboard/100).
- `true_sidereal.dart` (swe-dashboard/102) | the 13-constellation *unequal*
  True Sidereal zodiac — Chimenti's Midpoint Method, ported from Arrow's
  `calc/lib/src/zodiac`. `TrueSiderealSet` = optional name + 13
  `TrueSiderealConstellation` (editable name + first/last boundary-star search
  terms); `userTrueSiderealSetsProvider` (persisted list, seeded with the
  `defaultTrueSiderealSet()` Chimenti 26-star default) + `TrueSiderealSetNotifier`
  and `activeTrueSiderealSetIdProvider` (which set is active) mirror the
  user-ayanamsa shape. `TrueSiderealBinning.build(set, starLongitudes)` is the
  pure midpoint math (wrap-safe, rotated so `boundaries[0]` is Aries' start; a
  missing/NaN star throws `MissingBoundaryStarException`); `placementAt(lon)` →
  `(name, degrees from the unequal start)`. Unlike the equal schemes this one
  needs the engine: `trueSiderealBinningProvider` reads the ~26 boundary stars
  via `fixstar2Ut` at the **Context Moment** in the active sidereal frame (gated
  on Zodiac: Sidereal + Ayanamsa: True Sidereal), returning
  `(binning, error)` — the error (a boundary star that would not resolve) is
  surfaced by `SignNameSelector`, not repeated per card. Series steps reuse the
  Context-Moment binning (sub-degree precession drift over ordinary spans).

## Astronomical Models (lib/core/astro_models.dart, astro_model_relevance.dart)

`AstroModelSettings` holds the Context's model choices (null = Default).
`astroModelRelevance` is a pure mirror of the engine's dispatch: per field,
whether any calculation reads it (`enabled`), a hint (`reason`), and the model
that runs for body positions at the Moment (`effective`).
`astroModelRelevanceProvider` projects it from the Context. Its doc comment
cites the engine branch behind each rule; recheck them on a `swisseph_rs`
upgrade. `test/versions_test.dart` fails until `modelRelevanceCheckedVersion`
matches pubspec.lock. The UI is `AdvancedModelsButton`/`AdvancedModelsDialog` (context bar).

The Horizons approximation model also needs SEFLG_JPLHOR_APPROX, a Toggle Flag
(`horizonsApproxToggle`, kept in `FlagBarState.toggles`) whose checkbox sits in
that panel. It stays set when the Context rules it out (not JPL, or sidereal);
the engine ignores it there. `frameOfDateFlag` strips it, because removing the
sidereal bit alone would switch it on (swe-dashboard/138).

`contextSweProvider` (`applied_globals_provider.dart`) is `SweUtils` on an
engine configured for the current Context. A widget that shows a ΔT-dependent
value outside a Calculation (the date, time and JD fields on TT) reads and
listens to it instead of `sweProvider`, which holds whatever configuration the
last Calculation applied (swe-dashboard/137).

## Body Selection (lib/core/body_selection.dart, lib/core/body_catalog.dart)

Which bodies each tab has selected, and the app's body vocabulary. Both live in
core, and the direction of the dependency is the point (swe-dashboard/85).

| File | Key symbols | Role |
|------|-------------|------|
| `body_selection.dart` | `BodySelection` (enum registry), `BodySelectionNotifier`, `bodySelectionProvider` (family), `singleBodyProvider` (family), `selectedAsteroidMpcProvider`, `selectedPlanetMoonIdsProvider` | Core **defines** every body selection; a tab consumes one by naming its enum value. |
| `body_catalog.dart` | `BodyCatalog` (`classical`, `outers`, `lunarPoints`, `interpolatedPoints`, `centaursAndMinors`, `uranian`, `full`, `presets`, `namedAsteroids`, `namedComets`, `names`, `labelFor`), `BodyPreset` | The body vocabulary: which SE ids exist as pickable groups, and what to call them. |

The engine config must declare which asteroid / planet-moon `.se1` files it will
read — `swisseph_rs` fails engine creation on a missing declared file. That
aggregation (`selectedAsteroidMpcProvider` / `selectedPlanetMoonIdsProvider`)
used to fold over a hand-maintained list of *tab* providers imported by core,
which both inverted the layering (core → tabs → core via run_tab_calc →
runner, a 17-file SCC) and made "new body-selecting tab forgets to register" a
silent broken-engine-config bug.

Ownership is inverted, not just the import: the fold enumerates
`BodySelection.values`, which the language guarantees is complete. A tab cannot
own a selection core does not see, because there is nowhere else to declare one.

- The key is a **(tab, role)** identity, not a tab id — several tabs hold two
  selections (Planetocentric targets + center, Differential A + B).
- The value is uniformly `List<int>` of SE body ids so the fold works; a
  single-body role is a one-element list, read as a scalar through
  `singleBodyProvider`.
- **Outside the registry by design**: the Stars tab's `List<String>` names, the
  Eclipses occultation *star*, and Heliacal targets — names, not body ids, and
  they declare no Ephemeris Source files.
- Every selection persists (swe-dashboard/128), in `bodySelectionProvider` itself,
  so a value added to the enum has it already. Key `bodies_<tab>.<role>`. On read,
  ids `BodyCatalog.isKnown` rejects are dropped; if none are left the selection
  falls back to `initial`. A list the user emptied stays empty.
- Chip widgets: `lib/widgets/body_chips.dart` — `BodyChip` / `BodyChoiceChip`
  (single-body) and their `Wrap` / scrolling-`Row` forms. There is deliberately
  no all-encompassing `BodyPicker`: the six picker surfaces differ in real ways
  (presets, progressive disclosure, MPC entry, moon groups, comet lists), and
  the chip is the only piece genuinely shared.

## Persisted tab state (lib/core/persisted_state.dart)

`persistedState(key:, codec:, initial:)` declares a provider used like a
`StateProvider` whose value survives a restart (swe-dashboard/128). It saves in
the setter, so no caller can forget to. Use it for any tab option the user sets.

- Nothing is stored until the user sets a value, so a changed `initial` still
  reaches everyone who never touched the setting.
- `disclosureProvider(Disclosure.x)` holds a collapsible section's open state.
- The Horizons draft persists field by field (`horizonsDraftPrefFields`), written
  with `PersistenceService.saveChanged`.
- A text field over a persisted value must be seeded from its provider, not from
  a literal default.
- `test/persisted_state_test.dart` scans `lib/` and fails on a `persistedState`
  that has no round-trip case.

**Reset (swe-dashboard/158).** `resetTab` (`lib/layout/tab_reset.dart`, the app
bar's button) returns the active tab to its defaults and offers an undo.

- `Resettable.reset()` restores the default, *erases* the stored key and returns
  its undo. `PersistedController`, `BodySelectionNotifier`,
  `SeriesSettingsNotifier` and `HorizonsTabNotifier` implement it.
- A tab's `persistedState` settings are listed in its `TabDescriptor.settings`.
  Its body selections (by `BodySelection.tab`) and series settings are found by
  the tab id. `test/tab_reset_test.dart` fails on a setting left out.
- A text field over a persisted value must listen to `tabResetProvider(tabId)`
  and show its provider's value again, cancelling any pending debounce.
- Section headers are `DisclosureHeader`; its `changed` marks a closed section
  that holds an off-default setting. Open/closed state is not reset.

**Not persisted, on purpose:** anything that is a Moment (the Context JD, the
Dates and Differential overrides, the Horizons start/stop/time list), and the
Coordinates and Math calculator inputs.

## Ephemeris subsystem (lib/core/ephemeris/)

| File | Key types | Role |
|------|-----------|------|
| `ephemeris.dart` | `Ephemeris` | Abstract interface — ~35 calculation methods (no context setters). The seam between tabs and the engine. |
| `rust_eph.dart` | `RustEph` | Production adapter. `implements Ephemeris`. Wraps `rs.Ephemeris` (stateless Rust engine); `reconfigure(EphemerisConfig)` swaps engine. A thin pass-through — no stored config state — except that every star-name argument goes through `checkStarName` first. |
| `star_name.dart` | `checkStarName`, `isLineNumberStarName`, `starLookupTerm` | Digit-led star names: SE reads them as sefstars.txt line numbers and silently returns another star. `checkStarName` rejects them at the seam (`InvalidArgException`); `starLookupTerm` picks `,nomen` for a digit-led trad name (swe-dashboard/122). |
| `fake_ephemeris.dart` | `FakeEphemeris` | Test adapter. `implements Ephemeris`. Optional `on*` callbacks per method. |
| `runner.dart` | `EphemerisRunner`, `ephemerisRunnerProvider` | Owns the RustEph singleton (exposed as `eph`). `apply(globals)` diffs AppliedGlobals, calls `reconfigure` if changed; when the engine refuses a file it retries through `EpheStandIn`. `releaseFiles()` closes every ephemeris file until the next `apply`. |
| `applied_globals.dart` | `AppliedGlobals` | Equatable value object: ephePath, sidMode, topo, jplFile, astroModels, epheFilesRevision. `toEphemerisConfig()` builds `rs.EphemerisConfig` (ΔT override seconds → days). `withSidMode()` for per-mode overrides, `withJplFile()` for the scan fallback. Pure config leaf — must not import `calc_context`. |
| `ephe_stand_in.dart` | `EpheStandIn` | Keeps damaged files from the engine, which fails as a whole on one (swe-dashboard/186). Drops damaged asteroids and moons from the declared numbers; for a damaged `sepl`/`semo`/`seas` file, links the sound ones (copies them where links are not allowed) into a temporary directory used as `ephePath`. Made only after a refusal, kept per directory and files revision. |
| `applied_globals_provider.dart` | `appliedGlobalsProvider`, `appliedGlobalsFromContext` | Wiring layer: derives AppliedGlobals from EffectiveContext (sid-mode bit packing, topo, JPL-file fallback to the first of `installedJplFilesProvider`, then of `damagedJplFilesProvider`). The only file bridging context→engine config, which keeps `lib/core` imports acyclic (swe-dashboard/114). |

## Ephemeris Source bootstrap (`lib/core/ephe/`)

Startup staging — where the ephemeris files come from — is its own module. It is
the app's only conditional-import split, and it is *only* about staging: engine
dispatch needs no split (ADR-0002).

```
bootstrap.dart      ← EpheBootstrap (value), epheBootstrapProvider, bootstrapEpheSource()
  imports staging_io.dart          (native: dart:io, probe execution + asset extraction)
       if (js_interop) staging_web.dart   (web: WASM init + MEMFS load)
probes.dart         ← EpheProbe taxonomy + nativeEpheProbes(PlatformFacts) — pure, no I/O
```

| File | Key symbols | Role |
|------|-------------|------|
| `probes.dart` | `EpheProbe` (sealed: `DirectoryProbe`, `PackageConfigProbe`, `AssetExtractionProbe`), `PlatformFacts`, `nativeEpheProbes` | The *ordering policy*: which platform looks where, in what sequence. Pure function of `PlatformFacts`, so every platform's plan is asserted from one test process (`test/ephe/probes_test.dart`). |
| `staging_io.dart` | `stageEpheSource`, `isValidEpheDir`, `currentPlatformFacts`, `seedFromBundle` | Executes the plan. First probe yielding a dir with a `.se1` or `.se3` wins; then seeds `<appSupport>/ephe`, with the files this version ships only (`bundledEpheFileNames`). |
| `seeding.dart` | `seedEpheFiles` | Adds bundled files to the managed directory, on every launch. Never overwrites; adds an `.se3` only where every `.se1` of its block is the app's own (hash in `retired_bundle.dart` or the bundled manifest), because the engine ignores a block's `.se1` once it has an `.se3` (swe-dashboard/127). |
| `se3_blocks.dart` | `se1ChunkFamilies`, `se3ByBlock`, `se1Blocks` | That precedence rule, for the scanner's files: used by the file-in-use badge and the manager's "older files" section. |
| `staging_web.dart` | `stageEpheSource` | Loads WASM, then pushes bundled assets into MEMFS at `/ephe` after the first frame. No managed dir. |
| `progressive_load.dart` | `loadEpheFilesProgressively` | The web load loop, testable off the web: one file at a time, a failed one is recorded as a `StagingFailure` and retried once at the end. |
| `bootstrap.dart` | `EpheBootstrap`, `StagingFailure`, `epheBootstrapProvider`, `bootstrapEpheSource` | The result as a value: `bundledPath`, `managedPath`, `webFilenames`, `hasEpheFiles`, `failures`/`stagingFailed`. |
| `simbad.dart` | `querySimbad`, `parseSimbadResponse`, `buildEntryLines`, `dedupEntries` | Add Stars: SIMBAD lookup (CDS, then the IDIA and Harvard mirrors, 10 s each; SIMBAD's own errors are final), label-based record parser, catalogue lines. Port of swisseph-rs `make_swe_stars`. |
| `sefstars_file.dart` | `appendToSefstars`, `fixPrefixOrder`, `starNameKey` | Adds lines to `sefstars.txt`, reordering when needed so no name follows a longer name of another star. Our engine matches exactly and doesn't need this; C's legacy `swe_fixstar` on a shared directory does. |
| `star_catalog_update.dart` | `mergeStarCatalog`, `updateStarCatalogFile`, `writeStarCatalog` | Updates the managed `sefstars.txt` on every native launch, keeping the user's stars: any line not in the bundled file or `assets/star_catalog/retired-lines.txt` is theirs, and theirs win a name clash. Change the bundled file only via `tool/update_star_catalog.dart`, which records dropped lines. A custom ephe directory or a symlinked file is never touched. |

A **miss** and a **failure** are different things, and the value keeps them
apart (swe-dashboard/90). A miss is how staging normally narrows down — most
probes miss on any platform, and a build that legitimately ships no ephemeris
files misses every one. A failure means something broke: a corrupt package
config, an asset that would not extract. Each probe classifies its own errors
in `_execute`, because only the probe knows which is which; a blanket catch
one level up cannot tell them apart, and reporting both as "no ephemeris
files" is what made a packaging regression invisible.

Staging never aborts startup — Moshier is a real ephemeris, so a broken probe
leaves a usable app. Failures are collected, logged via `debugPrint`, carried
on `EpheBootstrap.failures`, and shown by the file-in-use badge, but only where
one explains what the user sees: the file for the current date failed to load,
or there are no files at all and the app is on Moshier for that reason
(swe-dashboard/183). While `EpheBootstrap.loading` is true (web), a failure is
not final and the badge says files are still loading.
`hasEpheFiles == false` does not imply healthy; check `stagingFailed`.

`main()` awaits `bootstrapEpheSource()` once and installs the result via
`epheBootstrapProvider.overrideWithValue` (the `sharedPrefsProvider` pattern).
The provider throws when unset, so a scope that forgets the override fails
loudly instead of silently reporting "no ephemeris files". Widget tests get it
from `epheBootstrapOverride` in `test/support/widget_fixtures.dart`.

`stageEpheSource` is the single name that must exist on both sides of the
conditional import, and its return type is checked at the call site — a
drifting stub is a compile error, not a runtime surprise.

Consumers read the value, never a global: `resolvedEphePathProvider` and
`ephemerisScanProvider` (`ephe/`), `contextBarProvider` (injects `hasEpheFiles`
into `ContextBarNotifier`, and listens: a change moves only the Ephemeris Source), `FileInUseIndicator`, and the
Ephemeris Manager screen.

### Download manifest (swe-dashboard/141)

What the Ephemeris Manager offers for download is data published by
`ninthhousestudios/ephemeris-data` (its README has the format and how to
publish), not a list in this app. Adding, moving or withdrawing a file needs no
app release; a new file *format* does, and older versions skip its family.

| File | Key symbols | Role |
|------|-------------|------|
| `manifest.dart` | `EphemerisManifest` (`parse`, `entryFor`, `asteroidEntryFor`), `kManifestSchema` | Pure parser and the trust boundary: an entry is admitted only with an https URL, a sha256, a filename the parser assigns to the claimed family, and the one subdir that family lives in. Bad entries are skipped, a bad manifest is rejected. |
| `manifest_provider.dart` | `ManifestSource`, `ManifestNotifier` (`loaded`), `ephemerisManifestProvider`, `loadLocalManifest`, `localManifestProvider` | Saved or bundled manifest (`assets/ephe_manifest/`), then the published one; highest `revision` wins. The first read of `ephemerisManifestProvider` goes online, so it is read by the manager screen or when the user asks for a download, never because a screen is shown; `notifier.loaded` is the first (local) manifest, without waiting for the refresh. `localManifestProvider` never goes online: for showing what could be downloaded (the Other Bodies pack note's size). Writes nothing but `<appSupport>/ephe_manifest.json`. |
| `outdated.dart` | `findOutdatedFiles`, `outdatedFilesProvider` | Installed files that differ from the manifest's: shown as "Update available", replaced only when the user asks. |
| `verify.dart` | `verificationsProvider` (`VerificationsNotifier`), `Verification` | Compares an installed JPL file with the manifest's SHA-256 when the user presses Verify: in another isolate, with progress and cancel. Advisory and in memory only: any rescan or new manifest drops the results, and a mismatch changes neither the file's status nor what the engine uses. |
| `catalog.dart` | `CatalogEntry`, `planetaryMoonGroups`, `cometSeed` | One downloadable file, plus the body lists the tabs use. |
| `se_header.dart` | `isSwissEphFileDamaged` | Whether the engine would refuse an `.se1`/`.se3`: a Dart port of its header checks, held to the engine by `test/ephe/damaged_files_test.dart`. Used by the scan (status corrupt) and by `EpheStandIn`. |
| `jpl_header.dart` | `readJplSpan` | Date range of an `.eph` from its own header, or null when the engine would refuse the file: a Dart port of its header and length checks, held to the engine by `test/ephe/damaged_jpl_file_test.dart`. Used by the scan (null is status corrupt). |

`epheFilesRevisionProvider` (`scanner.dart`) is bumped when files change under
the running app, by calling `epheFilesChangedProvider`, which also rescans. `engineFilesRevisionProvider`
adds the number of files loaded so far on web. That sum is part of `AppliedGlobals`, because the engine opens its
files when it is created and otherwise never sees a new or replaced one.

Ephemeris files are deleted only through `deleteEpheFilesProvider`
(`delete_files.dart`): it has the engine release its files (Windows does not
delete a mapped file, and the engine maps every `.se3` in its directory whatever
the Ephemeris Source), deletes, then calls `epheFilesChangedProvider`.
A file the user picks is copied in only through `dropInEpheFileProvider`
(`drop_in.dart`): to a `.copy` name the scanner does not list, then renamed, then
`epheFilesChangedProvider`.
`epheDirIsRestoredProvider` (`dir_provider.dart`) says whether the app puts its
shipped files back into the directory in use; only there are they protected.

Refresh the bundled snapshot before a release with
`tool/update_manifest_snapshot.sh`.

### Downloads (swe-dashboard/146)

| File | Key symbols | Role |
|------|-------------|------|
| `core/ephe/downloads.dart` | `downloadsProvider` (`DownloadsNotifier`), `DownloadRequest`, `DownloadState`, `DownloadKind` | Every queued, running and failed download, by destination path. Any screen can `start`, `enqueue` (one at a time), `cancel` or watch. `DownloadKind` decides what is refreshed afterwards: engine and scan, the atlas, or the asteroid data pack. |
| `core/ephe/folder_access.dart` | `rememberFolderAccess` | macOS only: has the runner save a security-scoped bookmark for a picked custom directory. The runner (`FolderAccess` in `MainFlutterWindow.swift`) claims it at launch, before Flutter starts, because the engine opens the directory at once. |
| `core/ephe/downloader.dart` | `EphemerisDownloader` | One transfer: curl or dio, resume, checksum. |
| `widgets/download_host.dart` | `DownloadHost` | Wraps the shell: reports failures on any tab, stops downloads on app exit. |
| `widgets/download_progress.dart` | `DownloadProgressCancel` | Spinner and cancel button for one download, by path (manager rows, Other Bodies). |
| `widgets/ephe_downloads.dart` | `downloadEphemerisEntries` | The one place the licence notice and the large-file confirmation come before `start`/`enqueue`; the manager, Other Bodies and the missing-file button all go through it. |
| `widgets/asteroid_downloads.dart` | `downloadAsteroidPack`, `fetchAsteroidFile`, `asteroidFileDownloadPath` | Licence notice, then `start`. `fetchAsteroidFile` does nothing on web, for `!asteroidHasOwnFile` (MPC 1–4, comets) or an installed file, and reads the manifest only for a missing one. |

Downloads survive leaving the Ephemeris Manager. Cancelling discards the partial
file; closing the app keeps it, so the download can resume. The notifier never
asks the user anything: the licence notice and the confirmation above
`kLargeDownloadThreshold` are the caller's to show first.

A file from `start` reaches the engine (`epheFilesChangedProvider`) as soon as it
finishes. Queued files reach it once, when the queue ends, because each change
recomputes the open tab; the scan still lists every file as it arrives.
Likewise `DownloadHost` reports a queue's first failure, then the total.

### Missing-file downloads (swe-dashboard/152, 156)

| File | Key symbols | Role |
|------|-------------|------|
| `core/ephe/needed_files.dart` | `se3FilenameFor`, `neededFileForBody`, `neededFilesForCalculation` | Pure: the file a failure lacked, from body + Moment + Ephemeris Source, never from the engine's message. |
| `widgets/missing_file_download.dart` | `MissingFileDownload`, `BodyFileDownload`, `CalculationFileDownload`, `CalcErrorView` | The button, with progress and cancel in place. Offers only files not installed and in `localManifestProvider` (never online until pressed); nothing on web. |

`CalcError.missingFile` is set in `run_tab_calc.dart` from the exception's type
(`EphemerisNotAvailable`, `BeyondEphemerisLimits`, `FileNotFound`). A failure of
the whole Calculation has no body, so its file is a guess (JPL file, or the
`.se3` for the Moment under Swiss) and only offered when that flag is set. A
per-body failure needs no flag: a body whose needed file is absent cannot have
computed. Cards: `ResultCardGrid` and the tabs' own error views use
`CalcErrorView`; Planets, Phenomena and Other Bodies rows use `BodyFileDownload`
(Other Bodies keeps its own asteroid footer from 148), as does a Rise/Set target
(once for its four events; a star stands on the Sun's file). Heliacal and
Planetocentric rows catch per row, so they carry their own `missingFile` from
`SweException.isMissingFile`: Heliacal targets are names, not bodies
(`CalculationFileDownload`), and Planetocentric is refused outright under
Moshier, where an absent file is not the cause. Series: `SeriesView`
offers every file its steps lacked in one press, from step errors and the tab's
`failedBodies`.

### Asteroid data pack (swe-dashboard/147)

Optional, native-only download (`asteroid_data.zip`, manifest family
`asteroidData`, `BodyFamily.asteroidData`): names, theme lists, discovery and
naming notes of every named asteroid. No positions. It lives in
`<ephe root>/asteroids/` (`asteroidDataSubdir`/`asteroidDataFilename` in
`catalog.dart`, fixed by the app, not the manifest), which the scanner does not
walk, so it never reaches the engine or `outdatedFilesProvider`.

| File | Key symbols | Role |
|------|-------------|------|
| `core/asteroids/asteroid_pack.dart` | `AsteroidPack` (`names`, `themes`, `membersOf`, `search`, `fromZip`), `AsteroidTheme`, `AsteroidNote`, `readAsteroidNote`, `PackTable`, `foldForSearch` | Pure parsing (package:archive). Tables are TSV by header name, `#` comments, **no quoting** — some naming texts begin with `"`. `search` folds case and accents (Danae finds Danaë), exact then prefix then substring, by name or number. The pack's `year_from`/`year_to` are not kept: they describe the long files, the app downloads the short ones. |
| `core/asteroids/asteroid_pack_store.dart` (`_io`/`_web`) | `loadAsteroidPack`, `loadAsteroidNote`, `installedAsteroidPackSha256`, `deleteAsteroidPack` | Conditional-import seam like the atlas store. Native parses in `Isolate.run`; any failure (absent, corrupt, deleted mid-read) is null, never an error. Web: always null. |
| `core/asteroids/asteroid_licences.dart` | `namingLicence`, `meaningLicence` (`NoteLicence`), `ccBy4Url`, `ccBySa4Url`, `asteroidPackNotice` | The pack README's terms: how each naming `licence` code is shown (CC ones linked), and the copyright notice shown in Config → License and the one-time download licence dialog. |
| `core/asteroids/asteroid_pack_provider.dart` | `asteroidPackProvider`, `asteroidNamesProvider`, `asteroidNoteProvider` (family, autoDispose), `asteroidPackStatusProvider` (`AsteroidPackStatus`) | Names and themes load whenever the pack is installed; the 8 MB of naming text is read only when a note is asked for. Status compares the installed zip's sha256 with the manifest's (absent / installed / outdated). Invalidated by `DownloadKind.asteroidData` and the manager's delete; not file-system reactive. |

Names: `BodyCatalog.labelFor(body, asteroidNames:)` — app's own name, then the
pack's, then `#<mpc>`. Result cards and exports name asteroids through
`bodyName(swe, body, asteroidNames)` (`body_utils.dart`), which routes asteroid
ids to `labelFor` and keeps the engine's name for everything else (the engine's
asteroid name is the `.se1` header's, often a provisional designation). Tabs
that take asteroids (Other Bodies, Phenomena, Nodes/Apsides, Planetocentric,
Differential) watch `asteroidNamesProvider` in their compute factory;
`BodyChip`/`BodyChoiceChip` watch it too. Manager row: "Asteroid Names" section
under the City Atlas.

Other Bodies tab (swe-dashboard/148): without the pack, a note under the
asteroid chips offers it (native only; size from `localManifestProvider`). With
it, the asteroid box searches by name or number (`RawAutocomplete`) and Browse
opens `AsteroidBrowser` (`tabs/other_bodies/asteroid_browser.dart`: theme
dropdown grouped by the pack's groups, lazy `ListView.builder` of members, each
with its installed state from `installedEpheFilenamesProvider`). Picking adds to
`BodySelection.otherBodies` and calls `fetchAsteroidFile`; an asteroid card
shows its file's download (progress, failure + Retry), or a "Download file"
button when the file is missing. Other tabs' asteroid pickers are unchanged.

Notes (swe-dashboard/149): an asteroid card whose number the installed pack
names (the pack has notes on every asteroid it names) gets a "Discovery and
naming" footer button opening `AsteroidNoteDialog`
(`tabs/other_bodies/asteroid_note_dialog.dart`, reads `asteroidNoteProvider`).
Each text is unedited with `Source:` beneath it; naming and meaning texts also
carry their licence. The notes are deliberately never in exports or the card's
copy text — share-alike text must not travel without its attribution.

## SweUtils

`swe_utils_provider.dart` holds `sweProvider`, which returns `SweUtils`
(utility calls backed by the runner's `rs.Ephemeris`). Nothing else — Source
staging lives in `ephe/` above.

## Tab calling patterns

Tabs access the engine two ways:

1. **Via runTabCalc**: `runTabCalc(ref, compute: (eph) => eph.calcUt(...))`.
   The `eph` is `RustEph`, inferred-typed as `Ephemeris`.
   Methods used: calcUt, calcPctr, houses, housesEx, housePos, getAyanamsaUt, deltat, sidTime,
   nodApsUt, getOrbitalElements, fixstar2Ut, azAlt, azAltRev, cotrans, refrac,
   phenoUt, riseTrans, solCrossUt, moonCrossUt, moonCrossNodeUt, helioCrossUt,
   heliacalUt.

2. **Via SweUtils**: `swe.getPlanetName(body)`, `swe.revjul(jd)`,
   `swe.degnorm(x)`, `swe.houseName(hsys)`, etc. Pure utilities and metadata,
   delegated to the runner's `rs.Ephemeris` instance.

## Context subsystem (lib/core/)

| File | Key types |
|------|-----------|
| `context_state.dart` | `ContextBarState` — immutable: jdUt, calendar, timeScale, lat, lon, alt, cityLabel, `timeZoneId` (nullable — the linked IANA zone, or null when the offset is manual), `anchorJd` (relocation mode — see below), zodiacRef, origin, epheSource, `astroModels` (`AstroModelSettings`; persisted as one JSON pref, erased when nothing is pinned). Also `contextBarPrefFields` — the declarative list of persisted fields, collocated with the state class; save and restore both fold over it (swe-dashboard/86). `timeZoneId` persists nullable like `jplFilename` (getter-returns-null erases the key). |
| `astro_models.dart` | `AstroModelSettings` (nullable model fields + ΔT override in seconds + tidal acceleration; null = Default, follows the swisseph_rs default), `AstroModelField`, `AstroModelSettingsPrefCodec`, `label` extensions on the rs model enums. `resolved` fills Defaults from `const rs.AstroModels()`; `pinnedNonDefault` lists fields that differ from it. Enums persist by name; an unknown name decodes to Default. The rs enums are re-exported through `swe_constants.dart` (swe-dashboard/135). |
| `timezone_offset.dart` | `TzOffset`, `TzWarning`, `resolveTzOffsetForLocal`, `resolveTzOffsetForInstant`, `ensureTimeZonesInitialized`, `describeTzWarnings` | The zone→offset resolver behind `package:timezone` (swe-dashboard/112). Pure, engine-free. Returns the offset *and* the confidence: `TzWarning.{preModern, lmt, gap, ambiguous}` (mean time is detected by a sub-minute offset, not just the `LMT` label). `resolveTzOffsetForLocal` treats a *wall time* as the anchor and detects DST gaps/folds by validity-around-the-transition; `resolveTzOffsetForInstant` maps a *UTC instant* (unambiguous, no gap/fold). |
| `time_scale.dart` | `TimeScale` (ut1/tt/utc) — pure enum: which time scale the civil date/time is entered/displayed on (swetest `-ut`/`-t`/`-utc`). View-layer only, like `Calendar`; the Moment stays a UT1 JD. Threaded into `JdUtils.civilToJdUt`/`jdUtToCivil` (the scale-aware civil↔JD mapping), Context-owned via `ContextBarState.timeScale`. |
| `context_provider.dart` | `ContextBarNotifier` — edits context, produces ContextBarState. Individual setters: setJd, setLocalCivil, setNow, setCalendar, setTimeScale, setUtcOffset, setLocation, setLatitude, setLongitude, setAltitude, setOrigin, setAstroModels/resetAstroModels, etc. `setCalendar` re-renders the displayed date from the (canonical) jdUt. The date/time fields commit **civil (wall-clock) fields through `setLocalCivil`** (which owns the civil→Moment mapping and, when a zone is linked, re-derives the offset for those fields — see below); the JD field and `setNow` commit an **instant through `setJd`**. Also hosts `contextTzStatusProvider` — the derived trust status of the linked zone for the current Context (ADR-0001 projection), consumed by the UTC field. |
| `date_time_input.dart` | Shared helpers: fmtDate, fmtTime, fmtOffset, fmtCoord, parseDateFields, parseTimeFields, labeledField, dateTimeIconButton, showPreciseTimePicker, showInvalidEntry (the revert-and-report snackbar every context-bar entry field uses) |
| `calc_context.dart` | `EffectiveContext` — merges context + flags into iflag, jdUt, lat, lon, alt, and resolves `userAyanId` against `userAyanamsasProvider` into the SE_SIDM_USER params (t0, value, `jdisut`) |
| `user_ayanamsa.dart` | `UserAyanamsa` (id, optional name, t0, value, t0IsUt, optional `star`), `UserAyanamsaNotifier`/`userAyanamsasProvider`, `userAyanamsaLabel` (name or "User-defined N"), `resolveUserAyanamsa`, `UserAyanamsaListPrefCodec`. In core because the Ayanamsa tab and the context bar share one list (swe-dashboard/96). |
| `flag_definitions.dart` | `FlagDef`, `FlagGroup` — flag metadata, locked/toggle classification |
| `flag_state.dart` | `FlagBarState` — selected flags; `flagBarPrefFields` (persisted fields, minus the derived `lockedFlags`) |
| `pref_field.dart` | `PrefField<S>` / `TypedPrefField<S, T>` / `PrefCodec<T>` — one persisted field as getter + copyWith-setter + codec + key. `PersistenceService` folds over a state owner's list in both directions, so a field is persisted by adding one row beside it rather than by keeping a writer, a reader and an applier in lockstep (swe-dashboard/86). |
| `flag_provider.dart` | `FlagBarNotifier` — auto-links locked flags from context via ref.listen |
| `active_tab.dart` | `activeTabProvider` (`StateProvider<AppTab>`) — the single source of truth for which tab is on screen, seeded from persistence; `activeTabIdProvider` is a derived `Provider<String>` over its `.name`. Lives in core, not `app_shell.dart`, because non-shell widgets set it (the file-in-use indicator jumps to Charts) and reaching it through the shell is what made app_shell → context_bar → file_in_use_indicator a cycle (swe-dashboard/81). |

### Derived UTC offset (swe-dashboard/112)

The offset is a derived projection of a linked zone, but the *direction* differs
by entry kind, so the notifier has two derivation paths (both call
`timezone_offset`):

- **Civil (wall-clock) entry** — `setLocalCivil`, used by the date/time fields.
  The wall time is the anchor: the offset is re-derived for it
  (`resolveTzOffsetForLocal`, which detects DST gap/fold) and the canonical UT
  Moment is recomputed to *keep the wall time*. This is why picking a city after
  typing a birth time, or later moving the date across a DST boundary, gives the
  same wall-clock birth time on the correct offset. (`jdUt` stays canonical and
  stored; only its value moves.)
- **Instant entry** — `setJd` / `setNow`, used by the JD field and Now. The
  instant is the anchor: the offset is re-derived for it
  (`resolveTzOffsetForInstant`, unambiguous) and the local *display* shifts.

`setUtcOffset` (manual edit / dropdown pick) detaches the zone; `setLocation`
with a non-empty `timeZoneId` (re)links; `loadFromChart` sets the chart's
explicit offset and clears the link.

**Relocation mode (`anchorJd`, swe-dashboard/117):** a persisted Context flag
that picks which derivation direction `setLocation` uses when a zone links —
the third derivation path, alongside civil-entry and instant-entry. Off
(default): preserve the wall clock, recompute the Moment (`_applyLocalWithZone`,
the same path civil entry uses) — "same local time, elsewhere". On: hold the
instant (`jdUt`) fixed and re-derive the offset for it
(`_deriveOffsetForInstant`, the instant-entry path) — the local clock shifts to
the new place, a relocation chart (angles/houses move, body longitudes stay).
`_deriveOffsetForInstant(jd, zoneId)` takes the zone explicitly (not from state)
so it can derive for the *newly* linked zone before it is committed. Scoped to
location change only — civil-field entry always moves the instant regardless of
the flag. UI: `AnchorJdToggle` in the context bar, by the location fields. `utcOffset` is not purely display — it is a
compute input for the Rise/Set local-midnight search window — so deriving it
correctly is a correctness win, not cosmetics. Series steps never re-derive it:
the derivation lives only in the notifier's setters, and computes take
`(Ephemeris, Moment)` with no notifier access (honours the "Moment comes from
the series step, never the Context" invariant — this is the Context side).

**Status label derivation (`contextTzStatusProvider`, swe-dashboard/118):** the
label shows the offset/abbreviation the notifier *committed*, which is always
the instant→offset mapping for the canonical Moment (`resolveTzOffsetForInstant`
on `jdUt`) — every linked-offset setter leaves `(jdUt, utcOffset)` internally
consistent, so the instant resolver reproduces the committed value in every
path, relocation included. The gap/fold warnings come from the wall-time
resolver (`resolveTzOffsetForLocal` on the reconstructed local clock) and are
merged onto that result: they flag a *displayed* clock that occurs twice/never,
so the warning survives while the shown value stays canonical. Deriving the
shown offset from the wall time instead diverged at a fall-back fold under
`anchorJd` (instant picked EST, ambiguous wall re-picked EDT — the label
contradicted the UTC field).

## Context bar widgets (lib/widgets/context_bar/)

`ContextBar` is a thin composition shell (~310 lines) that arranges shared field
widgets into mobile (2-col, collapsible) and desktop (4-col, horizontal-scroll)
layouts. Each field is a self-contained `ConsumerStatefulWidget` owning its own
controller, focus node, and sync/commit logic.

| File | Widget |
|------|--------|
| `context_bar.dart` | `ContextBar` — layout shell, chart actions, calculate button |
| `context_date_field.dart` | `ContextDateField` — date text + calendar picker |
| `context_time_field.dart` | `ContextTimeField` — time text + clock picker; `showNowButton` param |
| `context_utc_field.dart` | `ContextUtcField` — UTC offset text (accepts arbitrary derived offsets, not just the half-hour dropdown) + half-hour quick-pick dropdown. When a zone is linked (`contextTzStatusProvider`) it shows a zone indicator: a subtle icon (tooltip = zone + abbreviation + offset) when confident, an amber warning when low-confidence (pre-1970/LMT/gap/fold), never presenting a flagged offset as fact. Editing the field detaches the zone (via `setUtcOffset`) |
| `context_time_zone_label.dart` | `ContextTimeZoneLabel` — full-width row beneath the Lat/Lon/Alt/City row naming the linked IANA zone as a *visible string* (not just a tooltip): `Time zone: Europe/Paris · CEST +02:00`, amber "approximate, verify" when low-confidence. Watches `contextTzStatusProvider`; self-hides (zero height) when the offset is manual (swe-dashboard/112) |
| `anchor_jd_toggle.dart` | `AnchorJdToggle` — relocation-mode checkbox ("Keep JD when changing location"), by the location fields; drives `ContextBarState.anchorJd` via `setAnchorJd`. Tooltip contrasts the two modes |
| `clock_selector.dart` | `ClockSelector` — output-clock dropdown (Standard/LMT/LAT; Standard uses the Context UTC offset, 0 = UT), drives `outputClockProvider` |
| `time_scale_selector.dart` | `TimeScaleSelector` — time-scale dropdown (UT1/TT/UTC) for the civil time input; drives `ContextBarState.timeScale`. Tooltip surfaces the ΔT-vs-ephemeris consequence |
| `context_jd_field.dart` | `ContextJdField` — Julian Day text input |
| `context_location_field.dart` | `ContextLocationField(LocationFieldKind)` — lat/lon/alt fields, parameterized. Commits only when its text differs from the (rounded) rendering, so a tab-through changes nothing; invalid or out-of-range text reverts with a message (swe-dashboard/157) |
| `context_nearest_city_label.dart` | `ContextNearestCityLabel` — row beneath the time zone label: `Near <city> · N km`, plus a `Use <zone>` button when that zone is not the linked one; amber when the linked zone looks wrong. Watches `nearestCityProvider`; self-hides (swe-dashboard/157) |
| `location_search_field.dart` | `LocationSearchField` — city autocomplete over the bundled gazetteer (`atlasProvider`); on select does one atomic `setLocation(lat, lon, cityLabel)`. `RawAutocomplete` with a floating overlay (not the inline dropdown of `StarSearchField`) so the field stays single-line in the IntrinsicHeight row; reuses `labeledField` |
| `origin_selector.dart` | `OriginSelector` — geocentric/topocentric/helio dropdown |
| `zodiac_ref_selector.dart` | `ZodiacRefSelector` — tropical/sidereal dropdown |
| `eq_ref_selector.dart` | `EqRefSelector` — equinox reference dropdown |
| `ayanamsa_selector.dart` | `AyanamsaSelector` — sidereal ayanamsa dropdown: the built-in catalog, then every entry of `userAyanamsasProvider` by name, then "Add user-defined…" (opens `showUserAyanamsaDialog`) |
| `user_ayanamsa_dialog.dart` | `showUserAyanamsaDialog` — defines a *new* user-defined ayanamsha (optional name + t0, value, `jdisut`), appends it to the shared list and selects it; says so, pointing at the Ayanamsa tab for later edits |
| `sign_name_selector.dart` | `SignNameSelector` — sign-name dropdown (None/Zodiac/Aditya, then each `userTrueSiderealSetsProvider` set as "True Sidereal · <label>" + "Manage True Sidereal sets…", then each `userSignSetsProvider` set + "Add/Manage sign-name set…"), drives `signNameSelectionProvider` + `activeTrueSiderealSetIdProvider`. True Sidereal rows greyed with an unlock tooltip until the Context is sidereal + True Sidereal ayanamsha; surfaces the `trueSiderealBinningProvider` error inline (swe-dashboard/100, /102) |
| `user_sign_set_dialog.dart` | `showUserSignSetDialog` — defines a *new* 12-name sign set (optional name + 12 fields prefilled with the zodiac), appends it to the shared list and selects it (mirrors `showUserAyanamsaDialog`) |
| `true_sidereal_set_dialog.dart` | `showTrueSiderealSetDialog` — New/Manage tabs for `TrueSiderealSet`s: 13 constellations, each an editable name + two edge stars picked via `StarSearchField`, prefilled with the Chimenti default; New adds+activates, Manage renames/re-picks (live), marks active, or deletes (swe-dashboard/102) |
| `projection_selector.dart` | `ProjectionSelector` — sidereal projection plane (SE_SIDBIT_ECL_T0 / SSY_PLANE), disabled when tropical |
| `ephe_source_selector.dart` | `EpheSourceSelector` — ephemeris source dropdown. Writes the Context only on a user's pick: a chosen source without files stays chosen and is marked unavailable (swe-dashboard/185) |
| `jpl_file_selector.dart` | `JplFileSelector` — JPL file dropdown, shown for the JPL source. Shows `appliedGlobalsProvider`'s file, so what the engine uses; writes only on a pick, and a chosen file that is missing or damaged stays chosen and is marked unavailable (swe-dashboard/189, /191) |
| `file_in_use_indicator.dart` | `FileInUseIndicator` — the ephemeris file in use for the current date, or why there is none |
| `advanced_models_button.dart` | `AdvancedModelsButton` — opens the Astronomical Models panel; its label counts `pinnedNonDefault`. `AdvancedModelsDialog` — one picker per model (null = Default) and a number field each for the ΔT override and tidal acceleration (empty = null; invalid text is reported inline and not applied), gated and captioned by `astroModelRelevanceProvider`, plus reset. Choices apply at once (swe-dashboard/137, /139) |
| `labeled_dropdown.dart` | `LabeledDropdown<T>` — reusable labeled dropdown layout; `labelAbove` stacks it for long labels/values; `errorText` marks a chosen value that cannot be used now. T may be nullable, with null a real choice. `LabelAbove` is that stacked layout for any other input |

## City atlas (lib/core/atlas/)

`atlas.dart` — `LocationHit`, the `Atlas` interface, `InMemoryAtlas`, and
`atlasProvider` (FutureProvider, parse-once). Backed by a bundled TSV
(`assets/atlas/cities.tsv`, GeoNames `cities5000`, ~70k rows, population-sorted)
generated offline by `tool/gen_atlas.dart`. `search` returns name-prefix matches
first then substring, each group in descending-population order. The `tz` column
is the IANA zone fed to the derived-UTC-offset feature: `LocationSearchField`
passes `hit.tz` to `setLocation(timeZoneId:)` (swe-dashboard/112).
Bundled asset, so `atlasProvider` loads via `rootBundle` on every platform —
unlike `starCatalogProvider`, which reads user-downloaded ephemeris files.
Consumed by `LocationSearchField` and `nearestCityProvider`. GeoNames CC-BY 4.0
attribution lives on the config tab.

**Hand-edited coordinates (swe-dashboard/157):** `setLatitude`/`setLongitude`
clear `cityLabel` and touch nothing else: not the Moment, the offset or the zone
link. `nearest_city.dart` then projects `nearestCityProvider` from the Context
and `Atlas.nearest` (100 km cutoff). It only suggests; linking the zone takes the
button, which calls `setLocation` with the coordinates unchanged and so honours
`anchorJd`. It is not automatic because the nearest city can be across a border,
and an edit to a place must not move the Moment or replace a loaded chart's
explicit offset.

## Shared tab widgets (lib/widgets/)

Shared across every eligible tab — they take a `tabId` string and data, never a
tab-specific type, so rolling a tab into series mode is wiring, not new UI. The
same holds for card mode: `ResultCardGrid` is the one grid, `ResultSection` the
one card-and-export label source. Sizing follows the CLAUDE.md zoom rules:
horizontal-scrolling chip bars, two-axis scroll and intrinsic column widths in
the grid, `Wrap` + intrinsic card heights in the card grid.

| File | Widget |
|------|--------|
| `series_bar.dart` | `SeriesBar(tabId, {trailing})` — mode toggle, Calculate button (Enter in a field does the same), read-only start (= Context Moment), step value + unit chips, row count, row-cap warning. A Step or Rows value that cannot be used is reported below the bar and stops the run. Start is read-only because the Context owns the Moment. Optional `trailing` renders on the same row in both modes; the widget adapts its own content to the mode (see `BodyDisplayControls`). |
| `quantity_picker.dart` | `QuantityPicker` — chip row over field labels, with All/None; pure (labels + hidden set + callback). |
| `own_moment_fields.dart` | `OwnMomentFields` — State mixin: the Date/Time/JD fields of a tab with a Moment of its own (Dates, Differential). Owns the calendar rule, commit by source, the re-render on a Calendar switch, `setNow` and `resetToContext`; the tab supplies the override provider and `commitsWhileTyping` (Differential) or Enter (Dates). |
| `house_system_dropdown.dart` | `HouseSystemDropdown({width})` — the one app-wide house-system selector, driving `selectedHouseSystemProvider` + persistence. Used by the Houses tab and `BodyDisplayControls`. |
| `body_display_controls.dart` | `BodyDisplayControls({tabId, housePosToggle, horizontalToggle})` — the body tabs' `SeriesBar.trailing` (renamed from `HousePosControls`, swe-dashboard/69). Card mode: the "Horizontal coords" and "House position" toggles + house-system dropdown while house position is on. Series mode: both are picker quantities, so no toggles — only the house-system dropdown whenever House/House Pos is an active picker quantity. |
| `horizontal_fields.dart` | `horizontalResultFields(HorizontalCoords, DisplayFormat)` — the horizontal-frame `ResultField`s for a single-Moment card, gated by each tab's card toggle. Widget-side twin of the kernel's `horizontalExportRows`. |
| `house_fields.dart` | `houseResultFields(housePos, format)` — the House and House Pos card fields of the body tabs, with the House Pos tooltip. |
| `result_section.dart` | `ResultSection(title, subtitle, flagHex, fields)` + `sectionsToExportRows` — a card's worth of a Result, and its projection into `ExportRow`s. A tab builds its sections once and uses them for *both* encodings (cards and CSV/series columns/quantity chips), so a label or formatter has one home. Adopted by the five tabs that had bespoke unshared field lists and had drifted (swe-dashboard/91: `datesSections`, `eclipseSections`, `diffSections`, `phenomenaSections`, `heliacalSections`); the other tabs already shared a label source of their own (`coordLabels()`, `coordResultToFields`, math's card→export map). |
| `result_card_grid.dart` | `ResultCardGrid<T>` (`.outcome` / `.items` / `.cards`) + `resultGridColumns`, `resultCardWidth` — the card-mode counterpart to `SeriesView`: the one responsive grid every card tab renders into (swe-dashboard/92). Owns the `CalcOutcome` switch, the error text, the per-tab empty message, the breakpoints (`> 1200` → 3 cols, `> 600` → 2, capped by `maxColumns`), and the `SingleChildScrollView` + `Wrap` chrome — so the CLAUDE.md zoom rules are honoured in one place instead of fourteen. `cardOverlay(index)` is the top-right ✕ slot the six selectable-body tabs use; `footer` is the full-width card below the grid (Houses' Angles). Heliacal and Rise/Set stay grouped (per-target Wraps under a heading, their own breakpoints) and call `resultCardWidth` only. |
| `series_grid.dart` | `SeriesGrid` — renders a `SeriesTable`. Moment column + one column per quantity; an `Error` column appears only when some step failed, and errored rows show `—` in the quantity cells. Sticky Moment column deliberately deferred. |
| `series_view.dart` | `SeriesView(tabId, steps)` — picker over grid, wired to `seriesSettingsProvider`. Renders each step's Moment itself (`formatJdDateTime` over `clockViewProvider`/`sweProvider`): one app-wide policy, not eleven identical tab lambdas. The one widget a tab drops in. Labels a one-row preview as such and disables its export (ADR-0004). Shrink-wraps (`MainAxisSize.min`, no flex child): `AppShell.body` is a `SingleChildScrollView`, so tab content is laid out under unbounded height and an `Expanded` here throws. |
| `launch_link.dart` | `LaunchLink({label, url, subtitle, icon})` — a labelled link that opens outside the app. |
| `other_versions_card.dart` | `OtherVersionsCard` + the download and store URLs — points at the builds for other platforms; iOS and macOS builds leave out Android and Google Play (App Review). On the About tab everywhere, and in `ephe_manager/web_notice.dart`, which replaces the Ephemeris Manager's Files and Add Star pages on web. |

### Wiring a tab into series mode

The Planets tab is the worked example (swe-dashboard/51); Other Bodies and
Stars were rolled out in swe-dashboard/53; Phenomena, Nodes/Apsides,
Planetocentric, and Differential in swe-dashboard/54; Houses, Ayanamsa, and
Dates in swe-dashboard/55 — all eligible tabs now have series mode. Ayanamsa's
lifted compute varies the engine config per mode, so it takes the
`WithOverrides` pair (`_ayanamsaCompute` gets `baseGlobals` and `reconfigure`).
Dates ignores the override JD in series mode (the Context Moment is the series
start). Since swe-dashboard/84 the wiring is three lines in three places:

1. **Lift the compute binding** out of the single-Moment provider into a
   `_xCompute(ref)` returning `T Function(Ephemeris, Moment)`, so both modes
   run the identical calculation. Watch only the Context fields it uses
   (`ContextBarState.observer`, or a `.select` record): watching the whole
   Context lets a display-only edit discard a finished series. Add the tab to
   `test/series_display_edits_test.dart`, which checks this.
2. **Add `xSeriesProvider`** — one call to `seriesSteps(ref, AppTab.x.name,
   compute: () => _xCompute(ref))` (or `seriesStepsWithOverrides`), which is
   the kernel's, in `run_tab_calc.dart`. It owns the run/preview decision
   (ADR-0004), the enabled gate (recompute is synchronous; a series behind a switched-off
   toggle would tax every Context change) and the run. `compute` is a factory
   so a disabled series subscribes to nothing but its settings. The provider
   yields the tab's **typed** result per step, not `ExportRow`s.
3. **Drop in `SeriesBar(tabId: AppTab.x.name)`** above the results divider, and
   **branch the results body** on
   `seriesSettingsProvider(...).select((s) => s.enabled)`, projecting each step
   through the tab's existing `xToExportRows` with `CalcOutcome.map` and handing
   the result to `SeriesView`. That `map` fold is the only per-tab line left:
   `SeriesView` takes `(tabId, steps)` and resolves everything else — including
   the Moment column's label, which is one app-wide policy over `clockView` and
   `sweProvider`, not a tab's choice.

## Test files (ephemeris related)

| File | Tests |
|------|-------|
| `test/rust_eph_test.dart` | RustEph: every calculation family, reconfigure, sidereal/topocentric config |
| `test/ephemeris_runner_test.dart` | EphemerisRunner: apply configures engine, skips on unchanged globals, numeric accuracy |
| `test/layout_invariants_test.dart` | Overflow/zoom sweep: 18 surfaces x 3 viewports x 5 text scales. No golden images exist — see CLAUDE.md "Layout Tests" |

## Tab registry (lib/layout/)

| File | Key types | Role |
|------|-----------|------|
| `tab_definitions.dart` | `AppTab` | Enum: label, icon, hasFlags, isMore. Identity for persistence. |
| `tab_descriptor.dart` | `TabDescriptor` | Runtime wiring: content builder, flagBarTrailing, `settings` (what a tab reset covers). Delegates label/icon/hasFlags to AppTab. |
| `tab_registry.dart` | `tabRegistry`, `tabDescriptorMap` | Ordered list + lookup map. Single source of truth for tab ordering and wiring. Only file that imports tab widgets/providers. |

The shell (`app_shell.dart`) iterates the registry — no tab-specific imports,
no switch statements. Format-toggle trailing widgets (planets, houses,
otherBodies, planetocentric) are `ConsumerWidget`s in their respective tab files.
`test/tab_registry_test.dart` enforces completeness (every AppTab has a descriptor).

## Tabs (lib/tabs/)

17 reactive tab directories, each with `*_tab.dart` (UI) + `*_provider.dart`
(state/calc): planets, houses, ayanamsa, dates, nodes_apsides, stars,
coordinates, phenomena, rise_set, crossings, heliacal, eclipses, differential,
planetocentric, math, config, plus ephemeris_manager (widget, not a tab
directory). The reactive tabs are pure projections of the Context (ADR-0001).

## JPL Horizons (lib/core/horizons/, lib/tabs/jpl_horizons/)

A remote-query tab, **not** a reactive projection — request/response with an
explicit Run button (ADR-0003). HTTP is confined to the core seam (dio behind a
Provider), mirroring the SIMBAD/downloader discipline; the tab imports no
`package:dio`.

| File | Key types | Role |
|------|-----------|------|
| `core/horizons/horizons_types.dart` | `EphemType`, `RefPlane`, `OutUnits`, `VectorTable`, … + `horizonsApiEndpoint` | Fixed-vocabulary enums, each carrying its exact `wire` token (verified against the Horizons API doc). |
| `core/horizons/observer_quantities.dart` | `ObserverQuantity`, `observerQuantities`, `catalogedQuantityCodes` | Verbatim OBSERVER quantity table (codes 1–49) from the manual; drives the quantities checkbox grid. |
| `core/horizons/horizons_bodies.dart` | `HorizonsBody`, `horizonsBodyGroups`, `horizonsBodies` | Curated COMMAND-target catalogue for the body picker (majors bare-id, barycenters, minors as `<mpc>;` reusing `BodyCatalog.namedAsteroids`). One target per request — a picker, not a Context map. |
| `core/horizons/horizons_request.dart` | `HorizonsRequest`, sealed `ObserverCenter`/`HorizonsTimeSpec`/`EphemOptions`, `CommonOutput` | The typed query. The `EphemOptions` variant *is* the ephemeris type. `toQueryParameters()` (values single-quoted, `format` bare) + `requestUrl()` (`%20`/`%27` encoded) + `rawOverrides` escape hatch. |
| `core/horizons/horizons_response.dart` | sealed `HorizonsResponse` (`HorizonsTable`/`HorizonsDisambiguation`/`HorizonsSpk`/`HorizonsApiError`), `HorizonsException` | Result taxonomy. Transport death throws; everything Horizons reports is a value. |
| `core/horizons/horizons_client.dart` | `queryHorizons`, pure `parseHorizonsBody`, `parseEphemerisTable`, `horizonsDioProvider`, `horizonsCacheKey`, `HorizonsCache`+provider | The seam. `queryHorizons` uses `validateStatus:(_)=>true` so 4xx bodies parse instead of throwing. `parseEphemerisTable` extracts the `$$SOE`/`$$EOE` CSV block into `ParsedEphemeris`. Cache keyed by sha256 of the normalized query. |
| `tabs/jpl_horizons/horizons_draft.dart` | `HorizonsDraft`, `CenterMode`, `TimeMode` | Flat editable UI state; `build()` assembles the request, `loadedFrom(ctx)` pre-fills Moment (JD→single-epoch TLIST) + location (topocentric SITE_COORD). |
| `tabs/jpl_horizons/horizons_tab_providers.dart` | `HorizonsTabState`, `HorizonsTabNotifier`, `horizonsTabProvider` | Holds draft + last result + Run (cache-first; only transport failure sets `transportError`). |
| `tabs/jpl_horizons/jpl_horizons_tab.dart` | `JplHorizonsTab` | Two-pane console (Row >900px, stacked below). Ephem-type chips gate per-type controls (OBSERVER incl. output filters ELEV_CUT/AIRMASS/SOLAR_ELONG/…; VECTORS labels+Δt; ELEMENTS labels+TP_TYPE; APPROACH CA_TABLE_TYPE — the rest via raw overrides); the target field has a "Bodies" popup picker (`horizonsBodyGroups`); response pane renders a parsed table with a Table/Raw toggle + CSV export (`ExportService.matrixToCsv`/`saveText`) / api-error / disambiguation chips / SPK save-`.bsp` button (`ExportService.saveBytes`). |
