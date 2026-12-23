# Stand-in for MakieControlPlots without Makie: it records the calls, so the
# communication with the worker process can be tested quickly and without a display.
# Not precompiled, to leave the cache of the real package alone.
__precompile__(false)
module MakieControlPlots

import Base: close
using Dates   # as in the real package: loaded types can be received

mutable struct PlotX
    name::Symbol
    args
    kwargs
    title
end

# Types that the client does not know, like a Makie rich text and a color
struct Rich
    children::Vector{Union{Rich, String}}
end
Base.:(==)(a::Rich, b::Rich) = a.children == b.children
Base.String(r::Rich) = join(c isa Rich ? String(c) : c for c in r.children)
struct Color
    r::Float32
end

const DISPLAYED = Any[]
const FILES = Dict{String, PlotX}()

for name in (:plot, :plotx, :plotxy, :plot_polars)
    @eval $name(args...; title="", kwargs...) =
        PlotX($(QuoteNode(name)), args, Dict(kwargs), title)
end
plot2d(pos, reltime=0.0; kwargs...) = (push!(DISPLAYED, (pos, reltime)); nothing)
plot2d(pos, seg::AbstractVector, reltime=0.0; kwargs...) = plot2d(pos, reltime; kwargs...)

Base.display(p::PlotX; new_screen=true) = (push!(DISPLAYED, p.title); nothing)
savefig(filename; output_folder="output") = joinpath(output_folder, filename)
savefig(p::PlotX, filename; output_folder="output") =
    joinpath(output_folder, "$(p.title)-$filename")
save(filename::String, p::PlotX) = (touch(filename); FILES[abspath(filename)] = p; nothing)
load(filename::String) = FILES[abspath(filename)]
close(fig_name::String) = (push!(DISPLAYED, fig_name); nothing)
wait_for_figures() = nothing

end
