# Shared by the tests of the guides, with and without a solver.
const ROOT = joinpath(@__DIR__, "..")
page(name) = replace(read(joinpath(ROOT, name), String), "\r\n" => "\n")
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
"The first session of `M3.md` that needs the environment in `solver/`. All later ones do, too."
const NEEDS_SOLVER = "using OrdinaryDiffEqTsit5"

"""
Type in the sessions and compare what they print. All of them run in one module. Only those
with `checked(input)` are compared.
"""
function check_sessions(typed; equal=(==), checked=_ -> true)
    m = Module(:Guide)
    for (input, printed) in typed
        x = include_string(m, input)
        shown = x === nothing || endswith(input, ";") ? "" : repr(MIME"text/plain"(), x)
        checked(input) && @test equal(shown, printed)
    end
end
