using Test, DiffGeoJl, OrdinaryDiffEqTsit5
include("../guide_setup.jl")

# The numerical sessions of `M3.md`. The last digits can depend on the computer, so numbers
# with a decimal point are compared with a tolerance and everything else exactly.
const DECIMAL = r"\d+\.\d+(?:e-?\d+)?"
values_(s) = [parse(Float64, m.match) for m in eachmatch(DECIMAL, s)]
nearly(x, y) = split(x, DECIMAL) == split(y, DECIMAL) && all(isapprox(a, b; rtol=1e-6, atol=1e-5) for (a, b) in zip(values_(x), values_(y)))

@testset "numerical sessions of M3.md" begin
    typed = sessions(page("M3.md")); k = findfirst(p -> p.first == NEEDS_SOLVER, typed)
    @test k !== nothing && length(typed) - k >= 8
    numerical = Set(first.(typed[k:end]))
    check_sessions(typed; equal=nearly, checked=in(numerical))
end
