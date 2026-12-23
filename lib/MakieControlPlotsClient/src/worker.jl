# Included into `Main` of the worker process, which has MakieControlPlots loaded. The
# client process calls these functions; see `_call` in MakieControlPlotsClient.jl.
module PlotWorker

import MakieControlPlots as MCP
using Serialization: serialize, deserialize

# The PlotX structs stay here; the client only knows their ids.
const PLOTS = Dict{Int, MCP.PlotX}()
const LAST_ID = Ref(0)

reply(x) = (:value, encode(x))
function reply(p::MCP.PlotX)
    id = LAST_ID[] += 1
    PLOTS[id] = p
    return (:plot, id)
end

# ── Values of types that the client does not know ───────────────────────────
#
# The client loads neither Makie nor its dependencies, so it cannot read e.g. a Makie
# rich text or a color. `encode` replaces such a value, also inside containers, by the
# tuple `(TAG, bytes, text)`, which the client turns into a `WorkerValue`. `decode`
# restores the original when the client sends it back.

const TAG = Symbol("MakieControlPlotsClient.WorkerValue")

# Packages that the client has loaded, too: its dependencies
const SHARED = (:Core, :Base, :Dates, :LaTeXStrings)

is_shared(T::DataType) = nameof(Base.moduleroot(parentmodule(T))) in SHARED &&
                         all(is_shared, T.parameters)
is_shared(T::Union) = is_shared(T.a) && is_shared(T.b)
is_shared(T::UnionAll) = is_shared(Base.unwrap_unionall(T))
is_shared(T::TypeVar) = is_shared(T.ub)
is_shared(_) = true   # Union{} and parameters that are values

# Arrays of these element types contain nothing to encode or decode
const Plain = Union{Base.BitInteger, Base.IEEEFloat, Bool, Nothing, Missing, String, Symbol}

text(x) = hasmethod(String, Tuple{typeof(x)}) ? String(x) : repr(x; context=:limit => true)
opaque(x) = (TAG, sprint(serialize, x) |> codeunits |> Vector{UInt8}, text(x))

encode(x) = is_shared(typeof(x)) ? x : opaque(x)
encode(x::Tuple) = map(encode, x)
encode(x::NamedTuple) = map(encode, x)
encode(x::Pair) = encode(x.first) => encode(x.second)
encode(x::AbstractDict) = Dict{Any, Any}(encode(k) => encode(v) for (k, v) in x)
encode(x::AbstractArray{<:Plain}) = is_shared(typeof(x)) ? x : collect(x)
function encode(x::AbstractArray{T}) where T
    # e.g. a vector of colors: one value instead of one for each element
    isbitstype(T) && return is_shared(typeof(x)) ? x : opaque(x)
    y = map(encode, x)
    return is_shared(typeof(x)) && all(splat(===), zip(x, y)) ? x : y
end

decode(x) = x
decode(x::Tuple{Symbol, Vector{UInt8}, String}) =
    x[1] === TAG ? deserialize(IOBuffer(x[2])) : x
decode(x::Tuple) = map(decode, x)
decode(x::NamedTuple) = map(decode, x)
decode(x::Pair) = decode(x.first) => decode(x.second)
decode(x::AbstractArray{<:Plain}) = x
decode(x::AbstractArray{Any}) = Any[decode(v) for v in x]
decode(x::AbstractArray) = isbitstype(eltype(x)) ? x : [decode(v) for v in x]

# Relative paths (`output_folder`, `savefig`, `save`, `load`) and the save button refer
# to the working directory of the client, which may have changed since the last call.
function prepare(dir, freed)
    cd(dir)   # no check of `pwd()`, which fails if the old directory was deleted
    foreach(id -> delete!(PLOTS, id), freed)
    return nothing
end

api(name, args, kwargs) =
    reply(getglobal(MCP, name)(decode(args)...; decode(kwargs)...))
show_plot(id, new_screen) = (display(PLOTS[id]; new_screen); reply(nothing))
export_plot(id, filename, output_folder) =
    reply(MCP.savefig(PLOTS[id], filename; output_folder))
save_plot(filename, id) = (MCP.save(filename, PLOTS[id]); reply(nothing))
get_field(id, name) = reply(getproperty(PLOTS[id], name))
set_field(id, name, value) = (setproperty!(PLOTS[id], name, decode(value)); reply(nothing))
fields() = reply(fieldnames(MCP.PlotX))

end
