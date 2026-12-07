const _LAST_BUILDER = Ref{Any}(nothing)
const _LAST_FIGSIZE = Ref{Any}(nothing)
const _LAST_AXES = Ref{Any}(nothing)
const _LAST_FIG = Ref{Any}(nothing)
const _LAST_SCREEN = Ref{Any}(nothing)
# Set by `savefig(p, filename)`: the plot's builder and size go here, and no window opens.
const _EXPORT_SINK = Base.ScopedValues.ScopedValue{Union{Nothing,Ref{Any}}}(nothing)
const _SCREENS = Dict{String, Any}()
const _CONTROLS_HEIGHT = 40
# Gap between the plots and the column of user buttons of `callbacks`.
const _CALLBACK_COL_GAP = 12
const _DEFAULT_PLOTSIZE = (640, 480)
const _GL_UNAVAILABLE = Ref(false)

# Run `f()` with CairoMakie as the active backend, then restore the backend
# that was active before. GLMakie is not restored once it is known to be
# unusable (`_GL_UNAVAILABLE`), so the headless CairoMakie fallback survives
# exports and layout probes; a backend chosen by the user (e.g. WGLMakie)
# is restored as is.
function _with_cairo(f)
    prev = Makie.current_backend()
    prev === CairoMakie && return f()
    CairoMakie.activate!()
    try
        return f()
    finally
        if prev === GLMakie
            _GL_UNAVAILABLE[] || GLMakie.activate!()
        elseif prev isa Module
            prev.activate!()
        end
    end
end
# Figure names whose user callback is still running; clicks on their user
# buttons are ignored until it is done. Keyed by name rather than per figure,
# because a callback usually replaces the figure whose button started it.
const _CALLBACK_PENDING = Set{String}()
# The status text handler (`flash_status!` of `_add_controls!`) of the figure
# currently shown under each figure name. A callback that fails after its
# window was redrawn -- by the callback itself, or by hiding a panel while it
# ran -- reports through this, since the figure whose button started it is no
# longer shown.
const _STATUS_HANDLERS = Dict{String, Any}()
# The axes of the figure currently shown under each figure name; a callback
# compares them before and after it runs to see whether it redrew the window.
const _AXES_BY_NAME = Dict{String, Any}()

using Printf: @sprintf

_has_callbacks(callbacks) = !isnothing(callbacks) && !isempty(callbacks)

# A checkbox of the keyword `checkboxes` of `plotx`, shown in the column of the
# user buttons: the label `name`, the state `checked` it is drawn with, and `f`,
# called with the new state on a click.
# Gap in pixels between the user buttons and the checkboxes below them.
const _CHECKBOX_GAP = 16

struct _UserCheckbox
    name::String
    checked::Bool
    f::Any
    slow::Bool
end

# The user buttons of `callbacks` followed by the checkboxes of `checkboxes`, as
# one vector for the column right of the plots; `nothing` if there are none.
function _user_controls(callbacks, checkboxes)
    (isnothing(checkboxes) || isempty(checkboxes)) && return callbacks
    boxes = [_UserCheckbox(c[1], c[2], c[3], length(c) == 4 ? c[4] : false)
             for c in checkboxes]
    return isnothing(callbacks) ? Any[boxes...] : Any[callbacks..., boxes...]
end

# Width in pixels of the label of a user control at the standard button font
# size (12 px); a checkbox needs room for the box and a gap left of it.
_user_label_px(c) = c isa _UserCheckbox ? length(c.name) * 0.6 * 12 + 24 :
                                          length(c[1]) * 0.6 * 12

# Width of the user buttons of `callbacks`: all the same, wide enough for the
# longest label at the standard button font size (12 px).
_callback_btn_width(callbacks) =
    clamp(round(Int, maximum(_user_label_px, callbacks)) + 16, 60, 220)

# Extra window width for the column of user buttons right of the plots (0
# without `callbacks`), so that the plots keep their size.
_controls_width(callbacks=nothing) =
    _has_callbacks(callbacks) ? _callback_btn_width(callbacks) + _CALLBACK_COL_GAP : 0

# `callbacks` is `nothing` or a vector of `(name, f)` or `(name, f, slow)`
# tuples: `name` is the label of a button, `f` a function without arguments
# called on a click. With `slow=true` (default `false`) the mouse cursor is an
# hourglass while `f` runs.
function _check_callbacks(callbacks)
    isnothing(callbacks) && return nothing
    callbacks isa AbstractVector ||
        throw(ArgumentError("callbacks must be a vector of (name, function) or (name, function, slow) tuples"))
    for c in callbacks
        (c isa Tuple && length(c) in (2, 3)) ||
            throw(ArgumentError("each entry of callbacks must be a (name, function) or (name, function, slow) tuple, got $(repr(c))"))
        name, f = c
        (name isa AbstractString && !isempty(name)) ||
            throw(ArgumentError("the name of a callback must be a non-empty string, got $(repr(name))"))
        applicable(f) ||
            throw(ArgumentError("the callback of button \"$name\" must be callable without arguments"))
        (length(c) == 2 || c[3] isa Bool) ||
            throw(ArgumentError("the third element (slow) of callback \"$name\" must be a Bool, got $(repr(c[3]))"))
    end
    return nothing
end

# `checkboxes` is `nothing` or a vector of `(name, checked, f)` or
# `(name, checked, f, slow)` tuples: `name` is the label of a checkbox,
# `checked` its state when drawn, `f` a function called with the new state
# (a `Bool`) on a click. With `slow=true` (default `false`) the mouse cursor is
# an hourglass while `f` runs.
function _check_checkboxes(checkboxes)
    isnothing(checkboxes) && return nothing
    checkboxes isa AbstractVector ||
        throw(ArgumentError("checkboxes must be a vector of (name, checked, function) or (name, checked, function, slow) tuples"))
    for c in checkboxes
        (c isa Tuple && length(c) in (3, 4)) ||
            throw(ArgumentError("each entry of checkboxes must be a (name, checked, function) or (name, checked, function, slow) tuple, got $(repr(c))"))
        name, checked, f = c
        (name isa AbstractString && !isempty(name)) ||
            throw(ArgumentError("the name of a checkbox must be a non-empty string, got $(repr(name))"))
        checked isa Bool ||
            throw(ArgumentError("the state (checked) of checkbox \"$name\" must be a Bool, got $(repr(checked))"))
        applicable(f, true) ||
            throw(ArgumentError("the function of checkbox \"$name\" must take one argument, the new state"))
        (length(c) == 3 || c[4] isa Bool) ||
            throw(ArgumentError("the fourth element (slow) of checkbox \"$name\" must be a Bool, got $(repr(c[4]))"))
    end
    return nothing
end

_callback_slow(c) = length(c) == 3 ? c[3]::Bool : false

# An hourglass for the mouse cursor while a slow callback runs: GLFW has no
# standard "busy" cursor shape. `#` is black, `o` white, `s` sand, ` ` clear;
# each character is drawn as 2x2 pixels.
const _HOURGLASS_ART = [
    "################",
    "#oooooooooooooo#",
    "################",
    " #ssssssssssss# ",
    "  #ssssssssss#  ",
    "   #ssssssss#   ",
    "    #ssssss#    ",
    "     #ssss#     ",
    "     #osso#     ",
    "    #oossoo#    ",
    "   #oossssoo#   ",
    "  #oossssssoo#  ",
    " #ssssssssssss# ",
    "################",
    "#oooooooooooooo#",
    "################"]
const _BUSY_CURSOR = Ref{Any}(nothing)
# Names of the figures whose window shows the busy cursor.
const _BUSY_WINDOWS = Set{String}()

function _hourglass_image()
    colors = Dict(' ' => (0x00, 0x00, 0x00, 0x00), '#' => (0x00, 0x00, 0x00, 0xff),
                  'o' => (0xff, 0xff, 0xff, 0xff), 's' => (0xd9, 0xa4, 0x41, 0xff))
    n = length(_HOURGLASS_ART)
    img = Matrix{NTuple{4, UInt8}}(undef, 2n, 2n)
    for (r, row) in enumerate(_HOURGLASS_ART), (c, ch) in enumerate(row)
        img[2r-1:2r, 2c-1:2c] .= Ref(colors[ch])
    end
    return img
end

# The open GLMakie screen showing figure `fig`, or `nothing` without one
# (headless, CairoMakie fallback, window closed). Taken from the figure itself
# rather than from `_SCREENS`: a figure displayed with `new_screen=false` has a
# screen that is not registered there.
function _gl_screen(fig)
    screen = try
        Makie.getscreen(fig.scene, GLMakie)
    catch
        nothing
    end
    return (screen isa GLMakie.Screen && isopen(screen)) ? screen : nothing
end

# Shows the hourglass cursor in `screen` (`busy=true`) or the default cursor
# again. Best effort: a failure must not break the callback.
function _set_busy_cursor!(screen, busy::Bool)
    (screen isa GLMakie.Screen && isopen(screen)) || return nothing
    GLFW = GLMakie.GLFW
    try
        if busy
            if isnothing(_BUSY_CURSOR[])
                n = length(_HOURGLASS_ART)
                _BUSY_CURSOR[] = GLFW.CreateCursor(_hourglass_image(), (n, n))
            end
            GLFW.SetCursor(screen.glscreen, _BUSY_CURSOR[])
        else
            GLFW.SetCursor(screen.glscreen, nothing)
        end
    catch err
        @debug "could not set the mouse cursor" exception=err
    end
    return nothing
end

# The x range the user zoomed or panned the axes `axes` to, or `nothing` if
# they show their home range (the `xlims` of the plot). On a time axis the
# range is returned as `DateTime`s, so that it survives a redraw whose first
# sample, and hence `t0`, differs.
function _x_zoom(axes)
    isempty(axes) && return nothing
    ax = first(axes)
    home = ax.limits[][1]
    home isa Tuple || return nothing
    tl = ax.targetlimits[]
    lo, hi = tl.origin[1], tl.origin[1] + tl.widths[1]
    tol = 1e-6 * max(abs(home[2] - home[1]), eps())
    abs(lo - home[1]) <= tol && abs(hi - home[2]) <= tol && return nothing
    t0 = get(_TIME_ORIGINS, ax, nothing)
    return isnothing(t0) ? (lo, hi) : (_datetime(lo, t0), _datetime(hi, t0))
end

# Applies the x range `xr` of `_x_zoom` to the axes `axes`, keeping their y
# range. Skipped if the kind of axis changed (time or not) or if `xr` does not
# overlap the home range of the new plot, which then shows other data.
function _restore_x_zoom!(axes, xr)
    (isnothing(xr) || isempty(axes)) && return nothing
    ax = first(axes)
    t0 = get(_TIME_ORIGINS, ax, nothing)
    (xr[1] isa DateTime) == !isnothing(t0) || return nothing
    lo, hi = isnothing(t0) ? xr : (_seconds(xr[1], t0), _seconds(xr[2], t0))
    home = ax.limits[][1]
    home isa Tuple && (hi <= home[1] || lo >= home[2]) && return nothing
    for a in axes
        tl = a.targetlimits[]
        a.targetlimits[] = Makie.BBox(lo, hi, tl.origin[2], tl.origin[2] + tl.widths[2])
    end
    return nothing
end

# Calls the callback `f` of button `name` in figure `fig`, named `fig_name`. A
# callback usually redraws the figure whose button started it, which must not
# happen inside one of the figure's own event callbacks, so it runs in a task.
# Errors are logged and shown in the status text of the figure shown at that
# time (`flash_status!` is the originating figure's, used only if no figure is
# registered under `fig_name`) instead of killing the window.
# With `slow=true` the window shows an hourglass cursor while `f` runs. The
# screen is looked up before `f` runs: a redraw replaces `fig` but keeps its
# window, so the cursor is reset in the same window it was set in.
# If `f` redraws the window, the new plot keeps the x range the user had zoomed
# or panned the axes `axes` to (see `_restore_x_zoom!`).
function _run_callback(f, name, fig, fig_name, flash_status!; slow=false, axes=Any[])
    fig_name in _CALLBACK_PENDING && return nothing
    push!(_CALLBACK_PENDING, fig_name)
    screen = slow ? _gl_screen(fig) : nothing
    xr = _x_zoom(axes)
    @async try
        if !isnothing(screen)
            push!(_BUSY_WINDOWS, fig_name)
            _set_busy_cursor!(screen, true)
            # let the window system show the cursor before `f` may block
            yield()
        end
        f()
        new_axes = get(_AXES_BY_NAME, fig_name, axes)
        new_axes === axes || _restore_x_zoom!(new_axes, xr)
    catch err
        @error "callback of button \"$name\" failed" exception=(err, catch_backtrace())
        report! = get(_STATUS_HANDLERS, fig_name, flash_status!)
        report!("button \"$name\" failed: " * sprint(showerror, err))
    finally
        if !isnothing(screen)
            _set_busy_cursor!(screen, false)
            delete!(_BUSY_WINDOWS, fig_name)
        end
        delete!(_CALLBACK_PENDING, fig_name)
    end
    return nothing
end

# A checkbox `c` with its label at `pos` of the column of user buttons. A click
# while a callback of the window is still running leaves the box unchanged, as
# such clicks on user buttons are ignored, so the box always shows the state of
# the plot.
function _add_user_checkbox!(pos, c::_UserCheckbox, fontsize, fig, fig_name,
                             flash_status!, axes_list)
    row = GridLayout(pos; halign=:left)
    box = Checkbox(row[1, 1]; checked=c.checked,
                   onchange=state -> fig_name in _CALLBACK_PENDING ? state : !state)
    Label(row[1, 2], c.name; fontsize, halign=:left)
    colgap!(row, 6)
    on(box.checked) do state
        _run_callback(() -> c.f(state), c.name, fig, fig_name, flash_status!;
                      slow=c.slow, axes=axes_list)
    end
    return box
end

function _interp_line_y(p, x::Real)
    local raw
    try
        raw = p[1][]
    catch
        return nothing
    end
    (isempty(raw) || !(eltype(raw) <: Point)) && return nothing
    xs = Vector{Float64}(first.(raw))
    ys = Vector{Float64}(last.(raw))
    length(xs) < 2 && return nothing
    if !issorted(xs)
        ord = sortperm(xs)
        xs = xs[ord]
        ys = ys[ord]
    end
    (x < first(xs) || x > last(xs)) && return nothing
    i = searchsortedlast(xs, x)::Int
    i == length(xs) && return ys[end]
    x0, y0 = xs[i], ys[i]
    x1, y1 = xs[i+1], ys[i+1]
    x1 == x0 && return y0
    t = (x - x0) / (x1 - x0)
    return y0 + t * (y1 - y0)
end

function _set_interaction_active!(ax::Axis, name::Symbol, active::Bool)
    haskey(interactions(ax), name) || return nothing
    if active
        Makie.activate_interaction!(ax, name)
    else
        Makie.deactivate_interaction!(ax, name)
    end
    return nothing
end

# Copy `str` to the system clipboard and return whether that worked. On a
# Wayland session `wl-copy` is used if it is installed: Julia's `clipboard`
# would prefer `xclip`/`xsel`, which only reach the XWayland clipboard. In all
# other cases (X11, macOS, Windows, or Wayland without `wl-copy`) Julia's own
# `clipboard` picks the right tool.
function _copy_clipboard(str::String)
    try
        if Sys.islinux() && haskey(ENV, "WAYLAND_DISPLAY") &&
           Sys.which("wl-copy") !== nothing
            open(`wl-copy`, "w") do io
                print(io, str)
            end
        else
            InteractiveUtils.clipboard(str)
        end
        return true
    catch err
        @warn "could not copy to the clipboard" err
        return false
    end
end

function _ensure_folder(folder)
    f = isempty(folder) ? "." : folder
    isdir(f) || mkpath(f)
    return f
end

function _sanitize_filename(name::AbstractString)
    return replace(name, " " => "_", "/" => "_", "\\" => "_")
end

function _path_string(output_folder, base, ext)
    folder = isempty(output_folder) ? "." : output_folder
    name = _sanitize_filename(base)
    return joinpath(folder, "$(name).$(ext)")
end

function _output_path(output_folder, base, ext)
    _ensure_folder(output_folder)
    return _path_string(output_folder, base, ext)
end

# NaN is how a caller blanks a stretch of a curve — Makie draws it as a gap —
# so it must not decide where the legend goes. A single NaN reaching `extrema`
# poisons `ymin`/`ymax`, every `ny(yi)` becomes NaN, every comparison against
# `nearest` is false, and all four corners tie at `Inf`: the first one wins and
# the legend lands bottom-left regardless of the data. Non-finite samples are
# skipped instead, and a curve with nothing finite in it simply does not vote.
function _finite_extrema(v)
    lo, hi, seen = Inf, -Inf, false
    for x in v
        isfinite(x) || continue
        seen = true
        x < lo && (lo = x)
        x > hi && (hi = x)
    end
    return seen ? (lo, hi) : nothing
end

function _legend_corner(xvals, yvecs)
    isempty(yvecs) && return :rt
    xs = Float64.(collect(xvals))
    isempty(xs) && return :rt
    xex = _finite_extrema(xs)
    isnothing(xex) && return :rt
    xmin, xmax = xex
    ys_all = reduce(vcat, (Float64.(y) for y in yvecs))
    isempty(ys_all) && return :rt
    yex = _finite_extrema(ys_all)
    isnothing(yex) && return :rt
    ymin, ymax = yex
    nx(x) = xmax == xmin ? 0.5 : (x - xmin) / (xmax - xmin)
    ny(y) = ymax == ymin ? 0.5 : (y - ymin) / (ymax - ymin)
    corners = ((:lb, 0.0, 0.0), (:rb, 1.0, 0.0),
               (:lt, 0.0, 1.0), (:rt, 1.0, 1.0))
    best_corner = :rt
    best_dist = -1.0
    for (name, cx, cy) in corners
        nearest = Inf
        for y in yvecs
            for (xi, yi) in zip(xs, Float64.(y))
                (isfinite(xi) && isfinite(yi)) || continue
                d = (nx(xi) - cx)^2 + (ny(yi) - cy)^2
                d < nearest && (nearest = d)
            end
        end
        if nearest > best_dist
            best_dist = nearest
            best_corner = name
        end
    end
    return best_corner
end

function _resolve_corner(legend_position, xvals, yvecs)
    return legend_position === :auto ? _legend_corner(xvals, yvecs) :
           legend_position
end

# Same reason as `_legend_corner`: this feeds it, so a NaN anywhere in `y` must
# not turn the whole normalized curve into NaN. The gaps stay NaN and are
# skipped there; a curve with no finite sample normalizes to a flat 0.5.
function _normalize01(y)
    yf = Float64.(y)
    ex = _finite_extrema(yf)
    isnothing(ex) && return fill(0.5, length(yf))
    lo, hi = ex
    hi == lo && return fill(0.5, length(yf))
    return (yf .- lo) ./ (hi - lo)
end

function _corner_align(corner::Symbol)
    ha = corner in (:lb, :lt) ? :left : :right
    va = corner in (:lb, :rb) ? :bottom : :top
    return (ha, va)
end

# Ticks spaced `step` apart, spanning the data range of `ys` (one or more
# vectors), rounded outward to multiples of `step`.
function _step_yticks(ys::AbstractVector{<:AbstractVector}, step)
    ex = _finite_extrema(reduce(vcat, ys))
    isnothing(ex) && return nothing
    lo, hi = ex
    return (floor(lo / step) * step):step:(ceil(hi / step) * step)
end
_step_yticks(y::AbstractVector{<:Number}, step) = _step_yticks([y], step)

function _mouse_data(ax::Axis)
    mpos = Makie.mouseposition(ax.scene)
    inv_tf = Makie.inverse_transform(Makie.transform_func(ax.scene))
    return Makie.apply_transform(inv_tf, mpos)
end

function _emptiest_side(px, py, lines, lims)
    ox, oy = lims.origin[1], lims.origin[2]
    wx, wy = lims.widths[1], lims.widths[2]
    (wx == 0 || wy == 0) && return ((8.0, 8.0), (:left, :bottom))
    nxp = (px - ox) / wx
    nyp = (py - oy) / wy
    radius = 0.18
    counts = Dict(:rt => 0, :lt => 0, :rb => 0, :lb => 0)
    for ln in lines
        local raw
        try
            raw = ln[1][]
        catch
            continue
        end
        for pt in raw
            dx = (pt[1] - ox) / wx - nxp
            dy = (pt[2] - oy) / wy - nyp
            (abs(dx) > radius || abs(dy) > radius) && continue
            (dx == 0 && dy == 0) && continue
            counts[dx >= 0 ? (dy >= 0 ? :rt : :rb) :
                   (dy >= 0 ? :lt : :lb)] += 1
        end
    end
    side = findmin(counts)[2]
    sx = side in (:rt, :rb) ? 1.0 : -1.0
    sy = side in (:rt, :lt) ? 1.0 : -1.0
    return ((sx * 8.0, sy * 8.0),
            (sx > 0 ? :left : :right, sy > 0 ? :bottom : :top))
end

function _extract_axes(artifacts)
    if artifacts isa NamedTuple && haskey(artifacts, :axes)
        return Axis[ax for ax in artifacts.axes if ax isa Axis]
    elseif artifacts isa Axis
        return Axis[artifacts]
    elseif artifacts isa AbstractVector
        return Axis[ax for ax in artifacts if ax isa Axis]
    else
        return Axis[]
    end
end

# Per-axis legends as reported by a builder that tracks them (one entry per
# axis, `nothing` where an axis has no legend of its own). Builders that do
# not report legends yield all-`nothing`, i.e. "no legend information".
function _extract_legends(artifacts, n_axes::Int)
    out = Union{Legend,Nothing}[nothing for _ in 1:n_axes]
    if artifacts isa NamedTuple && haskey(artifacts, :legends)
        for (i, l) in pairs(artifacts.legends)
            i > n_axes && break
            l isa Legend && (out[i] = l)
        end
    end
    return out
end

function _add_controls!(fig::Figure, axes_list::AbstractVector,
                        builder, fig_name::String; output_folder="output",
                        fig_width=640, figsize=_DEFAULT_PLOTSIZE,
                        panels=nothing, callbacks=nothing)
    inactive_color = RGBAf(0.88, 0.88, 0.88, 1.0)
    active_color   = RGBAf(0.55, 0.78, 1.0, 1.0)
    btn_fontsize = 12
    info_fontsize = 13
    btn_labels = ["⌂ Home", "⌕ Zoom", "⇆ Pan", "↓ PNG", "↓ PDF", "⌖ Value"]
    # With `callbacks` the figure has a second column (the user buttons right
    # of the plots); the control row spans both.
    grid = GridLayout(fig[2, _has_callbacks(callbacks) ? (1:2) : 1];
                      tellwidth=false, tellheight=true)
    btns = GridLayout(grid[1, 1]; tellwidth=true)
    sum_len = sum(length, btn_labels)
    btn_overhead = 6 * 12 + 5 * 4 + 16 + _panel_menu_width(panels)
    # Width available to the control row's contents: the window width without
    # the column of user buttons. The font size and the wrapping of the status
    # text are decided on it, so adding buttons (which widens the window by
    # that column) does not change them, and with them the height of the plots.
    plot_w = w -> (w <= 1 ? fig_width : w) - _controls_width(callbacks)
    fit_btn_fs = function(w)
        avail = plot_w(w) - 8
        raw = (avail - btn_overhead) / (sum_len * 0.6)
        return clamp(2.0 * floor(raw / 2), 6.0, Float64(btn_fontsize))
    end
    btn_fs = lift(area -> fit_btn_fs(Makie.widths(area)[1]),
                  events(fig).window_area)
    mkbtn_at = function(pos, lbl, is_active=false; kw...)
        return Button(pos; label=lbl, fontsize=btn_fs,
                      height=26, padding=(6, 6, 3, 3),
                      buttoncolor=is_active ? active_color : inactive_color, kw...)
    end
    mkbtn = (col, lbl, is_active) -> mkbtn_at(btns[1, col], lbl, is_active)
    home_btn  = mkbtn(1, btn_labels[1], false)
    zoom_btn  = mkbtn(2, btn_labels[2], true)
    pan_btn   = mkbtn(3, btn_labels[3], false)
    png_btn   = mkbtn(4, btn_labels[4], false)
    pdf_btn   = mkbtn(5, btn_labels[5], false)
    value_btn = mkbtn(6, btn_labels[6], false)
    panel_menu = _add_panel_menu!(btns, panels, btn_fs)
    colgap!(btns, 4)

    base = isempty(fig_name) ? "plot" : fig_name
    status = Observable("")
    cursor = Observable("x=0.0  y=0.0")
    info = lift(status, cursor) do s, c
        isempty(s) ? c : s
    end
    text_px(str, sz) = length(str) * 0.6 * sz
    btns_px = sum(text_px(l, btn_fontsize) + 12 for l in btn_labels) +
              5 * 4 + 16 + _panel_menu_width(panels)
    cursor_sample = "x=-1.2346e+05  y=-1.2346e+05"
    need_px = btns_px + 8 + text_px(cursor_sample, info_fontsize) + 12
    fits_right = lift(events(fig).window_area) do area
        need_px <= plot_w(Makie.widths(area)[1])
    end
    Label(grid[1, 2], info; halign=:right, tellwidth=false,
          fontsize=info_fontsize, visible=fits_right)
    Label(grid[2, 1], info; halign=:left, tellwidth=false,
          fontsize=info_fontsize, visible=lift(!, fits_right))
    update_info_layout = function(fr)
        rowsize!(grid, 2, fr ? Makie.Fixed(0.0) : Makie.Auto())
        rowgap!(grid, 1, fr ? 0.0 : 4.0)
    end
    on(update_info_layout, fits_right)
    update_info_layout(fits_right[])
    status_timer = Ref{Union{Nothing, Timer}}(nothing)
    flash_status! = function(msg)
        status[] = msg
        if status_timer[] !== nothing
            close(status_timer[])
        end
        is_long = text_px(msg, info_fontsize) > 1.5 * text_px(cursor_sample, info_fontsize)
        if fits_right[]
            GridLayoutBase.colsize!(grid, 1, is_long ? Makie.Fixed(0.0) : Makie.Auto())
        else
            GridLayoutBase.colsize!(grid, 1, Makie.Auto())
        end
        status_timer[] = Timer(3.0) do _
            status[] = ""
            GridLayoutBase.colsize!(grid, 1, Makie.Auto())
        end
    end

    # User buttons of `callbacks`: a column right of the plots, at the top.
    # The window is wider by `_controls_width(callbacks)`, so the plots keep
    # their size and the control row keeps its width calculations.
    if _has_callbacks(callbacks)
        user_btns = GridLayout(fig[1, 2]; valign=:top, tellheight=false)
        btn_w = _callback_btn_width(callbacks)
        for (k, c) in enumerate(callbacks)
            if c isa _UserCheckbox
                _add_user_checkbox!(user_btns[k, 1], c, btn_fs, fig, fig_name,
                                    flash_status!, axes_list)
                continue
            end
            name, f = c
            slow = _callback_slow(c)
            b = mkbtn_at(user_btns[k, 1], name; width=btn_w)
            on(_ -> _run_callback(f, name, fig, fig_name, flash_status!; slow,
                                 axes=axes_list), b.clicks)
        end
        rowgap!(user_btns, 4)
        # A larger gap between the last button and the first checkbox.
        n_btns = count(c -> !(c isa _UserCheckbox), callbacks)
        0 < n_btns < length(callbacks) && rowgap!(user_btns, n_btns, _CHECKBOX_GAP)
        colgap!(fig.layout, 1, _CALLBACK_COL_GAP)
    end

    for ax in axes_list
        ax.panbutton[] = Makie.Mouse.left
    end
    mode = Ref{Symbol}(:zoom)
    apply_mode! = function()
        m = mode[]::Symbol
        for ax in axes_list
            _set_interaction_active!(ax, :dragpan, m == :pan)
            _set_interaction_active!(ax, :rectanglezoom, false)
        end
        pan_btn.buttoncolor[]  = m == :pan  ? active_color : inactive_color
        zoom_btn.buttoncolor[] = m == :zoom ? active_color : inactive_color
    end
    apply_mode!()

    zoom_start = Dict{Axis, Point2f}()
    zooming = Ref(false)
    press_px = Ref(Point2f(0, 0))
    rubber = Observable(Rect2f(0, 0, 0, 0))
    rubber_vis = Observable(false)
    rubber_plot = poly!(fig.scene, rubber; space=:pixel,
                        color=RGBAf(0.3, 0.5, 1.0, 0.12),
                        strokecolor=RGBAf(0.2, 0.4, 0.9, 0.8),
                        strokewidth=1, visible=rubber_vis, inspectable=false)
    translate!(rubber_plot, 0, 0, 1000)

    value_mode = Observable(false)
    crosshair_x = Observable(0.0)
    crosshair_pt = Observable(Point2f(0, 0))
    hovered = Dict{Axis, Observable{Bool}}()
    cross_y = Dict{Axis, Observable{Float64}}()
    line_markers = Dict{Axis, Vector{NamedTuple}}()
    axis_lines = Dict{Axis, Vector{Any}}()

    for ax in axes_list
        hovered[ax] = Observable(false)
        cross_y[ax] = Observable(0.0)
        show_ch = lift((v, h) -> v && h, value_mode, hovered[ax])
        vlines!(ax, crosshair_x; color=(:gray, 0.5), linestyle=:dot,
                linewidth=1, visible=show_ch, inspectable=false)
        hlines!(ax, cross_y[ax]; color=(:gray, 0.5), linestyle=:dot,
                linewidth=1, visible=show_ch, inspectable=false)

        lines_here = Any[p for p in ax.scene.plots if p isa Makie.Lines]
        axis_lines[ax] = lines_here
        markers = NamedTuple[]
        for line in lines_here
            pt_obs = Observable(Point2f(NaN, NaN))
            lbl_obs = Observable("")
            off_obs = Observable((8.0, 8.0))
            align_obs = Observable((:left, :bottom))
            scatter!(ax, pt_obs; color=:red, markersize=6,
                     visible=show_ch, inspectable=false)
            text!(ax, pt_obs; text=lbl_obs, fontsize=11, offset=off_obs,
                  align=align_obs, color=:black, visible=show_ch,
                  inspectable=false)
            push!(markers, (line=line, pt=pt_obs, lbl=lbl_obs, off=off_obs,
                            align=align_obs))
        end
        line_markers[ax] = markers
    end

    on(value_btn.clicks) do _
        value_mode[] = !value_mode[]
        value_btn.buttoncolor[] =
            value_mode[] ? active_color : inactive_color
    end

    on(events(fig).mouseposition) do _
        if zooming[]
            cur = events(fig).mouseposition[]
            s = press_px[]
            rubber[] = Rect2f(min(s[1], cur[1]), min(s[2], cur[2]),
                              abs(cur[1] - s[1]), abs(cur[2] - s[2]))
        end
        primary = false
        for ax in axes_list
            inside = Makie.is_mouseinside(ax.scene)
            hovered[ax][] = inside
            inside || continue
            mpos = Makie.mouseposition(ax.scene)
            inv_tf = Makie.inverse_transform(Makie.transform_func(ax.scene))
            x, y = Makie.apply_transform(inv_tf, mpos)
            cross_y[ax][] = y
            if !primary
                primary = true
                crosshair_x[] = x
                crosshair_pt[] = Point2f(x, y)
                cursor[] = "x=" * _format_x(ax, x) * @sprintf("  y=%.4g", y)
            end
            value_mode[] || continue
            lims = ax.finallimits[]
            for m in line_markers[ax]
                yi = _interp_line_y(m.line, x)
                if isnothing(yi)
                    m.pt[] = Point2f(NaN, NaN)
                    m.lbl[] = ""
                else
                    m.pt[] = Point2f(x, yi)
                    m.lbl[] = "x=" * _format_x(ax, x) * @sprintf("  y=%.4g", yi)
                    off, align = _emptiest_side(x, yi, axis_lines[ax], lims)
                    m.off[] = off
                    m.align[] = align
                end
            end
        end
        primary || (cursor[] = "x=0.0  y=0.0")
    end

    on(events(fig).mousebutton) do event
        (event.button::Makie.Mouse.Button) == Makie.Mouse.left || return
        if (event.action::Makie.Mouse.Action) == Makie.Mouse.press
            press_px[] = events(fig).mouseposition[]
            if (mode[]::Symbol) == :zoom
                empty!(zoom_start)
                for ax in axes_list
                    Makie.is_mouseinside(ax.scene) || continue
                    zoom_start[ax] = _mouse_data(ax)
                end
                if !isempty(zoom_start)
                    rubber[] = Rect2f(press_px[][1], press_px[][2], 0, 0)
                    rubber_vis[] = true
                    zooming[] = true
                end
            end
            return
        end
        cur_px = events(fig).mouseposition[]
        moved = hypot(cur_px[1] - press_px[][1], cur_px[2] - press_px[][2])
        if zooming[]
            zooming[] = false
            rubber_vis[] = false
            if moved >= 5
                for (ax, sd) in zoom_start
                    ed = _mouse_data(ax)
                    lo1, hi1 = minmax(sd[1], ed[1])
                    lo2, hi2 = minmax(sd[2], ed[2])
                    (hi1 > lo1 && hi2 > lo2) &&
                        (ax.targetlimits[] = Makie.BBox(lo1, hi1, lo2, hi2))
                end
            end
            empty!(zoom_start)
        end
        (value_mode[] && moved < 5) || return
        any(h -> h[], values(hovered)) || return
        pts = Point2f[]
        pt_axes = Any[]
        for ax in axes_list
            hovered[ax][] || continue
            for m in line_markers[ax]
                p = m.pt[]
                isnan(p[1]) || (push!(pts, p); push!(pt_axes, ax))
            end
        end
        if isempty(pts)
            p = crosshair_pt[]
            pts = Point2f[p]
            i = something(findfirst(ax -> hovered[ax][], axes_list), 1)
            pt_axes = Any[axes_list[i]]
        end
        fmt_pt(ax, p) = haskey(_TIME_ORIGINS, ax) ?
            "(\"" * _format_x(ax, p[1]) * "\", " * @sprintf("%.6g)", p[2]) :
            @sprintf("(%.6g, %.6g)", p[1], p[2])
        coords = "[" *
            join((fmt_pt(ax, p) for (ax, p) in zip(pt_axes, pts)), ", ") *
            "]"
        flash_status!(_copy_clipboard(coords) ? "copied $coords" :
                                                "copy failed: $coords")
    end

    if !isnothing(panel_menu)
        on(panel_menu.selection) do i
            isnothing(i) && return
            # The toggle runs in a task, after this check. A second selection
            # queued before it ran would pass the check against the same, not
            # yet updated `visible`, so both could hide panels — the last one
            # included. Selections are therefore ignored until the pending
            # toggle has redrawn the figure.
            if panels.pending[]
                panel_menu.i_selected[] = 0
                return
            end
            if panels.visible[i] && count(panels.visible) == 1
                flash_status!("cannot hide the last panel")
                panel_menu.i_selected[] = 0
                return
            end
            # The current x range (all panels share it) survives the rebuild,
            # so hiding a panel does not throw away the user's zoom.
            lims = isempty(axes_list) ? nothing : axes_list[1].finallimits[]
            xr = isnothing(lims) ? nothing :
                 (lims.origin[1], lims.origin[1] + lims.widths[1])
            # So does the window size, which may differ from the initial one
            # if the user resized the window.
            window = Tuple(round.(Int, Makie.widths(fig.scene.viewport[])))
            # Rebuilding replaces this very figure, so it must not run inside
            # one of its own event callbacks.
            panels.pending[] = true
            @async try
                panels.toggle!(i, xr, window)
            catch err
                @error "could not show/hide panel" exception=(err, catch_backtrace())
            finally
                panels.pending[] = false
            end
        end
    end

    on(pan_btn.clicks) do _
        mode[] = (mode[]::Symbol) == :pan ? :none : :pan
        apply_mode!()
    end
    on(zoom_btn.clicks) do _
        mode[] = (mode[]::Symbol) == :zoom ? :none : :zoom
        apply_mode!()
    end
    on(home_btn.clicks) do _
        for ax in axes_list
            reset_limits!(ax)
        end
    end
    on(png_btn.clicks) do _
        path = _export_figure(_output_path(output_folder, base, "png"), builder,
                              axes_list; figsize)
        flash_status!("saved $path")
    end
    on(pdf_btn.clicks) do _
        path = _export_figure(_output_path(output_folder, base, "pdf"), builder,
                              axes_list; figsize)
        flash_status!("saved $path")
    end
    return flash_status!
end

# Width of the "Panels" drop-down menu in the control row (0 without one).
_panel_menu_width(panels) =
    (isnothing(panels) || length(panels.names) < 2) ? 0 :
    clamp(round(Int, 7 * maximum(length, panels.names)) + 50, 90, 220)

# The "Panels" drop-down of a stacked `plotx` figure: one entry per panel,
# marked `[x]` when the panel is shown and `[ ]` when it is hidden. Picking
# an entry toggles that panel (see the `selection` handler in
# `_add_controls!`). `panels` is `nothing` for figures without panels to
# toggle, or a NamedTuple with `names`, `visible` (one `Bool` per panel),
# `pending` (a `Ref{Bool}`, true while a toggle is being drawn) and
# `toggle!(i, xrange, window)`, which flips panel `i` and redisplays the
# figure at the window size `window`.
function _add_panel_menu!(btns, panels, fontsize)
    (isnothing(panels) || length(panels.names) < 2) && return nothing
    options = [((v ? "[x] " : "[ ] ") * nm, i)
               for (i, (nm, v)) in enumerate(zip(panels.names, panels.visible))]
    # A search box is pointless for a handful of panels, but `searchable` only
    # exists since Makie 0.24.14, and older Menus reject unknown keywords.
    extra = _menu_has_searchable() ? (; searchable=false) : (;)
    return Menu(btns[1, 7]; options, prompt="Panels", default=nothing, direction=:up,
                fontsize, height=26, width=_panel_menu_width(panels),
                tellwidth=true, extra...)
end

# Whether the installed Makie's `Menu` has the `searchable` attribute.
function _menu_has_searchable()
    for f in (() -> Makie.attribute_names(Menu),
              () -> Makie.MakieCore.attribute_names(Menu))  # Makie < 0.24
        names = try f() catch; continue end
        return :searchable in names
    end
    return false
end

"""
    _copy_limits!(target_axes, source_axes)

Copy the current view (zoom/pan) from each source axis onto the matching
target axis, so exports reflect what is shown on screen.
"""
function _copy_limits!(target_axes, source_axes)
    source_axes isa AbstractVector || return nothing
    length(target_axes) == length(source_axes) || return nothing
    for (target, source) in zip(target_axes, source_axes)
        Makie.limits!(target, source.finallimits[])
    end
    return nothing
end

function _export_figure(filename::String, builder, source_axes=nothing;
                        figsize=_DEFAULT_PLOTSIZE)
    fig = Figure(; size=figsize)
    plot_grid = GridLayout(fig[1, 1])
    artifacts = builder(plot_grid)
    if source_axes !== nothing
        _copy_limits!(_extract_axes(artifacts), source_axes)
    end
    _with_cairo() do
        if endswith(lowercase(filename), ".png")
            Makie.save(filename, fig; px_per_unit=1)
        else
            Makie.save(filename, fig)
        end
    end
    return filename
end

function _prime_focus!(fig::Figure, screen)
    screen isa GLMakie.Screen || return nothing
    events(fig).hasfocus[] = true
    return nothing
end

"""
    close(fig_name::String)

Close the figure with the given name. If `fig_name` is `"all"`, close all
open figures (matching Matplotlib's `plt.close("all")` convention).
"""
function close(fig_name::String)
    if fig_name == "all"
        for (_, screen) in _SCREENS
            try
                GLMakie.close(screen)
            catch
            end
        end
        empty!(_SCREENS)
        empty!(_STATUS_HANDLERS)
        return nothing
    end
    delete!(_STATUS_HANDLERS, fig_name)
    screen = get(_SCREENS, fig_name, nothing)
    if screen === nothing
        @warn "Figure \"$fig_name\" not found. Open figures: $(collect(keys(_SCREENS)))"
        return nothing
    end
    try
        GLMakie.close(screen)
    catch
    end
    delete!(_SCREENS, fig_name)
    return nothing
end

function _display_figure(fig::Figure, fig_name::String, new_screen::Bool)
    if _GL_UNAVAILABLE[] || !(new_screen && Makie.current_backend() === GLMakie)
        return display(fig)
    end
    title = isempty(fig_name) ? "Makie" : fig_name
    existing = get(_SCREENS, fig_name, nothing)
    if existing isa GLMakie.Screen && isopen(existing)
        GLMakie.set_title!(existing, title)
        display(existing, fig)
        return existing
    end
    local screen
    try
        screen = GLMakie.Screen(; title)
    catch err
        _GL_UNAVAILABLE[] = true
        @warn "GLMakie could not create a window (no OpenGL context available); " *
              "falling back to CairoMakie for the rest of this session" err
        CairoMakie.activate!()
        return display(fig)
    end
    for k in collect(keys(_SCREENS))
        _SCREENS[k] === screen && delete!(_SCREENS, k)
    end
    _SCREENS[fig_name] = screen
    display(screen, fig)
    return screen
end

function _show_interactive(builder; figsize=_DEFAULT_PLOTSIZE, export_size=figsize,
                           fig_name::String="", output_folder="output",
                           new_screen=true, panels=nothing, callbacks=nothing)
    sink = _EXPORT_SINK[]
    if !isnothing(sink)
        sink[] = (; builder, figsize=export_size)
        return (nothing, nothing)
    end
    window_size = (figsize[1] + _controls_width(callbacks), figsize[2] + _CONTROLS_HEIGHT)
    fig = Figure(; size=window_size)
    plot_grid = GridLayout(fig[1, 1])
    artifacts = builder(plot_grid)
    axes_list = _extract_axes(artifacts)
    # Registered here, not in `_add_controls!`, which the plotx legend probe
    # also calls for a figure that is never shown.
    _STATUS_HANDLERS[fig_name] =
        _add_controls!(fig, axes_list, builder, fig_name; output_folder,
                       fig_width=window_size[1], figsize, panels, callbacks)
    _LAST_BUILDER[] = builder
    _LAST_FIGSIZE[] = export_size
    _LAST_AXES[] = axes_list
    _AXES_BY_NAME[fig_name] = axes_list
    _LAST_FIG[] = fig
    screen = _display_figure(fig, fig_name, new_screen)
    _LAST_SCREEN[] = screen
    _prime_focus!(fig, screen)
    return (fig, screen)
end

"""
    savefig(filename; output_folder="output") -> path
    savefig(p::PlotX, filename; output_folder="output") -> path

Write the most recently shown plot, at its current zoom, or the plot `p` without
showing it, to `filename`; a `filename` without a directory goes to `output_folder`.
"""
function savefig(filename::String; output_folder="output")
    if _LAST_BUILDER[] === nothing
        error("no plot to save; call plot/plotx/plotxy/plot2d with disp=true first")
    end
    figsize = something(_LAST_FIGSIZE[], _DEFAULT_PLOTSIZE)
    return _write_figure(filename, _LAST_BUILDER[], _LAST_AXES[]; figsize, output_folder)
end

function savefig(p::PlotX, filename::String; output_folder="output")
    sink = Ref{Any}(nothing)
    Base.ScopedValues.with(() -> display(p), _EXPORT_SINK => sink)
    return _write_figure(filename, sink[].builder, nothing; sink[].figsize, output_folder)
end

function _write_figure(filename, builder, source_axes; figsize, output_folder)
    dir = dirname(filename)
    name = replace(basename(filename), " " => "_")
    target = isempty(dir) ? joinpath(_ensure_folder(output_folder), name) :
             joinpath(dir, name)
    path = _export_figure(target, builder, source_axes; figsize)
    @info "wrote $path"
    return path
end

"""
    wait_for_figures()

Block until all interactive figure windows are closed. Polls every 0.2 s to
avoid busy-waiting. Useful in scripts that want to wait for user dismissal
before continuing.
"""
function wait_for_figures()
    while true
        all_closed = all(values(_SCREENS)) do s
            isa(s, GLMakie.Screen) || return true
            return isopen(s)::Bool ? false : true
        end
        all_closed && return nothing
        sleep(0.2)
    end
end
