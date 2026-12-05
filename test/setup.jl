# Shared setup of the test files, included by each of them.
using Test
using MakieControlPlots
using MakieControlPlots: PlotX
using JLD2
using LaTeXStrings
import Makie
import Makie: Figure
Base.display(::Figure) = nothing

X = collect(0.0:0.1:1.0)
Y = X .^ 2
