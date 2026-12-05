# Tests of src/MakieControlPlots.jl
using Pkg
if dirname(Pkg.project().path) == dirname(@__DIR__)
    Pkg.activate(@__DIR__)
end
include("setup.jl")

@testset verbose=true "MakieControlPlots.jl" begin
    @testset "save/load round-trip" begin
        p = plot(X, Y; xlabel="x", ylabel="y")
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.xlabel == p.xlabel
            @test p2.ylabels == p.ylabels
            @test p2.type == p.type
        end
    end

    @testset "save/load Dict format" begin
        p = plot(X, Y; xlabel="x", ylabel="y", label="test_line",
                 xscale=:log10, grid=false, xticks=[0.1, 1.0])
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)

            # Must contain __version__
            raw = JLD2.load(file)["plot"]
            @test raw isa Dict
            @test haskey(raw, :__version__)

            # Round-trip via load()
            p2 = MakieControlPlots.load(file)
            @test p2 isa PlotX
            @test p2.xlabel == "x"
            @test p2.ylabels == "y"
            @test p2.type == 1
            @test p2.label == "test_line"
            @test p2.xscale == :log10
            @test p2.grid == false
            @test p2.xticks == [0.1, 1.0]
        end
    end

    @testset "Upgrade rconvert fills defaults" begin
        # Simulate loading a legacy struct with fewer fields via rconvert
        nt = (X=collect(0.0:0.1:1.0), Y=collect(0.0:0.1:1.0),
              labels=nothing, xlabel="x", ylabels="y", title="old",
              ysize=16, yzoom=nothing, xlims=nothing, ylims=nothing,
              ann=nothing, scatter=false, fig="", type=1, xsize=16,
              legend_position=:auto, legendsize=16, titlesize=18)
        p = JLD2.rconvert(PlotX, nt)
        @test p isa PlotX
        @test p.xlabel == "x"
        @test p.ylabels == "y"
        @test p.title == "old"
        # Fields not in legacy file get defaults
        @test p.xscale == :identity
        @test p.grid == true
        @test p.label == ""
        @test p.xticks === nothing
    end

    @testset "migrate_legacy_plotx_file" begin
        p = plot(X, Y; xlabel="legacy_x", ylabel="legacy_y",
                 title="legacy test")
        mktempdir() do dir
            legacy = joinpath(dir, "legacy.jld2")
            JLD2.save(legacy, "plot", p)

            # Migrate in-place
            result = MakieControlPlots.migrate_legacy_plotx_file(legacy)
            @test result == true

            # Now reads as Dict format
            p2 = MakieControlPlots.load(legacy)
            @test p2 isa PlotX
            @test p2.xlabel == "legacy_x"
            @test p2.ylabels == "legacy_y"
            @test p2.title == "legacy test"

            # Second call returns false (already migrated)
            result2 = MakieControlPlots.migrate_legacy_plotx_file(legacy)
            @test result2 == false
        end
    end

    @testset "migrate_legacy_plotx_file to output_path" begin
        p = plot(X, Y; xlabel="mig", ylabel="test")
        mktempdir() do dir
            legacy = joinpath(dir, "legacy.jld2")
            migrated = joinpath(dir, "migrated.jld2")
            JLD2.save(legacy, "plot", p)

            result = MakieControlPlots.migrate_legacy_plotx_file(legacy;
                                                                 output_path=migrated)
            @test result == true
            @test isfile(migrated)
            @test isfile(legacy)  # original untouched

            p2 = MakieControlPlots.load(migrated)
            @test p2.xlabel == "mig"
            @test p2.ylabels == "test"
        end
    end

    @testset "save/load round-trip all fields" begin
        p = plotx(X, Y, 2 .* Y; labels=["a", "b"],
                 ylabels=["left", "right"], title="multi test",
                 xlims=(0.0, 0.5), ylims=(0.0, 0.25),
                 legend_position=:lt, legendsize=14, titlesize=22,
                 scatter=true, xsize=20, ysize=18)
        mktempdir() do dir
            file = joinpath(dir, "p.jld2")
            MakieControlPlots.save(file, p)
            p2 = MakieControlPlots.load(file)
            @test p2.labels == ["a", "b"]
            @test p2.ylabels == ["left", "right"]
            @test p2.title == "multi test"
            @test p2.xlims == (0.0, 0.5)
            @test p2.ylims == (0.0, 0.25)
            @test p2.legend_position == :lt
            @test p2.legendsize == 14
            @test p2.titlesize == 22
            @test p2.scatter == true
            @test p2.xsize == 20
            @test p2.ysize == 18
        end
    end

    @testset "install_examples" begin
        mktempdir() do dir
            cd(dir) do
                MakieControlPlots.install_examples(false)
                @test isdir("examples")
                @test isfile(joinpath("examples", "menu.jl"))
                @test isfile(joinpath("examples", "basic.jl"))
            end
        end
    end

    @testset "install_examples overwrite=false keeps existing files" begin
        mktempdir() do dir
            cd(dir) do
                mkdir("examples")
                menu_file = joinpath("examples", "menu.jl")
                write(menu_file, "sentinel")

                MakieControlPlots.install_examples(false; overwrite=false)
                @test read(menu_file, String) == "sentinel"
            end
        end
    end
end
nothing
