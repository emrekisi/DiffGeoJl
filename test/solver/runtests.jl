# The tests that need a numerical solver. They use the environment in `solver/`:
#
#     julia --startup-file=no --project=solver test/solver/runtests.jl
#
# Names select files, for example `... runtests.jl accuracy`. Each file also runs alone.
using Test
const FILES = ["accuracy", "geometry", "boundaries", "requests", "samples", "example", "guide"]
chosen = isempty(ARGS) ? FILES : ARGS
issubset(chosen, FILES) || error("unknown test file. Choose from: $(join(FILES, ", "))")
@testset "DiffGeoJl with a solver" begin
    @testset "$f" for f in chosen
        m = Module(Symbol(f))
        Core.eval(m, :(include(path) = Base.include($m, path)))
        Base.include(m, joinpath(@__DIR__, f * ".jl"))
    end
end
