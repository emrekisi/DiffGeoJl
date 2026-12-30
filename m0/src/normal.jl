# Exact normal form: a quotient of polynomials with rational coefficients in
# "atoms" (variables, pi, sin(a), cos(a), sqrt(p), abs(p), exp(a), log(a)).
#
# Supplementary algebra on top of Symbolics.jl:
#   N1  cos(a)^2 = 1 - sin(a)^2, parity of sin and cos, exact values at k*pi/12
#       restricted to k*pi/2, k*pi/3, k*pi/4, k*pi/6
#   N2  sqrt(p)^2 = p where the root is real. sqrt(q^2 r) = |q| sqrt(r) only if
#       r >= 0 or q != 0 is proved. Otherwise the two sides differ in domain:
#       sqrt(-a^2) is 0 at a = 0, where |a| sqrt(-1) has no real value.
#   N3  |q| = q or -q only with a recorded sign proof, |q|^2 = q^2
#   N4  common factors of numerator and denominator are cancelled. Their zeros
#       are already recorded as conditions before this step.
#
# A zero normal form proves identity on the common domain. A nonzero normal form
# proves nothing by itself: relations such as sin(2t) = 2 sin(t)cos(t) or
# exp(2t) = exp(t)^2 are outside N1-N4.

const PVar = DP.Variable{DP.Commutative{DP.CreationOrder},MP.Graded{MP.LexOrder}}
const Poly = DP.Polynomial{DP.Commutative{DP.CreationOrder},MP.Graded{MP.LexOrder},Q}
newatom(name) = PVar(name)
topoly(x)::Poly = convert(Poly, MP.polynomial(x, Q))
cpoly(q)::Poly = topoly(Q(q) * one(DP.Monomial{DP.Commutative{DP.CreationOrder},MP.Graded{MP.LexOrder}}))
const MAX_TERMS = 4_000
const MAX_PRODUCTS = 100_000        # term products in one multiplication

struct Rat
    num::Poly
    den::Poly
    why::Vector{String}   # sign facts used to resolve absolute values
end
Rat(q::Union{Integer,Rational}) = Rat(cpoly(q), cpoly(1), String[])
because(a, b) = isempty(b) ? a : isempty(a) ? b : unique(vcat(a, b))

struct Atom
    kind::Symbol                    # :var, :pi, :sin, ...
    name::Symbol                    # for :var
    ex::Ex                          # printable form
    square::Union{Nothing,Poly}     # replacement for atom^2
end

# A sign fact: `poly` takes a sign in `set` everywhere under the hypotheses.
struct SignFact
    poly::Poly
    set::UInt8
    label::String
    assumed::Bool                   # stated by the user as an assumption
end

struct Ctx
    atoms::Dict{String,PVar}
    info::Dict{PVar,Atom}
    memo::Dict{Ex,Rat}
    facts::Vector{SignFact}
    bounds::Dict{Symbol,Any}        # name => Interval (see problem.jl)
    factors::Dict{Poly,Any}
    signmemo::Dict{Poly,Any}
end
Ctx() = Ctx(Dict(), Dict(), Dict(), SignFact[], Dict(), Dict(), Dict())

function atom!(c::Ctx, kind::Symbol, ex::Ex; name=:_, square=nothing)
    get!(c.atoms, text(ex)) do
        v = newatom(text(ex))
        c.info[v] = Atom(kind, name, ex, square)
        v
    end
end

terms_of(p::Poly) = [(Q(MP.coefficient(t)), MP.monomial(t)) for t in MP.terms(p) if !iszero(MP.coefficient(t))]
monomial_powers(m) = [(v, e) for (v, e) in MP.powers(m) if e > 0]
isconst(p::Poly) = iszero(p) || MP.maxdegree(p) == 0
constval(p::Poly)::Q = iszero(p) ? Q(0) : Q(MP.leading_coefficient(p))
guard(p::Poly) = MP.nterms(p) > MAX_TERMS ?
    throw(LimitError("polynomial with more than $MAX_TERMS terms")) : p
# Two hand-written products keep the element type fixed.
function mul(a::Poly, b::Poly)::Poly
    MP.nterms(a) * MP.nterms(b) > MAX_PRODUCTS &&
        throw(LimitError("polynomial product with more than $MAX_PRODUCTS terms"))
    guard(topoly(a * b))
end
add(a::Poly, b::Poly)::Poly = topoly(a + b)
scale(q, a::Poly)::Poly = topoly(Q(q) * a)
ppow(a::Poly, n::Int)::Poly = n == 0 ? cpoly(1) : n == 1 ? a :
    iseven(n) ? (h = ppow(a, n ÷ 2); mul(h, h)) : mul(a, ppow(a, n - 1))
function pdiv(a::Poly, b::Poly)
    q, r = MP.divrem(a, b)
    iszero(r) ? topoly(q) : nothing
end

"Rewrite even powers of cos, sqrt and abs atoms (N1, N2, N3)."
function reduce_squares(c::Ctx, p::Poly)::Poly
    while true
        # Collect the terms that share the same squares, so each square is expanded once.
        groups = Dict{Vector{Pair{PVar,Int}},Vector{Any}}()
        for (q, m) in terms_of(p)
            squares = Pair{PVar,Int}[]
            for (v, e) in monomial_powers(m)
                c.info[v].square !== nothing && e >= 2 && push!(squares, v => e ÷ 2)
            end
            rest = isempty(squares) ? m : MP.div_multiple(m, prod(v^(2k) for (v, k) in squares))
            push!(get!(() -> [], groups, squares), MP.term(q, rest))
        end
        all(isempty, keys(groups)) && return p
        p = cpoly(0)
        for (squares, ts) in groups
            t = topoly(MP.polynomial([ts...]))
            for (v, k) in squares
                t = mul(t, ppow(c.info[v].square, k))
            end
            p = guard(add(p, t))
        end
    end
end

# Canonical order for printing and for the sign of a primitive polynomial. It uses
# names, so it does not depend on the order in which atoms were created.
monomial_key(c::Ctx, m) = sort!([(text(c.info[v].ex), e) for (v, e) in monomial_powers(m)])
ordered_terms(c::Ctx, p::Poly) = sort!(terms_of(p);
    by = ((q, m),) -> (k = monomial_key(c, m); (sum(last, k; init=0), k)))

"Write `p = content * primitive`, integer coefficients, first ordered term positive."
function primitive(c::Ctx, p::Poly)
    ts = ordered_terms(c, p)
    g = reduce(gcd, (abs(numerator(q)) for (q, _) in ts))   # abs: gcd of one term keeps its sign
    l = reduce(lcm, (denominator(q) for (q, _) in ts))
    content = Q(g, l) * sign(first(ts)[1])
    content, scale(1 / content, p)
end

function common(a::Poly, b::Poly)::Poly
    (isconst(a) || isconst(b)) && return cpoly(1)
    ints(p) = MP.map_coefficients(q -> numerator(q), p)
    # Callers pass primitive polynomials with integer coefficients.
    topoly(gcd(ints(a), ints(b)))
end

function make(c::Ctx, n::Poly, d::Poly, why=String[])
    n = reduce_squares(c, n); d = reduce_squares(c, d)
    iszero(d) && throw(UndefinedExpression("division by an expression that is identically zero"))
    iszero(n) && return Rat(cpoly(0), cpoly(1), why)
    # Clear a square-root factor of the denominator.
    for v in MP.variables(d)
        s = c.info[v].square
        if s !== nothing && c.info[v].kind === :sqrt && pdiv(d, topoly(v)) !== nothing
            return make(c, mul(n, topoly(v)), mul(d, topoly(v)), why)
        end
    end
    cn, n = primitive(c, n); cd, d = primitive(c, d)
    g = common(n, d)
    if !isconst(g)
        n = pdiv(n, g); d = pdiv(d, g)
        kn, n = primitive(c, n); kd, d = primitive(c, d)
        cn *= kn; cd *= kd
    end
    Rat(scale(cn / cd, n), d, why)
end

radd(c, a::Rat, b::Rat) = make(c, add(mul(a.num, b.den), mul(b.num, a.den)), mul(a.den, b.den), because(a.why, b.why))
rmul(c, a::Rat, b::Rat) = make(c, mul(a.num, b.num), mul(a.den, b.den), because(a.why, b.why))
rinv(c, a::Rat) = make(c, a.den, a.num, a.why)
rneg(a::Rat) = Rat(scale(-1, a.num), a.den, a.why)
rpow(c, a::Rat, n::Int) = n < 0 ? rpow(c, rinv(c, a), -n) : make(c, ppow(a.num, n), ppow(a.den, n), a.why)

# The same function with sin(a)^2 written as 1 - cos(a)^2. A square such as
# (a + r cos(u))^2 is only visible in this form.
function sine_squares_out(c::Ctx, p::Poly)
    for v in collect(values(c.atoms))
        i = c.info[v]
        i.kind === :cos && MP.maxdegree(p, v) > 0 || continue
        s = only(MP.variables(i.square))
        out = cpoly(0)
        for (q, m) in terms_of(p)
            e = MP.degree(m, s)
            t = e < 2 ? topoly(MP.term(q, m)) :
                mul(topoly(MP.term(q, MP.div_multiple(m, s^(2 * (e ÷ 2))))),
                    ppow(add(cpoly(1), scale(-1, topoly(v^2))), e ÷ 2))
            out = add(out, t)
        end
        p = out
    end
    p
end

"Squarefree-style factorization `p = content * prod(base^e)` into primitive bases."
function factorize(c::Ctx, p::Poly)
    get!(c.factors, p) do
        content, p1 = primitive(c, p)
        out = Tuple{Poly,Int}[]
        function put(b, e)
            i = findfirst(x -> x[1] == b, out)
            i === nothing ? push!(out, (b, e)) : (out[i] = (b, out[i][2] + e))
        end
        function split(b, e)
            isconst(b) && return
            for v in MP.variables(b)                          # monomial content
                x = topoly(v)
                if MP.maxdegree(b, v) > 0 && (r = pdiv(b, x)) !== nothing
                    put(x, e); k, r1 = primitive(c, r); content *= k^e
                    return split(r1, e)
                end
            end
            for f in c.facts                                  # stated hypotheses
                isconst(f.poly) && continue
                if b != f.poly && (r = pdiv(b, f.poly)) !== nothing
                    put(f.poly, e); k, r1 = primitive(c, r); content *= k^e
                    return split(r1, e)
                end
            end
            for v in collect(values(c.atoms))                 # 1 - sin(a)^2 = cos(a)^2
                i = c.info[v]
                i.kind === :cos || continue
                rel = primitive(c, i.square)
                if (r = pdiv(b, rel[2])) !== nothing
                    put(topoly(v), 2e); k, r1 = primitive(c, r); content *= (k / rel[1])^e
                    return split(r1, e)
                end
            end
            for b1 in (b, sine_squares_out(c, b))             # repeated factors
                for v in MP.variables(b1)
                    db = topoly(MP.differentiate(b1, v))
                    iszero(db) && continue
                    k1, b2 = primitive(c, b1)
                    g = common(b2, primitive(c, db)[2])
                    isconst(g) && continue
                    g = primitive(c, g)[2]
                    k, r = primitive(c, pdiv(b2, g)); content *= (k * k1)^e
                    split(g, e); return split(r, e)
                end
            end
            put(b, e)
        end
        split(p1, 1)
        content, out
    end::Tuple{Q,Vector{Tuple{Poly,Int}}}
end

function square_part(n::BigInt)          # n = s^2 * r, trial division by small primes
    s = big(1); r = big(1)
    for p in big(2):big(1000)
        k = 0
        while n % p == 0; n ÷= p; k += 1; end
        s *= p^(k ÷ 2); isodd(k) && (r *= p)
        n == 1 && break
    end
    t = isqrt(n)
    t^2 == n ? (s * t, r) : (s, r * n)
end

function abs_rat(c::Ctx, b::Poly)        # |b| for a primitive polynomial
    set, why = sign_set(c, b)
    set & NEG == 0 && return Rat(b, cpoly(1), why)
    set & POS == 0 && return Rat(scale(-1, b), cpoly(1), why)
    v = atom!(c, :abs, abs(poly_ex(c, b)); square=mul(b, b))
    Rat(topoly(v), cpoly(1), String[])
end
function abs_rat(c::Ctx, a::Rat)
    iszero(a.num) && return a
    kn, fn = factorize(c, a.num); kd, fd = factorize(c, a.den)
    r = Rat(abs(kn / kd))
    for (b, e) in fn; r = rmul(c, r, rpow(c, iseven(e) ? Rat(b, cpoly(1), String[]) : abs_rat(c, b), e)); end
    for (b, e) in fd; r = rmul(c, r, rpow(c, iseven(e) ? Rat(b, cpoly(1), String[]) : abs_rat(c, b), -e)); end
    Rat(r.num, r.den, because(a.why, r.why))
end

function sqrt_rat(c::Ctx, a::Rat)
    iszero(a.num) && return a
    kn, fn = factorize(c, a.num); kd, fd = factorize(c, a.den)
    k = kn / kd
    outside = Rat(1); inside = cpoly(1)
    powers = vcat(fn, [(b, -e) for (b, e) in fd])
    # What stays under the root if every square is taken out. An odd power keeps
    # its base inside, and a denominator is nonzero already, so only an even
    # positive power can hide a point where the remaining root is not real.
    rest = scale(sign(k), reduce(mul, (b for (b, e) in powers if isodd(e)); init=cpoly(1)))
    real_rest = sign_set(c, rest)[1] & NEG == 0
    for (b, e) in powers
        if iseven(e) && e > 0 && !real_rest && sign_set(c, b)[1] & ZERO != 0
            inside = mul(inside, ppow(b, e))
            continue
        end
        h = fld(e, 2)
        h == 0 || (outside = rmul(c, outside,
            rpow(c, iseven(h) ? Rat(b, cpoly(1), String[]) : abs_rat(c, b), h)))
        isodd(e) && (inside = mul(inside, b))
    end
    s, r = square_part(abs(numerator(k)) * denominator(k))   # sqrt(m/n) = sqrt(mn)/n
    outside = rmul(c, outside, Rat(s // denominator(k)))
    inside = scale(sign(k) * r, inside)
    if isconst(inside)
        q = constval(inside)
        q < 0 && throw(UndefinedExpression("square root of a negative constant"))
        q == 1 && return Rat(outside.num, outside.den, because(a.why, outside.why))
    end
    v = atom!(c, :sqrt, sqrt(poly_ex(c, inside)); square=inside)
    root = rmul(c, outside, Rat(topoly(v), cpoly(1), String[]))
    Rat(root.num, root.den, because(a.why, root.why))
end

"If `a = q*pi` with rational q, return q."
function pi_multiple(c::Ctx, a::Rat)
    iszero(a.num) && return Q(0)
    isconst(a.den) || return nothing
    ts = terms_of(a.num)
    length(ts) == 1 || return nothing
    q, m = ts[1]
    pw = monomial_powers(m)
    length(pw) == 1 && pw[1][2] == 1 && c.info[pw[1][1]].kind === :pi || return nothing
    q / constval(a.den)
end
function sin_pi(c::Ctx, q::Q)            # sin(q*pi), or nothing if not tabulated
    q = mod(q, 2)
    q >= 1 && return (r = sin_pi(c, q - 1); r === nothing ? nothing : rneg(r))
    q > 1 // 2 && (q = 1 - q)
    sq = get(Dict(Q(0) => 0 // 1, Q(1 // 6) => 1 // 4, Q(1 // 4) => 1 // 2,
                  Q(1 // 3) => 3 // 4, Q(1 // 2) => 1 // 1), q, nothing)
    sq === nothing ? nothing : sqrt_rat(c, Rat(sq))
end

function trig(c::Ctx, kind::Symbol, a::Rat)
    q = pi_multiple(c, a)
    if q !== nothing
        r = sin_pi(c, kind === :sin ? q : q + 1 // 2)
        r === nothing || return r
    end
    flip = first(ordered_terms(c, a.num))[1] < 0
    arg = rat_ex(c, flip ? rneg(a) : a)
    s = atom!(c, :sin, sin(arg))
    # Both atoms are created together so that 1 - sin(a)^2 is recognized as cos(a)^2.
    v = atom!(c, :cos, cos(arg); square=add(cpoly(1), scale(-1, mul(topoly(s), topoly(s)))))
    if kind === :sin
        r = Rat(topoly(s), cpoly(1), a.why)
        return flip ? rneg(r) : r
    end
    Rat(topoly(v), cpoly(1), a.why)
end

"Exact normal form of `a`. Throws `UndefinedExpression` on division by zero."
function normal(c::Ctx, a::Ex)::Rat
    haskey(c.memo, a) && return c.memo[a]
    c.memo[a] = _normal(c, a)
end
function _normal(c::Ctx, a::Ex)::Rat
    h = a.head
    h === :num && return Rat(a.value)
    h === :pi && return Rat(topoly(atom!(c, :pi, PI)), cpoly(1), String[])
    h === :var && return Rat(topoly(atom!(c, :var, a; name=a.name)), cpoly(1), String[])
    x = normal(c, a.args[1])
    h === :+ && return radd(c, x, normal(c, a.args[2]))
    h === :- && return radd(c, x, rneg(normal(c, a.args[2])))
    h === :* && return rmul(c, x, normal(c, a.args[2]))
    h === :/ && return rmul(c, x, rinv(c, normal(c, a.args[2])))
    h === :neg && return rneg(x)
    h === :^ && return rpow(c, x, exponent_of(a))
    h === :sin && return trig(c, :sin, x)
    h === :cos && return trig(c, :cos, x)
    h === :tan && return rmul(c, trig(c, :sin, x), rinv(c, trig(c, :cos, x)))
    h === :sqrt && return sqrt_rat(c, x)
    h === :abs && return abs_rat(c, x)
    if h === :exp
        iszero(x.num) && return Rat(1)
        return Rat(topoly(atom!(c, :exp, exp(rat_ex(c, x)))), cpoly(1), x.why)
    elseif h === :log
        x.num == x.den && return Rat(0)
        iszero(x.num) && throw(UndefinedExpression("logarithm of zero"))
        return Rat(topoly(atom!(c, :log, log(rat_ex(c, x)))), cpoly(1), x.why)
    end
    throw(ProblemError("no normal form rule for $h"))
end

# ---- back to a tree ----
function monomial_ex(c::Ctx, q::Q, m)
    fs = Ex[]
    for (_, v, e) in sort!([(text(c.info[v].ex), v, e) for (v, e) in monomial_powers(m)]; by=first)
        push!(fs, e == 1 ? c.info[v].ex : c.info[v].ex^e)
    end
    isempty(fs) && return num(q)
    signed_product(q, fs)
end
function signed_product(q::Q, fs)
    q == 1 && return reduce(*, fs)
    q == -1 && return foldl(*, fs[2:end]; init=-fs[1])
    foldl(*, fs; init=num(q))
end
"Sum of terms in canonical order."
function poly_ex(c::Ctx, p::Poly)::Ex
    iszero(p) && return num(0)
    ts = ordered_terms(c, p)
    out = monomial_ex(c, ts[1]...)
    for (q, m) in ts[2:end]
        out = q < 0 ? out - monomial_ex(c, -q, m) : out + monomial_ex(c, q, m)
    end
    out
end
function factored_ex(c::Ctx, p::Poly)::Ex    # repeated factors stay visible
    iszero(p) && return num(0)
    k, fs = factorize(c, p)
    items = sort!([(text(poly_ex(c, b)), b, e) for (b, e) in fs]; by=x -> (length(terms_of(x[2])), x[1]))
    ex = [e == 1 ? poly_ex(c, b) : poly_ex(c, b)^e for (_, b, e) in items]
    isempty(ex) && return num(k)
    signed_product(k, ex)
end
function rat_ex(c::Ctx, r::Rat)::Ex
    isconst(r.den) && return factored_ex(c, r.num)
    s = sign(factorize(c, r.den)[1])          # print a positive denominator content
    factored_ex(c, scale(s, r.num)) / factored_ex(c, scale(s, r.den))
end
simplify_ex(c::Ctx, a::Ex) = rat_ex(c, normal(c, a))

"""
True when `a - b` has zero normal form. This proves equality on the common
domain. `false` means only that the rules did not prove it.
"""
equivalent(c::Ctx, a, b) = iszero(normal(c, Ex(a) - Ex(b)).num)
