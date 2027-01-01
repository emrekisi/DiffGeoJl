include("setup.jl")
using Random: Xoshiro

# A typeset formula is what a reader sees and copies, so a lost bracket would be a wrong result. The tree
# of a formula is read here in the way a mathematician reads it, without a look at the expression.
# The value of this reading is compared with the value of the exact text.

const OPERATORS = ("+", "−", "⋅", "\u2062", "\u2061", "(", ")", "|")
"The parts of a row in one list. Brackets and bars keep what stands between them together."
function pieces(x)
    x[1] == "mrow" || return Any[x]
    length(x) == 4 && x[2] == ["mo", "("] && x[4] == ["mo", ")"] && return Any[Any["group", x[3]]]
    length(x) == 4 && x[2] == ["mo", "|"] && x[4] == ["mo", "|"] && return Any[Any["bars", x[3]]]
    reduce(vcat, (pieces(y) for y in x[2:end]); init=Any[])
end
is_operator(x, s) = x[1] == "mo" && x[2] == s
"The value of a formula by the usual rules: signs and sums last, then products from left to right, then functions, powers and fractions."
function reading(x, env)
    xs = filter(y -> y[1] != "mspace", pieces(x)); k = Ref(1); more() = k[] <= length(xs)
    @assert all(y -> y[1] != "mo" || y[2] in OPERATORS, xs)
    function factor()
        local v, y = nothing, xs[k[]]; k[] += 1
        name = y[1] == "mi" ? y[2] : y[1] == "msup" && y[2][1] == "mi" ? y[2][2] : ""
        if name in ("sin", "cos", "tan", "ln")
            @assert is_operator(xs[k[]], "\u2061"); arg = xs[k[]+1]; k[] += 2
            # Without brackets the argument has to be one symbol or number. Otherwise its end would not be clear.
            @assert arg[1] in ("group", "mi", "mn", "msub"); v = Dict("sin" => sin, "cos" => cos, "tan" => tan, "ln" => log)[name](reading(arg, env))
            return y[1] == "msup" ? (n = reading(y[3], env); @assert n > 0; v^n) : v
        end
        atom(y, env)
    end
    function product()
        local v = factor()
        while more() && !is_operator(xs[k[]], "+") && !is_operator(xs[k[]], "−")
            touching = is_operator(xs[k[]], "\u2062"); @assert touching || is_operator(xs[k[]], "⋅"); k[] += 1
            @assert !(touching && begins_with_digit(xs[k[]]) && xs[k[]-2][1] != "group")      # 2 3 would be read as 23, and x 2 as an index
            v *= factor()
        end
        v
    end
    minus = is_operator(xs[1], "−"); k[] += minus; v = minus ? -product() : product()
    while more()
        s = xs[k[]][2]; k[] += 1; @assert !is_operator(xs[k[]], "−"); w = product(); v = s == "+" ? v + w : v - w
    end
    v
end
begins_with_digit(x) = x[1] == "mn" || x[1] == "msup" && begins_with_digit(x[2])
function atom(y, env)
    y[1] == "group" && return reading(y[2], env)
    y[1] == "bars" && return abs(reading(y[2], env))
    y[1] == "mn" && return parse(BigFloat, y[2])
    y[1] == "mi" && return y[2] == "π" ? BigFloat(pi) : env[y[2]]
    y[1] == "msub" && return env[(y[2][2], y[3][2])]
    y[1] == "mfrac" && return reading(y[2], env) / reading(y[3], env)
    y[1] == "msqrt" && return sqrt(reading(y[2], env))
    if y[1] == "msup"
        y[2] == ["mi", "e"] && return exp(reading(y[3], env))
        @assert y[2][1] in ("mn", "mi", "msub", "msqrt", "mrow") && (y[2][1] != "mrow" || length(pieces(y[2])) == 1)      # a power binds to one symbol, root or bracket
        return reading(y[2], env)^reading(y[3], env)
    end
    error("the element $(y[1]) is not expected here")
end

const NAMES = Dict(:u => "u", :v => "v", :R => "R", :alpha => "α", :du => "du", :y0 => ("y", "0"))
"A random expression as a text with many signs, nested quotients and products of sums."
function random_text(rng, depth)
    pick(xs) = xs[rand(rng, 1:length(xs))]; sub() = random_text(rng, depth - 1)
    depth == 0 && return pick(("u", "v", "R", "alpha", "du", "y0", "2", "3", "7", "1/2", "-1", "-5/3", "pi"))
    k = rand(rng, 1:14)
    k <= 2 ? "($(sub()) + $(sub()))" : k <= 4 ? "($(sub()) - $(sub()))" : k <= 7 ? "($(sub()))*($(sub()))" : k <= 9 ? "($(sub()))/(($(sub()))^2 + 2)" : k == 10 ? "-($(sub()))" :
        k == 11 ? "($(sub()))^$(pick((2, 3)))" : k == 12 ? "$(pick(("sin", "cos")))($(sub()))" : k == 13 ? "sqrt(($(sub()))^2 + 3)" : "$(pick(("abs", "exp")))(($(sub()))/50)"
end

@testset "the typeset form has the value of the text" begin
    rng = Xoshiro(2026); env = Dict{Any,BigFloat}(); numbers = Dict(k => BigFloat(x) for (k, x) in (:u => 0.71, :v => -1.33, :R => 1.9, :alpha => -0.57, :du => 2.21, :y0 => 0.37)); for (k, x) in numbers; env[NAMES[k]] = x; end
    forms = String["2*3", "2*(-3)", "-2^2", "(-2)^2", "2^2*3^2", "u*2", "u/v/R", "u/(v/R)", "u - (v - R)", "u - (v + R)", "u - (-v)", "-(u + v)*R", "sin(u)*v", "v*sin(u)", "sin(u)^2*v", "sin(u*v)", "sin(-u)", "exp(-u^2/2)", "exp(u)^2", "abs(u*v)*R", "1/2*u", "u*1/2",
        "(1/2)^2", "(u/v)^2", "sqrt(u^2)*v", "du*u", "du^2", "y0*2", "y0^2", "1/(2*sqrt(R))", "(u + v)/2*R", "-1/2*u*v", "u^(-2)", "(-u)^3", "2*(u + v)^2", "-(-u)", "3*pi/4", "u*(v + (R - u))"]
    append!(forms, (random_text(rng, d) for d in 2:4 for _ in 1:250)); checked = 0
    for s in forms
        e = M0.parse_expression(s); x = E.shown(e); haskey(x, "math") || continue
        same_ = setprecision(BigFloat, 256) do
            a, b = reading(x["math"], env), M0.evaluate_float(e, numbers, BigFloat); abs(a - b) <= big"1e-60" * max(1, abs(b))
        end
        same_ || println("different: $s   $(x["latex"])"); @test same_ && M0.parse_expression(x["text"]) == e; checked += 1
    end
    @test checked > 750
end

@testset "LaTeX of single forms" begin
    tex(s) = replace(E.shown(M0.parse_expression(s))["latex"], r"\s+" => " ")
    for (s, expected) in ("1/R^2" => raw"\frac{1}{R^{2}}", "R*sin(u)*cos(v)" => raw"R \sin u \cos v", "-1/2*u" => raw"-\frac{1}{2} u", "sqrt(1 + 4*u^2)" => raw"\sqrt{1+4 u^{2}}", "exp(-2*t)" => raw"e^{-2 t}", "alpha*theta1" => raw"\alpha \theta_{1}",
        "sin(u)^2" => raw"\sin^{2}u", "abs(sin(u))" => raw"|\sin u|", "log(x)" => raw"\ln x", "2*3^2" => raw"2\cdot 3^{2}", "abs(u/2)" => raw"\left|\frac{u}{2}\right|", "7*pi/4" => raw"\frac{7 \pi}{4}")
        @test tex(s) == expected
    end
    @test E.shown(M0.parse_relation("x^2 + y^2 < R^2"))["latex"] == raw"x^{2}+y^{2}<R^{2}" && E.shown(:u, open_interval(0, DiffGeoJl.PI))["latex"] == raw"0<u<\pi" && E.shown(:v, real_line())["latex"] == raw"v\in \mathbb{R}"
    @test E.shown(:t, DiffGeoJl.closed_interval(-1, 1//2))["latex"] == raw"-1\le t\le \frac{1}{2}" && E.shown(:t, open_interval(0, nothing))["latex"] == "t>0"
    @test E.shown(Matrix{M0.Ex}([M0.num(1) M0.num(0); M0.num(0) M0.var(:u)]))["latex"] == raw"\left(\begin{array}{cc}1 & 0 \\ 0 & u\end{array}\right)"
    # A very long formula keeps its exact text and has no typeset form.
    long = sum(M0.parse_expression("sin($k*u)*cos($k*v)") for k in 1:80); x = E.shown(long); @test !haskey(x, "math") && !haskey(x, "latex") && x["text"] == E.text(long)
end
