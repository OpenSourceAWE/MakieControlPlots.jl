# Code review of `src/`

- Date: 2026-12-05
- Package version: 0.1.26 (commit `ec2f059`)
- Scope: every file in `src/` (`MakieControlPlots.jl`, `controls.jl`, `plot.jl`,
  `plotx.jl`, `plotxy.jl`, `plot2d.jl`, `time_axis.jl`, `precompile.jl`).
  The `ext/` folder and the tests are not covered.

Severity levels:

- **High**: wrong behaviour that users will hit in normal use.
- **Medium**: wrong behaviour in less common cases, or a real performance or
  resource problem.
- **Low**: an inconsistency, a cosmetic defect, or an unused parameter.
- **Nit**: style or maintainability only.

Each finding gives the location, the problem, and a suggested fix. Findings
marked *verified* were checked by running code. The other findings come from
reading the code.

## Summary

The code is in good shape. The builder pattern from `CLAUDE.md` is applied
consistently: every displayed figure and every export calls the same builder
closure. The comments explain the non-obvious decisions well, for example
NaN handling in the legend placement and the legend pairing in
`_predict_row1_deficit`. The versioned save/load format is careful about
backward compatibility.

The main problems are:

1. Several functions always switch the global Makie backend back to GLMakie.
   This undoes the CairoMakie fallback on machines without OpenGL. It also
   overrides a backend that the user selected (finding 1, **fixed**).
2. "Copy value to clipboard" works only on Wayland, but it always reports
   success (finding 2, **fixed**).
3. Some fixes made in `plotx` were not applied to `plot` and `plotxy`:
   `(values, labels)` x ticks on log axes, and LaTeX legend labels
   (findings 3 and 4).
4. Each export of a `plot2d` figure adds listeners to the animation state
   that are never removed (finding 5).
5. The value inspector does O(N) work with new allocations on every mouse
   move, for every curve (finding 6).

## High

### 1. Backend is always reset to GLMakie

**Status: fixed** in [PR #26](https://github.com/OpenSourceAWE/MakieControlPlots.jl/pull/26).
The helper `_with_cairo` restores the previous backend in all three places.

Locations: [controls.jl:598-607](../src/controls.jl#L598-L607) (`_export_figure`),
[plotx.jl:30-49](../src/plotx.jl#L30-L49) (`_legend_row_height_px`).

Both functions call `CairoMakie.activate!()` and then, in `finally`, call
`GLMakie.activate!()` without a condition. `_predict_row1_deficit`
([plotx.jl:73-103](../src/plotx.jl#L73-L103)) does this correctly: it saves
`Makie.current_backend()` and restores it.

Effects:

- **Headless fallback is lost.** `_display_figure` sets `_GL_UNAVAILABLE[] = true`,
  activates CairoMakie, and then calls `display(fig)` on every later plot.
  After one `savefig`, one PNG/PDF button click, or one `plotx(...; disp=true)`,
  GLMakie is active again. The next `display(fig)` then tries to open a GL
  window, which fails again.
- **The user's backend choice is lost.** A user who runs `CairoMakie.activate!()`
  or `WGLMakie.activate!()`, for example for inline plots in a notebook, is
  switched back to GLMakie by any export or `plotx` call.
  `_display_figure` checks `Makie.current_backend() === GLMakie`, so non-GL
  backends are meant to work.

Fix: add a helper that is used in all three places:

```julia
function _with_cairo(f)
    prev = Makie.current_backend()
    CairoMakie.activate!()
    try
        return f()
    finally
        prev === GLMakie && !_GL_UNAVAILABLE[] && GLMakie.activate!()
    end
end
```

### 2. Clipboard copy works only on Wayland and always reports success

**Status: fixed** in [PR #26](https://github.com/OpenSourceAWE/MakieControlPlots.jl/pull/26).
`wl-copy` is used on Wayland if installed, `InteractiveUtils.clipboard`
otherwise; a failed copy shows `copy failed` in the status line.

Locations: [controls.jl:49-58](../src/controls.jl#L49-L58),
[controls.jl:472-473](../src/controls.jl#L472-L473).

`_copy_clipboard` runs `wl-copy` only. On X11, macOS and Windows the call
fails and logs a warning. The status line still shows `copied [...]`.

Fix: try `wl-copy`, then `xclip -selection clipboard` or `xsel -b`, then
`pbcopy` (macOS), then `clip` (Windows). Another option is the `clipboard()`
function from `InteractiveUtils`, which already supports these platforms.
Return a `Bool`, and show `copy failed` in the status line on failure.

## Medium

### 3. `plot` and `plotxy` ignore `(values, labels)` x ticks on log10 axes

Locations: [plot.jl:92-97](../src/plot.jl#L92-L97), the same pattern at
plot.jl:145, 234, 252, 326 and 341, and
[plotxy.jl:52-57](../src/plotxy.jl#L52-L57) and 107.

`plotx` sets the custom `xtickformat` only when `!(xticks isa Tuple)`
([plotx.jl:287-291](../src/plotx.jl#L287-L291)). The comment there says that
Makie uses the labels of `(values, labels)` ticks only with its default
formatter. `plot` and `plotxy` do not have this guard, so explicit tick
labels on a log10 axis are replaced.

Fix: add the same guard. Better, use one axis-setup helper (see finding 16).

### 4. LaTeX labels lost in the multi-curve dual-axis `plot`

Location: [plot.jl:359](../src/plot.jl#L359).

`leg_labels = String[]` converts each `LaTeXString` label to a plain `String`
when it is pushed. The legend then shows the literal `$...$` text. `plotx`
documents this problem and uses an untyped vector
([plotx.jl:331-336](../src/plotx.jl#L331-L336)).

Fix: use `leg_labels = []` or `AbstractString[]`. Also use
`lbl = labels[i] isa AbstractString ? labels[i] : string(labels[i])`.

Related nit (*verified*): the comment on `_axis_label`
([plotx.jl:116-121](../src/plotx.jl#L116-L121)) says that `string` on a
`LaTeXString` returns a plain `String`. In fact, `string(L"\alpha")` returns
a `LaTeXString`. The real problem is conversion into a `Vector{String}`, as
described above. Correct the comment so that nobody adds needless
workarounds based on it.

### 5. Each `plot2d` export leaks listeners on the animation state

Locations: [plot2d.jl:210-225](../src/plot2d.jl#L210-L225),
[controls.jl:590-609](../src/controls.jl#L590-L609).

`_plot2d_build_axes!` registers `on(state.xlim)` and `on(state.ylim)`. It
also plots the shared observables `state.line_pts`, `state.scatter_pts`,
`state.segment_pts` and `state.label_pos`. A PNG/PDF click or `savefig()`
calls the builder again on a temporary figure. That figure is never released,
because the state observables still reference it. On every later animation
frame, `xlims!`, `ylims!` and the plot updates also run on all of these
discarded axes. Over a long animation with periodic exports, memory use and
frame time grow without limit.

Fix: in the export path, give the builder copies of the current values,
`Observable(state.xlim[])` and so on. Alternative: let the builder return
its `ObserverFunction`s, and call `off` on them in `_export_figure` after
saving.

### 6. The value inspector is O(lines² × N) on every mouse move

Locations: [controls.jl:13-37](../src/controls.jl#L13-L37),
[controls.jl:172-201](../src/controls.jl#L172-L201),
[controls.jl:398-410](../src/controls.jl#L398-L410).

On every mouse-move event in value mode, the code does this for each line:

- `_interp_line_y` allocates two `Vector{Float64}` copies of the whole curve.
  It sorts them again if they are not sorted.
- `_emptiest_side` scans every point of every line on the axis.

With a few curves of 10⁵ to 10⁶ samples, the window lags noticeably.

Fix: cache `xs`, `ys` (sorted) per line, and invalidate the cache with
`on(line[1])`. Use `searchsortedfirst` on the cached x values to limit
`_emptiest_side` to the points inside the x window of `radius`.

Related low issue: in a NaN gap of y, the interpolation returns NaN, and the
label shows `y=NaN`. Return `nothing` when `yi` is not finite.

### 7. Unnamed figures share one window

Locations: [controls.jl:647-674](../src/controls.jl#L647-L674),
[plot2d.jl:70](../src/plot2d.jl#L70).

`_SCREENS` uses `fig_name` as the key, and the default is `fig=""`. All
unnamed plots therefore go into the same window, even with `new_screen=true`.
`plot2d` with the default `fig=""` uses the same key. A `plot(...; disp=true)`
call between two `plot2d` frames takes over the `plot2d` window. `plot2d`
detects this (`screen_reused`) and rebuilds, so the two calls take the window
from each other.

Fix: check `requirements.md` and ControlPlots for the intended behaviour of
`fig=""`. If each unnamed plot should get its own window, give it a generated
key such as `"Figure $(n)"`. At minimum, use a separate key such as
`"plot2d"` for the default `plot2d` figure.

## Low

### 8. Log10 tick labels round to one decimal

Location: `xtickformat = xs -> [string(round(x, digits=1)) for x in xs]`, used
in every builder.

*Verified*: `round(0.001, digits=1) == 0.0`. On a log axis that starts below
0.05, all small ticks show `0.0`. Fix: use a significant-digits format, for
example `@sprintf("%.3g", x)`, or Makie's default log formatter.

### 9. `ann` and other keywords are ignored by the dual-axis `plot`

Locations: [plot.jl:207-289](../src/plot.jl#L207-L289),
[plot.jl:291-382](../src/plot.jl#L291-L382).

Both dual-axis methods accept `ann` and `label`, and store them in the
returned `PlotX`, but never draw them. The multi-curve method also ignores
`ylims` and `scatter`. The two-curve method applies `ylims` only in the
nested form `((lo1, hi1), (lo2, hi2))`. A plain `(lo, hi)` is ignored
silently. Fix: draw `ann` on `ax1`, apply the `ylims` handling to both
methods, and document the accepted shapes.

### 10. Legend with empty entries in the multi-curve dual-axis `plot`

Location: [plot.jl:357-376](../src/plot.jl#L357-L376).

With the default `labels=["", ""]` and three or more curves, all labels are
`""`. A legend box is still drawn, with line patches and no text. The
two-curve method falls back to `ylabels` in this case. Fix: drop entries with
empty labels, and draw no legend when none are left.

### 11. `yticks` tuple is ambiguous in the dual-axis `plot`

Locations: [plot.jl:241](../src/plot.jl#L241), [plot.jl:259](../src/plot.jl#L259).

`yticks isa Tuple` means "one entry per axis". Makie's own explicit tick
format `(values, labels)` is also a tuple. That value is therefore split:
the values go to the left axis and the labels to the right axis. Fix: accept
the per-axis form only as a 2-element tuple whose elements are each `nothing`,
a `Real`, or a tick specification, or document this restriction.

### 12. PNG/PDF buttons and `savefig()` export `plotx` at different sizes

Locations: [plotx.jl:463-472](../src/plotx.jl#L463-L472),
[controls.jl:527-536](../src/controls.jl#L527-L536).

After the legend-deficit padding, `_LAST_FIGSIZE[]` is reset to `size_px`, so
`savefig()` exports at the content size. The window's PNG/PDF buttons captured
`figsize = display_px` (the padded size) when `_add_controls!` ran, so their
exports are taller. The comment at plotx.jl:469 says that exports keep the
content size. That is true only for `savefig`. Fix: pass a separate
`export_size` to `_add_controls!`.

### 13. Read-only example files after `install_examples`

Location: [MakieControlPlots.jl:287-301](../src/MakieControlPlots.jl#L287-L301).

*Verified*: the files in the package depot have mode `-r--r--r--`. `cp` keeps
the mode, so the user's copied examples are read-only. Fix: call
`chmod(dst, filemode(dst) | 0o200)` after `cp`.

### 14. Other small issues

- `plot2d`: `dz_zoom` is accepted but not used
  ([plot2d.jl:37](../src/plot2d.jl#L37), [plot2d.jl:49](../src/plot2d.jl#L49)).
  If it is kept only for API compatibility, add a comment.
- `plot2d` zoom: the first frame uses the x range `(x_max-15, x_max+5)`, and
  later frames use `(x_min-5, x_max+5)`
  ([plot2d.jl:137-142](../src/plot2d.jl#L137-L142)). Check this against
  ControlPlots. It looks unintended.
- `plot2d` without `seg` and with more than `segments+1` points uses the fixed
  kite indices up to `s+5`. With `segments+2` to `segments+4` points this gives
  a `BoundsError` ([plot2d.jl:123-130](../src/plot2d.jl#L123-L130)).
- `_plot2d_build_axes!` types `labelsize::Int`. A `Float64` label size gives a
  `MethodError`. Use `Real`.
- `plot2d` returns `nothing`. `CLAUDE.md` says that every plotting function
  returns a `PlotX`. Either `plot2d` is a documented exception, or
  `CLAUDE.md` needs an update.
- `_xscale_func` maps unknown symbols (for example `:log`) to `identity`
  without a warning.
- `plot(X, Y)` sets `xlims!` to the data range by default. `plot(X, [Y])` does
  not, so Makie adds margins. With a single sample, `xlims!(a, a)` gets a zero
  width.
- Vectors that contain `missing` (common from CSV.jl and DataFrames) are not
  converted the way `nothing` is. The user gets a `MethodError`. `plotxy`
  also does not handle `nothing`.
- `savefig("dir/name.png")` does not create `dir`. It also does not sanitize
  the name the way `_output_path` does.
- With `new_screen=false`, or after the GL fallback, the window is not stored
  in `_SCREENS`. `close(name)` cannot close it, and `wait_for_figures()`
  returns at once.
- `_time_ticks` with steps of `Day(30)` or more rounds from the epoch, so the
  ticks are not on month starts. Spans of more than about 6 years give an
  unlimited number of yearly ticks.
- The status `Timer` in `_add_controls!` is not closed when its window closes.
  `_LAST_FIG` and `_LAST_SCREEN` keep closed figures in memory, and
  `_PLOT2D_STATES` is never cleared.
- An exception in a PNG/PDF button handler, for example a permission error, is
  printed to the REPL. No status message is shown in the window.
- `load` does not warn when a file's `__version__` is newer than
  `_PLOTX_SERIAL_VERSION`. Unknown fields are dropped silently.
- `Base.display(::PlotX)` does nothing for a `type` outside 1-5. An `error`
  would show corrupted files.

## Nits and maintainability

### 15. Unused imports

`StaticArraysCore` and `LaTeXStrings` are loaded in
[MakieControlPlots.jl:11-12](../src/MakieControlPlots.jl#L11-L12), but no file
in `src/` uses them. `Pkg` is loaded at startup only for `install_examples`.
Removing these imports reduces load time, if no extension or test needs them.

### 16. Duplicated axis setup

The same block (log10 tick format, `xticks`, `_time_axis!`, grid flags)
appears about 12 times in `plot.jl`, `plotx.jl` and `plotxy.jl`. Findings 3
and 8 exist because the copies diverged. Add one helper:

```julia
function _setup_xaxis!(ax; xscale, xticks, t0=nothing, grid=nothing)
```

Then call it everywhere.

### 17. Three copies of the `PlotX` field list

`save`, `JLD2.rconvert` and `_reconstruct_plotx` each list all 27 fields
with the same defaults. Every new field needs four edits, as `CLAUDE.md`
notes. Use one `const _PLOTX_DEFAULTS` table, and build `rconvert` and
`_reconstruct_plotx` from `fieldnames(PlotX)`. Then adding a field means
editing only the struct and the table.

The positional `PlotX(...)` constructor calls in `plot.jl` and `plotxy.jl`
end with long runs of `nothing`. They are easy to get wrong. A keyword
constructor (`Base.@kwdef`) would make them safer.

### 18. Duplicate helpers

`_linestyle_at` ([plotxy.jl:75](../src/plotxy.jl#L75)) and `_curve_linestyle`
([plotx.jl:135](../src/plotx.jl#L135)) do the same thing.
`isopen(s)::Bool ? false : true` in `wait_for_figures` is `!isopen(s)`.

### 19. Precompile workload

- The CairoMakie block calls the same `disp=false` functions a second time.
  These calls only build structs and do not depend on the backend, so they add
  no coverage.
- `plotx(...; disp=true)` is the most expensive path (legend measurement,
  deficit probe, panel menu), but the workload does not run it. `plot2d` and
  the `DateTime` time axis are not covered either. Adding them inside the
  existing `try` blocks would reduce time to first plot for `plotx`.
- The `disp=true` calls open real windows on a desktop during
  `Pkg.precompile`. This is a known trade-off and is acceptable.

## Suggested order of work

1. ~~Finding 1 (backend restore). This is a small change with a large effect.~~ Done.
2. ~~Finding 2 (clipboard on other platforms).~~ Done.
3. Findings 3, 8 and 16 together (one axis-setup helper).
4. Findings 4 and 5.
5. Finding 6, if users plot long time series in value mode.
6. The remaining items as time permits.
