# MakieControlPlots

[![CI](https://github.com/OpenSourceAWE/MakieControlPlots.jl/actions/workflows/CI.yml/badge.svg)](https://github.com/OpenSourceAWE/MakieControlPlots.jl/actions/workflows/CI.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

A reimplementation of the [ControlPlots.jl](https://github.com/aenarete/ControlPlots.jl)
API on top of [Makie](https://docs.makie.org), instead of Matplotlib/PyPlot.
The function names and keyword arguments match ControlPlots, so existing
scripts keep working, but the rendering, the interactive controls
and the display model are native Makie.

Interactive windows use `GLMakie`; headless export (e.g. on CI) falls back to
`CairoMakie`. No Python or Matplotlib installation is required.

For the original API and additional background, see the
[ControlPlots.jl documentation](https://github.com/aenarete/ControlPlots.jl#readme).

## Introduction

This package provides the following features:

- simple plots can be created with the `plot()` function
- the plots are interactive: buttons for pan and zoom, home and save are provided
- a value mode shows the values of the curves under the mouse and copies them
  to the clipboard
- plots can be saved in PNG or PDF format from the GUI
- an oscilloscope-like plot with multiple channels can be created
  with the `plotx()` function; its "Panels" drop-down menu shows or
  hides any of the channels
- `plotx()` can add your own buttons at the right side of the window, e.g. to switch
  between plots (keyword `callbacks`)
- `plot()` and `plotx()` accept `DateTime` values for the x axis and `nothing`
  values (shown as gaps) in the data
- an XY plot can be created with the `plotxy()` function
- the `plot2d` function can create fast animations of particle systems,
  connected with segments
- bode plots using the `bode_plot()` function
- airfoil polars (Cl, Cd and Cm over the angle of attack) using the
  `plot_polars()` function
- LaTeX can be used for the labels
- the parameters of the plot commands are stored in a struct and returned
- this struct can be displayed again or stored in a file and loaded; the
  labels etc. can be edited and a new plot can be displayed or exported

The goal of this package is to provide simple plots for control system
developers and students.

**The GUI:**

<p align="center"><img src="./docs/gui.png" width="400" /></p>

## Installation

```julia
using Pkg
pkg"add MakieControlPlots"
```

## Usage

### Basic example

```julia
using MakieControlPlots, LaTeXStrings

X = 0:0.1:2pi
Y = sin.(X)
p = plot(X, Y; xlabel=L"\alpha = [0..2\pi]", ylabel="sin", fig="basic")
```

A plot window like this should pop up:

<p align="center"><img src="./docs/basic.png" width="400" /></p>

The package `LaTeXStrings` is only required if you want to use LaTeX for any of
your labels like in the example above. You need to prefix LaTeX strings with the
letter `L`.

**Value mode:** click the button "⌖ Value" to switch the value mode on or off.
While it is on, a dotted crosshair follows the mouse, and each curve of the
panel under the mouse shows a red dot with its value at the x position of the
mouse (interpolated between the data points). A click (without dragging) copies
these values to the clipboard as a vector of points, e.g. `[(1.5, 0.997495)]`, and
the status text at the right of the control row shows `copied [...]`, or
`copy failed: [...]` if nothing could be copied. On Linux this needs a clipboard
tool: `wl-clipboard` on Wayland, `xclip` or `xsel` on X11. With a time axis, the
x values are copied as clock times.

You can now close the plot window.
You can re-display the plot by typing:

```julia
p
```

You can also save the plot under a name of your choice:

```julia
save("plot.jld2", p)
```

Restart Julia and load it with:

```julia
using MakieControlPlots
p = load("plot.jld2")
p
```

Full function signatures:

```julia
plot(X, Y::AbstractVector{<:Number}; xlabel="", ylabel="", title="",
     xlims=nothing, ylims=nothing, ann=nothing, scatter=false,
     fig="", ysize=nothing, xsize=nothing, labelsize=16,
     output_folder="output", disp=false, new_screen=true,
     titlesize=18, legendsize=16, xscale=:identity, grid=true,
     label="", xticks=nothing)
```

Plot a matrix — each column is plotted as a separate line:

```julia
plot(Y::AbstractMatrix{<:Number}; xlabel="", ylabel="", title="",
     labels=nothing, fig="", ysize=nothing, xsize=nothing,
     labelsize=16, output_folder="output", disp=false,
     new_screen=true, titlesize=18, legendsize=16,
     xscale=:identity, grid=true, xticks=nothing)

plot(X, Y::AbstractMatrix{<:Number}; xlabel="", ylabel="", title="",
     labels=nothing, xlims=nothing, ylims=nothing, ann=nothing,
     scatter=false, fig="", ysize=nothing, xsize=nothing,
     labelsize=16, legend_position=:auto, output_folder="output",
     disp=false, new_screen=true, legendsize=16, titlesize=18,
     xscale=:identity, grid=true, label="", xticks=nothing)
```

### Multi-channel plot

```julia
using MakieControlPlots

T = 0:0.1:2pi
X = sin.(T)
Y = cos.(T)
p = plotx(T, X, Y; ylabels=["sin","cos"], fig="multi-channel", title="Two channels")
```

<p align="center"><img src="./docs/multi-channel.png" width="400" /></p>

Full function signature:

```julia
plotx(X, Y...; xlabel="time [s]", ylabels=nothing, labels=nothing,
      xlims=nothing, ylims=nothing, ann=nothing, scatter=false, fig="",
      title="", ysize=nothing, xsize=nothing, labelsize=16,
      legend_position=:auto, output_folder="output", yzoom=1.0,
      disp=false, new_screen=true, legendsize=16, titlesize=18,
      xscale=:identity, grid=true, xticks=nothing, rowgap=18,
      linestyle=nothing, color=nothing, yerr=nothing, callbacks=nothing,
      yticks=nothing, checkboxes=nothing)
```

The optional parameter `ysize` can be used to change the size of the y-axis
labels. The optional parameter `yzoom` scales the vertical size of each channel.
The optional parameter `rowgap` sets the vertical gap, in pixels, between the
stacked subplots. The optional parameter `linestyle` sets a line style per
channel (one entry per `Y...` channel, the same convention as `labels`/
`ylabels`): a single style (e.g. `:dash`) applies to every curve in that
channel, or a vector gives one style per curve in a multi-curve channel.
The optional parameter `xlims` sets the x range shared by every channel;
without it the stack clamps to the data range, which leaves no room for a
marker or an error bar on the first or last sample.
The optional parameter `ylims` sets the y range per channel: a vector with one
`(lo, hi)` pair, or `nothing` for automatic limits, per channel, e.g.
`ylims=[(0, 2), nothing]`.
The optional parameter `yticks` sets the y ticks per channel: a vector with one
entry per channel, `nothing` for automatic ticks or any value of Makie's
`Axis.yticks`, e.g. positions with labels for a channel of states:
`yticks=[nothing, ([0, 1], ["swell", "wind sea"])]`. A twin channel applies it to
its left axis.
The optional parameter `ann` annotates channels, one entry per channel: `nothing`,
one `(x, y, text)` or a vector of them. A number `y` places the text at `(x, y)`;
a pair `y = (y1, y2)` draws a solid black vertical line from `y1` to `y2` at `x`,
e.g. to mark a margin, with the text right of its midpoint:
`ann=[nothing, (0.14, (0, 28.4), "±28.4°")]`.
With `xscale=:log10`, `xticks` may also be a `(values, labels)` pair, e.g.
`xticks=([0.01, 0.1, 1], ["0.01", "0.1", "1"])`.
The optional parameter `yerr` draws error bars, one entry per channel: an error
series the length of `X`, or `nothing` for a channel that has no uncertainty to
show. Unlike `linestyle` and `color` it is never broadcast across channels — a
bare numeric vector is the *first* channel's errors — and within a multi-curve
channel it applies to the first curve.

```julia
plotx(u_s, c1, delay; ylabels=["c1", "delay [s]"],
      yerr=[c1_std, delay_std], xlabel="depower [-]")
```
`nothing` (the default, at either level) keeps Makie's solid line.
`legend_position` (`:auto`, or one of `:lt`/`:rt`/`:lb`/`:rb`) can likewise be
a single corner applied to every channel, or a vector giving one corner (or
`:auto`) per channel. `color` follows the same one-entry-per-channel
convention as `linestyle`: a single color for the whole channel, or a vector
giving one color per curve — a `nothing` curve entry (or a channel left out
of the vector) keeps that curve on the default cycle, so only the curves that
need an explicit color have to name one.

### Buttons with callbacks

`plotx` accepts the optional keyword `callbacks`: a vector of `(name, f)`
tuples. Each tuple adds a button labeled `name` to a column at the right side
of the window, next to the top of the plots. The window is wider by that
column, so the plots keep their size. A click calls `f()`, a function without
arguments. An optional third element `slow` (default `false`), as in
`(name, f, true)`, shows an hourglass mouse cursor while `f` runs; use it for
callbacks that take a noticeable time.
To show a different plot in the same window, `f` calls `plotx` again with the
same `fig` name, `disp=true` and the same `callbacks`:

```julia
using MakieControlPlots

t = 0:0.02:10
n = length(t)
show1() = plotx(t, sin.(t), cos.(t); ylabels=["sin", "cos"],
                fig="callbacks", disp=true, callbacks=buttons)
show2() = plotx(t, rand(n), rand(n); ylabels=["rand 1", "rand 2"],
                fig="callbacks", disp=true, callbacks=buttons)
buttons = [("sin, cos", show1), ("rand, rand", show2)]
show1()
```

See `examples/callbacks.jl` for an example with three buttons.

The optional keyword `checkboxes` adds checkboxes below the buttons: a vector of
`(name, checked, f)` tuples, `checked` the state the checkbox is drawn with. A click
calls `f(state)` with the new state, a `Bool`; like a button callback, `f` can call
`plotx` again with the same `fig` name, `callbacks` and `checkboxes`, passing the
new state as `checked`. An optional fourth element `slow=true` shows an hourglass
mouse cursor while `f` runs:

```julia
double = false
function show()
    plotx(t, (double ? 2 : 1) .* sin.(t); ylabels=["sin"], fig="checkboxes",
          disp=true, checkboxes=[("double", double, s -> (global double = s; show()))])
end
show()
```
The window of that example after a click on its third button, "sin(2t), ramp":

<p align="center"><img src="./docs/callbacks.png" width="500" /></p>

Callbacks run in a separate task; clicks on the buttons of a window are
ignored while one of its callbacks is still running, and an error in a callback
is logged and shown in the status text. The buttons are not part of PNG/PDF
exports. If the user had zoomed or panned the x axis, the redrawn plot keeps that x
range (on a time axis as clock times), unless it does not overlap the data of the
new plot or the new plot has another kind of x axis (time or not). Limitations: the window gets the default size of the new plot (a
window size set by the user is not kept); `new_screen` must be `true` (the
default) to reuse the window; callbacks are not saved with `save`, so a
loaded plot is shown without them. `callbacks` has no equivalent in
ControlPlots.jl.

### n x m plot

You can put more than one time series in one or more of the vertically aligned
plots. This is useful for combining set value and actual value of a signal in
one plot.

```julia
using MakieControlPlots, LaTeXStrings

T = 0:0.1:2pi
Y1 = sin.(T)
Y2 = 0.2*sin.(2T)
Y = cos.(T)
p = plotx(T, [Y1, Y2], Y; ylabels=["sin","cos"], labels=[[L"Y_1", L"Y_2"]], 
         fig="multi-channel-dual", title="Multi-Channel Dual", titlesize=20, legendsize=18)
```

<p align="center"><img src="./docs/multi-channel-dual.png" width="400" /></p>

It is sufficient to pass one or more vectors of time series to `plotx`. In this
case the labels have to be a vector of vectors.

### Twin y-axis in a channel

Any channel can get a second y axis on the right by passing a two-element
vector as its `ylabels` entry — the same left/right convention
`plot(X, Y1, Y2)` uses. The channel's **last** curve is drawn against the right
axis, the earlier ones against the left axis:

```julia
using MakieControlPlots

T = 0:0.05:2pi
FORCE = 300 .+ 100*sin.(2T)
POS_Z = sin.(T)
VEL_Z = 5*cos.(T)
p = plotx(T, FORCE, [POS_Z, VEL_Z];
          ylabels=["force [N]", ["pos_z [m]", "vel_z [m/s]"]],
          labels=[nothing, ["pos_z", "vel_z"]],
          fig="multi-channel-twin", title="Twin y-axis in one channel",
          titlesize=20, legendsize=18)
```

<p align="center"><img src="./docs/multi-channel-twin.png" width="400" /></p>

The right-hand axis label and tick labels take the color of their curve. Both
axes of a twin channel share the stack's x axis, so they pan and zoom together,
and the channel gets a single legend covering the curves on both. A channel
with only one curve ignores the second entry and is labeled by the first.

Full function signature:

```julia
plotx(X, Y...; xlabel="time [s]", ylabels=nothing, labels=nothing,
      xlims=nothing, ylims=nothing, ann=nothing, scatter=false, fig="",
      title="", ysize=nothing, xsize=nothing, labelsize=16,
      legend_position=:auto, output_folder="output", yzoom=1.0,
      disp=false, new_screen=true, legendsize=16, titlesize=18,
      xscale=:identity, grid=true, xticks=nothing, rowgap=18,
      linestyle=nothing, color=nothing, yerr=nothing, callbacks=nothing,
      yticks=nothing, checkboxes=nothing)
```

### Gaps in the data

`plot` and `plotx` accept vectors whose elements are a number or `nothing`,
e.g. `Vector{Union{Float64, Nothing}}`, also as curves of a multi-curve
channel. Every `nothing` is replaced by `NaN` and shown as a gap in the line:

```julia
using MakieControlPlots

T = 0:0.1:2pi
X = Union{Float64, Nothing}[sin(t) for t in T]
Y = Union{Float64, Nothing}[cos(t) for t in T]
X[15:20] .= nothing
Y[40:45] .= nothing
p = plotx(T, X, Y; ylabels=["sin", "cos"], fig="gaps",
          title="Two channels with gaps")
```

### Time axis

`plot` and `plotx` accept a vector of `DateTime` (or `Date`) as `X`. The x axis
is then labelled with clock times or dates, depending on the visible range, and
the ticks fall on round times, also after zooming. `xlims` can be given as
`DateTime`s, and the cursor readout and the values copied in the value mode show
the time. With a time axis the default `xlabel` of `plotx` is `"time"` instead
of `"time [s]"`.

```julia
using Dates, MakieControlPlots, Random

# Low-pass filtered random wind speed for October 2026, one sample per hour
Random.seed!(42)
T = DateTime(2026, 10, 1):Hour(1):DateTime(2026, 11, 1)
raw = 15 .* rand(length(T))
alpha = 1 / (1 + 12.0)          # time constant of 12 hours
v = similar(raw)
v[1] = raw[1]
for i in 2:length(raw)
    v[i] = v[i-1] + alpha * (raw[i] - v[i-1])
end
v = 15 .* (v .- minimum(v)) ./ (maximum(v) - minimum(v))
p = plot(collect(T), v; xlabel="date", ylabel="wind speed [m/s]",
         title="Wind speed, October 2026", fig="wind")
```

Explicitly passed `xticks` are used as they are. `plotxy` does not support time
axes.

### XY plot

```julia
using MakieControlPlots

T = 0:0.05:2pi+0.1
X = sin.(T)
Y = cos.(3T)
p = plotxy(X, Y; xlabel="X", ylabel="Y", fig="xy")
```

<p align="center"><img src="./docs/xy-plot.png" width="400" /></p>

Full function signature:

```julia
plotxy(X, Y; xlabel="", ylabel="", title="", xlims=nothing,
       ylims=nothing, ann=nothing, scatter=false, fig="",
       ysize=nothing, xsize=nothing, labelsize=16,
       output_folder="output", disp=false, new_screen=true,
       titlesize=18, legendsize=16, xscale=:identity, grid=true, xticks=nothing,
       aspect=nothing, linestyle=nothing)
```

Pass `aspect=:equal` to give the X and Y axes equal scaling (matplotlib's
`ax.set_aspect("equal")`), useful for plotting paths where distances along X
and Y must look the same. The optional `linestyle` parameter sets the line
style of the curve, e.g. `linestyle=:dash`.

#### Multiple XY series in one plot

You can also pass a vector of `X` and a vector of `Y` series to plot several
XY curves in one plot:

```julia
using MakieControlPlots

T = 0:0.05:2pi+0.1
X = sin.(T)
Y1 = cos.(3T)
Y2 = cos.(4T)
p = plotxy([X, X], [Y1, Y2], fig="dual xy-plot", xlabel="X", ylabel="Y", title="XY plot",
           legend=["cos(3T)", "cos(4T)"], linestyle=[:solid, :dash], legendsize=16)
```

Full function signature:

```julia
plotxy(Xs::AbstractVector{<:AbstractVector}, Ys::AbstractVector{<:AbstractVector};
       xlabel="", ylabel="", title="", xlims=nothing,
       ylims=nothing, ann=nothing, scatter=false, fig="",
       ysize=nothing, xsize=nothing, labelsize=16,
       output_folder="output", disp=false, new_screen=true,
       titlesize=18, legendsize=16, xscale=:identity, grid=true, xticks=nothing,
       aspect=nothing, legend=nothing, linestyle=nothing)
```

The optional `legend` parameter takes a vector of labels, one per series.
The optional `linestyle` parameter can be a single line style applied to all
series, or a vector of line styles, one per series.

### n-in-one plot

You can plot multiple time series in one plot:

```julia
using MakieControlPlots

x   = 1.5*ones(11)
y   = 1:0.1:2
out = min.(x, y)
plot(1:11, [x, y, out]; labels=["input_a", "input_b", "output"],
     fig="2-in-one", legendsize=18)
```

<p align="center"><img src="./docs/2-in-one.png" width="400" /></p>

### Dual y-axis

```julia
using MakieControlPlots

T = 0:0.05:2pi+0.1
POS_Z = sin.(T)
VEL_Z = 5*cos.(T)
CTRL = 0.1*sign.(5*cos.(T))
p=plot(T, [POS_Z, CTRL], VEL_Z; 
       xlabel="time [s]", ylabels=["pos_z [m]", "vel_z [m/s]"], legendsize=16, labels=["pos_z", "ctrl", "vel_z"],
       fig="dual-y-axis-3", title="Dual y-axis, three plots", xticks=0:1:2pi+0.1, yticks=(0.25, 2))
```

<p align="center"><img src="./docs/dual-y-axis-3.png" width="400" /></p>

Full function signature:

```julia
plot(X, Y1::AbstractVector{<:AbstractVector}, Y2::AbstractVector{<:Number};
     xlabel="", ylabels=["", ""], title="", labels=["", ""],
     xlims=nothing, ylims=nothing, ann=nothing, scatter=false,
     fig="", ysize=nothing, xsize=nothing, labelsize=16,
     legend_position=:auto, output_folder="output", disp=false,
     new_screen=true, legendsize=16, titlesize=18, xscale=:identity,
     grid=true, label="", xticks=nothing, yticks=nothing)
```

The optional `yticks` parameter sets tick spacing on the dual axes: a single
number spaces ticks that many units apart, computed independently from each
axis's own data range, so `yticks=20` gives the left and right axes their own
0/20/40/... ranges rather than a shared one. A `(left, right)` tuple lets the
axes differ — each entry can be a step, an explicit tick collection/range, or
`nothing` to leave that axis on Makie's automatic ticks, e.g.
`yticks=(0.05, nothing)` sets a 0.05 spacing on the left axis only. The
right-hand axis never draws its own horizontal gridlines (they wouldn't align
with the left axis's), regardless of the `grid` setting.

### Bode plot

```julia
using ControlSystemsBase
using MakieControlPlots

P = tf([1.], [1., 1])
bode_plot(P; from=-2, to=2, title="Low pass filter")
```

<p align="center"><img src="./docs/bode.png" width="400" /></p>

Full function signature:

```julia
bode_plot(sys::Union{StateSpace, TransferFunction}; title="",
          from=-1, to=1, fig="", db=true, hz=true, bw=false,
          linestyle=:solid, show_title=true, fontsize=18,
          output_folder="output", disp=false, new_screen=true,
          phase_offset=0.0, ref_lines=false, xticks=nothing)
```

`phase_offset` [deg] is added to the phase. `bode` unwraps the phase starting from
the lowest frequency, so a loop with integrators or unstable poles can end up a
multiple of 360° away from the usual range; `phase_offset=-360` moves it back, so
that the margins are read at -180°. `ref_lines=true` draws dotted lines at 0 dB
and -180°, and a dashed vertical line where the magnitude drops below 0 dB (the gain
crossover), with the phase margin as a solid black line from -180° to the phase there, labelled
with its value, and the gain margin as a solid black line from 0 dB to the magnitude
at each -180° crossing of the phase, labelled with its value in dB (negative for a
lower gain margin). `xticks` sets the frequency ticks of both
axes, in Makie's format, e.g. `xticks=([0.01, 0.1, 1], ["0.01", "0.1", "1"])`.

For using this function you need to do `using ControlSystemsBase` first, because
this is a package extension.

### Airfoil polars

`plot_polars` shows Cl, Cd, Cm and L/D over the angle of attack side by side, e.g. to
compare CFD results with wind tunnel measurements. Each polar is a `NamedTuple` with
the vector `alpha` [°] and any of `cl`, `cd`, `cm` and `ld` (the lift-to-drag ratio,
e.g. `ld = cl ./ cd`); a panel is shown only if at least one polar has data for it.
Four panels are shown in a 2×2 grid, any other number in one row.

```julia
using MakieControlPlots

α = -4:2:16
measured = (alpha=α, cl=0.11 .* α, cd=0.008 .+ 0.0001 .* α .^ 2, label="experiment",
            scatter=true)
computed = (alpha=α, cl=0.105 .* α, cd=0.009 .+ 0.0001 .* α .^ 2,
            cm=0.001 .* α, label="CFD")
plot_polars(measured, computed; title="Polars", disp=true)
```

The example `examples/polars.jl` compares CFD results of the NACA0012 with the
measurements of Ladson (NASA TM-4074):

<p align="center"><img src="./docs/polars.png" width="700" /></p>

The example `examples/polars_depower.jl` compares the CFD polars of a powered and a
depowered kite wing, with the L/D ratio as a fourth panel in a 2×2 grid.

Full function signature:

```julia
plot_polars(polars...; title="", xlabel=L"\alpha \; [^\circ]",
            ylabels=[L"C_\mathrm{l}", L"C_\mathrm{d}", L"C_\mathrm{m}",
                     L"C_\mathrm{l}/C_\mathrm{d}"],
            xlims=nothing, cl_lims=nothing, cd_lims=nothing, cm_lims=nothing,
            ld_lims=nothing, note="", fig="polars",
            legend_position=[:lt, :lt, :lb, :rb],
            labelsize=18, legendsize=14, titlesize=18, grid=true,
            output_folder="output", disp=false, new_screen=true)
```

Optional fields of a polar: `label` (the legend entry), `scatter=true` (markers only,
for measurements, drawn in black with a different marker each), `markers=true`
(markers on the line), `converged` (a `Bool` vector; points that did not converge
are drawn as open markers) and `color`, `marker`, `linestyle`. To show the pressure
and friction drag as extra curves, pass them as extra polars with only `alpha` and
`cd`. `note` is a line of text below the panels.

### 2D video

A video-like display of a particle system (points, connected by lines) can be
created with `plot2d`:

```julia
using MakieControlPlots

x0 = 2.0
z0 = 0.0
for t in 0:0.1:5
    global x0, z0
    plot2d([[1,0,0], [x0,0,z0]], t; segments=1, fig="plot2d")
    x0 += 0.1; z0 += 0.1
    sleep(0.1)
end
```

When the function is called at `t=0` the line, dot and text objects are created.
Each time afterwards these objects are just moved/updated. Therefore the update
is very fast and you can achieve a high frame rate.

Full function signature:

```julia
plot2d(pos::AbstractVector, reltime::Real=0.0; zoom=true, front=false,
       segments::Integer=6, fig::String="", figsize=(6.4, 4.8),
       dpi=100, dz_zoom=1.5, dz=-5.0, dx=-16.0,
       xlim=nothing, ylim=nothing, xy=nothing, output_folder="output",
       new_screen=true, labelsize=20)
```

### 2D video with custom segments

You can create 2D animations with custom line segments between points:

```julia
using MakieControlPlots

for t in 0:0.05:5
    points = [
        [t, 0, 2.0],           # top
        [t-0.5, 0, 1.0],       # bottom left
        [t+0.5, 0, 1.0]        # bottom right
    ]
    segments = [
        [1, 2],  # top to bottom left
        [2, 3],  # bottom left to right
        [3, 1]   # bottom right to top
    ]
    plot2d(points, segments, t; zoom=false, xlim=(0, 5), ylim=(0, 3),
           fig="triangle")
    sleep(0.05)
end
```

The `segments` parameter defines which points should be connected by lines,
making it easy to create shapes and animations. Each segment is defined by a
pair of indices referring to points in the `points` array.

Full function signature:

```julia
plot2d(pos::AbstractVector,
        seg::AbstractVector{<:AbstractVector{<:Integer}},
        reltime::Real=0.0; zoom=true, front=false,
        segments::Integer=6, fig::String="", figsize=(6.4, 4.8),
        dpi=100, dz_zoom=1.5, dz=1.0, dx=1.0,
        xlim=nothing, ylim=nothing, xy=nothing, output_folder="output",
        new_screen=true, labelsize=20)
```

## Plotting in a separate process

Loading Makie invalidates much of the precompiled code of ModelingToolkit, so the first
build of a model can take about a minute longer. The package
[MakieControlPlotsClient](lib/MakieControlPlotsClient/README.md) in this repository offers
the same plot functions, but loads Makie in a separate Julia process.

## Running the examples

If you use the main branch of this package, you can do:
```bash
mkdir test
cd test
julia --project=.
```
and then in Julia:
```
]add MakieControlPlots#main
```

Then you can do:

```julia
using MakieControlPlots
MakieControlPlots.install_examples()
include("examples/menu.jl")
```

Select an example with the `<UP>`/`<DOWN>` keys and press `<ENTER>` to run it.

## Utility functions

### `close(fig_name)`

Close a figure window programmatically.

```julia
close("my_figure")   # close a specific figure by name
close("all")         # close all open figure windows
```

### `savefig(filename; output_folder="output")`

Save the most recently displayed plot to a file, keeping its current zoom and
pan. The format (PNG/PDF/...) is inferred from `filename`'s extension. A
`filename` without a directory is written under `output_folder`; spaces and
path separators (`/`, `\`) in the base name are replaced with `_`. Requires a
plot to have been displayed first (e.g. via `disp=true`, or by `display`ing
the returned struct), otherwise it errors.

```julia
using MakieControlPlots

X = 0:0.1:2pi
Y = sin.(X)
p = plot(X, Y; fig="my-plot", disp=true)
savefig("my-plot.png")
```

`savefig(p, filename; output_folder="output")` writes the plot `p` returned by
`plot`, `plotx`, `plotxy` or `plot_polars` without showing it, at its default
zoom, which suits scripts and headless runs:

```julia
p = plot(X, Y)               # not shown
savefig(p, "my-plot.png")
```

### `wait_for_figures()`

Block execution until all interactive figure windows have been closed by the
user. Polls every 0.2 s to avoid busy-waiting. Useful in scripts that open
figures and want to wait for the user to dismiss them before continuing.

```julia
using MakieControlPlots

X = 0:0.1:2pi
Y = sin.(X)

p1 = plot(X, Y; fig="plot-1", title="First plot")
display(p1)
p2 = plot(X, Y; fig="plot-2", title="Second plot")
display(p2)

# Wait until both figure windows are closed
wait_for_figures()
println("All figures closed.")
```

### `install_examples(add_packages=true; overwrite=true)`

Copy the package `examples/` scripts to a local `examples/` folder in your
current working directory. If `add_packages` is `true`, it also installs
`ControlSystemsBase` and `LaTeXStrings`, which are used by some examples.

