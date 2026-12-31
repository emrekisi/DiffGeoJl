include("setup.jl")

# The guide is checked against the package: each REPL session is typed in again,
# links must lead somewhere, and every public name needs a help text.
const GUIDE = replace(read(joinpath(@__DIR__, "..", "M1.md"), String), "\r\n" => "\n")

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

@testset "sessions" begin
    m = Module(:Guide)
    for (input, printed) in sessions(GUIDE)
        x = include_string(m, input)
        shown = x === nothing || endswith(input, ";") ? "" : repr(MIME"text/plain"(), x)
        @test shown == printed
    end
end

@testset "links and names" begin
    links = [l[1] for l in eachmatch(r"\]\(([^)#:]+)\)", GUIDE)]
    @test !isempty(links) && all(l -> ispath(joinpath(@__DIR__, "..", l)), links)
    public = setdiff(names(DiffGeoJl), (:DiffGeoJl,))
    @test all(n -> occursin("`$n", GUIDE), public)
    @test isempty(Base.Docs.undocumented_names(DiffGeoJl))
end
