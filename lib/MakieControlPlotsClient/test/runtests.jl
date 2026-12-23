using Test

@testset verbose=true "MakieControlPlotsClient" begin
    include("test-client.jl")
    include("test-figures.jl")
end
nothing
