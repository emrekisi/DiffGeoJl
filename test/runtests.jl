# Each file also runs alone: julia --startup-file=no --project=. test/frame.jl
# Several names select files: julia --startup-file=no --project=. test/runtests.jl frame algebra
using Test
const FILES = ["statement", "frame", "agreement", "arclength", "parameters", "unitspeed", "algebra", "divisors", "long", "example", "guide",
    "surfaces", "shape", "principal", "charts", "patchsigns", "numerics", "systems", "scalar", "geodesics", "trajectories", "samples", "figures",
    "reference", "tutorials", "project"]
chosen = isempty(ARGS) ? FILES : ARGS
issubset(chosen, FILES) || error("unknown test file. Choose from: $(join(FILES, ", "))")
@testset "DiffGeoJl" begin
    @testset "$f" for f in chosen
        m = Module(Symbol(f))
        Core.eval(m, :(include(path) = Base.include($m, path)))
        Base.include(m, joinpath(@__DIR__, f * ".jl"))
    end
end
