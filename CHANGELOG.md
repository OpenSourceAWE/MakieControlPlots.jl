# CHANGELOG

## Unreleased

### Added
- `savefig(p, filename)` writes a plot to a file without showing it, so scripts and
  headless runs can save plots without opening a window or an image viewer. It is also
  available in `MakieControlPlotsClient`.

## v0.1.31 23-12-2026

### Added
- The package `MakieControlPlotsClient` in `lib/MakieControlPlotsClient`: the plot
  functions, executed in a separate Julia process. Makie is not loaded in the process of
  the user, which avoids the invalidation of precompiled code, e.g. of ModelingToolkit.
  `callbacks`, `checkboxes` and `bode_plot` are not supported yet. `bin/run_client` starts
  Julia with it and defines `menu()`, which runs the examples with the client.
  `bin/install -i` offers to add the alias `jl2` for this script.
- Julia 1.14 support: the compat entries allow it, `Manifest-v1.14.toml.default` holds the
  tested package versions, and CI tests it with its release candidate until 1.14.0 is
  released. The package versions are those for Julia 1.13, except Setfield 1.1.2, because
  Setfield 1.2.0 does not allow Julia 1.14.
- `bin/install -i` and `bin/update_default_manifests` use the juliaup channel `1.14+opt` if
  the plain channel `1.14` is not installed; this holds for the other versions, too.

### Fixed
- The example `plot2d-seg.jl` with `SAVE = true`: it used `plt`, which does not exist.
- The CI job `install` failed after each patch release of Julia, because its check of the
  manifest included the standard libraries. It now compares only the packages from the
  registry.

### Removed
- Julia 1.12 is no longer supported: the compat entries are `1.13, 1.14`,
  `Manifest-v1.12.toml.default` is removed, and CI no longer tests it.

## v0.1.30 07-12-2026

### Added
- The keyword `checkboxes` of `plotx`: a vector of `(name, checked, f)` tuples that
  adds checkboxes below the user buttons at the right side of the window. A click
  calls `f(state)` with the new state; `f` can call `plotx` again with the same `fig`
  name to show the plot for that state. An optional fourth element `slow=true`
  shows an hourglass mouse cursor while `f` runs.

## v0.1.29 07-12-2026

### Added
- The keyword `yticks` of `plotx`: the y ticks per channel, one entry per channel,
  `nothing` or any value of Makie's `Axis.yticks`, e.g. labels for the states of a
  channel: `yticks=[nothing, ([0, 1], ["swell", "wind sea"])]`. It is kept in the
  `PlotX` struct, so `display`, `save` and `load` keep it.

### Changed
- A user button of `callbacks` that redraws its window keeps the x range the user
  had zoomed or panned to. On a time axis the range is kept as clock times, so it
  also fits a new plot that starts at another time. Not applied if the user had not
  zoomed, if the new plot has no time axis where the old one had one (or the other
  way round), or if the range does not overlap the data of the new plot.

## v0.1.28 05-12-2026

### Added
- The function `plot_polars`: airfoil polars, Cl, Cd and Cm over the angle of attack
  in three panels side by side, e.g. to compare CFD results with measurements.
  Markers-only polars for measurements, open markers for points that did not
  converge, a note below the panels. New example `examples/polars.jl`.
- An optional fourth panel of `plot_polars`, the lift-to-drag ratio L/D (polar
  field `ld`, keyword `ld_lims`); four panels are shown in a 2×2 grid. New example
  `examples/polars_depower.jl`: CFD polars of a powered and a depowered kite wing.

### Changed
- `test/runtests.jl` activates the `test` environment itself, so
  `include("test/runtests.jl")` works in a REPL started with the main project.

## v0.1.27 05-12-2026

### Added
- The keyword `callbacks` of `plotx`: a vector of `(name, f)` tuples that adds a
  column of user buttons at the right side of the window; a click calls `f()`. A
  callback can call `plotx` again with the same `fig` name to show a different plot
  in the same window. An optional third element `slow=true` in the tuple shows an
  hourglass mouse cursor while the callback runs. New example `examples/callbacks.jl`.

### Fixed
- Saving a PNG/PDF and `plotx` no longer switch the Makie backend to GLMakie. Before,
  this undid the CairoMakie fallback on machines without OpenGL, and a backend chosen
  by the user, e.g. CairoMakie or WGLMakie, was replaced by GLMakie.
- Copying values to the clipboard in the value mode works on X11, macOS and Windows,
  and on Wayland without `wl-clipboard`; before, only `wl-copy` was used. The
  status line shows "copy failed" instead of "copied" if no clipboard tool works.

## v0.1.26 04-12-2026

### Added
- A "Panels" drop-down menu in the control row of `plotx` figures with two or more
  panels: picking a panel shows or hides it. The other panels fill the window, the
  zoomed x range is kept, and PNG/PDF exports contain only the shown panels.

## v0.1.25 02-12-2026

### Added
- Docstring of `bode_plot` with all keywords, e.g. that `from` and `to` are the
  exponents of the frequency in rad/s, also with `hz=true`.

### Changed
- The `title` of `bode_plot` may be a `LaTeXString` or a Makie `rich` text; it was
  converted to a plain `String` before.

## v0.1.24 01-12-2026

### Fixed
- `display` of a `PlotX` returned by `plotx` now keeps the `linestyle`; dashed lines
  no longer turn solid when the struct is displayed.

## v0.1.23 13-11-2026

### Added
- `plot` and `plotx` accept vectors of `Union{Float64, Nothing}`; `nothing` is
  replaced by `NaN` and drawn as a gap. New example `gaps.jl`.
- `plot` and `plotx` accept a vector of `DateTime` (or `Date`) as X. The x axis
  is labelled with clock times, `xlims` may be given as times, and the cursor
  readout and copied values show the time. New examples `time_axis.jl` and
  `plot_wind.jl` (one month of low-pass filtered wind speed).

### Fixed
- `savefig()` in a new session, before any plot was displayed, exported a plot
  of the precompile workload instead of failing with "no plot to save".
- `docs/basic.png` now shows the plot of the basic example in the README.

## v0.1.22 25-10-2026

### Added
- Default manifests `Manifest-v1.12.toml.default` and
  `Manifest-v1.13.toml.default` with the tested package versions.
- `bin/update_default_manifests`: updates all packages for each supported Julia
  version, runs the tests and, if they pass, commits the new default manifests.
- CI job that runs `bin/install` and then the tests with exactly the package
  versions of the default manifests, on Julia 1.12 and 1.13.

### Changed
- Supported Julia versions are now 1.12 and 1.13; Julia 1.11 is no longer
  supported. CI tests on 1.12 and 1.13.
- `bin/install` follows the repository scripts guideline of KiteUtils.jl: it
  checks the Julia version, updates the registry, copies the default manifest
  and `.JETLSConfig.toml.default`, and precompiles the package and the examples.
  `bin/install -i` offers an interactive installation for end users, and `-y`
  never prompts.
- `bin/run_julia` loads Revise only if it is available, then MakieControlPlots;
  a script name as first argument is run in the REPL, and a system image is used
  if one is provided.
- `bin/install`, `bin/run_julia` and `bin/update_default_manifests` print a help
  text with `-h` or `--help`.

### Fixed
- `bode_plot` with `ref_lines=true`: a phase that crossed -180° exactly at a
  frequency grid point was counted twice, so the gain margin line and label
  were drawn twice.

## v0.1.21 11-10-2026

### Fixed
- `plot2d` with several `fig` names: after closing the windows, a new call
  could show only one of the figures. GLMakie reuses the screens of closed
  windows, so the screen of one figure could be handed to another figure; it
  was then open, so the first figure was not rebuilt and its updates were drawn
  into a figure that was no longer displayed. Now `plot2d` rebuilds a figure if
  its screen is no longer registered for its `fig` name, without closing the
  screen, which belongs to the other figure.

## v0.1.20 07-10-2026

### Added
- `phase_offset` keyword to `bode_plot` [deg], added to the phase. `bode`
  unwraps the phase from the lowest frequency, so a loop with integrators or
  unstable poles can land a multiple of 360° away from the usual range;
  `phase_offset=-360` moves it back, so the margins are read at -180°.
- `ref_lines` keyword to `bode_plot`: dotted reference lines at 0 dB and
  -180°, a dashed vertical line at each gain crossover, and the phase and gain
  margins as solid black lines labelled with their values (`Pm` in degrees,
  `Gm` in dB, negative for a lower gain margin).
- `xticks` keyword to `bode_plot`, setting the frequency ticks of both axes.
- `ann` keyword to `plotx` now takes effect: one entry per channel, `nothing`,
  one `(x, y, text)` or a vector of them. A number `y` places the text at
  `(x, y)`; a pair `y = (y1, y2)` draws a solid black vertical line from `y1`
  to `y2`, e.g. to mark a margin, with the text right of its midpoint.
  Previously the keyword was accepted but ignored.
- `ylims` keyword to `plotx` now takes effect: one `(lo, hi)` pair, or
  `nothing` for automatic limits, per channel. Previously it was accepted but
  ignored.

### Fixed
- `plotx` with `xscale=:log10` failed when `xticks` was given as a
  `(values, labels)` pair: the log axis replaced the tick format, which Makie
  does not accept together with explicit labels.

## v0.1.19 22-09-2026

### Added
- `yerr` keyword to `plotx` — draws error bars, one entry per channel, on the
  same convention as `ylabels`: an error series the length of `X`, or
  `nothing` for a channel with no uncertainty to show. Unlike `linestyle` and
  `color` it is never broadcast across channels (a bare numeric vector is the
  *first* channel's errors), and within a multi-curve channel it applies to
  the first curve only. Persisted in `PlotX`, so a saved-and-reloaded plot
  keeps its error bars.
- `xlims` now actually takes effect in `plotx`: previously every panel's x
  range was silently clamped to the data range regardless of the `xlims`
  argument, leaving no room for a marker or an error bar sitting on the first
  or last sample.

### Fixed
- `plotx` axis and x-axis labels passed as a `LaTeXString` were stringified
  with `string`, which turns a `LaTeXString` into a plain `String` holding
  literal `$...$` text instead of typeset math — the same trap the twin-axis
  legend labels hit in v0.1.14. Non-string labels (a `Symbol`, a number) are
  still stringified as before.

## v0.1.18 05-09-2026

### Added
- `xticks` and `yticks` keywords to `plot2d`, forwarded through all methods
  (`AbstractVector`/`AbstractMatrix` position input, with or without
  segments) down to the underlying axis.

### Fixed
- On macOS, a `GLMakie.Screen` creation failure (no OpenGL context
  available) is now caught: the backend falls back to CairoMakie for the
  rest of the session instead of erroring out.

## v0.1.17 05-09-2026

### Added
- `yticks` keyword to the twin-axis `plot(X, Y1, Y2)` methods — a single
  number spaces ticks that many units apart, computed from each axis's own
  data range; a `(spec1, spec2)` tuple gives each axis its own spec
  independently (a step, an explicit tick collection, or `nothing` to leave
  that axis on Makie's automatic ticks). Persisted in `PlotX`, so a
  saved-and-reloaded plot keeps its tick spacing.

### Changed
- Twin-axis `plot(X, Y1, Y2)`: the secondary (right) y-axis no longer draws
  its own horizontal gridlines, since they don't align with the primary
  axis's gridlines and only added visual noise. The shared x-axis grid and
  the primary y-axis grid are unaffected.

## v0.1.16 23-08-2026

### Added
- `linestyle` keyword to `plotx` — one entry per channel, the same
  convention as `labels`/`ylabels`: a single style (e.g. `:dash`) applies to
  every curve in that channel, or a vector gives one style per curve in a
  multi-curve channel. `nothing` (the default, at either level) keeps
  Makie's solid line. Persisted in `PlotX`, so a saved-and-reloaded plot
  keeps its line styles.
- `color` keyword to `plotx` — same per-channel/per-curve convention as
  `linestyle`: a single color for the whole channel, or a vector giving one
  color per curve. A `nothing` curve entry, or a channel left out of the
  vector, keeps that curve on the default cycle. Render-only, like
  `disp`/`new_screen`/`output_folder`: not a persisted `PlotX` field, so a
  saved-and-reloaded plot redraws with the default cycle.
- `legend_position` now also accepts a vector, one corner (`:auto`, `:lt`,
  `:rt`, `:lb`, `:rb`) per channel, instead of only a single value applied
  to every channel. A bare symbol still applies to all channels as before.

## v0.1.15 20-08-2026

### Fixed
- `plot`/`plotx`: automatic legend placement and curve normalization broke
  on a `NaN` sample (the usual way to draw a gap in a curve). A single `NaN`
  reaching `extrema` poisoned `ymin`/`ymax`, so every corner tied at `Inf`
  and the legend always landed bottom-left regardless of the data, while
  normalizing a curve with any `NaN` turned the whole curve to `NaN`. Both
  computations now skip non-finite samples; a curve with nothing finite in
  it simply does not vote on the legend corner and normalizes to a flat 0.5.
- `savefig`/`save`: output file names containing `/` or `\` are now
  sanitized to `_` like spaces already were, so they can't be misread as
  path separators.

## v0.1.14 17-08-2026

### Fixed
- `plotx` twin y-axis legends rendered `LaTeXString` labels as literal
  `$...$` text instead of typeset math. The legend label collector was
  typed as `String[]`, which converted each pushed `LaTeXString` down to a
  plain `String` on insertion; it's now untyped so labels keep their
  original type through to the `Legend` call.

## v0.1.13 17-08-2026

### Added
- Twin y axes in a `plotx` channel: passing a two-element vector as a
  channel's `ylabels` entry draws that channel's last curve against a
  second y axis on the right, labeled by the second entry, and the earlier
  curves against the left one — the same left/right convention
  `plot(X, Y1, Y2)` already uses for `ylabels`. No new keyword argument, so
  `PlotX` structs keep round-tripping through `save`/`load` unchanged and
  existing calls render exactly as before. The right-hand axis label and
  tick labels take their curve's color, both axes are x-linked into the
  stack so they pan and zoom with it, and the channel gets a single legend
  spanning the curves on both axes. A channel with only one curve ignores
  the second label and stays single-axis.

## v0.1.12 28-07-2026

### Added
- `rowgap` keyword to `plotx` — controls the vertical gap, in pixels,
  between stacked subplots (default `18`, matching Makie's own
  `GridLayout` default, so existing calls render unchanged). Passed
  through `PlotX` save/load round-tripping like the other display
  keywords.

## v0.1.11 28-07-2026

### Fixed
- Legends drawn with a non-default `legendsize` kept a frame sized for the
  default: only `labelsize` was passed to Makie, and the patch, row gap,
  padding and patch-label gap come from theme constants that do not track it.
  With a small `legendsize` the 20 px color patch — not the glyphs — set the
  row pitch, so entries looked over-spaced inside an over-large box. That
  geometry now scales with `legendsize` in `plot`, `plotx` and `plotxy`, and
  in the row-height probe `plotx` uses to reserve space for legends, so small
  legends no longer over-reserve window height. Plots that do not override
  `legendsize` are unaffected: the scaling is anchored to the default of 16,
  which reproduces Makie's stock legend metrics exactly.

## v0.1.10 27-07-2026

### Fixed
- `plotx`: the extra window height reserved for legends could be assigned to
  the wrong channel. The legend-overflow probe used to pair legends with axes
  geometrically, but an `axislegend` sits flush with the top of its axis, so
  sub-pixel layout rounding could push it into the neighboring row's band —
  leaving one channel with two legends and another with none, and producing
  bogus growth. The `plotx` builder now reports each channel's legend
  (`nothing` where a channel has none) alongside its axes, so the pairing is
  correct by construction.

## v0.1.9 17-07-2026

### Added
- `plotxy(Xs::AbstractVector{<:AbstractVector}, Ys::AbstractVector{<:AbstractVector}; ...)` —
  plot multiple XY series in one plot. Each element of `Xs` and `Ys` is a
  separate series; the optional `legend` keyword provides per-series labels.
- `linestyle` keyword to `plotxy` — sets the line style (e.g. `:solid`,
  `:dash`, `:dot`). Accepts a single style for all series or a vector of
  styles, one per series.

### Fixed
- `plotx`: the aspect ratio of saved plots could be wrong

## v0.1.8 15-07-2026

### Fixed
- `plotx`: a channel's legend (e.g. many labeled lines, or a title/x-label
  competing for space) could extend past that channel's own axis line,
  overlapping the x-axis in the interactive window. The window now grows by
  exactly the amount needed to keep every legend within its axis panel,
  without padding channels that already fit.

### Added
- `examples/many_entries_with_title.jl` — a titled `plotx` channel with 1 to
  6 legend entries, used to exercise the fix above.
- `examples/show_example.jl` — loads and displays a saved `.jld2` plot from
  the `data/` folder.
- `CLAUDE.md` — guidance for AI coding agents working in this repository.

### Changed
- `bin/release`: now aborts if the working tree has uncommitted changes, or
  if the current branch has commits not yet pushed to its upstream, instead
  of only printing a warning.

## v0.1.7 12-07-2026

### Added
- `plotxy(X, Y; ..., aspect=nothing)` — pass `aspect=:equal` to give the X and
  Y axes equal scaling 

### Changed
- `PlotX` struct gained an `aspect` field 
- README: documented the new `aspect` parameter for `plotxy`.

## v0.1.6 05-07-2026

### Added
- `plot(Y::AbstractMatrix)` and `plot(X, Y::AbstractMatrix)` — each column of
  the matrix is plotted as a separate line. 
- Extended precompile workload — all plotting functions (`plot`, `plotx`,
  `plotxy`) are now exercised during precompilation, including GLMakie
  rendering paths (wrapped in `try`/`catch` for headless environments).
- Time-to-first-plot benchmark (`test/ttfp.jl`).
- Developer tooling: JET analysis script (`bin/jetls`),
  `.JETLSConfig.toml.default`, `.markdownlint.json`.

### Changed
- Type annotations added throughout (`xscale::Symbol`, `mode[]::Symbol`,
  `event.button::Makie.Mouse.Button`, etc.) to eliminate method-overwrite
  warnings from Julia's compiler.
- Exports in `MakieControlPlots.jl` sorted alphabetically.
- README: added full function signatures for the new `Matrix` methods.
- Cleaned up obsolete `plan.md` and `testing.md` files.

## v0.1.5 20-06-2026

### Added
- `wait_for_figures()` — blocks execution until all interactive figure windows
  have been closed by the user. Polls every 0.2 s to avoid busy-waiting.
- `install_examples(add_packages=true; overwrite=true)` — copies packaged
  example scripts to the current working directory and can install optional
  example dependencies (`ControlSystemsBase`, `LaTeXStrings`).
- Example script `examples/wait_for_figures.jl` demonstrating interactive
  figures that wait for user dismissal.
- `wait_for_figures` entry in the example menu.

### Changed
- README: updated install instructions from GitHub URL to registry package name
  (`pkg"add MakieControlPlots"`), added documentation for `close()` and
  `wait_for_figures()`.

### Internal
- Added `_LAST_FIG` and `_LAST_SCREEN` refs in `controls.jl` for tracking the
  most recently displayed figure and its screen.

## v0.1.4 19-06-2026

### Added
- `migrate_legacy_plotx_file(input_path; output_path=nothing)` — migrate old
  `.jld2` files to the current versioned format.
- `xticks` keyword parameter to `plot`, `plotx`, `plotxy`, and `Base.display`.
- `xscale` keyword parameter (`:identity`, `:log10`, `:log2`, `:ln`) to `plot`,
  `plotx`, `plotxy`, and `Base.display`.
- `label` keyword parameter to `plot` — adds a legend entry for single-line
  plots.
- `grid` keyword parameter to `plot`, `plotx`, `plotxy`, and `Base.display` —
  toggles grid line visibility.
- `LINE_WIDTH` constant — applied consistently to all line plots.
- `zoom` field to `Plot2DState` for proper plot rebuild detection when the
  zoom flag changes.

### Changed
- **`PlotX` save/load now uses a versioned Dict format** instead of raw struct
  serialization. Old `.jld2` files saved with v0.1.3 or earlier are still
  readable via `load()`, but `save()` writes the new format. Use
  `migrate_legacy_plotx_file(path)` to upgrade old files in-place.
- `PlotX` struct gained `xscale`, `grid`, `label`, and `xticks` fields. The
  Dict format ensures forwards/backwards compatibility for future field additions.
- Default `labelsize` and `legendsize` reduced from 20 to 16; `titlesize`
  reduced from 20 to 18.
- `plot2d` time annotation uses relative coordinates (`space=:relative`) when
  zoomed, preventing the label from drifting off-screen.

### Fixed
- XY plot window width increased from 576 to 640 px so the cursor coordinate
  label fits beside the buttons instead of wrapping to a second row.
- Label positions in `plot2d` — the time annotation is now anchored at a
  stable relative position `(0.02, 0.98)` when zoomed without explicit `xy`.
- Long status messages (e.g. save paths wider than cursor text) now
  temporarily collapse the button column via `colsize!` so the info label
  doesn't overflow/wrap.
- `GridLayoutBase` added as a direct dependency.

### Removed
- Unused `save_sample` variable in `controls.jl`.

## v0.1.3 18-06-2026

### Added
- `close(fig_name::String)` function — matches Matplotlib's `plt.close`:
  close a specific figure by name, or `close("all")` to close all figures.

### Fixed
- `plot2d` now correctly rebuilds the plot when the screen has been closed
  externally, preventing errors on subsequent display calls.

## v0.1.2 13-06-2026

### Added
- `legendsize` keyword parameter to `plot`, `plotx`, `plotxy`, and `Base.display`.
- `titlesize` keyword parameter to `plot`, `plotx`, `plotxy`, and `Base.display`.
- `labelsize` keyword parameter to `plot2d`, applied to axis labels and the
  time annotation text.
- Continuous integration workflow (`.github/workflows/CI.yml`).
- Comprehensive README with usage documentation, badges, and example screenshots.
- Documentation images for all example types.

### Changed
- `PlotX` struct now stores `legendsize::Int` and `titlesize::Int` fields for
  persistence across save/load cycles.
- Cleaned up test imports by hoisting common imports (`CairoMakie`, `Figure`,
  `Base.display`) to the top-level `@testset` block.

## v0.1.1 09-06-2026

### Added
- README with usage documentation.
- Test suite (`test/runtests.jl`).
- REUSE-compliant licensing (`REUSE.toml`, `LICENSES/`) and a top-level
  `LICENSE` for Julia registry AutoMerge.

### Changed
- Raised Makie compat: Makie 0.23/0.24, CairoMakie 0.14/0.15, GLMakie 0.12/0.13.
- Reordered the control buttons to Home, Zoom, Pan.
- Corrected the package UUID.

### Fixed
- Saving a plot (PNG/PDF buttons or `savefig`) now keeps the current zoom and
  pan, so the exported image matches what is shown on screen.
- Plot windows and exported images now use a 4:3 aspect ratio matching
  ControlPlots.jl. The default plot size is 640×480.
- Zoom and Home reset behavior.
- Automatic display in a new window.

## v0.1.0

### Added
- Initial release: `plot`, `plotx`, `plotxy`, `plot2d`, `save`/`load`,
  `savefig`, and `bode_plot` (via the ControlSystemsBase extension), with an
  interactive GLMakie window offering Home/Zoom/Pan controls and PNG/PDF export.
