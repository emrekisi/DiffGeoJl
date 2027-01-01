using Test, DiffGeoJl, OrdinaryDiffEqTsit5
include("../guide_setup.jl")

@testset "numerical sessions of M3.md" begin
    typed = sessions(page("M3.md")); k = findfirst(p -> p.first == NEEDS_SOLVER, typed)
    @test k !== nothing && length(typed) - k >= 8
    numerical = Set(first.(typed[k:end]))
    check_sessions(typed; equal=nearly, checked=in(numerical))
end

@testset "sessions of reference/trajectories.md" begin
    typed = sessions(page("reference/trajectories.md"))
    @test length(typed) >= 10
    check_sessions(typed; equal=nearly)
end
