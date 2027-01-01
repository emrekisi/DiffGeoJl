using Test, DiffGeoJl
include("guide_setup.jl")
include("../tools/reference.jl")

# The entries of `reference/` against the help texts, and the sessions of its pages against the package.
# `test/solver/guide.jl` has the sessions on trajectories, which need a solver.
@testset "entries" begin
    found = Reference.problems()
    @test isempty(found.missing) && isempty(found.unknown) && isempty(found.outdated)
    public = Reference.public_names(); kinds = [x isa Type ? :type : x isa Function ? :function : :constant for x in getfield.(Ref(DiffGeoJl), public)]
    @test [count(==(k), kinds) for k in (:function, :type, :constant)] == [87, 50, 1]
    @test occursin("makes $(length(public)) names available", page("reference/README.md"))
    # A function begins with a signature, and no reference stays without a target.
    @test all(startswith(first(Reference.help_texts(n)), "    ") for (n, k) in zip(public, kinds) if k === :function)
    @test !any(occursin("@ref", page("reference/$p.md")) for p in [Reference.PAGES; "README"])
end

@testset "sessions of reference/$name.md" for name in setdiff(Reference.PAGES, ["trajectories"])
    typed = sessions(page("reference/$name.md"))
    @test length(typed) >= 8
    check_sessions(typed)
end
