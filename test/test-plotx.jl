# Tests of src/plotx.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "plotx.jl" begin
    @testset "plotx" begin
        p = plotx(X, Y, 2 .* Y; ylabels=["a", "b"])
        @test p isa PlotX
        @test p.type == 2
        @test p.yzoom == 1.0
    end

    @testset "plotx twin y-axis" begin
        import MakieControlPlots: _LAST_BUILDER, _extract_axes
        import Makie: GridLayout

        p = plotx(X, [Y, 30 .* Y], 2 .* Y;
                  ylabels=[["left", "right"], "c"],
                  labels=[["l", "r"], nothing], disp=true)
        @test p isa PlotX
        @test p.type == 2
        # The nested `ylabels` entry rides in an existing field, so a twin
        # plot stays save/load-able without a serialization bump.
        @test p.ylabels == [["left", "right"], "c"]

        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        # Two channels, and the first one's second y axis appended after them.
        @test length(axs) == 3
        @test axs[1].ylabel[] == "left"
        @test axs[2].ylabel[] == "c"
        @test axs[3].ylabel[] == "right"
        @test axs[3].yaxisposition[] == :right
        @test axs[1].yaxisposition[] == :left
    end

    @testset "plotx ylims and labelled log ticks" begin
        import MakieControlPlots: _LAST_BUILDER, _extract_axes
        import Makie: GridLayout

        f = exp10.(range(-2, 0; length=50))
        plotx(f, f, 2 .* f; ylims=[(0, 3), nothing], xscale=:log10,
              xticks=([0.01, 0.1, 1.0], ["0.01", "0.1", "1"]), disp=true)
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test axs[1].limits[][2] == (0, 3)
        @test isnothing(axs[2].limits[][2])
        @test axs[1].xticks[] == ([0.01, 0.1, 1.0], ["0.01", "0.1", "1"])

        # A line with its label in the second channel, a bare text in the first.
        plotx(f, f, 2 .* f; ann=[(0.1, 0.5, "a"), (0.1, (0.0, 0.2), "b")], disp=true)
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test count(p -> p isa Makie.Text, axs[1].scene.plots) == 1
        @test count(p -> p isa Makie.Lines, axs[2].scene.plots) == 2
    end

    @testset "plotx panels menu shows and hides panels" begin
        import MakieControlPlots: _LAST_BUILDER, _LAST_FIG, _extract_axes, _panel_name
        import Makie: GridLayout

        plotx(X, Y, 2 .* Y, 3 .* Y; ylabels=["a", "b", "c"], disp=true, fig="panels")
        menu() = only(filter(b -> b isa Makie.Menu, _LAST_FIG[].content))
        @test isnothing(menu().selection[])
        @test first.(menu().options[]) == ["[x] a", "[x] b", "[x] c"]
        # Hiding a panel redraws the figure without it, in the same window,
        # and the export builder draws the same panels.
        menu().selection[] = 2
        for _ in 1:50
            length(_extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))) == 2 && break
            sleep(0.1)
        end
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test [ax.ylabel[] for ax in axs] == ["a", "c"]
        @test axs[1].title[] == ""   # no title given
        @test axs[end].xlabel[] == "time [s]"
        @test first.(menu().options[]) == ["[x] a", "[ ] b", "[x] c"]
        # The last shown panel cannot be hidden.
        plotx(X, Y, 2 .* Y; disp=true, fig="panels")
        menu().selection[] = 1
        sleep(0.5)
        menu().selection[] = 2
        sleep(0.5)
        @test first.(menu().options[]) == ["[ ] panel 1", "[x] panel 2"]
        # Two selections queued before the first toggle ran: the second is
        # ignored, so the last shown panel is not hidden along with the first.
        plotx(X, Y, 2 .* Y; disp=true, fig="panels")
        m = menu()
        m.selection[] = 1
        m.selection[] = 2
        sleep(0.5)
        @test first.(menu().options[]) == ["[ ] panel 1", "[x] panel 2"]
        # A toggle keeps the size the user resized the window to.
        plotx(X, Y, 2 .* Y, 3 .* Y; disp=true, fig="panels")
        resize!(_LAST_FIG[], 1000, 900)
        menu().selection[] = 2
        sleep(0.5)
        @test Tuple(Makie.widths(_LAST_FIG[].scene.viewport[])) == (1000, 900)
        # Long panel names widen the menu enough to push the status text onto
        # a second row; the window must still leave room for a tall legend.
        plotx(X, [k .* Y for k in 1:12], 2 .* Y;
              ylabels=["a very long panel name one", "another long panel name"],
              labels=[["curve $k" for k in 1:12], nothing], disp=true, fig="panels")
        leg = only(filter(b -> b isa Makie.Legend, _LAST_FIG[].content))
        ax1 = MakieControlPlots._LAST_AXES[][1]
        @test leg.layoutobservables.computedbbox[].origin[2] >=
              ax1.layoutobservables.computedbbox[].origin[2] - 1
        # A single panel has nothing to toggle.
        plotx(X, Y; disp=true, fig="panels")
        @test isempty(filter(b -> b isa Makie.Menu, _LAST_FIG[].content))
        @test _panel_name(["\$\\alpha_{x}\$"], nothing, 1) == "alpha_x"
        @test _panel_name([["l", "r"]], nothing, 1) == "l / r"
        @test _panel_name(nothing, [["s", "c"]], 1) == "s, c"
        MakieControlPlots.close("panels")
    end

    @testset "plotx callbacks" begin
        import MakieControlPlots: _LAST_FIG, _LAST_AXES, _LAST_BUILDER,
                                  _check_callbacks, _extract_axes, _controls_width
        import Makie: GridLayout

        # Validation
        @test _check_callbacks(nothing) === nothing
        @test _check_callbacks([("a", () -> 1), ("b", () -> 2)]) === nothing
        @test_throws ArgumentError _check_callbacks(("a", () -> 1))
        @test_throws ArgumentError _check_callbacks([("a",)])
        @test_throws ArgumentError _check_callbacks([("", () -> 1)])
        @test_throws ArgumentError _check_callbacks([(:a, () -> 1)])
        @test_throws ArgumentError _check_callbacks([("a", x -> x)])
        @test _check_callbacks([("a", () -> 1, true), ("b", () -> 2, false)]) === nothing
        @test_throws ArgumentError _check_callbacks([("a", () -> 1, 1)])
        @test_throws ArgumentError _check_callbacks([("a", () -> 1, true, 1)])
        @test_throws ArgumentError plotx(X, Y; callbacks=[("a", 1)])
        @test _controls_width([("a", () -> 1)]) > _controls_width(nothing) == 0

        # Without display, no callback is called.
        called = Ref(0)
        p = plotx(X, Y, 2 .* Y; callbacks=[("a", () -> called[] += 1)])
        @test p isa PlotX
        @test called[] == 0

        user_btn(label) = only(filter(b -> b isa Makie.Button && b.label[] == label,
                                      _LAST_FIG[].content))
        function wait_until(cond)
            for _ in 1:50
                cond() && return true
                sleep(0.1)
            end
            return cond()
        end
        ylabels() = [ax.ylabel[] for ax in _LAST_AXES[]]

        # A click shows a different plot in the same window, with the buttons.
        buttons = Any[]
        show1() = plotx(X, Y, 2 .* Y; ylabels=["a", "b"], fig="callbacks",
                        disp=true, callbacks=buttons)
        show2() = plotx(X, Y, 3 .* Y; ylabels=["c", "d"], fig="callbacks",
                        disp=true, callbacks=buttons)
        append!(buttons, [("one", show1), ("two", show2),
                          ("fail", () -> error("boom"))])
        show1()
        @test ylabels() == ["a", "b"]
        # The buttons are in a column right of the plots, at the top; the
        # window is wider by that column and the plots keep their size.
        bb(b) = b.layoutobservables.computedbbox[]
        ax_bb = bb(_LAST_AXES[][1])
        @test all(bb(user_btn(l)).origin[1] > ax_bb.origin[1] + ax_bb.widths[1]
                  for l in ("one", "two", "fail"))
        @test bb(user_btn("one")).origin[2] > bb(user_btn("two")).origin[2]
        w_with = Makie.widths(_LAST_FIG[].scene.viewport[])[1]
        ax_w_with = ax_bb.widths[1]
        ax_h_with = ax_bb.widths[2]
        plotx(X, Y, 2 .* Y; ylabels=["a", "b"], fig="callbacks", disp=true)
        @test isempty(filter(b -> b isa Makie.Button && b.label[] == "one",
                             _LAST_FIG[].content))
        w_without = Makie.widths(_LAST_FIG[].scene.viewport[])[1]
        ax_bb = bb(_LAST_AXES[][1])
        @test w_with - w_without == _controls_width(buttons)
        @test abs(ax_w_with - ax_bb.widths[1]) <= 2
        @test abs(ax_h_with - ax_bb.widths[2]) <= 2
        show1()
        user_btn("two").clicks[] += 1
        @test wait_until(() -> ylabels() == ["c", "d"])
        # The export builder (used by savefig) draws the new plot.
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test [ax.ylabel[] for ax in axs] == ["c", "d"]
        user_btn("one").clicks[] += 1
        @test wait_until(() -> ylabels() == ["a", "b"])
        # A failing callback is logged; the window and its plot stay.
        fig_before = _LAST_FIG[]
        @test_logs (:error, r"boom|failed") match_mode=:any begin
            user_btn("fail").clicks[] += 1
            sleep(0.5)
        end
        @test _LAST_FIG[] === fig_before
        @test ylabels() == ["a", "b"]
        @test isempty(MakieControlPlots._CALLBACK_PENDING)
        # A callback that redraws the window and then fails reports the error
        # in the status text of the new figure, the one that is shown.
        status_texts(fig) = [string(b.text[]) for b in fig.content if b isa Makie.Label]
        push!(buttons, ("redraw, fail", () -> (show2(); error("after redraw"))))
        show1()
        fig_before = _LAST_FIG[]
        @test_logs (:error, r"failed") match_mode=:any begin
            user_btn("redraw, fail").clicks[] += 1
            @test wait_until(() -> isempty(MakieControlPlots._CALLBACK_PENDING))
        end
        @test _LAST_FIG[] !== fig_before
        @test any(occursin("after redraw", t) for t in status_texts(_LAST_FIG[]))
        @test !any(occursin("after redraw", t) for t in status_texts(fig_before))
        pop!(buttons)
        show1()
        # A slow callback shows the busy cursor while it runs, and only then.
        busy_seen = Ref(false)
        push!(buttons, ("slow", () -> (sleep(0.3);
                                       busy_seen[] = "callbacks" in MakieControlPlots._BUSY_WINDOWS;
                                       show1()), true))
        push!(buttons, ("fast", () -> (busy_seen[] = "callbacks" in MakieControlPlots._BUSY_WINDOWS;
                                       show1())))
        show1()
        @test !isnothing(MakieControlPlots._gl_screen(_LAST_FIG[]))
        user_btn("slow").clicks[] += 1
        @test wait_until(() -> busy_seen[] && isempty(MakieControlPlots._CALLBACK_PENDING))
        @test isempty(MakieControlPlots._BUSY_WINDOWS)
        busy_seen[] = true
        user_btn("fast").clicks[] += 1
        @test wait_until(() -> isempty(MakieControlPlots._CALLBACK_PENDING))
        @test !busy_seen[]
        img = MakieControlPlots._hourglass_image()
        @test size(img) == (32, 32)
        # A short callback does not move the status text of a control row with
        # a wide panel menu onto another row, so the plots keep their height.
        long_panels(cb) = plotx(X, Y, 2 .* Y;
            ylabels=["a very long panel name one", "another long panel name"],
            fig="callbacks", disp=true, callbacks=cb)
        long_panels(nothing)
        hs_without = [ax.layoutobservables.computedbbox[].widths[2] for ax in _LAST_AXES[]]
        long_panels([("x", () -> nothing)])
        hs_with = [ax.layoutobservables.computedbbox[].widths[2] for ax in _LAST_AXES[]]
        @test all(abs.(hs_with .- hs_without) .<= 2)
        show1()
        # Hiding a panel keeps the user buttons.
        menu = only(filter(b -> b isa Makie.Menu, _LAST_FIG[].content))
        menu.selection[] = 2
        @test wait_until(() -> length(_LAST_AXES[]) == 1)
        @test user_btn("two") isa Makie.Button
        # savefig works after a swap.
        mktempdir() do dir
            path = savefig(joinpath(dir, "callbacks.png"))
            @test isfile(path)
        end
        MakieControlPlots.close("callbacks")
    end

    @testset "plotx callbacks keep the x zoom" begin
        import MakieControlPlots: _LAST_AXES, _LAST_FIG
        import Makie
        DateTime, Minute = MakieControlPlots.Dates.DateTime, MakieControlPlots.Dates.Minute

        user_btn(label) = only(filter(b -> b isa Makie.Button && b.label[] == label,
                                      _LAST_FIG[].content))
        function wait_until(cond)
            for _ in 1:50
                cond() && return true
                sleep(0.1)
            end
            return cond()
        end
        xrange(ax) = (tl = ax.targetlimits[]; (tl.origin[1], tl.origin[1] + tl.widths[1]))
        # every axis shows the x range `r`
        shows(r; atol=1e-9) = all(all(isapprox.(xrange(ax), r; atol)) for ax in _LAST_AXES[])
        zoom!(lo, hi) = for ax in _LAST_AXES[]
            tl = ax.targetlimits[]
            ax.targetlimits[] = Makie.BBox(lo, hi, tl.origin[2], tl.origin[2] + tl.widths[2])
        end
        ylabels() = [ax.ylabel[] for ax in _LAST_AXES[]]

        # Numbers on x: the zoomed range stays when a button redraws the window.
        buttons = Any[]
        show1() = plotx(X, Y, 2 .* Y; ylabels=["a", "b"], fig="zoom", disp=true,
                        callbacks=buttons)
        show2() = plotx(X, Y, 3 .* Y; ylabels=["c", "d"], fig="zoom", disp=true,
                        callbacks=buttons)
        append!(buttons, [("one", show1), ("two", show2)])
        show1()
        zoom!(0.2, 0.5)
        user_btn("two").clicks[] += 1
        @test wait_until(() -> ylabels() == ["c", "d"])
        @test shows((0.2, 0.5))
        # Without a zoom, the new plot shows its whole range.
        show1()
        user_btn("two").clicks[] += 1
        @test wait_until(() -> ylabels() == ["c", "d"])
        @test shows((0.0, 1.0))
        # A zoom outside the data of the new plot is not applied.
        show3() = plotx(X .+ 10, Y; ylabels=["e"], fig="zoom", disp=true,
                        callbacks=buttons)
        push!(buttons, ("three", show3))
        show1()
        zoom!(0.2, 0.5)
        user_btn("three").clicks[] += 1
        @test wait_until(() -> ylabels() == ["e"])
        @test shows((10.0, 11.0))

        # Time on x: the zoom is kept as clock times, also if the new plot
        # starts at another time (another t0).
        t = DateTime(2026, 10, 1) .+ Minute.(0:10:600)
        tbuttons = Any[]
        tshow1() = plotx(t, sin.(1:61); ylabels=["s"], fig="zoom", disp=true,
                         callbacks=tbuttons)
        tshow2() = plotx(t[7:end], cos.(7:61); ylabels=["c"], fig="zoom", disp=true,
                         callbacks=tbuttons)
        append!(tbuttons, [("sin", tshow1), ("cos", tshow2)])
        tshow1()
        zoom!(7200.0, 14400.0)         # 02:00 - 04:00 after t[1]
        user_btn("cos").clicks[] += 1
        @test wait_until(() -> ylabels() == ["c"])
        # t0 of the new plot is t[7], one hour later: 01:00 - 03:00 after it
        @test shows((3600.0, 10800.0); atol=1e-3)
        MakieControlPlots.close("zoom")
    end

    @testset "plotx checkboxes" begin
        import MakieControlPlots: _LAST_AXES, _LAST_FIG, _check_checkboxes,
                                  _controls_width, _CALLBACK_PENDING
        import Makie

        @test _check_checkboxes(nothing) === nothing
        @test _check_checkboxes([("a", false, s -> s), ("b", true, s -> s, true)]) === nothing
        @test_throws ArgumentError _check_checkboxes(("a", false, s -> s))
        @test_throws ArgumentError _check_checkboxes([("a", s -> s)])
        @test_throws ArgumentError _check_checkboxes([("", false, s -> s)])
        @test_throws ArgumentError _check_checkboxes([("a", 1, s -> s)])
        @test_throws ArgumentError _check_checkboxes([("a", false, () -> 1)])
        @test_throws ArgumentError _check_checkboxes([("a", false, s -> s, 1)])
        @test_throws ArgumentError plotx(X, Y; checkboxes=[("a", false)])

        function wait_until(cond)
            for _ in 1:50
                cond() && return true
                sleep(0.1)
            end
            return cond()
        end
        checkbox() = only(filter(b -> b isa Makie.Checkbox, _LAST_FIG[].content))
        labels() = [string(l.text[]) for l in _LAST_FIG[].content if l isa Makie.Label]
        ylabels() = [ax.ylabel[] for ax in _LAST_AXES[]]

        # The checkbox is drawn with the given state; a click calls f with the
        # new state, and f redraws the window with that state.
        double = Ref(false)
        buttons = Any[]
        function show()
            plotx(X, Y, (double[] ? 2 : 1) .* Y;
                  ylabels=double[] ? ["a", "2b"] : ["a", "b"], fig="checkboxes",
                  disp=true, callbacks=buttons,
                  checkboxes=[("double", double[], s -> (double[] = s; show()))])
        end
        push!(buttons, ("again", show))
        show()
        @test checkbox().checked[] == false
        @test "double" in labels()
        @test only(filter(b -> b isa Makie.Button && b.label[] == "again",
                          _LAST_FIG[].content)) isa Makie.Button
        # The gap between the button and the checkbox is larger than the one
        # between buttons.
        bb(o) = o.layoutobservables.computedbbox[]
        btn = only(filter(b -> b isa Makie.Button && b.label[] == "again",
                          _LAST_FIG[].content))
        gap = bb(btn).origin[2] - (bb(checkbox()).origin[2] + bb(checkbox()).widths[2])
        @test gap >= MakieControlPlots._CHECKBOX_GAP
        checkbox().checked[] = true
        @test wait_until(() -> ylabels() == ["a", "2b"])
        @test double[]
        @test checkbox().checked[] == true
        checkbox().checked[] = false
        @test wait_until(() -> ylabels() == ["a", "b"])
        @test isempty(_CALLBACK_PENDING)
        # Only checkboxes, no buttons: the column is there and wide enough.
        plotx(X, Y; ylabels=["a"], fig="checkboxes", disp=true,
              checkboxes=[("a long checkbox label", false, s -> nothing)])
        @test checkbox() isa Makie.Checkbox
        @test _controls_width(MakieControlPlots._user_controls(nothing,
                  [("a long checkbox label", false, s -> nothing)])) >
              _controls_width([("a long checkbox label", () -> nothing)])
        MakieControlPlots.close("checkboxes")
    end

    @testset "plotx twin y-axis needs two curves" begin
        import MakieControlPlots: _LAST_BUILDER, _extract_axes
        import Makie: GridLayout

        # A single curve cannot fill two axes: the channel falls back to one,
        # labeled by the left-hand entry, rather than drawing an empty axis.
        plotx(X, Y, 2 .* Y; ylabels=[["left", "right"], "c"], disp=true)
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test length(axs) == 2
        @test axs[1].ylabel[] == "left"
    end

    @testset "plotx yerr" begin
        import CairoMakie, Makie
        import Makie: GridLayout, FileIO
        import MakieControlPlots: _channel_yerr, _export_figure, _LAST_BUILDER

        E = fill(0.05, length(X))

        # Per-channel selection: a vector picks per channel, a bare numeric
        # vector is channel 1 only, and nothing anywhere means no bars.
        @test _channel_yerr(nothing, 1) === nothing
        @test _channel_yerr([E, nothing], 1) === E
        @test _channel_yerr([E, nothing], 2) === nothing
        @test _channel_yerr([E], 2) === nothing
        @test _channel_yerr(E, 1) === E
        @test _channel_yerr(E, 2) === nothing

        # An error series must actually change the rendering -- a silently
        # ignored yerr would otherwise pass every other test here.
        CairoMakie.activate!()
        mktempdir() do dir
            plotx(X, Y, 2 .* Y; ylabels=["a","b"], disp=true)
            plain = joinpath(dir, "plain.png")
            _export_figure(plain, _LAST_BUILDER[])

            plotx(X, Y, 2 .* Y; ylabels=["a","b"], yerr=[E, nothing], disp=true)
            barred = joinpath(dir, "barred.png")
            _export_figure(barred, _LAST_BUILDER[])

            @test isfile(plain) && isfile(barred)
            @test FileIO.load(plain) != FileIO.load(barred)
        end

        # `yerr` is a persisted `PlotX` field, unlike `color`/`linestyle`.
        mktempdir() do dir
            p = plotx(X, Y, 2 .* Y; ylabels=["a", "b"], yerr=[E, nothing])
            file = joinpath(dir, "yerr.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.yerr == [E, nothing]
        end

        # The twin-axis and multi-curve paths draw bars too, and must not throw.
        mktempdir() do dir
            plotx(X, [Y, 30 .* Y], 2 .* Y;
                  ylabels=[["left","right"], "c"], yerr=[E, E], disp=true)
            png = joinpath(dir, "twin.png")
            _export_figure(png, _LAST_BUILDER[])
            @test isfile(png)
            @test filesize(png) > 1024
        end
    end

    @testset "plotx xlims" begin
        import CairoMakie, Makie
        import MakieControlPlots: _xrange, _export_figure, _LAST_BUILDER, _LAST_AXES

        @test _xrange(nothing, X) == (first(X), last(X))
        @test _xrange((-1.0, 2.0), X) == (-1.0, 2.0)

        # The kwarg was accepted and stored but never applied before, so assert
        # on the axis limits rather than only on the helper.
        CairoMakie.activate!()
        plotx(X, Y; ylabels=["a"], xlims=(-1.0, 2.0), disp=true)
        lims = _LAST_AXES[][1].finallimits[]
        @test lims.origin[1] ≈ -1.0
        @test lims.origin[1] + lims.widths[1] ≈ 2.0

        # ... and without it the panel still clamps to the data range.
        plotx(X, Y; ylabels=["a"], disp=true)
        lims = _LAST_AXES[][1].finallimits[]
        @test lims.origin[1] ≈ first(X)
        @test lims.origin[1] + lims.widths[1] ≈ last(X)
    end

    @testset "plotx yticks" begin
        import CairoMakie, Makie
        import MakieControlPlots: _LAST_AXES

        CairoMakie.activate!()
        states = ([0, 1], ["swell", "wind sea"])
        p = plotx(X, Y, 2 .* Y; ylabels=["a", "b"], yticks=[nothing, states],
                  disp=true)
        @test p.yticks == [nothing, states]
        axs = _LAST_AXES[]
        @test axs[1].yticks[] isa Makie.Automatic
        @test axs[2].yticks[] == states
        # Fewer entries than channels: the others keep the automatic ticks.
        plotx(X, Y, 2 .* Y; ylabels=["a", "b"], yticks=[states], disp=true)
        @test _LAST_AXES[][1].yticks[] == states
        @test _LAST_AXES[][2].yticks[] isa Makie.Automatic
        # A twin channel applies them to its left axis only.
        plotx(X, [Y, 2 .* Y]; ylabels=[["left", "right"]], yticks=[states],
              disp=true)
        left, right = _LAST_AXES[]
        @test left.yticks[] == states
        @test right.yticks[] isa Makie.Automatic
        # save and load keep them.
        mktempdir() do dir
            file = joinpath(dir, "yticks.jld2")
            MakieControlPlots.save(file, p)
            @test MakieControlPlots.load(file).yticks == [nothing, states]
        end
    end
end
nothing
