# The tests that draw. They use the environment in `graphics/` and need OpenGL 3.3:
#
#     julia --startup-file=no --project=graphics test/graphics/runtests.jl
#
# Names select files, for example `... runtests.jl vectors`. Each file also runs alone. No window
# appears, and all images go to temporary folders.
using Test
const FILES = ["images", "vectors", "window", "example", "guide"]
chosen = isempty(ARGS) ? FILES : copy(ARGS)
issubset(chosen, FILES) || error("unknown test file. Choose from: $(join(FILES, ", "))")
@testset "DiffGeoJl with graphics" begin
    @testset "$f" for f in chosen
        m = Module(Symbol(f))
        Core.eval(m, :(include(path) = Base.include($m, path)))
        Base.include(m, joinpath(@__DIR__, f * ".jl"))
    end
end
