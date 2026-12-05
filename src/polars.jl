const _POLAR_FIELDS = (:cl, :cd, :cm, :ld)
const _POLAR_YLABELS = [L"C_\mathrm{l}", L"C_\mathrm{d}", L"C_\mathrm{m}",
                        L"C_\mathrm{l}/C_\mathrm{d}"]
const _POLAR_LEGEND_POSITIONS = [:lt, :lt, :lb, :rb]
const _POLAR_MARKERS = (:circle, :rect, :utriangle, :diamond, :dtriangle, :star5)

"""
    plot_polars(polars...; title="", xlabel=L"\\alpha \\; [^\\circ]",
                ylabels=[L"C_\\mathrm{l}", L"C_\\mathrm{d}", L"C_\\mathrm{m}",
                         L"C_\\mathrm{l}/C_\\mathrm{d}"],
                xlims=nothing, cl_lims=nothing, cd_lims=nothing, cm_lims=nothing,
                ld_lims=nothing, note="", fig="polars",
                legend_position=[:lt, :lt, :lb, :rb],
                labelsize=18, legendsize=14, titlesize=18, grid=true,
                output_folder="output", disp=false, new_screen=true) -> PlotX

Plot airfoil polars side by side: the lift coefficient Cl, the drag coefficient Cd,
the pitching moment coefficient Cm and the lift-to-drag ratio L/D over the angle of
attack, one panel each, e.g. to compare CFD results with wind tunnel measurements.

Each polar is a `NamedTuple` with the vector `alpha` and any of the vectors `cl`, `cd`,
`cm` and `ld` (the lift-to-drag ratio, e.g. `ld = cl ./ cd`), all of the same length.
A polar is drawn in each panel for which it has data, and a panel is shown only if at
least one polar has data for it. The panels are shown in one row, except for four
panels, which are shown in a 2×2 grid. To show more than one
curve of the same polar in a panel, e.g. the pressure and friction drag, pass them as
extra polars with only `alpha` and `cd`.

Optional fields of a polar:
- `label`: the legend entry; polars without a label are not in the legend.
- `scatter`: `true` to draw only markers, e.g. for measurements (default `false`).
  Scatter polars are drawn in semi-transparent black with a different marker each,
  line polars in the colours of the default colour cycle.
- `markers`: `true` to draw markers on top of the line (default `false`).
- `converged`: a `Bool` vector; the points that did not converge are drawn as open
  markers, the others as filled markers. Implies `markers=true`.
- `color`, `marker`, `linestyle`: override the default style.

# Keywords
- `title`: the title above the panels.
- `xlabel`, `ylabels`: the axis labels; `ylabels` has one entry for Cl, Cd, Cm and L/D.
  Strings, `LaTeXString`s (e.g. `L"C_\\mathrm{L}"` for a 3D wing) and Makie `rich` texts work.
- `xlims`: the range of α of all panels; `cl_lims`, `cd_lims`, `cm_lims`, `ld_lims`:
  the y range of each panel, as `(min, max)` tuples. `nothing` for automatic limits.
- `note`: a line of text below the panels, e.g. remarks on points outside the axes.
- `legend_position`: the position of the legend in each panel (Cl, Cd, Cm, L/D), e.g.
  `:lt` for left top or `:rb` for right bottom.
- `fig`, `output_folder`, `disp`, `new_screen`, `labelsize`, `legendsize`,
  `titlesize`, `grid`: as for the other plot functions.

# Example
```julia
using MakieControlPlots

α = -4:2:16
measured = (alpha=α, cl=0.11 .* α, cd=0.008 .+ 0.0001 .* α .^ 2, label="experiment",
            scatter=true)
computed = (alpha=α, cl=0.105 .* α, cd=0.009 .+ 0.0001 .* α .^ 2,
            cm=0.001 .* α, label="CFD")
plot_polars(measured, computed; title="Polars", disp=true)
```
"""
function plot_polars(polars::NamedTuple...; title="", xlabel=L"\alpha \; [^\circ]",
                     ylabels=_POLAR_YLABELS, xlims=nothing, cl_lims=nothing,
                     cd_lims=nothing, cm_lims=nothing, ld_lims=nothing, note="",
                     fig="polars", legend_position=_POLAR_LEGEND_POSITIONS,
                     labelsize=18, legendsize=14,
                     titlesize=18, grid=true, output_folder="output", disp=false,
                     new_screen=true)
    isempty(polars) && error("plot_polars needs at least one polar")
    for p in polars
        haskey(p, :alpha) || error("each polar needs the field alpha")
        any(k -> haskey(p, k), _POLAR_FIELDS) ||
            error("each polar needs at least one of the fields cl, cd, cm and ld")
    end
    polar_vec = Any[polars...]  # concrete element types, JLD2 cannot load a UnionAll eltype
    ylims = (cl_lims, cd_lims, cm_lims, ld_lims)
    plotx_struct = PlotX(polar_vec, nothing, nothing, xlabel, ylabels, title,
                         labelsize, nothing, xlims, ylims, note, false, fig, 6,
                         labelsize, legend_position, legendsize, titlesize, :identity,
                         grid, "", nothing, nothing, nothing, nothing, nothing, nothing)
    if disp
        panels = [i for i in eachindex(_POLAR_FIELDS)
                  if any(p -> haskey(p, _POLAR_FIELDS[i]), polar_vec)]
        builder = function(layout)
            _polars_builder(layout, polar_vec, panels; title, xlabel, ylabels, xlims,
                            ylims, note, legend_position, labelsize, legendsize,
                            titlesize, grid)
        end
        nrows, ncols = _polar_grid(length(panels))
        height = 480 + 420 * (nrows - 1) + (isempty(note) ? 0 : 30)
        _show_interactive(builder; figsize=(500 * ncols, height),
                          fig_name=fig, output_folder, new_screen)
    end
    return plotx_struct
end

function _polars_builder(layout, polars, panels; title, xlabel, ylabels, xlims, ylims,
                         note, legend_position, labelsize, legendsize, titlesize, grid)
    nrows, ncols = _polar_grid(length(panels))
    row = 1
    if !isempty(string(title))
        Label(layout[row, 1:ncols], title; fontsize=titlesize, font=TITLE_FONT)
        row += 1
    end
    axes = [Axis(layout[row + (j - 1) ÷ ncols, mod1(j, ncols)]; xlabel,
                 ylabel=_polar_setting(ylabels, i, _POLAR_YLABELS),
                 xlabelsize=labelsize, ylabelsize=labelsize, xgridvisible=grid,
                 ygridvisible=grid) for (j, i) in enumerate(panels)]
    colors = Makie.wong_colors()
    n_line = 0
    n_scatter = 0
    for p in polars
        if get(p, :scatter, false)
            n_scatter += 1
            color = get(p, :color, (:black, 0.6))
            marker = get(p, :marker, _POLAR_MARKERS[mod1(n_scatter, length(_POLAR_MARKERS))])
        else
            n_line += 1
            color = get(p, :color, colors[mod1(n_line, length(colors))])
            marker = get(p, :marker, :circle)
        end
        for (ax, i) in zip(axes, panels)
            haskey(p, _POLAR_FIELDS[i]) || continue
            _draw_polar!(ax, p, p[_POLAR_FIELDS[i]], color, marker)
        end
    end
    for (j, (ax, i)) in enumerate(zip(axes, panels))
        isnothing(xlims) || xlims!(ax, xlims[1], xlims[2])
        lims = get(ylims, i, nothing)
        isnothing(lims) || ylims!(ax, lims[1], lims[2])
        if any(p -> haskey(p, _POLAR_FIELDS[i]) && haskey(p, :label), polars)
            pos = legend_position isa AbstractVector ?
                  _polar_setting(legend_position, i, _POLAR_LEGEND_POSITIONS) : legend_position
            axislegend(ax; position=pos, _legend_style(legendsize)...)
        end
    end
    if !isempty(note)
        Label(layout[row + nrows, 1:ncols], note; fontsize=0.8 * labelsize)
    end
    return (; axes)
end

# Rows and columns of the panel grid: one row, except for four panels (2×2).
_polar_grid(n) = n == 4 ? (2, 2) : (1, n)

# The setting of panel i; a vector with fewer entries (e.g. the three ylabels of a
# plot saved before the L/D panel existed) falls back to the default.
_polar_setting(v, i, defaults) = i <= length(v) ? v[i] : defaults[i]

function _draw_polar!(ax, p, y, color, marker)
    alpha = p.alpha
    label = get(p, :label, nothing)
    if get(p, :scatter, false)
        if haskey(p, :converged)
            _draw_converged!(ax, alpha, y, Bool.(p.converged), color, marker; label)
        else
            scatter!(ax, alpha, y; color, marker, markersize=9, label)
        end
        return
    end
    lines!(ax, alpha, y; color, linewidth=LINE_WIDTH,
           linestyle=get(p, :linestyle, nothing), label)
    if haskey(p, :converged)
        _draw_converged!(ax, alpha, y, Bool.(p.converged), color, marker)
    elseif get(p, :markers, false)
        scatter!(ax, alpha, y; color, marker, markersize=9)
    end
    return
end

# Filled markers for the converged points, open markers for the others. The
# label, if any, goes on the filled markers, so the legend shows a filled marker.
function _draw_converged!(ax, alpha, y, ok, color, marker; label=nothing)
    scatter!(ax, alpha[ok], y[ok]; color, marker, markersize=9, label)
    any(.!ok) && scatter!(ax, alpha[.!ok], y[.!ok]; color=:white, marker,
                          markersize=9, strokecolor=color, strokewidth=1.5)
    return
end
