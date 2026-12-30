# Bridge to Symbolics.jl. It supplies derivatives and vector algebra only.
# Conditions are recorded on `Ex` before a term enters this file.

struct Backend
    vars::Dict{Symbol,Symbolics.Num}
    opaque::Dict{Symbol,Ex}      # parameter-free roots, sines, pi: kept exact as symbols
    params::Vector{Symbol}
end
Backend(params) = Backend(Dict(), Dict(), params)
symbol!(b::Backend, s::Symbol) = get!(() -> Symbolics.variable(s), b.vars, s)
function opaque!(b::Backend, a::Ex)
    for (k, v) in b.opaque; v == a && return symbol!(b, k); end
    s = Symbol("_k", length(b.opaque) + 1)      # names starting with _ are not valid input
    b.opaque[s] = a
    symbol!(b, s)
end

function rational_value(a::Ex)::Union{Nothing,Q}
    isnum(a) && return a.value
    a.head in (:+, :-, :*, :/, :neg, :^) || return nothing
    x = rational_value(a.args[1]); x === nothing && return nothing
    a.head === :neg && return -x
    if a.head === :^
        n = exponent_of(a)
        n < 0 && iszero(x) && throw(UndefinedExpression("negative power of zero"))
        return x^n
    end
    y = rational_value(a.args[2]); y === nothing && return nothing
    a.head === :/ && iszero(y) && throw(UndefinedExpression("division by zero in $(text(a))"))
    a.head === :+ ? x + y : a.head === :- ? x - y : a.head === :* ? x * y : x / y
end
literal(q::Q) = Symbolics.Num(isinteger(q) ? numerator(q) : q)

function to_num(b::Backend, a::Ex)::Symbolics.Num
    q = rational_value(a)
    q === nothing || return literal(q)
    a.head === :var && return symbol!(b, a.name)
    a.head === :pi && return opaque!(b, a)
    # A precaution: constant calls stay opaque, so no version can round them.
    a.head in FUNCTIONS && !any(in(b.params), variables(a)) && return opaque!(b, a)
    x = to_num(b, a.args[1])
    a.head === :neg && return -x
    a.head === :^ && return x^exponent_of(a)
    a.head in FUNCTIONS && return getfield(Base, a.head)(x)
    y = to_num(b, a.args[2])
    a.head === :+ ? x + y : a.head === :- ? x - y : a.head === :* ? x * y : x / y
end

from_num(b::Backend, z)::Ex = from_term(b, Symbolics.unwrap(z))
function from_term(b::Backend, z)::Ex
    if SymbolicUtils.issym(z)
        s = nameof(z)
        return haskey(b.opaque, s) ? b.opaque[s] : var(s)
    elseif !SymbolicUtils.iscall(z)
        c = SymbolicUtils.unwrap_const(z)
        c isa Union{Integer,Rational} && !(c isa Bool) && return num(c)
        throw(BackendError("backend returned a non-exact constant $c of type $(typeof(c))"))
    end
    f = SymbolicUtils.operation(z)
    raw = SymbolicUtils.arguments(z)
    if f === ifelse                              # derivative of |x|
        t = Symbolics.unwrap(raw[1])
        if SymbolicUtils.iscall(t) && SymbolicUtils.operation(t) === signbit
            x = from_term(b, only(SymbolicUtils.arguments(t)))
            minus, plus = from_term(b, raw[2]), from_term(b, raw[3])
            minus == plus && return plus
            # x != 0 is a recorded derivative condition, so x/|x| is the sign of x.
            return minus == num(-1) && plus == num(1) ? x / abs(x) :
                (minus + plus) / 2 + (plus - minus) / 2 * (x / abs(x))
        end
        throw(BackendError("unsupported conditional from the backend"))
    end
    if f === (^)
        n = SymbolicUtils.unwrap_const(raw[2])
        x = from_term(b, raw[1])
        n isa Integer && return x^n
        # sqrt(t)^3 has a derivative that Symbolics writes with exponents such as 3//1.
        n isa Rational && isinteger(n) && return x^numerator(n)
        n isa Rational && denominator(n) == 2 && return sqrt(x)^numerator(n)
        throw(BackendError("unsupported exponent $n from the backend"))
    end
    args = Ex[from_term(b, x) for x in raw]
    f === (+) && return reduce(+, args)
    f === (*) && return reduce(*, args)
    f === (-) && return length(args) == 1 ? -args[1] : args[1] - args[2]
    f === (/) && return args[1] / args[2]
    f === sign && return args[1] / abs(args[1])
    f === inv && return num(1) / args[1]
    s = nameof(f)
    s in FUNCTIONS && f === getfield(Base, s) && return node(s, args[1])
    throw(BackendError("unsupported backend operation $f"))
end

derive(z::Vector{Symbolics.Num}, x::Symbolics.Num) =
    Symbolics.Num[Symbolics.derivative(w, x) for w in z]
"Exact derivative of one tree with respect to a variable, through the backend."
function derivative_ex(a::Ex, s::Symbol)
    b = Backend([s])
    from_num(b, Symbolics.derivative(to_num(b, a), symbol!(b, s)))
end
