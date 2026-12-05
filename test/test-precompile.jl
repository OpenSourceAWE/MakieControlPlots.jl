# Tests of src/precompile.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "precompile.jl" begin
    @testset "no plot of the precompile workload is left over" begin
        # In a new process, because this process may have displayed plots already
        code = "using MakieControlPlots; exit(MakieControlPlots._LAST_BUILDER[] === nothing ? 0 : 1)"
        @test success(`$(Base.julia_cmd()) --project=$(Base.active_project()) -e $code`)
    end
end
nothing
