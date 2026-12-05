# Tests of src/plot.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "plot.jl" begin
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
end
nothing
