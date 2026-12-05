# Tests of src/polars.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "polars.jl" begin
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
end
nothing
