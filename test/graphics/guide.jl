using Test, DiffGeoJl
include("../guide_setup.jl")

# The sessions of `M4.md` that draw. The files go to a temporary folder. The earlier sessions are
# typed in as well, since the later ones use their names, and compared by the core tests.
@testset "sessions of M4.md that draw" begin
    typed = sessions(page("M4.md")); k = findfirst(p -> p.first == NEEDS_GRAPHICS, typed)
    @test k !== nothing && length(typed) - k >= 8
    drawing = Set(first.(typed[k:end]))
    cd(() -> check_sessions(typed; equal=nearly, checked=in(drawing)), mktempdir())
end

@testset "sessions of tutorials/geodesic.md" begin
    typed = sessions(page("tutorials/geodesic.md"))
    @test length(typed) >= 25
    folder = mktempdir(); cd(() -> check_sessions(typed; equal=nearly), folder)
    @test sort(readdir(folder)) == ["geodesics.png", "geodesics.png.toml"]
end
