# Ordered expression tree. Constructors never cancel anything, so `t/t` stays a
# quotient. The only foldings are on literals: -(number) and number/nonzero
# number. These cannot remove a restriction and make `-2` and `1//2` typed in
# Julia agree with "-2" and "1/2" read from a file.

struct ProblemError <: Exception; msg::String; end
struct LimitError <: Exception; msg::String; end
struct ParseError <: Exception; msg::String; end
struct BackendError <: Exception; msg::String; end
"An expression that is undefined for every value of its variables."
struct UndefinedExpression <: Exception; msg::String; end
for E in (:ProblemError, :LimitError, :ParseError, :BackendError, :UndefinedExpression)
    @eval Base.showerror(io::IO, e::$E) = print(io, $(string(E)), ": ", e.msg)
end

const Q = Rational{BigInt}

struct Ex
    head::Symbol          # :num, :pi, :var, :+, :-, :*, :/, :neg, :^ or a function
    value::Q              # literal value, or the exponent when head is :^
    name::Symbol          # variable name
    args::Tuple{Vararg{Ex}}   # a tuple, so a tree cannot change after construction
end

const FUNCTIONS = (:sin, :cos, :tan, :sqrt, :abs, :exp, :log)
const RESERVED = (FUNCTIONS..., :pi, :inf)

num(x::Union{Integer,Rational}) = Ex(:num, Q(x), :_, ())
var(s::Symbol) = Ex(:var, Q(0), s, ())
const PI = Ex(:pi, Q(0), :_, ())
node(h::Symbol, a::Ex...) = Ex(h, Q(0), :_, a)

Ex(x::Ex) = x
Ex(x::Union{Integer,Rational}) = num(x)
Ex(::Irrational{:π}) = PI
Ex(x::AbstractFloat) = throw(ProblemError(
    "floating-point constant $x in exact input. Write a rational such as 1//10."))
Ex(::Symbolics.Num) = throw(ProblemError(
    "a Symbolics term may already have lost restrictions. Rebuild it from `var` and `num`."))

Base.:(==)(a::Ex, b::Ex) =
    a.head === b.head && a.name === b.name && a.value == b.value && a.args == b.args
Base.hash(a::Ex, h::UInt) = hash(a.args, hash(a.value, hash(a.name, hash(a.head, h))))

isnum(a::Ex) = a.head === :num
const ExLike = Union{Ex,Integer,Rational,Irrational{:π},AbstractFloat}
for (op, h) in ((:+, :(:+)), (:-, :(:-)), (:*, :(:*)))
    @eval Base.$op(a::Ex, b::Ex) = node($h, a, b)
end
function Base.:/(a::Ex, b::Ex)
    isnum(a) && isnum(b) && !iszero(b.value) && return num(a.value / b.value)
    node(:/, a, b)
end
for op in (:+, :-, :*, :/)
    @eval Base.$op(a::Ex, b::ExLike) = $op(a, Ex(b))
    @eval Base.$op(a::ExLike, b::Ex) = $op(Ex(a), b)
end
Base.:-(a::Ex) = isnum(a) ? num(-a.value) : node(:neg, a)
Base.:^(a::Ex, n::Integer) = Ex(:^, Q(n), :_, (a,))
# Julia rewrites x^-1 as inv(x) for literal exponents. Keep the written power.
Base.literal_pow(::typeof(^), a::Ex, ::Val{p}) where {p} = a^p
for f in FUNCTIONS
    @eval Base.$f(a::Ex) = node($(QuoteNode(f)), a)
end

exponent_of(a::Ex) = Int(numerator(a.value))
node_count(a::Ex) = 1 + sum(node_count, a.args; init=0)
depth(a::Ex) = 1 + maximum(depth, a.args; init=0)

function variables!(s::Set{Symbol}, a::Ex)
    a.head === :var && push!(s, a.name)
    foreach(b -> variables!(s, b), a.args)
    s
end
variables(a::Ex) = variables!(Set{Symbol}(), a)

rebuild(a::Ex, args) =
    a.head === :^ ? args[1]^exponent_of(a) :
    a.head === :neg ? -args[1] :
    a.head === :/ ? args[1] / args[2] : Ex(a.head, a.value, a.name, args)
"Replace variables. No simplification beyond the two literal foldings."
function substitute(a::Ex, env::AbstractDict{Symbol,Ex})
    a.head === :var && return get(env, a.name, a)
    isempty(a.args) ? a : rebuild(a, map(b -> substitute(b, env), a.args))
end

brief(s, n=160) = length(s) <= n ? s : first(s, n) * " ..."
# ---- printing. The text parses back to the same tree. ----
function precedence(a::Ex)
    a.head in (:+, :-) && return 1
    a.head in (:*, :/) && return 2
    a.head === :neg && return 2
    a.head === :^ && return 4
    isnum(a) && (a.value < 0 || !isinteger(a.value)) && return 2
    5
end
starts_negative(a::Ex) = a.head === :neg || (isnum(a) && a.value < 0) ||
    (a.head in (:+, :-, :*, :/) && starts_negative(a.args[1]))
wrap(a::Ex, p; right=false) =
    (precedence(a) < p || (right && starts_negative(a))) ? "(" * text(a) * ")" : text(a)
function text(a::Ex)::String
    h = a.head
    h === :num && return isinteger(a.value) ? string(numerator(a.value)) :
        string(numerator(a.value), "/", denominator(a.value))
    h === :pi && return "pi"
    h === :var && return string(a.name)
    h === :+ && return wrap(a.args[1], 1) * " + " * wrap(a.args[2], 2; right=true)
    h === :- && return wrap(a.args[1], 1) * " - " * wrap(a.args[2], 2; right=true)
    h === :* && return wrap(a.args[1], 2) * "*" * wrap(a.args[2], 3; right=true)
    h === :/ && return wrap(a.args[1], 2) * "/" * wrap(a.args[2], 3; right=true)
    h === :neg && return "-" * wrap(a.args[1], 3; right=true)
    if h === :^
        n = exponent_of(a)
        return wrap(a.args[1], 5) * "^" * (n < 0 ? "($n)" : string(n))
    end
    string(h, "(", text(a.args[1]), ")")
end
Base.show(io::IO, a::Ex) = print(io, text(a))

# ---- relations ----
struct Relation
    lhs::Ex
    op::Symbol            # :<, :<=, :>, :>=, :!=
    rhs::Ex
end
Relation(a, op::Symbol, b) = Relation(Ex(a), op, Ex(b))
Base.:(==)(a::Relation, b::Relation) = a.lhs == b.lhs && a.op === b.op && a.rhs == b.rhs
text(r::Relation) = string(text(r.lhs), " ", r.op, " ", text(r.rhs))
Base.show(io::IO, r::Relation) = print(io, text(r))
