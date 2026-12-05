# When included from the package's main project (e.g. in a REPL started with
# `julia --project`), switch to the test project. Under `Pkg.test()` the active
# project is Pkg's temporary test sandbox, which must be left alone.
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
using Test

# One test file per source file; each can also be run on its own, e.g.
# include("test/test-polars.jl")
const TEST_FILES = ["test-precompile.jl", "test-plot.jl", "test-plotx.jl",
                    "test-plotxy.jl", "test-polars.jl", "test-controls.jl",
                    "test-MakieControlPlots.jl",
                    "test-MakieControlPlotsControlSystemsBaseExt.jl"]

@testset verbose=true "MakieControlPlots" begin
    for file in TEST_FILES
        include(file)
    end
end
nothing
