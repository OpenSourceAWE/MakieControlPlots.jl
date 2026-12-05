# When included from the package's main project (e.g. in a REPL started with
# `julia --project`), switch to the test project. Under `Pkg.test()` the active
# project is Pkg's temporary test sandbox, which must be left alone.
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end

using Test
using MakieControlPlots
using MakieControlPlots: PlotX
using JLD2
using LaTeXStrings
import Makie
import Makie: Figure
Base.display(::Figure) = nothing

X = collect(0.0:0.1:1.0)
Y = X .^ 2

ts = @testset "MakieControlPlots" begin
    @testset "no plot of the precompile workload is left over" begin
        # In a new process, because this process may have displayed plots already
        code = "using MakieControlPlots; exit(MakieControlPlots._LAST_BUILDER[] === nothing ? 0 : 1)"
        @test success(`$(Base.julia_cmd()) --project=$(Base.active_project()) -e $code`)
    end

    @testset "plot(X, Y)" begin
        p = plot(X, Y; xlabel="x", ylabel="y")
        @test p isa PlotX
        @test p.X === X
        @test p.Y === Y
        @test p.xlabel == "x"
        @test p.ylabels == "y"
        @test p.type == 1
    end

    @testset "plot(Y)" begin
        p = plot(Y; xlabel="x", ylabel="y")
        @test p isa PlotX
        @test p.type == 1
        @test length(p.X) == length(Y)
    end

    @testset "plot(Matrix)" begin
        M = rand(10, 3)
        p = plot(M; xlabel="x", ylabel="y", title="Matrix")
        @test p isa PlotX
        @test p.type == 4
        @test length(p.Y) == 3
        @test length(p.Y[1]) == 10
        @test p.Y[1] == M[:, 1]
        @test p.Y[2] == M[:, 2]
        @test p.Y[3] == M[:, 3]
    end

    @testset "plot(X, Matrix)" begin
        X = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
        M = rand(10, 2)
        p = plot(X, M; xlabel="x", ylabel="y", labels=["a", "b"])
        @test p isa PlotX
        @test p.type == 4
        @test length(p.Y) == 2
        @test p.X == X
        @test p.Y[1] == M[:, 1]
        @test p.Y[2] == M[:, 2]
    end

    @testset "plot(X, Ys) multi" begin
        p = plot(X, [Y, 2 .* Y]; labels=["a", "b"])
        @test p isa PlotX
        @test p.type == 4
        @test p.labels == ["a", "b"]
    end

    @testset "plot(X, Ys) errorbars" begin
        Yerr = 0.1 .* ones(length(Y))
        p = plot(X, [(Y, Yerr)]; labels=["a"])
        @test p isa PlotX
        @test p.type == 4
    end

    @testset "plot(X, Y1, Y2) twin-y" begin
        p = plot(X, Y, 2 .* Y; ylabels=["a", "b"])
        @test p isa PlotX
        @test p.type == 5
    end

    @testset "plot(X, [Y1, Y2], Y3) multi-left twin-y" begin
        p = plot(X, [Y, 2 .* Y], 3 .* Y;
                 ylabels=["a", "b"], labels=["a1", "a2", "b"])
        @test p isa PlotX
        @test p.type == 5
    end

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

    @testset "plotxy" begin
        p = plotxy(X, Y)
        @test p isa PlotX
        @test p.type == 3
    end

    @testset "plot_polars" begin
        import MakieControlPlots: _LAST_BUILDER, _extract_axes
        import Makie: GridLayout
        exp = (alpha=X, cl=Y, cd=0.01 .+ Y, label="experiment", scatter=true)
        cfd = (alpha=X, cl=Y, cd=Y, cm=-Y, label="CFD", converged=X .< 0.9)
        p = plot_polars(exp, cfd; cd_lims=(0, 0.1), title="polars")
        @test p isa PlotX
        @test p.type == 6
        @test p.X == [exp, cfd]
        @test p.ylims == (nothing, (0, 0.1), nothing, nothing)
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.type == 6
            @test p2.X == p.X
        end
        # a LaTeX title survives the save/load round-trip
        tex = L"CFD ($\mathrm{Re} = 5 \times 10^6$)"
        p = plot_polars(cfd; title=tex)
        @test p.title isa MakieControlPlots.LaTeXString
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.title isa MakieControlPlots.LaTeXString
            @test p2.title == tex
        end
        # One panel per coefficient that is present
        plot_polars(cfd; disp=true, fig="polars")
        @test length(_extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))) == 3
        plot_polars(exp; disp=true, fig="polars", note="no Cm")
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test length(axs) == 2
        @test axs[2].ylabel[] == L"C_\mathrm{d}"
        # LaTeX labels reach the axis unchanged, not as "$C_d$" text
        plot_polars((alpha=X, cl=Y, label=L"C_l^{exp}"); disp=true, fig="polars",
                    ylabels=[L"c_l", "b", "c"])
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test axs[1].ylabel[] isa LaTeXString
        # ... and so does the legend label of the polar's line
        line = only(filter(p -> p isa Makie.Lines, axs[1].scene.plots))
        @test line.label[] isa LaTeXString
        @test line.label[] == L"C_l^{exp}"
        # A scatter-only polar with a convergence mask: filled markers for the
        # converged points, open (white) markers for the others
        ok = X .< 0.9
        plot_polars((alpha=X, cl=Y, scatter=true, converged=ok, label="CFD");
                    disp=true, fig="polars")
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        sc = filter(p -> p isa Makie.Scatter, axs[1].scene.plots)
        @test length(sc) == 2
        # (an unlabelled plot has no :label attribute, so tell them apart by colour)
        white(p) = Makie.to_color(p.color[]) == Makie.to_color(:white)
        hollow = only(filter(white, sc))
        filled = only(filter(!white, sc))
        @test filled.label[] == "CFD"
        @test length(filled[1][]) == count(ok)
        @test length(hollow[1][]) == count(.!ok)
        # Four panels (with L/D) are laid out in a 2×2 grid
        four = (alpha=X, cl=Y, cd=0.01 .+ Y, cm=-Y, ld=Y ./ (0.01 .+ Y), label="CFD")
        plot_polars(four; disp=true, fig="polars", ld_lims=(0, 50))
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test length(axs) == 4
        cell(ax) = (span = ax.layoutobservables.gridcontent[].span;
                    (first(span.rows), first(span.cols)))
        @test cell.(axs) == [(1, 1), (1, 2), (2, 1), (2, 2)]
        @test axs[4].ylabel[] == L"C_\mathrm{l}/C_\mathrm{d}"
        @test axs[4].limits[][2] == (0, 50)
        # three ylabels (e.g. from a plot saved before L/D existed) still work
        plot_polars(four; disp=true, fig="polars", ylabels=["a", "b", "c"])
        axs = _extract_axes(_LAST_BUILDER[](GridLayout(Figure()[1, 1])))
        @test axs[4].ylabel[] == L"C_\mathrm{l}/C_\mathrm{d}"
        @test_throws ErrorException plot_polars((alpha=X,))
        @test_throws ErrorException plot_polars((cl=Y,))
    end

    @testset "save/load round-trip" begin
        p = plot(X, Y; xlabel="x", ylabel="y")
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.xlabel == p.xlabel
            @test p2.ylabels == p.ylabels
            @test p2.type == p.type
        end
    end

    @testset "headless export" begin
        import MakieControlPlots: _export_figure, _LAST_BUILDER

        cases = [
            () -> plot(X, Y; xlabel="x", ylabel="y", disp=true),
            () -> plot(X, [Y, 2 .* Y]; labels=["a","b"], disp=true),
            () -> plot(X, Y, 2 .* Y;
                       ylabels=["a","b"], labels=["a","b"], disp=true),
            () -> plot(X, [Y, 2 .* Y], 3 .* Y;
                       ylabels=["a","b"], labels=["a1","a2","b"],
                       disp=true),
            () -> plotx(X, Y, 2 .* Y; ylabels=["a","b"], disp=true),
            () -> plotx(X, [Y, 30 .* Y], 2 .* Y;
                        ylabels=[["left","right"], "c"],
                        labels=[["l","r"], nothing], disp=true),
            () -> plotxy(Y, X; xlabel="X", ylabel="Y", disp=true),
            () -> plot_polars((alpha=X, cl=Y, cd=Y, cm=Y, label="a"); disp=true),
            () -> plot(rand(10, 2); title="Matrix", disp=true),
            () -> plot([0.1, 0.2, 0.3], rand(3, 2); title="X+Matrix", disp=true),
        ]
        mktempdir() do dir
            for (i, mk) in enumerate(cases)
                mk()
                png = joinpath(dir, "case$(i).png")
                _export_figure(png, _LAST_BUILDER[])
                @test isfile(png)
                @test filesize(png) > 1024
            end
            plot2d([[1.0,0.0,0.0],[2.0,0.0,0.0]], 0.0;
                   segments=1, fig="p2d")
            plot2d([[1.0,0.0,0.0],[2.5,0.0,0.5]], 0.5;
                   segments=1, fig="p2d")
            png = joinpath(dir, "p2d.png")
            _export_figure(png, _LAST_BUILDER[])
            @test isfile(png)
            @test filesize(png) > 1024
        end
    end

    @testset "export and layout probes keep the active backend" begin
        import CairoMakie
        import MakieControlPlots: _export_figure, _LAST_BUILDER,
                                  _GL_UNAVAILABLE, _with_cairo, GLMakie
        prev_backend = Makie.current_backend()
        prev_gl_unavailable = _GL_UNAVAILABLE[]
        try
            mktempdir() do dir
                plotx(X, Y, 2 .* Y; ylabels=["a","b"], labels=["a","b"],
                      disp=true)
                builder = _LAST_BUILDER[]

                # A backend chosen by the user stays active.
                _GL_UNAVAILABLE[] = false
                CairoMakie.activate!()
                _export_figure(joinpath(dir, "a.png"), builder)
                @test Makie.current_backend() === CairoMakie
                plotx(X, Y, 2 .* Y; ylabels=["a","b"], labels=["a","b"],
                      disp=true)
                @test Makie.current_backend() === CairoMakie

                # GLMakie is restored when it was active and usable.
                GLMakie.activate!()
                _export_figure(joinpath(dir, "b.png"), builder)
                @test Makie.current_backend() === GLMakie
                @test _with_cairo(() -> Makie.current_backend()) === CairoMakie
                @test Makie.current_backend() === GLMakie

                # The headless fallback survives an export and a plotx call.
                _GL_UNAVAILABLE[] = true
                CairoMakie.activate!()
                _export_figure(joinpath(dir, "c.png"), builder)
                @test Makie.current_backend() === CairoMakie
                plotx(X, Y, 2 .* Y; ylabels=["a","b"], labels=["a","b"],
                      disp=true)
                @test Makie.current_backend() === CairoMakie
            end
        finally
            _GL_UNAVAILABLE[] = prev_gl_unavailable
            prev_backend isa Module && prev_backend.activate!()
        end
    end

    @testset "clipboard copy reports whether it worked" begin
        import MakieControlPlots: _copy_clipboard
        # CI may have no clipboard tool: then the copy must fail with a
        # warning instead of an error, and the caller must be told.
        @test _copy_clipboard("[(0.5, 0.25)]") isa Bool
    end

    @testset "export preserves zoom" begin
        import CairoMakie, Makie
        import Makie: GridLayout, FileIO
        CairoMakie.activate!()
        import MakieControlPlots: _export_figure, _LAST_BUILDER, _extract_axes

        plot(X, Y; xlabel="x", ylabel="y", disp=true)
        builder = _LAST_BUILDER[]
        fig = Figure()
        live = _extract_axes(builder(GridLayout(fig[1, 1])))
        @test !isempty(live)
        Makie.limits!(live[1], 0.2, 0.4, 0.0, 0.1)
        mktempdir() do dir
            zoomed = joinpath(dir, "zoomed.png")
            full = joinpath(dir, "full.png")
            _export_figure(zoomed, builder, live)
            _export_figure(full, builder)
            @test isfile(zoomed) && isfile(full)
            @test FileIO.load(zoomed) != FileIO.load(full)
        end
    end

    @testset "saved size matches screen" begin
        import CairoMakie
        import Makie: FileIO
        CairoMakie.activate!()
        import MakieControlPlots: _export_figure, _LAST_BUILDER, _LAST_FIGSIZE

        plotx(X, Y, 2 .* Y, 3 .* Y, 4 .* Y, 5 .* Y;
              ylabels=["a","b","c","d","e"], disp=true)
        figsize = _LAST_FIGSIZE[]
        @test figsize[2] > figsize[1]
        mktempdir() do dir
            png = joinpath(dir, "tall.png")
            _export_figure(png, _LAST_BUILDER[]; figsize)
            img = FileIO.load(png)
            ppu = 1
            @test size(img) == (figsize[2] * ppu, figsize[1] * ppu)
        end
    end

    @testset "bode_plot extension" begin
        import ControlSystemsBase
        import CairoMakie
        CairoMakie.activate!()
        import MakieControlPlots: _export_figure, _LAST_BUILDER

        sys = ControlSystemsBase.tf([1.0], [1.0, 1.0])
        bp = MakieControlPlots.bode_plot(sys; from=-2, to=2, title="lpf")
        @test bp.fig == ""
        @test bp.phase_offset == 0.0 && !bp.ref_lines
        bp2 = MakieControlPlots.bode_plot(sys; phase_offset=-360, ref_lines=true)
        @test bp2.phase_offset == -360.0 && bp2.ref_lines
        # a LaTeX title keeps its type (it is not converted to a plain String)
        tex = MakieControlPlots.LaTeXString("\$f_c = 1\\,\\mathrm{Hz}\$")
        bp3 = MakieControlPlots.bode_plot(sys; title=tex)
        @test bp3.title isa MakieControlPlots.LaTeXString
        ext = Base.get_extension(MakieControlPlots, :MakieControlPlotsControlSystemsBaseExt)
        w = exp10.(range(-2, 2; length=401))
        wc = ext._gain_crossovers(w, 1 ./ w)   # |1/(jω)| = 1 at ω = 1
        @test length(wc) == 1 && isapprox(wc[1], 1.0; rtol=1e-6)
        wp = ext._phase_crossovers(w, -180 .- 90 .* log10.(w))   # -180° at ω = 1
        @test length(wp) == 1 && isapprox(wp[1], 1.0; rtol=1e-6)
        MakieControlPlots.bode_plot(sys; from=-2, to=2, title="lpf", disp=true,
                                    phase_offset=-360, ref_lines=true,
                                    xticks=([0.1, 1.0], ["0.1", "1"]))
        mktempdir() do dir
            png = joinpath(dir, "bode.png")
            _export_figure(png, _LAST_BUILDER[])
            @test isfile(png)
            @test filesize(png) > 1024
        end
    end

    @testset "save/load Dict format" begin
        p = plot(X, Y; xlabel="x", ylabel="y", label="test_line",
                 xscale=:log10, grid=false, xticks=[0.1, 1.0])
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)

            # Must contain __version__
            raw = JLD2.load(file)["plot"]
            @test raw isa Dict
            @test haskey(raw, :__version__)

            # Round-trip via load()
            p2 = MakieControlPlots.load(file)
            @test p2 isa PlotX
            @test p2.xlabel == "x"
            @test p2.ylabels == "y"
            @test p2.type == 1
            @test p2.label == "test_line"
            @test p2.xscale == :log10
            @test p2.grid == false
            @test p2.xticks == [0.1, 1.0]
        end
    end

    @testset "Upgrade rconvert fills defaults" begin
        # Simulate loading a legacy struct with fewer fields via rconvert
        nt = (X=collect(0.0:0.1:1.0), Y=collect(0.0:0.1:1.0),
              labels=nothing, xlabel="x", ylabels="y", title="old",
              ysize=16, yzoom=nothing, xlims=nothing, ylims=nothing,
              ann=nothing, scatter=false, fig="", type=1, xsize=16,
              legend_position=:auto, legendsize=16, titlesize=18)
        p = JLD2.rconvert(PlotX, nt)
        @test p isa PlotX
        @test p.xlabel == "x"
        @test p.ylabels == "y"
        @test p.title == "old"
        # Fields not in legacy file get defaults
        @test p.xscale == :identity
        @test p.grid == true
        @test p.label == ""
        @test p.xticks === nothing
    end

    @testset "migrate_legacy_plotx_file" begin
        p = plot(X, Y; xlabel="legacy_x", ylabel="legacy_y",
                 title="legacy test")
        mktempdir() do dir
            legacy = joinpath(dir, "legacy.jld2")
            JLD2.save(legacy, "plot", p)

            # Migrate in-place
            result = MakieControlPlots.migrate_legacy_plotx_file(legacy)
            @test result == true

            # Now reads as Dict format
            p2 = MakieControlPlots.load(legacy)
            @test p2 isa PlotX
            @test p2.xlabel == "legacy_x"
            @test p2.ylabels == "legacy_y"
            @test p2.title == "legacy test"

            # Second call returns false (already migrated)
            result2 = MakieControlPlots.migrate_legacy_plotx_file(legacy)
            @test result2 == false
        end
    end

    @testset "migrate_legacy_plotx_file to output_path" begin
        p = plot(X, Y; xlabel="mig", ylabel="test")
        mktempdir() do dir
            legacy = joinpath(dir, "legacy.jld2")
            migrated = joinpath(dir, "migrated.jld2")
            JLD2.save(legacy, "plot", p)

            result = MakieControlPlots.migrate_legacy_plotx_file(legacy;
                                                                 output_path=migrated)
            @test result == true
            @test isfile(migrated)
            @test isfile(legacy)  # original untouched

            p2 = MakieControlPlots.load(migrated)
            @test p2.xlabel == "mig"
            @test p2.ylabels == "test"
        end
    end

    @testset "save/load round-trip all fields" begin
        p = plotx(X, Y, 2 .* Y; labels=["a", "b"],
                 ylabels=["left", "right"], title="multi test",
                 xlims=(0.0, 0.5), ylims=(0.0, 0.25),
                 legend_position=:lt, legendsize=14, titlesize=22,
                 scatter=true, xsize=20, ysize=18)
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.labels == ["a", "b"]
            @test p2.ylabels == ["left", "right"]
            @test p2.title == "multi test"
            @test p2.xlims == (0.0, 0.5)
            @test p2.ylims == (0.0, 0.25)
            @test p2.legend_position == :lt
            @test p2.legendsize == 14
            @test p2.titlesize == 22
            @test p2.scatter == true
            @test p2.xsize == 20
            @test p2.ysize == 18
        end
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

    @testset "install_examples" begin
        mktempdir() do dir
            cd(dir) do
                MakieControlPlots.install_examples(false)
                @test isdir("examples")
                @test isfile(joinpath("examples", "menu.jl"))
                @test isfile(joinpath("examples", "basic.jl"))
            end
        end
    end

    @testset "install_examples overwrite=false keeps existing files" begin
        mktempdir() do dir
            cd(dir) do
                mkdir("examples")
                menu_file = joinpath("examples", "menu.jl")
                write(menu_file, "sentinel")

                MakieControlPlots.install_examples(false; overwrite=false)
                @test read(menu_file, String) == "sentinel"
            end
        end
    end
end
nothing