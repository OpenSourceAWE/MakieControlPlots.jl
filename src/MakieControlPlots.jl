module MakieControlPlots

using GLMakie
using CairoMakie
using Makie
using Makie: RGBAf
using GridLayoutBase
import JLD2
import InteractiveUtils
using Pkg
using Dates
using StaticArraysCore
using LaTeXStrings
import Base: close

export bode_plot, close, install_examples, load, migrate_legacy_plotx_file,
    plot, plot2d, plot_polars, plotx, plotxy, save, savefig, wait_for_figures

TITLE_FONT::String = "CMU Serif"
LINE_WIDTH::Float64 = 2

# Makie sizes a legend's *box* — the color patch, the gap between rows, the
# frame padding, the patch-to-label gap — from theme constants that do not
# track `labelsize`. Passing only `labelsize=legendsize` therefore shrinks the
# text while the frame stays put: with a small `legendsize` the 20 px patch,
# not the glyphs, sets the row pitch, so the entries look over-spaced inside an
# over-large box. Scale that geometry with the label size instead. The
# reference is the package's own default `legendsize` of 16 (not Makie's
# `labelsize` default of 14), so plots that don't override `legendsize` keep
# Makie's stock legend metrics exactly and render unchanged.
const _LEGEND_REF_SIZE = 16

function _legend_style(legendsize)
    s = legendsize / _LEGEND_REF_SIZE
    return (; labelsize     = legendsize,
              patchsize     = (20f0 * s, 20f0 * s),
              rowgap        = 3 * s,
              colgap        = 16 * s,
              padding       = (6f0 * s, 6f0 * s, 6f0 * s, 6f0 * s),
              patchlabelgap = 5 * s)
end

"""
    bode_plot(sys::Union{StateSpace, TransferFunction}; title="", from=-1, to=1,
              fig="", db=true, hz=true, bw=false, linestyle=:solid, show_title=true,
              fontsize=18, output_folder="output", disp=false, new_screen=true,
              phase_offset=0.0, ref_lines=false, xticks=nothing) -> BodePlot

Bode plot of the system `sys` of ControlSystemsBase: the magnitude above and the phase
below, on a common logarithmic frequency axis. This is a package extension: it needs
`using ControlSystemsBase` first.

The frequency response is computed at 1000 logarithmically spaced points. With
`disp=false` (the default) the plot is only returned as a `BodePlot`; it is shown by
`display(bp)` or, with `disp=true`, at once.

# Keywords
- `title`: the title above the magnitude plot, a `String`, a `LaTeXString` (e.g.
  `L"f_{c} = 0.5"`) or a Makie `rich` text; `show_title=false` hides it.
- `from`, `to`: the frequency range as the exponents of 10 of the frequency in
  **rad/s**, whatever `hz` is: `from=-2, to=2` is 0.01 to 100 rad/s. With `hz=true`
  the axis is labelled in Hz, so for the range `f1` to `f2` Hz use
  `from=log10(2π * f1), to=log10(2π * f2)`.
- `db`: the magnitude in dB (default) or as a plain number on a logarithmic axis.
- `hz`: the frequency axis in Hz (default) or in rad/s.
- `bw`: black line instead of the first colour of the default colour cycle.
- `linestyle`: the line style of both curves, e.g. `:dash`.
- `fontsize`: the size of the labels, the title and the text of the margins.
- `phase_offset`: an offset [deg] added to the phase. The phase is unwrapped from the
  lowest frequency, so with integrators or unstable poles it can end up a multiple of
  360° away from the usual range; `phase_offset=-360` moves it back.
- `ref_lines`: draw dotted lines at 0 dB and -180°, a dashed vertical line at each
  gain crossover (the magnitude drops below 0 dB), the phase margin P_m as a black
  line from -180° to the phase there, and the gain margin G_m as a black line from
  0 dB to the magnitude at each -180° crossing of the phase, both with their values
  (G_m is negative for a lower gain margin).
- `xticks`: the frequency ticks of both axes in Makie's format, e.g.
  `xticks=([0.01, 0.1, 1], ["0.01", "0.1", "1"])`; `nothing` for the automatic ticks.
- `fig`: the name of the figure, used for the window and for saving (default
  `"bode"`).
- `disp`: show the plot immediately.
- `output_folder`, `new_screen`: the folder for saving and whether the plot opens in a
  new window, as for the other plot functions.

# Example
```julia
using ControlSystemsBase, MakieControlPlots

P = tf([1.0], [1.0, 1.0])
bode_plot(P; from=-2, to=2, title="Low pass filter", disp=true)
```
"""
function bode_plot end

function _xscale_func(xscale::Symbol)
    if xscale == :log10
        return log10
    elseif xscale == :log2
        return log2
    elseif xscale == :ln
        return log
    else
        return identity
    end
end

function __init__()
    try
        GLMakie.activate!()
    catch err
        @warn "could not activate GLMakie" err
    end
end

mutable struct PlotX
    X
    Y
    labels
    xlabel
    ylabels
    title     # a String, a LaTeXString or a Makie rich text
    ysize::Int
    yzoom
    xlims
    ylims
    ann
    scatter::Bool
    fig::String
    type::Int
    xsize::Int
    legend_position
    legendsize::Int
    titlesize::Int
    xscale::Symbol
    grid::Bool
    label::String
    xticks
    aspect::Union{Nothing, Symbol}
    linestyle
    rowgap
    yticks
    yerr
end

# Serialization format version — bump when adding/removing fields
const _PLOTX_SERIAL_VERSION = 8

# ── Migration-safe save/load ────────────────────────────────────────────────
# Instead of raw struct serialization we use a versioned Dict.
# This ensures old .jld2 files can still be read by filling defaults for
# missing keys.
#
# Legacy files (v0.1.3 and earlier) saved the struct directly. JLD2 cannot
# reconstruct the new struct from old data, so we use JLD2.Upgrade with a
# custom rconvert to fill sensible defaults for newly added fields.

function save(filename::String, p::PlotX)
    data = Dict{Symbol, Any}(
        :__version__ => _PLOTX_SERIAL_VERSION,
        :X           => p.X,
        :Y           => p.Y,
        :labels      => p.labels,
        :xlabel      => p.xlabel,
        :ylabels     => p.ylabels,
        :title       => p.title,
        :ysize       => p.ysize,
        :yzoom       => p.yzoom,
        :xlims       => p.xlims,
        :ylims       => p.ylims,
        :ann         => p.ann,
        :scatter     => p.scatter,
        :fig         => p.fig,
        :type        => p.type,
        :xsize       => p.xsize,
        :legend_position => p.legend_position,
        :legendsize  => p.legendsize,
        :titlesize   => p.titlesize,
        :xscale      => p.xscale,
        :grid        => p.grid,
        :label       => p.label,
        :xticks      => p.xticks,
        :aspect      => p.aspect,
        :linestyle   => p.linestyle,
        :rowgap      => p.rowgap,
        :yticks      => p.yticks,
        :yerr        => p.yerr,
    )
    JLD2.save(filename, "plot", data)
end

"""
    JLD2.rconvert(::Type{PlotX}, nt::NamedTuple)

Used by `JLD2.Upgrade` to reconstruct a `PlotX` from legacy serialized data
when loading files saved by v0.1.3 or earlier.
"""
function JLD2.rconvert(::Type{PlotX}, nt::NamedTuple)
    return PlotX(
        get(nt, :X,                   nothing),
        get(nt, :Y,                   nothing),
        get(nt, :labels,              nothing),
        get(nt, :xlabel,              nothing),
        get(nt, :ylabels,             nothing),
        get(nt, :title,               ""),
        get(nt, :ysize,               16),
        get(nt, :yzoom,               nothing),
        get(nt, :xlims,               nothing),
        get(nt, :ylims,               nothing),
        get(nt, :ann,                 nothing),
        get(nt, :scatter,             false),
        get(nt, :fig,                 ""),
        get(nt, :type,                1),
        get(nt, :xsize,               16),
        get(nt, :legend_position,     :auto),
        get(nt, :legendsize,          16),
        get(nt, :titlesize,           18),
        get(nt, :xscale,              :identity),
        get(nt, :grid,                true),
        get(nt, :label,               ""),
        get(nt, :xticks,              nothing),
        get(nt, :aspect,              nothing),
        get(nt, :linestyle,           nothing),
        get(nt, :rowgap,              18),
        get(nt, :yticks,              nothing),
        get(nt, :yerr,                nothing),
    )
end

function load(filename::String)
    raw = JLD2.load(filename; typemap=Dict(
        "MakieControlPlots.PlotX" => JLD2.Upgrade(PlotX),
    ))["plot"]
    raw isa PlotX && return raw
    return _reconstruct_plotx(raw)
end

function _reconstruct_plotx(d::Dict)
    return PlotX(
        get(d, :X,                   nothing),
        get(d, :Y,                   nothing),
        get(d, :labels,              nothing),
        get(d, :xlabel,              nothing),
        get(d, :ylabels,             nothing),
        get(d, :title,               ""),
        get(d, :ysize,               16),
        get(d, :yzoom,               nothing),
        get(d, :xlims,               nothing),
        get(d, :ylims,               nothing),
        get(d, :ann,                 nothing),
        get(d, :scatter,             false),
        get(d, :fig,                 ""),
        get(d, :type,                1),
        get(d, :xsize,               16),
        get(d, :legend_position,     :auto),
        get(d, :legendsize,          16),
        get(d, :titlesize,           18),
        get(d, :xscale,              :identity),
        get(d, :grid,                true),
        get(d, :label,               ""),
        get(d, :xticks,              nothing),
        get(d, :aspect,              nothing),
        get(d, :linestyle,           nothing),
        get(d, :rowgap,              18),
        get(d, :yticks,              nothing),
        get(d, :yerr,                nothing),
    )
end

"""
    migrate_legacy_plotx_file(input_path; output_path=nothing)

Read a .jld2 file saved by an older version of MakieControlPlots (v0.1.3 or
earlier) and rewrite it in the current versioned Dict format.

If `output_path` is `nothing` (default) the file is updated in-place.
Returns `true` on success, `false` if the file is already up-to-date.
"""
function migrate_legacy_plotx_file(input_path::String; output_path=nothing)
    raw = JLD2.load(input_path; typemap=Dict(
        "MakieControlPlots.PlotX" => JLD2.Upgrade(PlotX),
    ))["plot"]
    raw isa Dict && return false   # already migrated
    dest = something(output_path, input_path)
    save(dest, raw)                # raw is a PlotX (from Upgrade or direct)
    return true
end

function _copy_files(relpath::String, files; overwrite::Bool=true)
    isdir(relpath) || mkdir(relpath)
    src_path = joinpath(@__DIR__, "..", relpath)
    for file in files
        src = joinpath(src_path, file)
        dst = joinpath(relpath, file)
        if abspath(src) == abspath(dst)
            continue
        end
        if overwrite || !isfile(dst)
            cp(src, dst; force=true)
        end
    end
    return nothing
end

function _copy_examples(; overwrite::Bool=true)
    src_path = joinpath(@__DIR__, "..", "examples")
    _copy_files("examples", readdir(src_path); overwrite)
end

"""
    install_examples(add_packages=true; overwrite=true)

Install example scripts into the current working directory.

This function copies the package's `examples` scripts to a local `examples`
folder. If `add_packages` is `true`, it also installs additional packages
required by some examples (`ControlSystemsBase`, `LaTeXStrings`). If
`overwrite` is `false`, existing files are kept.
"""
function install_examples(add_packages::Bool=true; overwrite::Bool=true)
    _copy_examples(; overwrite)
    if add_packages
        Pkg.add(["ControlSystemsBase", "LaTeXStrings"])
    end
    return nothing
end

include("controls.jl")
include("time_axis.jl")
include("plot.jl")
include("plotx.jl")
include("plotxy.jl")
include("plot2d.jl")
include("polars.jl")
include("precompile.jl")

function Base.display(p::PlotX; new_screen=true)
    if p.type == 1
        plot(p.X, p.Y; xlabel=p.xlabel, ylabel=p.ylabels, title=p.title,
             xlims=p.xlims, ylims=p.ylims, ann=p.ann, scatter=p.scatter,
             fig=p.fig, ysize=p.ysize, xsize=p.xsize, disp=true, new_screen,
             titlesize=p.titlesize, legendsize=p.legendsize,
             xscale=p.xscale, grid=p.grid, label=p.label, xticks=p.xticks)
    elseif p.type == 2
        plotx(p.X, p.Y...; xlabel=p.xlabel, ylabels=p.ylabels,
              title=p.title, labels=p.labels, xlims=p.xlims, ylims=p.ylims,
              ann=p.ann, scatter=p.scatter, fig=p.fig, ysize=p.ysize,
              xsize=p.xsize, legend_position=p.legend_position,
              yzoom=p.yzoom, legendsize=p.legendsize, disp=true, new_screen,
              titlesize=p.titlesize, xscale=p.xscale, grid=p.grid,
              xticks=p.xticks, rowgap=p.rowgap, yerr=p.yerr,
              linestyle=p.linestyle, yticks=p.yticks)
    elseif p.type == 3
        if p.X isa AbstractVector{<:AbstractVector}
            plotxy(p.X, p.Y; xlabel=p.xlabel, ylabel=p.ylabels, title=p.title,
                   xlims=p.xlims, ylims=p.ylims, ann=p.ann, scatter=p.scatter,
                   fig=p.fig, ysize=p.ysize, xsize=p.xsize, disp=true, new_screen,
                   titlesize=p.titlesize, legendsize=p.legendsize,
                   xscale=p.xscale, grid=p.grid, xticks=p.xticks, aspect=p.aspect,
                   legend=p.labels, linestyle=p.linestyle)
        else
            plotxy(p.X, p.Y; xlabel=p.xlabel, ylabel=p.ylabels, title=p.title,
                   xlims=p.xlims, ylims=p.ylims, ann=p.ann, scatter=p.scatter,
                   fig=p.fig, ysize=p.ysize, xsize=p.xsize, disp=true, new_screen,
                   titlesize=p.titlesize, legendsize=p.legendsize,
                   xscale=p.xscale, grid=p.grid, xticks=p.xticks, aspect=p.aspect,
                   linestyle=p.linestyle)
        end
    elseif p.type == 4
        plot(p.X, p.Y; xlabel=p.xlabel, ylabel=p.ylabels, title=p.title,
             labels=p.labels, xlims=p.xlims, ylims=p.ylims, ann=p.ann,
             scatter=p.scatter, fig=p.fig, ysize=p.ysize, xsize=p.xsize,
             legend_position=p.legend_position, legendsize=p.legendsize,
             disp=true, new_screen, titlesize=p.titlesize,
             xscale=p.xscale, grid=p.grid, label=p.label, xticks=p.xticks)
    elseif p.type == 5
        plot(p.X, p.Y[1], p.Y[2]; xlabel=p.xlabel, ylabels=p.ylabels,
             title=p.title, labels=p.labels, xlims=p.xlims, ylims=p.ylims,
             ann=p.ann, scatter=p.scatter, fig=p.fig, ysize=p.ysize,
             xsize=p.xsize, legend_position=p.legend_position,
             legendsize=p.legendsize, disp=true, new_screen,
             titlesize=p.titlesize, xscale=p.xscale, grid=p.grid,
             label=p.label, xticks=p.xticks, yticks=p.yticks)
    elseif p.type == 6
        plot_polars(p.X...; title=p.title, xlabel=p.xlabel, ylabels=p.ylabels,
                    xlims=p.xlims, cl_lims=p.ylims[1], cd_lims=p.ylims[2],
                    cm_lims=p.ylims[3], ld_lims=get(p.ylims, 4, nothing),
                    note=p.ann, fig=p.fig,
                    legend_position=p.legend_position, labelsize=p.ysize,
                    legendsize=p.legendsize, titlesize=p.titlesize, grid=p.grid,
                    disp=true, new_screen)
    end
    return nothing
end

end
