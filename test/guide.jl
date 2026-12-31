include("setup.jl")

# The guides are checked against the package: each REPL session is typed in again, links must
# lead somewhere, and every public name needs a help text and a place in one of the guides.
const ROOT = joinpath(@__DIR__, "..")
page(name) = replace(read(joinpath(ROOT, name), String), "\r\n" => "\n")
const GUIDES = ["M1.md" => page("M1.md"), "M2.md" => page("M2.md")]

"Pairs of input and printed result. Lines indented by seven spaces continue an input."
function sessions(text)
    out = Pair{String,String}[]
    for block in eachmatch(r"```julia-repl\n(.*?)```"s, text), part in split(block[1], "julia> "; keepempty=false)
        lines = split(rstrip(part), '\n')
        n = something(findfirst(l -> !startswith(l, " "^7), lines[2:end]), length(lines))
        push!(out, join(lines[1:n], '\n') => join(lines[n+1:end], '\n'))
    end
    out
end

@testset "sessions of $name" for (name, text) in GUIDES
    m = Module(:Guide)
    @test length(sessions(text)) > 15
    for (input, printed) in sessions(text)
        x = include_string(m, input)
        shown = x === nothing || endswith(input, ";") ? "" : repr(MIME"text/plain"(), x)
        @test shown == printed
    end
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
