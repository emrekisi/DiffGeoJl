# Formulas for the reader. One function decides about brackets and spaces and returns a tree in the
# form of MathML, as nested lists such as ["mfrac", ["mn", "1"], ["mi", "R"]]. The browser builds
# its elements from this tree, and `latex` writes the same tree as LaTeX.
#
# The typeset form is for reading. The exact input and result is always the text, which the grammar
# of the package reads back to the same expression.

const Tree = Vector{Any}
const APPLY, TIMES = "\u2061", "\u2062"         # invisible operators of MathML
row(xs...) = Any["mrow", xs...]
mo(s) = Any["mo", s]
mn(s) = Any["mn", string(s)]
word(s) = Any["mtext", s]
const THIN, GAP = Any["mspace", "0.17em"], Any["mspace", "0.2em"]      # LaTeX sets the first one itself, beside the name of a function
fenced(x, open="(", close=")") = row(mo(open), x, mo(close))
listed(xs) = fenced(row(Iterators.flatten((k == 1 ? (x,) : (mo(","), x)) for (k, x) in enumerate(xs))...))

"A name with its index: y0 and y_0 have the index 0, and primes are raised."
function math(name::Symbol)::Tree
    s = string(name); primes = length(s) - length(rstrip(s, '\'')); s = rstrip(s, '\'')
    m = match(r"^([A-Za-z]+)(\d+)$", s); m === nothing && (m = match(r"^([A-Za-z][A-Za-z0-9]*?)_([A-Za-z0-9_]+)$", s))
    letter(x) = Any["mi", get(GREEK, String(x), String(x))]
    out = m === nothing ? letter(s) : Any["msub", letter(m[1]), all(isdigit, m[2]) ? mn(m[2]) : letter(m[2])]
    primes == 0 ? out : Any["msup", out, mo("′"^primes)]
end

# A minus sign of the first factor or of a numerator is written in front of the whole term.
negative(e::Ex) = e.head === :neg || e.head === :num && e.value < 0 || e.head in (:*, :/) && negative(e.args[1])
"A negative term without its sign."
function positive(e::Ex)
    e.head === :neg && return e.args[1]
    e.head === :num && return -e
    a = positive(e.args[1])
    e.head === :* && a == num(1) ? e.args[2] : M0.node(e.head, a, e.args[2])
end
# How tightly an expression holds together: sums and negative terms, products, everything that
# needs no brackets in a product, single symbols.
level(e::Ex) = negative(e) || e.head in (:+, :-) ? 1 : e.head === :* ? 2 :
    e.head in (:/, :^, :sin, :cos, :tan, :log, :exp) || e.head === :num && !isinteger(e.value) ? 3 : 4
bracketed(e::Ex, least) = level(e) < least ? fenced(math(e)) : math(e)
starts(e::Ex) = e.head === :* ? starts(e.args[1]) : e
finishes(e::Ex) = e.head === :* ? finishes(e.args[2]) : e
is_word(e::Ex) = e.head in (:sin, :cos, :tan, :log) || e.head === :^ && is_word(e.args[1])
"Is it a name of several letters, such as du?"
is_name(e::Ex) = e.head === :var && math(e.name)[1] == "mi" && length(math(e.name)[2]) > 1 || e.head === :^ && is_name(e.args[1])
"What stands between two factors: a dot before a number, otherwise nothing or a thin space."
function between_factors(a::Ex, b::Ex)
    x, y = finishes(a), starts(b)
    y.head === :num || y.head === :^ && y.args[1].head === :num && level(a) > 1 ? (mo("⋅"),) :
        is_name(x) || is_name(y) ? (mo(TIMES), GAP) : is_word(x) || is_word(y) ? (mo(TIMES), THIN) : (mo(TIMES),)
end
"The argument of a function, without brackets if it is a single symbol or number."
argument(e::Ex) = level(e) == 4 && e.head !== :abs && e.head !== :sqrt ? (mo(APPLY), THIN, math(e)) : (mo(APPLY), fenced(math(e)))
function math(e::Ex)::Tree
    h, xs = e.head, e.args
    negative(e) && return row(mo("−"), bracketed(positive(e), 2))
    h === :num && return isinteger(e.value) ? mn(numerator(e.value)) : Any["mfrac", mn(numerator(e.value)), mn(denominator(e.value))]
    h === :pi && return Any["mi", "π"]
    h === :var && return math(e.name)
    h === :+ && return negative(xs[2]) ? row(math(xs[1]), mo("−"), bracketed(positive(xs[2]), 2)) :
        row(math(xs[1]), mo("+"), negative(first_term(xs[2])) ? fenced(math(xs[2])) : math(xs[2]))
    h === :- && return row(math(xs[1]), mo("−"), bracketed(xs[2], 2))
    h === :* && return row(bracketed(xs[1], 2), between_factors(xs...)..., bracketed(xs[2], 2))
    h === :/ && return quotient(xs...)
    h === :sqrt && return Any["msqrt", math(xs[1])]
    h === :abs && return fenced(math(xs[1]), "|", "|")
    h === :exp && return Any["msup", Any["mi", "e"], math(xs[1])]
    if h === :^
        n = M0.exponent_of(e); index = n < 0 ? row(mo("−"), mn(-n)) : mn(n); x = xs[1]
        x.head in (:sin, :cos, :tan) && n > 0 && return row(Any["msup", Any["mi", string(x.head)], index], argument(x.args[1])...)
        return Any["msup", bracketed(x, 4), index]
    end
    row(Any["mi", h === :log ? "ln" : string(h)], argument(xs[1])...)
end
"A quotient. A fraction in front of the numerator is written in the numerator and the denominator, so no fraction stands in another one."
function quotient(a::Ex, b::Ex)
    x = starts(a)
    x.head === :num && !isinteger(x.value) || return Any["mfrac", math(a), math(b)]
    Any["mfrac", math(with_first(a, num(numerator(x.value)))), math(num(denominator(x.value)) * b)]
end
"The product `e` with another first factor, which is left out if it is 1."
function with_first(e::Ex, x::Ex)
    e.head === :* || return x
    a = with_first(e.args[1], x)
    a == num(1) ? e.args[2] : a * e.args[2]
end
first_term(e::Ex) = e.head in (:+, :-) ? first_term(e.args[1]) : e

const SIGNS = Dict(:< => "<", :<= => "≤", :> => ">", :>= => "≥", :!= => "≠")
math(r::Relation) = row(math(r.lhs), mo(SIGNS[r.op]), math(r.rhs))
"The interval `i` of the name `v` as an inequality, or as a statement about the real line."
function math(v::Symbol, i::Interval)
    i.lo === nothing && i.hi === nothing && return row(math(v), mo("∈"), Any["mi", "ℝ"])
    below, above = i.lo_open ? "<" : "≤", i.hi_open ? "<" : "≤"
    i.lo === nothing && return row(math(v), mo(above), math(i.hi))
    i.hi === nothing && return row(math(v), mo(i.lo_open ? ">" : "≥"), math(i.lo))
    row(math(i.lo), mo(below), math(v), mo(above), math(i.hi))
end
math(xs::Union{Tuple{Vararg{Ex}},Vector{Ex}}) = listed(math.(xs))
math(m::Matrix{Ex}) = fenced(Any["mtable", (Any["mtr", (Any["mtd", math(x)] for x in r)...] for r in eachrow(m))...])
equals(a, b) = row(a, mo("="), b)

# ---- LaTeX ----
"Letters of a name that LaTeX reads as commands are escaped."
escaped(s) = replace(s, "_" => "\\_")
function latex(x::Tree)::String
    tag = x[1]; inner(k) = latex(x[k]); braces(k) = "{" * strip(inner(k)) * "}"
    tag == "mi" && return haskey(TEX_SYMBOLS, x[2]) ? TEX_SYMBOLS[x[2]] : x[2] in ("sin", "cos", "tan", "ln", "det") ? "\\$(x[2]) " :
        length(x[2]) == 1 ? x[2] : "\\mathit{$(escaped(x[2]))}"
    tag == "mo" && return all(==('′'), x[2]) ? "'"^length(x[2]) : get(TEX_SYMBOLS, x[2], x[2])
    tag == "mn" && return x[2]
    tag == "mtext" && return "\\text{$(tex_text(x[2]))}"
    tag == "mspace" && return x == GAP ? "\\," : ""
    tag == "mfrac" && return "\\frac" * braces(2) * braces(3)
    tag == "msup" && return x[3][1] == "mo" ? braces(2) * inner(3) : base(x[2]) * "^" * braces(3)
    tag == "msub" && return base(x[2]) * "_" * braces(3)
    tag == "msubsup" && return base(x[2]) * "_" * braces(3) * "^" * braces(4)
    tag == "msqrt" && return "\\sqrt" * braces(2)
    tag == "mtable" && return "\\begin{array}{" * "c"^(length(x[2]) - 1) * "}" * join((join((strip(latex(d[2])) for d in r[2:end]), " & ") for r in x[2:end]), " \\\\ ") * "\\end{array}"
    if tag == "mrow"
        tall = length(x) == 4 && x[2][1] == "mo" && x[4][1] == "mo" && x[2][2] in ("(", "|") && is_tall(x[3])
        tall && return "\\left$(x[2][2])" * inner(3) * "\\right$(x[4][2])"
        return join(latex(y) for y in x[2:end])
    end
    error("no LaTeX for the element $tag")
end
base(x) = x[1] in ("mi", "mn", "mo") || x[1] == "mrow" && x[2] == mo("(") ? strip(latex(x)) : "{" * strip(latex(x)) * "}"
is_tall(x) = x isa Vector && !isempty(x) && (x[1] in ("mfrac", "mtable", "msqrt") || any(is_tall, x[2:end]))
const MAX_TYPESET = 600               # nodes of an expression
"""
A formula as data: the exact `text`, its LaTeX and the tree for the browser. A formula with more
than $MAX_TYPESET nodes has no typeset form, because nobody reads it and the browser would be slow.
"""
function shown(text_::AbstractString, tree, nodes::Int)
    out = Data("text" => String(text_))
    nodes <= MAX_TYPESET && (t = tree(); out["latex"] = String(strip(latex(t))); out["math"] = t)
    out
end
shown(e::Ex) = shown(text(e), () -> math(e), M0.node_count(e))
shown(r::Relation) = shown(text(r), () -> math(r), M0.node_count(r.lhs) + M0.node_count(r.rhs))
shown(v::Symbol, i::Interval) = shown("$v in $(text(i))", () -> math(v, i), sum(M0.node_count(e) for e in (i.lo, i.hi) if e !== nothing; init=1))
shown(xs::Union{Tuple{Vararg{Ex}},Vector{Ex},Matrix{Ex}}) = shown(DiffGeoJl.show_value(xs isa Vector ? Tuple(xs) : xs), () -> math(xs), sum(M0.node_count, xs; init=0))
