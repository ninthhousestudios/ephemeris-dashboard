---
status: accepted
---

# A series is computed on request; until then its first row is live

**In series mode a tab shows the first row of the series, recomputed reactively
like any other Result. The full series is computed only when the user presses
Calculate.** Any change to what the series contains (Context, Flags, body
selections, step, row count, visible quantities) returns it to that one-row
preview. The table layout and the number format apply to the full series at once.

This narrows ADR-0001 to single-Moment Results. The reactive model assumed a
recompute is cheap enough to repeat on every edit, and a series is not:
configuring one takes many edits, and each paid for the whole table. Measured on
Planets with 7 bodies and 30 rows in a debug build, the engine took about 170 ms
and redrawing the table after hiding one quantity 400 to 900 ms with no engine
call at all. That is why the visible quantities count as part of the series here.

ADR-0001 rejected a Calculate trigger because it needs a staleness indicator.
This one does not: rows computed for other settings are never on screen.

## Considered options

- **Keep the old table, marked out of date** (rejected): a tab labels and formats
  its results with the live Flags, so held rows would be mislabelled. After a
  switch to equatorial, ecliptic longitudes would appear under "RA".
- **Run small series automatically** (rejected): whether an edit is applied would
  depend on a threshold the user cannot see.
- **Gate only the engine run** (rejected): the redraw is the larger cost.

## Consequences

- `_seriesSteps` in `run_tab_calc.dart` decides between the two. An evaluation
  that follows a new run request computes every row; any other one means an input
  changed, and computes the first. An input is therefore whatever the compute
  watches, and no tab declares anything.
- A provider the compute watches must not notify without a change, or a finished
  series falls back to its preview unasked.
- A series left on is not computed when its tab is opened or the app restarts.
- Export is unavailable from the preview.
- A run is still one synchronous pass, and drawing a large table still blocks the
  UI thread.
