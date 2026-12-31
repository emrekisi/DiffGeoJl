# Equality beyond the M0 normal form.
#
# M0 treats sin(2t) and sin(t), or exp(2t) and exp(t), as unrelated atoms. The
# rules below express such calls through one common argument. They are identities
# for all real arguments, so they never change a value.
#
#   A1  exp(x + y) = exp(x) exp(y), and exp(n x) = exp(x)^n for integers n
#   A2  cos(n x) + i sin(n x) = (cos x + i sin x)^n for integers n
#   A3  log(exp x) = x, and exp(n log x) = x^n for 2n an integer, where log x is defined
#   A4  (f0 + f1 v)(f0 - f1 v) = f0^2 - q f1^2 for v = sqrt(q), which finds common
#       factors of a quotient that depend on v^2 = q
#   A5  sqrt(p) sqrt(q) = sqrt(p q) where both roots are real
#   A6  sqrt(q^2 r) = |q| sqrt(r) if r is never negative or q is never zero. M0
#       finds such a square only if r is a constant or q a single name.
#   A7  a = b if a^2 = b^2 and neither of them is negative

const TRIG = (:sin, :cos, :tan)

"Calls of the functions in `heads` whose argument contains the name `t`, or no name at all if `t` is `nothing`."
function calls!(out, e::Ex, heads, t::Union{Symbol,Nothing})
    foreach(a -> calls!(out, a, heads, t), e.args)
    e.head in heads && (t === nothing ? isempty(variables(e)) : t in variables(e)) && !(e in out) && push!(out, e)
    out
end
"The rational number `a/b` for two normal forms, or nothing."
function rational_ratio(c::Ctx, a::Ex, b::Ex)
    r = normal(c, a / b)
    isconst(r.num) && isconst(r.den) ? constval(r.num) / constval(r.den) : nothing
end
"Arguments grouped into integer multiples `n * unit` of a common unit."
function common_units(c::Ctx, xs::Vector{Ex}; halve=false)
    out = Dict{Ex,Tuple{Ex,Int}}()
    left = copy(xs)
    while !isempty(left)
        x = popfirst!(left)
        group = [x => Q(1)]
        for y in copy(left)
            q = rational_ratio(c, y, x)
            q === nothing && continue
            push!(group, y => q); filter!(!=(y), left)
        end
        l = reduce(lcm, denominator(q) for (_, q) in group)
        g = reduce(gcd, abs(numerator(q * l)) for (_, q) in group) // l // (halve ? 2 : 1)
        # If exp(t) and exp(-t) both occur, use exp(t).
        any(y -> y[2] < 0, group) && MP.leading_coefficient(normal(c, x).num) < 0 && (g = -g)
        unit = simplify_ex(c, num(g) * x)
        for (y, q) in group; out[y] = (unit, Int(q / g)); end
    end
    out
end
"Real and imaginary part of (cos x + i sin x)^n as trees, by the binomial formula."
function multiple_angle(x::Ex, n::Int)
    n == 0 && return num(1), num(0)
    m = abs(n); power(a, k) = k == 0 ? num(1) : k == 1 ? a : a^k
    term(k) = num((-1)^(k ÷ 2) * binomial(m, k)) * power(cos(x), m - k) * power(sin(x), k)
    co, si = m == 1 ? (cos(x), sin(x)) : (reduce(+, term.(0:2:m)), reduce(+, term.(1:2:m)))
    co, n < 0 ? -si : si
end
const MAX_MULTIPLE = 12

"A3, from the inside out."
function undo_logs(a::Ex)
    isempty(a.args) && return a
    args = map(undo_logs, a.args); x = args[1]
    (a.head, x.head) in ((:log, :exp), (:exp, :log)) ? x.args[1] : M0.rebuild(a, args)
end
"The first part of A1, one factor for each term of an exponent, and A3 for a term with a single logarithm."
function split_powers(c::Ctx, a::Ex)
    isempty(a.args) && return a
    args = map(x -> split_powers(c, x), a.args)
    a.head === :exp || return M0.rebuild(a, args)
    r = normal(c, args[1])
    function power(q, m)
        n = isconst(r.den) ? 2q / constval(r.den) : Q(1, 2); v = monomial_powers(m)
        length(v) == 1 && v[1][2] == 1 && c.info[v[1][1]].kind === :log && isinteger(n) ||
            return exp(rat_ex(c, fraction(c, M0.topoly(MP.term(q, m)), r.den)))
        x = c.info[v[1][1]].ex.args[1]
        iseven(Int(n)) ? x^(Int(n) ÷ 2) : sqrt(x)^Int(n)
    end
    reduce(*, (power(q, m) for (q, m) in terms_of(r.num)); init=num(1))
end
"The normal form as a tree without the factorization of `simplify_ex`, which is slow for long sums."
expanded(c::Ctx, e::Ex)::Ex = (r = normal(c, e); poly_ex(c, r.num) / poly_ex(c, r.den))
"""
Apply A1 to A3 to the calls that contain `t`, or to those without a name. `halve`
uses half of the common angle. `form` writes the normal form as a tree first.
"""
function common_arguments(c::Ctx, e::Ex, t::Union{Symbol,Nothing}; halve=false, form=simplify_ex)
    e = form(c, e)
    isempty(calls!(Ex[], e, (:log,), t)) || (e = form(c, undo_logs(e)))
    isempty(calls!(Ex[], e, (:exp,), t)) || (e = split_powers(c, e))
    waves = common_units(c, unique(Ex[f.args[1] for f in calls!(Ex[], e, TRIG, t)]); halve)
    powers = common_units(c, unique(Ex[f.args[1] for f in calls!(Ex[], e, (:exp,), t)]))
    any(u -> abs(u[2]) > MAX_MULTIPLE, values(waves)) && return e
    function visit(a::Ex)
        isempty(a.args) && return a
        if a.head in TRIG && haskey(waves, a.args[1])
            co, si = multiple_angle(waves[a.args[1]]...)
            return a.head === :cos ? co : a.head === :sin ? si : si / co
        elseif a.head === :exp && haskey(powers, a.args[1])
            u, n = powers[a.args[1]]
            root = u.head === :log ? u.args[1] : exp(u)
            return n == 1 ? root : root^n
        end
        M0.rebuild(a, map(visit, a.args))
    end
    visit(e)
end
"Is the quotient of polynomials known to be nonnegative, by the M0 sign rules or by Sturm's theorem?"
function never_negative(c::Ctx, r::Rat)
    sign_set(c, rat_ex(c, r))[1] & NEG == 0 && return true
    f = M0.mul(r.num, r.den); names = variables(poly_ex(c, f))
    u = length(names) == 1 ? rational_polynomial(c, f, only(names)) : nothing
    u !== nothing && polynomial_signs(u, RealRange(nothing, nothing, true, true)).set & NEG == 0
end
"""
The square root of `x`, by A6 with every square factor in front. If `x = q^2 r` is
a sum of squares, no sign rule is needed: the identity is polynomial in the atoms,
so it gives `r >= 0` for all their real values with `q != 0` and, by continuity,
for the others. This also covers a `q` that vanishes along the whole curve.
"""
function root(c::Ctx, x::Ex; sum_of_squares=false)::Ex
    r = normal(c, x)
    iszero(r.num) && return num(0)
    (kn, fn), (kd, fd) = coprime_factors(c, r.num), coprime_factors(c, r.den)
    squares = [(b, e) for (b, e) in fn if e >= 2]
    isempty(squares) && all(((_, e),) -> e == 1, fd) && return sqrt(x)
    odd(fs) = reduce(M0.mul, (b for (b, e) in fs if isodd(e)); init=M0.cpoly(1))
    rest = fraction(c, M0.scale(kn / kd, odd(fn)), odd(fd))
    is_long(c, rest) && return sqrt(x)
    sum_of_squares || never_negative(c, rest) || all(((b, _),) -> sign_set(c, b)[1] & ZERO == 0, squares) || return sqrt(x)
    front(fs) = reduce(*, ((q = poly_ex(c, b); n = e ÷ 2; iseven(n) ? q^n : abs(q)^n) for (b, e) in fs if e >= 2); init=num(1))
    front(fn) / front(fd) * sqrt(rat_ex(c, rest))
end
"A6 for every square root in a tree."
roots_out(c::Ctx, a::Ex) = isempty(a.args) ? a : a.head === :sqrt ? root(c, roots_out(c, a.args[1])) :
    M0.rebuild(a, map(x -> roots_out(c, x), a.args))

"`e`, or a form with common arguments if that is shorter. Tried only where different arguments of one kind occur."
function shortest(c::Ctx, e::Ex)
    is_long(c, e) && return e
    for t in (sort!(collect(variables(e)))..., nothing)
        mixed(heads) = length(unique(Ex[f.args[1] for f in calls!(Ex[], e, heads, t)])) > 1
        mixed((:exp,)) || mixed(TRIG) || continue
        x = simplify_ex(c, common_arguments(c, e, t))
        length(text(x)) < length(text(e)) && (e = x)
    end
    e
end

"""
`g / f` as a numerator and a denominator, for a factor `f` that contains a square
root, or nothing. The denominator is proved nonzero, so no new zero appears.
"""
function divide_by_conjugate(c::Ctx, g::Poly, f::Poly)
    for v in MP.variables(f)
        c.info[v].kind === :sqrt && MP.maxdegree(f, v) == 1 || continue
        conjugate = reduce(M0.add, (M0.topoly(MP.term(MP.degree(m, v) == 1 ? -q : q, m)) for (q, m) in terms_of(f)))
        norm = M0.reduce_squares(c, M0.mul(f, conjugate))
        iszero(norm) && continue
        r = fraction(c, M0.mul(g, conjugate), norm)
        sign_set(c, r.den)[1] & ZERO == 0x00 && return r.num, r.den
    end
    nothing
end
"A4. Cancel factors that numerator and denominator share only because of `v^2 = q`."
function cancel_roots(c::Ctx, e::Ex)::Ex
    r = normal(c, e); n, d = r.num, r.den
    any(v -> c.info[v].kind === :sqrt && MP.maxdegree(d, v) > 0, MP.variables(d)) || return e
    size(a, b) = MP.nterms(a) + MP.nterms(b)
    for side in (:top, :bottom), (f, k) in factors(c, side === :top ? n : d)[2], _ in 1:k
        rest = M0.pdiv(side === :top ? n : d, f)
        found = rest === nothing ? nothing : divide_by_conjugate(c, side === :top ? d : n, f)
        found === nothing && break
        n1, d1 = side === :top ? (M0.mul(rest, found[2]), found[1]) : (found[1], M0.mul(rest, found[2]))
        size(n1, d1) < size(n, d) || break
        n, d = n1, d1
    end
    size(n, d) < size(r.num, r.den) || return e
    out = rat_ex(c, fraction(c, n, d))
    equal_forms(c, out, e) ? out : e
end
"A5 applied to every term of `p`."
function merge_roots(c::Ctx, p::Poly)::Ex
    out = num(0)
    for (q, m) in terms_of(p)
        roots = [v for (v, _) in monomial_powers(m) if c.info[v].kind === :sqrt]
        rest = length(roots) < 2 ? m : MP.div_multiple(m, prod(roots))
        term = poly_ex(c, M0.topoly(MP.term(q, rest)))
        length(roots) < 2 || (term *= sqrt(poly_ex(c, M0.reduce_squares(c, reduce(M0.mul, (c.info[v].square for v in roots))))))
        out += term
    end
    out
end

"True when `a = b` is proved on the common domain, by the M0 normal form or with the rules above."
same(c::Ctx, a::Ex, b::Ex) = try
    same_by_rules(c, a, b) || all(x -> sign_set(c, x)[1] & NEG == 0, (a, b)) && same_by_rules(c, a^2, b^2)     # A7
catch e
    e isa LimitError || rethrow()                   # no proof within the limits
    false
end
function same_by_rules(c::Ctx, a::Ex, b::Ex)
    equal_forms(c, a, b) && return true
    d = roots_out(c, a - b)
    for t in (sort!(collect(variables(d)))..., nothing)
        isempty(calls!(Ex[], d, (TRIG..., :exp, :log), t)) || (d = common_arguments(c, d, t; form=expanded))
    end
    rest = normal(c, d).num
    iszero(rest) || iszero(normal(c, merge_roots(c, rest)).num)
end
