include("setup.jl")
include("../script_setup.jl")

# The script writes into the folder named by its first argument. The statements are those that do
# not depend on the last digits, in the order of the script.
@testset "figures.jl" begin
    names_ = ["sphere.png", "saddle.png", "saddle_maps.svg", "saddle_maps.pdf", "cylinder.png", "strip.svg", "strip.pdf", "exit.png", "cubic.svg", "curvature.svg", "gap.svg", "helix.png"]
    given = copy(ARGS); copy!(ARGS, [FOLDER])
    try
        check_script("figures.jl", (
            "N along X_u x X_v:  K = 1/4,  H = -1/2", "N along X_v x X_u (reversed):  K = 1/4,  H = 1/2", "saved sphere.png and sphere.png.toml", "saved saddle.png",
            "sequential scale on [-4, -0.0493827]", "diverging scale on [-0.384874, 0.384874]", "saved saddle_maps.svg", "saved saddle_maps.pdf",
            "isometric(cylinder, strip): true", "saved cylinder.png", "saved strip.svg", "saved strip.pdf", "below 1e-14 at all 25 states: true", "below 1e-7: true",
            "[chart_exit]", "57 of 65 nodes valid, 56 of 64 edges connected", "saved exit.png", "saved cubic.svg", "saved curvature.svg", "saved gap.svg",
            "9 arrows: tangent T, drawn at 2 times the true length", "saved helix.png"))
    finally
        copy!(ARGS, given)
    end
    @test Set(readdir(FOLDER)) == Set([names_; names_ .* ".toml"])
    for name in names_
        path = joinpath(FOLDER, name); d = TOML.parsefile(path * ".toml"); ending = splitext(name)[2]
        @test d["schema"] == "DiffGeoJl.figure.1" && d["image"]["file"] == name && d["image"]["format"] == ending[2:end] && !isempty(d["caption"])
        # A bar of colours or the axis of a graph names the only quantity in some of them.
        @test isempty(d["legend"]) == (splitext(name)[1] in ("saddle", "saddle_maps", "curvature"))
        ending == ".png" && @test png_size(path) == Tuple(3 .* d["size"])
        ending == ".svg" && @test (s_ = read(path, String); occursin("viewBox=\"0 0 $(join(d["size"], ' '))\"", s_) && !occursin("<image", s_))
        ending == ".pdf" && @test (b = read(path); String(b[1:5]) == "%PDF-" && !occursin("/Image", String(copy(b))))
    end
    @test all(s_ -> !s_.config.visible, GLMakie.ALL_SCREENS)
end
