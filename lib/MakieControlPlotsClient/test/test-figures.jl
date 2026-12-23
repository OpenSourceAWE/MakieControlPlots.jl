# Tests with the real MakieControlPlots of this repository in the worker process. They
# need a display (or xvfb-run) and an instantiated main project.
using Test
using MakieControlPlotsClient
import Malt

@testset verbose=true "figures" begin
    stop_worker()
    X = 0:0.1:2pi
    mktempdir() do dir
        cd(dir) do
            p = plot(X, sin.(X); title="sin", fig="sin", disp=true)
            @test p.type == 1
            @test isfile(savefig("sin.png"))
            plotx(X, sin.(X), cos.(X); ylabels=["sin", "cos"], fig="plotx", disp=true)
            @test isfile(savefig("plotx.pdf"))
            hidden = plotxy(sin.(X), cos.(X); fig="hidden")
            path = savefig(hidden, "hidden.png"; output_folder="plots")
            @test path == joinpath("plots", "hidden.png")
            @test isfile(path)
            save("p.jld2", p)
            q = load("p.jld2")
            q.title = "changed"
            display(q)
            @test q.title == "changed"
            # Labels of types that this process has not loaded by itself
            q = plot_polars((alpha=[0.0, 1.0], cl=[0.0, 0.1]))
            @test nameof(typeof(q.xlabel)) === :LaTeXString
            @test all(l -> nameof(typeof(l)) === :LaTeXString, q.ylabels)
            q.xlabel, q.ylabels = q.xlabel, q.ylabels
            worker = getfield(q, :process).worker
            rich = :(MakieControlPlots.Makie.rich("H", MakieControlPlots.Makie.subscript("2");
                                                  color=MakieControlPlots.RGBAf(1, 0, 0, 1)))
            remote(expr) = Malt.remote_call_fetch(Core.eval, worker, Main, expr)
            field = :(PlotWorker.PLOTS[$(getfield(q, :id))].title)
            remote(:($field = $rich; nothing))
            title = q.title
            @test string(title) == "H2"
            q.title = "x"
            q.title = title
            @test remote(:($field == $rich))
            display(q)
            @test isfile(savefig("polars.png"))
            for t in 0:0.1:0.5
                plot2d([[i, 0.0, i + t] for i in 0.0:6.0], t; fig="video")
            end
            close("all")
            wait_for_figures()
        end
    end
    stop_worker()
end
nothing
