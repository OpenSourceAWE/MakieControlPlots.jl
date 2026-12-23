# Tests of src/controls.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

# A list with one annotation that counts how often it is drawn
struct CountedAnn
    count::Ref{Int}
end
Base.iterate(a::CountedAnn, state=1) =
    state == 1 ? (a.count[] += 1; ((0.5, 0.5, "note"), 2)) : nothing

@testset verbose=true "controls.jl" begin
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

    @testset "savefig writes a plot without showing it" begin
        import Makie: FileIO
        import MakieControlPlots: _LAST_BUILDER, _LAST_FIGSIZE, _SCREENS

        shown = plot(X, Y; disp=true)
        last_builder = _LAST_BUILDER[]
        screens = copy(_SCREENS)
        hidden = plotx(X, Y, 2 .* Y, 3 .* Y, 4 .* Y, 5 .* Y;
                       ylabels=["a","b","c","d","e"], fig="hidden")
        mktempdir() do dir
            path = savefig(hidden, joinpath(dir, "hidden.png"))
            @test isfile(path)
            @test _LAST_BUILDER[] === last_builder
            @test _SCREENS == screens
            display(hidden)
            figsize = _LAST_FIGSIZE[]
            @test size(FileIO.load(path)) == (figsize[2], figsize[1])
        end
        haskey(_SCREENS, "hidden") && MakieControlPlots.close("hidden")

        # With legends, a window needs a layout probe, which builds the axes; an export
        # must build them only once.
        ann = CountedAnn(Ref(0))
        legends = plotx(X, Y, 2 .* Y; labels=["a", "b"], ann=[ann, nothing])
        mktempdir() do dir
            @test isfile(savefig(legends, joinpath(dir, "legends.png")))
        end
        @test ann.count[] == 1
    end
end
# Close the windows that the tests of this file opened
MakieControlPlots.close("all")
nothing
