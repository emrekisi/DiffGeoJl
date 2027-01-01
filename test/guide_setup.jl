# Shared by the tests of the guides, with and without a solver or a graphics package.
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
"The anchor that a heading gets on GitHub, and all of them in a page."
anchor(h) = replace(filter(c -> isletter(c) || isdigit(c) || c in " -_", lowercase(h)), ' ' => '-')
anchors(name) = [anchor(h[1]) for h in eachmatch(r"^#+ (.+)$"m, replace(page(name), r"```.*?```"s => ""))]
"The links of a page inside of the package, as pairs of a path from `ROOT` and an anchor."
function links(name)
    text = replace(page(name), r"```.*?```"s => "")
    [(isempty(l[1]) ? name : replace(normpath(joinpath(dirname(name), l[1])), '\\' => '/'), l[2]) for l in eachmatch(r"\]\(([^)#:]*)(?:#([^)]+))?\)", text)]
end
# The first session of `M3.md` that needs the environment in `solver/`, and of `M4.md` that needs `graphics/`. All later ones do, too.
const NEEDS_SOLVER, NEEDS_GRAPHICS = "using OrdinaryDiffEqTsit5", "import GLMakie, CairoMakie"

"What the REPL prints for an input typed into the module `m`. Of an error this is the first line."
function answer(m, input)
    x = try
        Base.invokelatest(include_string, m, input)     # the input may load a package whose methods are newer
    catch e
        e isa InterruptException && rethrow()
        return "ERROR: " * first(split(Base.invokelatest(sprint, showerror, e isa LoadError ? e.error : e), '\n'))
    end
    x === nothing || endswith(input, ";") ? "" : Base.invokelatest(repr, MIME"text/plain"(), x)
end
"An input failed, although its page prints no error."
fails(shown, printed) = startswith(shown, "ERROR: ") && !startswith(printed, "ERROR: ")

"""
Type in the sessions and compare what they print. All of them run in one module. Only those
with `checked(input)` are compared. None may fail unless its page prints the error.
"""
function check_sessions(typed; equal=(==), checked=_ -> true)
    m = Module(:Guide)
    for (input, printed) in typed
        shown = answer(m, input)
        checked(input) || fails(shown, printed) ? (@test equal(shown, printed)) : nothing
    end
end
# The last digits of a numerical result can depend on the computer, so numbers with a decimal
# point are compared with a tolerance and everything else exactly.
const DECIMAL = r"\d+\.\d+(?:e-?\d+)?"
values_(s) = [parse(Float64, m.match) for m in eachmatch(DECIMAL, s)]
nearly(x, y) = split(x, DECIMAL) == split(y, DECIMAL) && all(isapprox(a, b; rtol=1e-6, atol=1e-5) for (a, b) in zip(values_(x), values_(y)))
