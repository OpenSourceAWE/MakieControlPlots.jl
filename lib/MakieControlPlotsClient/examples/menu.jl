# Menu of the examples of MakieControlPlots, run with MakieControlPlotsClient. Start it
# with bin/run_client. The example scripts themselves are not changed: `include` replaces
# the name of the package while it loads them.
using MakieControlPlotsClient
using REPL.TerminalMenus

const EXAMPLES_DIR = normpath(@__DIR__, "..", "..", "..", "examples")
# Not supported by the client: bode_plot, the keyword `callbacks` and the import of `plt`
const UNSUPPORTED = ["bode-plot.jl", "callbacks.jl", "plot2d-seg.jl"]

to_client(x) = x
to_client(x::Symbol) = x === :MakieControlPlots ? :MakieControlPlotsClient : x
to_client(x::Expr) = Expr(x.head, map(to_client, x.args)...)

# The show_example files need data files that are not part of the repository.
client_examples() = filter(readdir(EXAMPLES_DIR)) do file
    endswith(file, ".jl") && file != "menu.jl" && !(file in UNSUPPORTED) &&
        !startswith(file, "show_example")
end

run_example(file) =
    Base.invokelatest(Base.include, to_client, Main, joinpath(EXAMPLES_DIR, file))

function client_menu()
    files = client_examples()
    options = [first.(splitext.(files)); "quit"]
    while true
        choice = request("\nType q to quit. Choose example to execute: ",
                         RadioMenu(options; pagesize=8))
        if choice == -1 || choice == length(options)
            println("Left menu. Press <ctrl><d> to quit Julia!")
            return nothing
        end
        result = run_example(files[choice])
        result isa MakieControlPlotsClient.RemotePlot && display(result)
    end
end

isinteractive() && client_menu()
