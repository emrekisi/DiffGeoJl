include("setup.jl")

# The guides are checked against the package: each REPL session is typed in again, links must
# lead somewhere, and every public name needs a help text and a place in one of the guides.
include("guide_setup.jl")
const GUIDES = [name => page(name) for name in ("M1.md", "M2.md", "M3.md", "M4.md")]

@testset "sessions of $name" for (name, text) in GUIDES
    typed = collect(Iterators.takewhile(p -> !(p.first in (NEEDS_SOLVER, NEEDS_GRAPHICS)), sessions(text)))
    @test length(typed) > 15
    check_sessions(typed)
end

@testset "sessions of README.md" begin
    typed = sessions(page("README.md"))
    @test !isempty(typed)
    check_sessions(typed)
end

"The anchor that a heading gets on GitHub."
anchor(h) = replace(filter(c -> isletter(c) || isdigit(c) || c in " -_", lowercase(h)), ' ' => '-')
@testset "links of $name" for (name, text) in [GUIDES; "README.md" => page("README.md")]
    links = [(l[1], l[2]) for l in eachmatch(r"\]\(([^)#:]*)(?:#([^)]+))?\)", text)]
    @test !isempty(links)
    for (file, place) in links
        @test ispath(joinpath(ROOT, file))
        place === nothing && continue
        headings = [anchor(h[1]) for h in eachmatch(r"^#+ (.+)$"m, isempty(file) ? text : page(file))]
        @test place in headings
    end
end
@testset "names" begin
    public = setdiff(names(DiffGeoJl), (:DiffGeoJl,))
    @test all(n -> any(occursin("`$n", text) for (_, text) in GUIDES), public)
    @test isempty(Base.Docs.undocumented_names(DiffGeoJl))
end
