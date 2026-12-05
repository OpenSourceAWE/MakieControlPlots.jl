# Tests of src/plotxy.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "plotxy.jl" begin
    @testset "plotxy" begin
        p = plotxy(X, Y)
        @test p isa PlotX
        @test p.type == 3
    end
end
nothing
