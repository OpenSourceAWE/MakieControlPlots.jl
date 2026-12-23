# Tests of the communication with the worker process, with the stand-in for
# MakieControlPlots in test/stub: fast, and no display is needed.
using Test, Dates
using MakieControlPlotsClient
import MakieControlPlotsClient as MCPC
import Malt

# Evaluate `expr` in the worker
remote(expr) = Malt.remote_call_fetch(Core.eval, MCPC._process().worker, Main, expr)
# The newest call that the stand-in recorded
last_displayed() = remote(:(last(MakieControlPlots.DISPLAYED)))

# An array type that the worker does not know
struct MyVector{T} <: AbstractVector{T}
    data::Vector{T}
end
Base.size(v::MyVector) = size(v.data)
Base.getindex(v::MyVector, i::Int) = v.data[i]

@testset verbose=true "client" begin
    stop_worker()
    @test close("all") === nothing          # does not start a worker
    @test wait_for_figures() === nothing
    @test MCPC._PROCESS[] === nothing
    start_worker(; project=joinpath(@__DIR__, "stub"))
    X = 0:0.1:1
    plot(X, X)      # outside of the testsets below: if the worker fails, stop here

    @testset "arguments" begin
        p = plotx(X, sin.(X), [1.0, nothing]; title="t", ylims=[nothing, (0, 1)],
                  legend_position=:lt)
        @test p isa MCPC.RemotePlot
        @test p.name === :plotx
        @test isequal(p.args, (X, sin.(X), [1.0, nothing]))
        @test p.kwargs[:ylims] == [nothing, (0, 1)]
        @test p.kwargs[:legend_position] === :lt
        @test plotxy(MyVector([1.0, 2.0]), view([3.0, 4.0], 1:2)).args ==
              ([1.0, 2.0], [3.0, 4.0])
        @test plot([DateTime(2026)], [1]).args == ([DateTime(2026)], [1])
        @test plot_polars((; alpha=MyVector([1.0]), label="a")).args ==
              ((; alpha=[1.0], label="a"),)
        @test plot2d([MyVector([1.0, 2.0, 3.0])], 0.5) === nothing
        @test last_displayed() == ([[1.0, 2.0, 3.0]], 0.5)
    end
    @testset "RemotePlot" begin
        p = plot(X, X; title="a")
        p.title = "b"
        @test p.title == "b"
        @test :title in propertynames(p)
        display(p)
        @test last_displayed() == "b"
        mktempdir() do dir
            cd(dir) do                      # relative to the directory of the client
                save("p.bin", p)
                @test isfile(joinpath(dir, "p.bin"))
                @test load("p.bin").title == "b"
            end
        end
        @test savefig("a.png"; output_folder="out") == joinpath("out", "a.png")
        @test savefig(p, "a.png") == joinpath("output", "b-a.png")
        @test savefig(p, "a.png"; output_folder="out") == joinpath("out", "b-a.png")
        close("fig")
        @test last_displayed() == "fig"
    end
    @testset "types of the worker" begin
        p = plot(X, X)
        id = getfield(p, :id)
        # Set a field in the worker and return the value it has there
        inject(expr) = remote(:(PlotWorker.PLOTS[$id].title = $expr; nothing))
        same(expr) = remote(:(PlotWorker.PLOTS[$id].title == $expr))
        rich = :(MakieControlPlots.Rich(["a", MakieControlPlots.Rich(["b"])]))
        inject(rich)
        label = p.title
        @test label isa MCPC.WorkerValue
        @test string(label) == "ab"
        @test label == p.title
        p.title = "x"
        p.title = label
        @test same(rich)
        nested = :(["plain", nothing, [$rich, "c"], (1, $rich)])
        inject(nested)
        labels = p.title
        @test labels[1:2] == ["plain", nothing]
        @test labels[3] == [label, "c"]
        @test labels[4] == (1, label)
        p.title = "x"
        p.title = labels
        @test same(nested)
        @test plot(X, X; title=label).title == label      # as an argument
        colors = :([MakieControlPlots.Color(1), MakieControlPlots.Color(2)])
        inject(colors)
        p.title = p.title
        @test same(colors)
    end
    @testset "garbage collection" begin
        n() = remote(:(length(PlotWorker.PLOTS)))
        make() = (foreach(_ -> plot(X, X), 1:20); nothing)
        make()
        GC.gc()
        keep = plot(X, X)
        @test n() < 20
        @test keep.name === :plot
    end
    @testset "errors" begin
        @test_throws ArgumentError plotx(X, X; callbacks=[("a", () -> nothing)])
        @test_throws ArgumentError plotx(X, X; checkboxes=[("a", true, identity)])
        @test plotx(X, X; callbacks=nothing) isa MCPC.RemotePlot
        @test_throws Malt.RemoteException load("does-not-exist")
        @test_throws ErrorException start_worker(; project=tempdir())
        p = plot(X, X)
        stop_worker()
        @test_throws ErrorException p.title
        @test_throws ErrorException savefig(p, "a.png")
        mktempdir() do dir                  # a project without MakieControlPlots
            write(joinpath(dir, "Project.toml"), "")
            start_worker(; project=dir)
            @test_throws "could not load MakieControlPlots" plot(X, X)
            @test MCPC._PROCESS[] === nothing
        end
    end
    @testset "Makie is not loaded" begin
        @test !any(id.name in ("Makie", "FixedPointNumbers")
                   for id in keys(Base.loaded_modules))
    end
    stop_worker()
end
nothing
