# Compare CFD polars of the NACA0012 (Re = 5e6, k-ω SST) with the measurements of
# Ladson (NASA TM-4074, 1988, Re = 6e6, transition tripped with 80 grit).
using MakieControlPlots, LaTeXStrings

ladson = (alpha=[-4.04, -2.14, -0.05, 2.05, 4.04, 6.09, 8.30, 10.12, 11.13, 12.12,
                 13.08, 14.22, 15.26, 16.30, 17.13, 18.02, 19.08],
          cl=[-0.4417, -0.2385, -0.0126, 0.2125, 0.4316, 0.6546, 0.8873, 1.0707, 1.1685,
              1.2605, 1.3455, 1.4365, 1.5129, 1.5739, 1.6116, 0.9967, 1.1358],
          cd=[0.00871, 0.00800, 0.00809, 0.00816, 0.00823, 0.00885, 0.01050, 0.01201,
              0.01239, 0.01332, 0.01503, 0.01625, 0.01900, 0.02218, 0.02560, 0.18785,
              0.27292],
          label="experiment, 80 grit", scatter=true)

α = [0.0, 10.0, 12.5, 15.0, 17.5, 20.0]
converged = [true, true, true, true, true, false]
cfd = (alpha=α, cl=[0.001, 1.0381, 1.2541, 1.3770, 1.2559, 0.9199],
       cd=[0.0093, 0.02259, 0.03136, 0.04495, 0.08282, 0.18995],
       cm=[0.0, 0.0057, 0.0099, 0.0194, 0.0081, -0.0521], label="CFD", converged)
pressure = (alpha=α, cd=[0.0028, 0.01694, 0.02623, 0.04038, 0.07910, 0.18712],
            label="CFD, pressure", converged)
friction = (alpha=α, cd=[0.0065, 0.00565, 0.00513, 0.00457, 0.00372, 0.00283],
            label="CFD, friction", converged)

p = plot_polars(ladson, cfd, pressure, friction;
                title=L"NACA0012: CFD ($\mathrm{Re} = 5 \times 10^6$) vs. Ladson ($\mathrm{Re} = 6 \times 10^6$, tripped)",
                xlims=(-5, 21), cl_lims=(-0.5, 1.8), cd_lims=(0, 0.1),
                note="Open markers: not converged. Points above Cd = 0.1 are outside the axis.",
                fig="polars")
