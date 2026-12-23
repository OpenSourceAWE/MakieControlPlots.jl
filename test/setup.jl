# Shared setup of the test files, included by each of them.
using Test
using MakieControlPlots
using MakieControlPlots: PlotX
using JLD2
using LaTeXStrings
import Makie
import Makie: Figure
# Only once, because defining the method again prints a warning.
if !@isdefined(DISPLAY_DISABLED)
    Base.display(::Figure) = nothing
    const DISPLAY_DISABLED = true
end

X = collect(0.0:0.1:1.0)
Y = X .^ 2
