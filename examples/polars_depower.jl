# Compare the CFD polars of a kite wing in the powered and in the depowered state.
# Depowering reduces the angle of attack of the wing sections and twists the wing,
# so the depowered wing has less lift and more drag at the same angle of attack.
# The numbers are illustrative, not the results of a real simulation.
using MakieControlPlots, LaTeXStrings

α = [-4.0, 0.0, 4.0, 8.0, 12.0, 16.0, 20.0]
# A polar with the lift-to-drag ratio L/D as fourth coefficient
kite_polar(cl, cd, cm; kwargs...) = (alpha=α, cl, cd, cm, ld=cl ./ cd, kwargs...)

powered = kite_polar([0.10, 0.42, 0.74, 1.02, 1.22, 1.30, 1.18],
                     [0.060, 0.065, 0.085, 0.120, 0.170, 0.240, 0.330],
                     [-0.10, -0.11, -0.12, -0.13, -0.13, -0.12, -0.14];
                     label="powered", markers=true)
depowered = kite_polar([-0.05, 0.22, 0.50, 0.74, 0.90, 0.96, 0.88],
                       [0.080, 0.090, 0.115, 0.155, 0.210, 0.285, 0.380],
                       [-0.06, -0.07, -0.08, -0.09, -0.09, -0.08, -0.10];
                       label="depowered", markers=true, linestyle=:dash)

# Four panels (CL, CD, CM and L/D) are shown in a 2×2 grid.
p = plot_polars(powered, depowered;
                title="Kite wing: CFD polars, powered vs. depowered",
                ylabels=[L"C_\mathrm{L}", L"C_\mathrm{D}", L"C_\mathrm{M}", L"L/D"],
                xlims=(-5, 21), fig="polars_depower")
