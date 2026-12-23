# MakieControlPlotsClient

The plot functions of MakieControlPlots, executed in a separate Julia process.

Loading Makie invalidates much of the precompiled code of ModelingToolkit. In a test
with a model of 10 masses and Julia 1.13, the first build and solve took 2.5 s without
Makie and 53 to 59 s with it. This package does not load Makie: it starts a worker
process that loads MakieControlPlots, and sends it the plot commands.

## Installation

```julia
using Pkg
Pkg.add("MakieControlPlotsClient")
```

Then create the environment of the worker, once per Julia version. This takes several
minutes:

```julia
using MakieControlPlotsClient
install_worker()
```

To use a checkout of the repository instead, run `bin/install` in it and add the package
with `Pkg.develop(path="MakieControlPlots/lib/MakieControlPlotsClient")`. The worker then
uses the environment of the checkout, and `install_worker()` is not needed.

## Usage

Replace `using MakieControlPlots` by `using MakieControlPlotsClient`:

```julia
using MakieControlPlotsClient
start_worker()          # optional: load Makie in the background now

X = 0:0.1:2pi
p = plot(X, sin.(X); xlabel="x", ylabel="sin", fig="basic")
display(p)
savefig("basic.png")
savefig(p, "basic.pdf") # also works for a plot that is not displayed
wait_for_figures()      # in a script: the windows close when the script ends
```

`plot`, `plotx`, `plotxy`, `plot2d`, `plot_polars`, `savefig`, `save`, `load`, `close` and
`wait_for_figures` take the same arguments as in MakieControlPlots. The buttons of the
windows work as usual. Relative paths refer to the working directory of your process.

- `start_worker(; project)` uses another environment for the worker. It must contain
  MakieControlPlots.
- `stop_worker()` stops the worker and closes its windows.

## Examples

In a checkout of the repository, run `bin/install` once, then

```bash
bin/run_client
```

or `jl2`, if you added this alias with `bin/install -i`. This starts Julia with the
client. Type `menu()` to choose one of the examples in the
folder `examples` of the repository. They are the scripts of MakieControlPlots, but run
with the client. `bode-plot.jl` and `callbacks.jl` are left out, because the client does
not support them yet.

## Limitations

- The keywords `callbacks` and `checkboxes` of `plotx` and the function `bode_plot` are
  not supported yet.
- The plot functions return a handle, not a `PlotX` struct. Its fields can be read and
  changed (`p.title = "New title"`), but it is no longer valid after `stop_worker()`.
- Fields with values of Makie types, e.g. a `rich` title of a loaded plot, are read as a
  `WorkerValue`. It can be assigned to a field or passed to a plot function again, but not
  changed. LaTeX labels are normal `LaTeXString`s.
- Arguments may only contain types of packages that MakieControlPlots loads, too. Arrays
  of other packages are converted to `Array`.
- Package extensions that need MakieControlPlots, e.g. those of SymbolicAWEModels and
  VortexStepMethod, are not loaded.
- Do not load MakieControlPlots in the same process: the names clash, and the
  invalidations are back.

## Tests

```bash
julia --project=lib/MakieControlPlotsClient -e 'using Pkg; Pkg.test()'
```

`test/test-client.jl` uses a stand-in for MakieControlPlots and needs no display.
`test/test-figures.jl` opens windows, so it needs a display or `xvfb-run`.

## Maintainer

Uwe Fechner ([ufechner7](https://github.com/ufechner7))

## Use of AI

Most of the code, the tests and the documentation of this package were written with
Claude Code, a tool based on a large language model. All code and documentation were
carefully reviewed and tested by the maintainer.
