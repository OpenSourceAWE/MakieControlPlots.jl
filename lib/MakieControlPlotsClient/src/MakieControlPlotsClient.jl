"""
The plot functions of MakieControlPlots, executed in a separate Julia process.

Loading Makie invalidates much of the precompiled code of ModelingToolkit. This package
does not load Makie: it starts a worker process that does, and sends it the plot commands.
"""
module MakieControlPlotsClient

import Malt
# Not used here, but the values of these types that the worker returns can only be read if
# their packages are loaded. Keep in sync with `SHARED` in worker.jl.
import Dates, LaTeXStrings
import Base: close

export close, install_worker, load, plot, plot2d, plot_polars, plotx, plotxy, save,
    savefig, start_worker, stop_worker, wait_for_figures

const _WORKER_FILE = joinpath(@__DIR__, "worker.jl")
include_dependency(_WORKER_FILE)

mutable struct PlotProcess
    const worker::Malt.Worker
    const project::String
    const loading::Task               # loads MakieControlPlots in the worker
    const plots::Dict{Int, WeakRef}   # the RemotePlots the user may still hold
end

const _PROCESS = Ref{Union{Nothing, PlotProcess}}(nothing)
const _LOCK = ReentrantLock()

"""
    RemotePlot

Handle of a plot in the worker process, returned by the plot functions. It is used like
the `PlotX` struct of MakieControlPlots: `display` shows it, `save` stores it in a file,
and its fields can be read and changed, e.g. `p.title = "New title"`. The data stays in
the worker, so a handle is no longer valid after `stop_worker()`.
"""
mutable struct RemotePlot
    const process::PlotProcess
    const id::Int
end

# ── The worker process ──────────────────────────────────────────────────────

_worker_env() = joinpath(first(DEPOT_PATH), "environments",
                         "makiecontrolplots-client-v$(VERSION.major).$(VERSION.minor)")

# The project of the worker: in a checkout of the MakieControlPlots repository that
# checkout, else the environment created by `install_worker`.
function _default_project()
    repo = normpath(pkgdir(@__MODULE__), "..", "..")
    isfile(joinpath(repo, "src", "MakieControlPlots.jl")) && return repo
    env = _worker_env()
    isfile(joinpath(env, "Project.toml")) && return env
    error("The environment of the plot process does not exist yet. " *
          "Create it once with `install_worker()`.")
end

"""
    install_worker()

Create the environment of the worker process, or update it if it exists: a shared
environment of the first depot that contains only MakieControlPlots. Needed once per
Julia version, but not if this package is used from a checkout of the MakieControlPlots
repository. The installation precompiles Makie, which takes several minutes.
"""
function install_worker()
    env = _worker_env()
    mkpath(env)
    code = """using Pkg; Pkg.add("MakieControlPlots"); Pkg.update(); Pkg.precompile()"""
    run(addenv(`$(Base.julia_cmd()[1]) --startup-file=no --project=$env -e $code`,
               "JULIA_LOAD_PATH" => nothing))
    return nothing
end

"""
    start_worker(; project=nothing)

Start the worker process and let it load MakieControlPlots in the background. Calling this
is optional, because the first plot starts the worker, too; call it at the beginning of a
script to have the worker ready when the first plot is needed.

`project` is the environment of the worker, which must contain MakieControlPlots. The
default is the repository if this package is used from a checkout of MakieControlPlots,
else the environment created by `install_worker`.
"""
function start_worker(; project=nothing)
    @lock _LOCK begin
        p = _PROCESS[]
        if p !== nothing && Malt.isrunning(p.worker)
            isnothing(project) || abspath(project) == p.project ||
                error("The plot process already runs with the project $(p.project). " *
                      "Call `stop_worker()` first.")
            return nothing
        end
        dir = abspath(isnothing(project) ? _default_project() : project)
        sep = Sys.iswindows() ? ";" : ":"
        # JULIA_LOAD_PATH: do not inherit the restricted one of e.g. `Pkg.test`
        w = Malt.Worker(; exeflags=["--project=$dir"],
                        env=["JULIA_LOAD_PATH=@$(sep)@stdlib"])
        loading = Malt.remote_call(Core.eval, w, Main, quote
            import MakieControlPlots
            include($_WORKER_FILE)
            nothing
        end)
        _PROCESS[] = PlotProcess(w, dir, loading, Dict{Int, WeakRef}())
    end
    return nothing
end

"""
    stop_worker()

Stop the worker process. This closes all figures and invalidates the plots returned so
far; store plots that are needed later with `save`. The next plot starts a new worker.
"""
function stop_worker()
    @lock _LOCK begin
        p = _PROCESS[]
        p === nothing || Malt.stop(p.worker)
        _PROCESS[] = nothing
    end
    return nothing
end

# The running worker process, with MakieControlPlots loaded.
function _process()
    p = @lock _LOCK (start_worker(); _PROCESS[]::PlotProcess)
    try
        wait(p.loading)
    catch err
        err isa TaskFailedException || rethrow()
        @lock _LOCK (_PROCESS[] === p && stop_worker())
        error("The plot process could not load MakieControlPlots from the project " *
              "$(p.project):\n" * sprint(showerror, err.task.result))
    end
    return p
end

# ── Calls ───────────────────────────────────────────────────────────────────

# Ids of plots whose handles have been garbage collected.
function _freed!(p::PlotProcess)
    @lock _LOCK begin
        ids = [id for (id, ref) in p.plots if ref.value === nothing]
        foreach(id -> delete!(p.plots, id), ids)
        return ids
    end
end

# Call the function `f` of src/worker.jl. `args` is a tuple, so symbols in it are data.
function _call(p::PlotProcess, f::Symbol, args...)
    dir, freed = pwd(), _freed!(p)
    kind, value = Malt.remote_call_fetch(Core.eval, p.worker, Main, quote
        PlotWorker.prepare($dir, $freed)
        PlotWorker.$f($args...)
    end)
    kind === :plot || return _from_worker(value)
    plot = RemotePlot(p, value)
    @lock _LOCK p.plots[value] = WeakRef(plot)
    return plot
end

function _call(plot::RemotePlot, f::Symbol, args...)
    p = getfield(plot, :process)
    p === _PROCESS[] && Malt.isrunning(p.worker) ||
        error("This plot is lost, because its plot process was stopped.")
    return _call(p, f, args...)
end

# The tag of an encoded value; the same as in worker.jl
const _TAG = Symbol("MakieControlPlotsClient.WorkerValue")

"""
    WorkerValue

A value whose type only the worker process knows, e.g. a Makie `rich` text or a color,
read from a field of a plot. `string` returns its text. It can be assigned to a field or
passed to a plot function, which restores the original value in the worker.
"""
struct WorkerValue
    bytes::Vector{UInt8}   # the serialized value
    text::String
end

Base.:(==)(a::WorkerValue, b::WorkerValue) = a.bytes == b.bytes
Base.hash(v::WorkerValue, h::UInt) = hash(v.bytes, hash(:WorkerValue, h))
Base.print(io::IO, v::WorkerValue) = print(io, v.text)
Base.show(io::IO, v::WorkerValue) = print(io, "WorkerValue(", repr(v.text), ")")

# Replace the encoded values in a reply of the worker
_from_worker(x) = x
_from_worker(x::Tuple{Symbol, Vector{UInt8}, String}) =
    x[1] === _TAG ? WorkerValue(x[2], x[3]) : x
_from_worker(x::Tuple) = map(_from_worker, x)
_from_worker(x::NamedTuple) = map(_from_worker, x)
_from_worker(x::Pair) = _from_worker(x.first) => _from_worker(x.second)
_from_worker(x::Dict{Any, Any}) =
    Dict{Any, Any}(_from_worker(k) => _from_worker(v) for (k, v) in x)
function _from_worker(x::Array{T}) where T
    (isbitstype(T) || T <: Union{Number, Nothing, Missing, AbstractString}) && return x
    y = map(_from_worker, x)
    return all(splat(===), zip(x, y)) ? x : y
end

# The worker can only read types of packages it has loaded, too. Convert containers of
# other packages (e.g. static arrays, views of them) to arrays.
_plain(x) = x
_plain(v::WorkerValue) = (_TAG, v.bytes, v.text)
_plain(x::Tuple) = map(_plain, x)
_plain(x::NamedTuple) = map(_plain, x)
_plain(x::Pair) = _plain(x.first) => _plain(x.second)
_plain(x::Union{Array{<:Base.BitInteger}, Array{<:Base.IEEEFloat}}) = x
_plain(x::AbstractRange) = x
_plain(x::AbstractArray{<:Union{Number, Nothing, Missing}}) = collect(x)
_plain(x::AbstractArray{Any}) = Any[_plain(v) for v in x]
_plain(x::AbstractArray) = [_plain(v) for v in x]

function _api(name::Symbol, args, kwargs)
    for key in (:callbacks, :checkboxes)
        isnothing(get(kwargs, key, nothing)) ||
            throw(ArgumentError("The keyword `$key` is not supported by " *
                                "MakieControlPlotsClient; use MakieControlPlots."))
    end
    kw = Pair{Symbol, Any}[k => _plain(v) for (k, v) in kwargs]
    return _call(_process(), :api, name, _plain(args), kw)
end

for name in (:plot, :plotx, :plotxy, :plot2d, :plot_polars)
    @eval begin
        @doc """
            $($(string(name)))(args...; kwargs...)

        The function `$($(string(name)))` of MakieControlPlots, executed in the worker
        process. See the documentation of MakieControlPlots for the arguments.
        """
        $name(args...; kwargs...) = _api($(QuoteNode(name)), args, kwargs)
    end
end

"""
    savefig(filename; output_folder="output")
    savefig(p::RemotePlot, filename; output_folder="output")

Save the plot displayed last, at its current zoom, or the plot `p` without showing it, as
PNG or PDF file and return its path.
"""
savefig(filename::String; kwargs...) = _api(:savefig, (filename,), kwargs)
savefig(p::RemotePlot, filename::String; output_folder="output") =
    _call(p, :export_plot, getfield(p, :id), filename, output_folder)

"""
    save(filename, p::RemotePlot)

Store the plot `p` in a `.jld2` file, which MakieControlPlots can load, too.
"""
save(filename::String, p::RemotePlot) = _call(p, :save_plot, filename, getfield(p, :id))

"""
    load(filename) -> RemotePlot

Load a plot that was stored with `save`, here or by MakieControlPlots.
"""
load(filename::String) = _api(:load, (filename,), (;))

# Without a running worker there are no figures, so do not start one.
_is_running() = (p = _PROCESS[]; p !== nothing && Malt.isrunning(p.worker))

"""
    close(fig_name::String)

Close the figure with the given name, or all figures if `fig_name` is `"all"`.
"""
function close(fig_name::String)
    _is_running() && _api(:close, (fig_name,), (;))
    return nothing
end

"""
    wait_for_figures()

Block until all figure windows are closed. Needed at the end of a script, because the
windows close when the script ends.
"""
function wait_for_figures()
    _is_running() && _api(:wait_for_figures, (), (;))
    return nothing
end

# ── RemotePlot ──────────────────────────────────────────────────────────────

function Base.display(p::RemotePlot; new_screen=true)
    return _call(p, :show_plot, getfield(p, :id), new_screen)
end

Base.getproperty(p::RemotePlot, name::Symbol) =
    _call(p, :get_field, getfield(p, :id), name)

function Base.setproperty!(p::RemotePlot, name::Symbol, value)
    _call(p, :set_field, getfield(p, :id), name, _plain(value))
    return value
end

Base.propertynames(p::RemotePlot) = _call(p, :fields)

Base.show(io::IO, p::RemotePlot) = print(io, "RemotePlot(", getfield(p, :id), ")")

end
