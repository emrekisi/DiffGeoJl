# Each file also runs alone: julia --startup-file=no --project=. test/curves.jl
using Test
const FILES = ["input.jl", "algebra.jl", "curves.jl", "surfaces.jl", "portable.jl", "corrections.jl"]
@testset "M0 trial" begin
    @testset "$f" for f in FILES
        m = Module(Symbol(replace(f, ".jl" => "")))
        Core.eval(m, :(include(path) = Base.include($m, path)))
        Base.include(m, joinpath(@__DIR__, f))
    end
end
