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

@testset "sessions of $name" for name in ("README.md", "INSTALL.md")
    typed = sessions(page(name))
    @test !isempty(typed)
    check_sessions(typed)
end

"All pages of the package, without the ones of the published explorer in `docs/`."
documents() = [replace(joinpath(folder, f), '\\' => '/') for folder in ("", "m0", "m0/requests", "reference", "tutorials")
    for f in readdir(joinpath(ROOT, folder)) if endswith(f, ".md")]
@testset "links" begin
    pages = documents()
    @test issubset([first.(GUIDES); "README.md"; "reference/README.md"; "tutorials/helix.md"], pages)
    @testset "$name" for name in pages
        found = links(name)
        @test !isempty(found) || name == "m0/requests/README.md"
        for (file, place) in found
            ok = ispath(joinpath(ROOT, file)) && (place === nothing || place in anchors(file))
            ok || println("$name has a broken link to ", file, place === nothing ? "" : "#$place")
            @test ok
        end
    end
end
@testset "names" begin
    public = setdiff(names(DiffGeoJl), (:DiffGeoJl,))
    @test all(n -> any(occursin("`$n", text) for (_, text) in GUIDES), public)
    @test isempty(Base.Docs.undocumented_names(DiffGeoJl))
end
