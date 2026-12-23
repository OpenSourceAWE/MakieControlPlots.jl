# Included into `Main` of the worker process, which has MakieControlPlots loaded. The
# client process calls these functions; see `_call` in MakieControlPlotsClient.jl.
module PlotWorker

import MakieControlPlots as MCP

# The PlotX structs stay here; the client only knows their ids.
const PLOTS = Dict{Int, MCP.PlotX}()
const LAST_ID = Ref(0)

reply(x) = (:value, x)
function reply(p::MCP.PlotX)
    id = LAST_ID[] += 1
    PLOTS[id] = p
    return (:plot, id)
end

# Relative paths (`output_folder`, `savefig`, `save`, `load`) and the save button refer
# to the working directory of the client, which may have changed since the last call.
function prepare(dir, freed)
    cd(dir)   # no check of `pwd()`, which fails if the old directory was deleted
    foreach(id -> delete!(PLOTS, id), freed)
    return nothing
end

api(name, args, kwargs) = reply(getglobal(MCP, name)(args...; kwargs...))
show_plot(id, new_screen) = (display(PLOTS[id]; new_screen); reply(nothing))
save_plot(filename, id) = (MCP.save(filename, PLOTS[id]); reply(nothing))
get_field(id, name) = reply(getproperty(PLOTS[id], name))
set_field(id, name, value) = (setproperty!(PLOTS[id], name, value); reply(nothing))
fields() = reply(fieldnames(MCP.PlotX))

end
