# Tests of ext/MakieControlPlotsControlSystemsBaseExt.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "MakieControlPlotsControlSystemsBaseExt.jl" begin
    @testset "bode_plot extension" begin
        import ControlSystemsBase
        import CairoMakie
        CairoMakie.activate!()
        import MakieControlPlots: _export_figure, _LAST_BUILDER

        sys = ControlSystemsBase.tf([1.0], [1.0, 1.0])
        bp = MakieControlPlots.bode_plot(sys; from=-2, to=2, title="lpf")
        @test bp.fig == ""
        @test bp.phase_offset == 0.0 && !bp.ref_lines
        bp2 = MakieControlPlots.bode_plot(sys; phase_offset=-360, ref_lines=true)
        @test bp2.phase_offset == -360.0 && bp2.ref_lines
        # a LaTeX title keeps its type (it is not converted to a plain String)
        tex = MakieControlPlots.LaTeXString("\$f_c = 1\\,\\mathrm{Hz}\$")
        bp3 = MakieControlPlots.bode_plot(sys; title=tex)
        @test bp3.title isa MakieControlPlots.LaTeXString
        ext = Base.get_extension(MakieControlPlots, :MakieControlPlotsControlSystemsBaseExt)
        w = exp10.(range(-2, 2; length=401))
        wc = ext._gain_crossovers(w, 1 ./ w)   # |1/(jω)| = 1 at ω = 1
        @test length(wc) == 1 && isapprox(wc[1], 1.0; rtol=1e-6)
        wp = ext._phase_crossovers(w, -180 .- 90 .* log10.(w))   # -180° at ω = 1
        @test length(wp) == 1 && isapprox(wp[1], 1.0; rtol=1e-6)
        MakieControlPlots.bode_plot(sys; from=-2, to=2, title="lpf", disp=true,
                                    phase_offset=-360, ref_lines=true,
                                    xticks=([0.1, 1.0], ["0.1", "1"]))
        mktempdir() do dir
            png = joinpath(dir, "bode.png")
            _export_figure(png, _LAST_BUILDER[])
            @test isfile(png)
            @test filesize(png) > 1024
        end
    end
end
nothing
