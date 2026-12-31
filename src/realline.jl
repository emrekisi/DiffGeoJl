# Conditions that involve the curve parameter alone. M0 decides first. These
# rules look only at what it left open.
#
#   R1  Polynomials with rational coefficients. Sturm's theorem isolates the real
#       roots, so every sign on the interval is known exactly. Joint inequalities
#       between such polynomials are taken into account.
#   R2  Closed bounded intervals. Bisection with outward-rounded enclosures
#       proves a strict sign, or two exact points show opposite signs. A
#       continuous expression then vanishes between them.
#   R3  a + b sqrt(q) has the sign of b where b^2 q > a^2, and the sign of a where
#       a^2 > b^2 q.
#   R4  The zeros next to an interior point are known exactly on both sides and
#       lie outside the interval, so there is no zero in it.
#
# The rules for a condition on a surface patch are in `patchsigns.jl`.

# ---- polynomials in one variable over the rationals ----
const UPoly = Vector{Q}                     # constant term first, no trailing zero
trimmed(p) = (n = findlast(!iszero, p); n === nothing ? Q[] : Q[p[i] for i in 1:n])
value_at(p::UPoly, x::Q) = foldr((a, y) -> a + x * y, p; init=Q(0))
slope(p::UPoly) = Q[k * p[k+1] for k in 1:length(p)-1]
function divide(a::UPoly, b::UPoly)
    r = trimmed(a); q = zeros(Q, max(length(a) - length(b) + 1, 0))
    while length(r) >= length(b)
        k = length(r) - length(b); x = r[end] / b[end]
        q[k+1] = x
        for i in eachindex(b); r[i+k] -= x * b[i]; end
        r = trimmed(r)
    end
    trimmed(q), r
end
product(a::UPoly, b::UPoly) = trimmed([sum((a[i] * b[k-i+1] for i in max(1, k - length(b) + 1):min(k, length(a))); init=Q(0))
    for k in 1:length(a)+length(b)-1])
"The multiple `k p`, `k > 0`, with coprime integer coefficients. Without it the fractions in a chain of remainders explode."
function scaled(p::UPoly)
    isempty(p) && return p
    n = numerator.(p .* reduce(lcm, denominator.(p)))
    Q.(n .÷ reduce(gcd, n; init=BigInt(0)))             # this gcd is positive
end
common_factor(a::UPoly, b::UPoly) = isempty(b) ? a ./ a[end] : common_factor(b, scaled(divide(a, b)[2]))
squarefree(p::UPoly) = length(p) <= 2 ? p : divide(p, common_factor(p, slope(p)))[1]

function sturm_chain(p::UPoly)              # p squarefree
    out = [scaled(p)]
    length(p) > 1 && push!(out, scaled(slope(p)))
    while length(out[end]) > 1
        push!(out, scaled(-divide(out[end-1], out[end])[2]))
    end
    out
end
function variations(chain, x::Q)
    s = filter(!iszero, [sign(value_at(f, x)) for f in chain])
    count(i -> s[i] != s[i+1], 1:length(s)-1)
end
"Disjoint brackets `(a, b]`, one for each distinct root of a squarefree `p` in `(lo, hi]`."
function isolate(p::UPoly, lo::Q, hi::Q)
    chain = sturm_chain(p); out = Tuple{Q,Q}[]
    function visit(a, b, n)
        n == 0 && return
        n == 1 && return push!(out, (a, b))
        m = (a + b) / 2; k = variations(chain, a) - variations(chain, m)
        visit(a, m, k); visit(m, b, n - k)
    end
    lo < hi && visit(lo, hi, variations(chain, lo) - variations(chain, hi))
    out
end
"Halve a bracket `(a, b]` with one simple root until `done(a, b)`. An exact root gives `a == b`."
function shrink(done, p::UPoly, a::Q, b::Q)
    iszero(value_at(p, b)) && return b, b
    right = sign(value_at(p, b))
    while !done(a, b)
        m = (a + b) / 2; s = sign(value_at(p, m))
        s == 0 && return m, m
        s == right ? (b = m) : (a = m)
    end
    a, b
end
root_bound(p::UPoly) = 1 + maximum(abs, p[1:end-1]; init=Q(0)) / abs(p[end])      # Cauchy

"The fraction with the smallest denominator in the closed interval `[a, b]`."
function simplest(a::Q, b::Q)
    a <= 0 <= b && return Q(0)
    b < 0 && return -simplest(-b, -a)
    n = ceil(BigInt, a)
    n <= b && return Q(n)
    f = floor(BigInt, a)
    f + 1 / simplest(1 / (b - f), 1 / (a - f))
end
"""
Rational roots of a squarefree polynomial and the factor without any. Two
fractions whose denominators divide the leading integer coefficient `n` differ by
at least `1/n^2`, so a shorter bracket holds at most one candidate.
"""
function rational_roots(p::UPoly)
    roots = Q[]; rest = p
    n = abs(numerator(p[end] * reduce(lcm, denominator.(p))))
    B = root_bound(p)
    for (a, b) in isolate(p, -B, B)
        a, b = shrink((a, b) -> 2n^2 * (b - a) < 1, p, a, b)
        r = simplest(a, b)
        iszero(value_at(p, r)) || continue
        push!(roots, r); rest = divide(rest, Q[-r, 1])[1]
    end
    roots, rest
end

"Interval with rational or infinite ends."
struct RealRange
    lo::Union{Nothing,Q}
    hi::Union{Nothing,Q}
    lo_open::Bool
    hi_open::Bool
end
contains_point(i::RealRange, x::Q) = (i.lo === nothing || (i.lo_open ? i.lo < x : i.lo <= x)) &&
    (i.hi === nothing || (i.hi_open ? x < i.hi : x <= i.hi))

"Sign of `q` at a root in the bracket `(a, b]`, if the bracket contains no other root of `q`."
sign_in(q::UPoly, a::Q, b::Q) = a == b ? M0.sign_of(value_at(q, b)) :
    (s = squarefree(q); sign(value_at(s, a)) != sign(value_at(s, b))) ? ZERO : M0.sign_of(value_at(q, b))
"""
Every sign that `p` takes on a range, with exact evidence: one rational point in
each region between roots, and a bracket around each root in the range. Pairs
`(q, signs)` in `given` leave only the points where every `q` has such a sign.
"""
function polynomial_signs(p::UPoly, i::RealRange, given=())
    s = squarefree(foldl(product, (q for (q, _) in given); init=p)); B = root_bound(s)
    lo = i.lo === nothing ? min(-B, i.hi === nothing ? -B : i.hi - 1) : i.lo
    hi = i.hi === nothing ? max(B, lo + 1) : i.hi
    points = Q[]; roots = Tuple{Q,Q}[]
    between(l, r) = push!(points, simplest((3l + r) / 4, (l + 3r) / 4))
    iszero(value_at(s, lo)) && contains_point(i, lo) && push!(roots, (lo, lo))
    left = lo                               # no root between `left` and the next bracket
    for (a, b) in isolate(s, lo, hi)
        a, b = shrink((a, b) -> a > left && b < hi && b - a < Q(1, 2^20), s, a, b)
        between(left, a)
        (a != b || contains_point(i, a)) && push!(roots, (a, b))
        left = b
    end
    left < hi && between(left, hi)
    filter!(x -> all(((q, signs),) -> M0.sign_of(value_at(q, x)) & signs != 0x00, given), points)
    filter!(((a, b),) -> all(((q, signs),) -> sign_in(q, a, b) & signs != 0x00, given), roots)
    set = 0x00
    for x in points; set |= M0.sign_of(value_at(p, x)); end
    for (a, b) in roots; set |= sign_in(p, a, b); end
    (; set, points, roots=filter(((a, b),) -> sign_in(p, a, b) == ZERO, roots))
end

# ---- conditions on the declared interval ----
const NOWHERE = Dict{Symbol,Enclosure}()
exact(x::BigFloat) = Rational{BigInt}(x)
"Ends without free constants, read as a rational range that contains (`:outer`) or lies inside (`:inner`) the interval."
function real_range(i::Interval, side::Symbol)
    function bound(e, lower)
        e === nothing && return nothing, false
        q = rational_value(e)
        q === nothing || return q, true
        x = setprecision(() -> enclose(e, NOWHERE), BigFloat, 256)
        exact(lower == (side === :outer) ? x.lo : x.hi), false
    end
    any(e -> e !== nothing && !isempty(variables(e)), (i.lo, i.hi)) && return nothing
    lo, sharp_lo = bound(i.lo, true); hi, sharp_hi = bound(i.hi, false)
    lo !== nothing && hi !== nothing && lo > hi && return nothing
    RealRange(lo, hi, i.lo_open && sharp_lo, i.hi_open && sharp_hi)
end

"Coefficients of `f` if it is a polynomial in the parameter with rational coefficients."
function rational_polynomial(c::Ctx, f::Poly, t::Symbol)::Union{Nothing,UPoly}
    out = Q[]
    for (q, m) in terms_of(f)
        n = 0
        for (v, e) in monomial_powers(m)
            c.info[v].kind === :var && c.info[v].name === t || return nothing
            n = e
        end
        length(out) <= n && append!(out, zeros(Q, n + 1 - length(out)))
        out[n+1] += q
    end
    trimmed(out)
end

"Exact sign of a tree without free names, or `ANY` if the rules cannot tell."
function constant_sign(e::Ex)::UInt8
    try sign_set(Ctx(), e)[1] catch err
        err isa Union{LimitError,UndefinedExpression} || rethrow()
        ANY
    end
end
"Approximate value of a constant, used only to order trial points."
middle(x::Ex) = (z = enclose(x, NOWHERE); (z.lo + z.hi) / 2)
at_value(e::Ex, t::Symbol, x) = substitute(e, Dict(t => Ex(x)))
"The same requirement with `t` replaced."
at_value(r::Requirement, t::Symbol, x) =
    Requirement(r.relation, at_value(r.expr, t, x), r.origin, r.necessary, r.detail)
decimal(q::Q) = string(round(Float64(q); sigdigits=6))

# Signs found on the interval. `at` is an exact point with a sign outside the
# wanted set. `between` brackets a point where the expression vanishes.
struct Finding
    set::UInt8
    why::String
    at::Union{Nothing,Ex}
    between::Union{Nothing,Tuple{Q,Q}}
end
const NOTHING_FOUND = Finding(ANY, "", nothing, nothing)

"The joint inequalities between rational polynomials in the parameter, as pairs `(q, signs)`."
function joint_polynomials(p::Problem)
    out = Tuple{UPoly,UInt8}[]
    for r in p.joint
        d = normal(p.ctx, r.lhs - r.rhs)
        u = isconst(d.den) ? rational_polynomial(p.ctx, d.num, only(p.parameters)) : nothing
        u === nothing || isempty(u) || push!(out, (u, M0.relation_set(r.op)))
    end
    out
end
function polynomial_rule(p::Problem, e::UPoly, want::UInt8)
    i = only(p.domain); given = joint_polynomials(p)
    outer = real_range(i, :outer)
    (outer === nothing || length(e) <= 1) && return NOTHING_FOUND
    why = "R1 Sturm's theorem on $(text(i))" * (isempty(given) ? "" : " with the joint relations")
    r = polynomial_signs(e, outer, given)
    r.set == 0x00 && return NOTHING_FOUND
    r.set & ~want == 0x00 && return Finding(r.set, why, nothing, nothing)
    inner = real_range(i, :inner)
    inner === nothing && return NOTHING_FOUND
    r = polynomial_signs(e, inner, given)
    k = findfirst(x -> M0.sign_of(value_at(e, x)) & want == 0x00, r.points)
    k === nothing || return Finding(ANY, why, num(r.points[k]), nothing)
    want & ZERO == 0x00 && !isempty(r.roots) || return NOTHING_FOUND
    a, b = r.roots[1]
    q = filter(x -> a <= x <= b, rational_roots(squarefree(e))[1])
    isempty(q) || return Finding(ANY, why, num(q[1]), nothing)
    length(given) == length(p.joint) ? Finding(ANY, why, nothing, (a, b)) : NOTHING_FOUND
end

"R2. Open ends only weaken a proof attempt. A counterexample is always inside the interval."
function scan_rule(e::Ex, want::UInt8, t::Symbol, i::Interval)
    inner = real_range(i, :inner)
    (inner === nothing || inner.lo === nothing || inner.hi === nothing) && return NOTHING_FOUND
    setprecision(BigFloat, 128) do
        a = enclose(i.lo, NOWHERE).lo; b = enclose(i.hi, NOWHERE).hi
        why = "R2 enclosures on $(text(i))"
        for (f, s) in ((e, POS), (-e, NEG))
            s & want != 0x00 && M0.proved_on(f, :positive, t, a, b, 10) && return Finding(s, why, nothing, nothing)
        end
        want == ZERO | POS && M0.proved_on(e, :nonnegative, t, a, b, 10) && return Finding(want, why, nothing, nothing)
        want == ANY && return NOTHING_FOUND
        ends = Ex[x for (x, open) in ((i.lo, i.lo_open), (i.hi, i.hi_open)) if !open]
        grid = [inner.lo + (inner.hi - inner.lo) * k // 64 for k in 0:64]
        filter!(x -> contains_point(inner, x), grid)
        for x in vcat(ends, num.(grid))
            constant_sign(at_value(e, t, x)) & want == 0x00 && return Finding(ANY, "exact substitution", x, nothing)
        end
        want == NEG | POS || return NOTHING_FOUND
        signs = [constant_sign(at_value(e, t, x)) for x in grid]
        k = findfirst(j -> (signs[j], signs[j+1]) in ((NEG, POS), (POS, NEG)), 1:length(grid)-1)
        k === nothing ? NOTHING_FOUND : zero_between(e, t, grid[k], grid[k+1], signs[k+1])
    end
end
"Close in on a sign change, then try the simplest fraction and multiple of pi in the bracket."
function zero_between(e::Ex, t::Symbol, a::Q, b::Q, right::UInt8)
    for _ in 1:40
        m = (a + b) / 2; s = constant_sign(at_value(e, t, m))
        s == ZERO && return Finding(ANY, "exact substitution", num(m), nothing)
        s in (NEG, POS) || break
        s == right ? (b = m) : (a = m)
    end
    for z in simple_values(a, b)
        constant_sign(at_value(e, t, z)) == ZERO && return Finding(ANY, "exact substitution", z, nothing)
    end
    Finding(ANY, "opposite signs at two exact points", nothing, (a, b))
end
"The simplest fraction and the simplest multiple of pi in `[a, b]`."
function simple_values(a::Q, b::Q)
    c = enclose(PI, NOWHERE); l, h = exact(c.lo), exact(c.hi)
    x, y = max(a / l, a / h), min(b / l, b / h)          # x*pi and y*pi lie in [a, b]
    x <= y ? Ex[num(simplest(a, b)), num(simplest(x, y)) * PI] : Ex[num(simplest(a, b))]
end

"R3 for a normal form that is linear in one square root."
function root_rule(p::Problem, r::Rat)
    c = p.ctx
    is_long(c, r) && return ANY, ""
    for v in MP.variables(r.num)
        c.info[v].kind === :sqrt && MP.maxdegree(r.num, v) == 1 || continue
        a = b = M0.cpoly(0)
        for (q, m) in terms_of(r.num)
            MP.degree(m, v) == 0 ? (a = M0.add(a, M0.topoly(MP.term(q, m)))) :
                (b = M0.add(b, M0.topoly(MP.term(q, MP.div_multiple(m, v)))))
        end
        gap = M0.add(M0.mul(M0.mul(b, b), c.info[v].square), M0.scale(-1, M0.mul(a, a)))
        gap = M0.reduce_squares(c, gap)
        g = strong_sign(p, poly_ex(c, gap))[1]
        g in (POS, NEG) || continue
        s = strong_sign(p, poly_ex(c, g == POS ? b : a))[1]; d = strong_sign(p, poly_ex(c, r.den))[1]
        s = M0.mulset(s, d & (NEG | POS))
        s in (POS, NEG) && return s, "R3 one term dominates in $(brief(text(rat_ex(c, r))))"
    end
    ANY, ""
end

"Signs of `e` on the domain, by the M0 rules and then R1 to R4. Always a superset."
function strong_sign(p::Problem, e::Ex; want::UInt8=0x00)::M0.Signs
    s = sign_set(p.ctx, e)
    count_ones(s[1]) <= 1 && return s
    want != 0x00 && s[1] & ~want == 0x00 && return s
    strict = s[1] & ~ZERO
    f = finding(p, e, want != 0x00 ? want : count_ones(strict) == 1 ? strict : s[1])
    f.set & s[1] == s[1] ? s : (f.set & s[1], isempty(f.why) ? s[2] : [f.why])
end
function finding(p::Problem, e::Ex, want::UInt8)
    length(p.parameters) == 2 && return patch_finding(p, e, want)
    c = p.ctx; t = only(p.parameters); i = only(p.domain)
    r = normal(c, e)
    u = rational_polynomial(c, r.num, t)
    u === nothing || isconst(r.den) || (u = rational_polynomial(c, M0.mul(r.num, r.den), t))     # the same sign, as `r.den` is not zero
    u === nothing || return polynomial_rule(p, u, want)
    s, why = root_rule(p, r)
    s != ANY && s & ~want == 0x00 && return Finding(s, why, nothing, nothing)
    variables(e) == Set([t]) || return NOTHING_FOUND
    reduced = is_long(c, r) ? e : rat_ex(c, r); s = sign_set(c, e)[1]
    if want & ZERO == 0x00 && s & ~(want | ZERO) == 0x00         # only a zero can violate it
        f = zero_rule(c, reduced, t, i, s & ~ZERO)
        f === nothing || return f
    end
    f = scan_rule(reduced, want, t, i)
    f.between === nothing || isempty(p.joint) ? f : NOTHING_FOUND      # the zero may violate a joint inequality
end
"R4. `nonzero` holds the signs that remain if `e` has no zero."
function zero_rule(c::Ctx, e::Ex, t::Symbol, i::Interval, nonzero::UInt8)
    zs = interior_zeros(c, e, t, i; near=interior_point(i))
    zs === nothing && return nothing
    vanishes(x) = constant_sign(at_value(e, t, x))
    for z in sort(zs; by=z -> abs(middle(z) - middle(interior_point(i))))
        vanishes(z) == ZERO && return Finding(ANY, "exact substitution", z, nothing)
    end
    isempty(zs) || return nothing
    for (x, open) in ((i.lo, i.lo_open), (i.hi, i.hi_open))
        (x === nothing || open) && continue
        s = vanishes(x)
        s == ZERO && return Finding(ANY, "exact substitution", x, nothing)
        s & ZERO == 0x00 || return nothing
    end
    Finding(nonzero, "R4 the zeros are known exactly and lie outside $(text(i))", nothing, nothing)
end

"""
Look again at a condition that M0 left open. A counterexample must lie in the
declared domain, joint inequalities included.
"""
function improve(p::Problem, k::Condition)
    k.status === :unresolved || return k
    r = k.requirement; want = M0.REQUIRED[r.relation]
    q = length(p.parameters) == 1 ? p : one_parameter(p, k.reduced)
    f = try finding(p, k.reduced, want) catch e
        e isa Union{LimitError,UndefinedExpression} || rethrow()
        return k
    end
    f.set & ~want == 0x00 && return Condition(r, k.reduced, :proved, false, (), (f.why,))
    (q === nothing || f.at === nothing && f.between === nothing) && return k
    t = only(q.parameters)
    if f.at !== nothing
        occurs(p, t, f.at) || return k
        return Condition(r, k.reduced, :contradicted, false, (t => f.at,), (f.why,))
    elseif length(q.joint) == length(p.joint)
        return Condition(r, k.reduced, :contradicted, false, (),
            (f.why, "changes sign near $t = $(decimal(f.between[1])), so it vanishes or is undefined there"))
    end
    k
end
"""
The same nonvanishing condition for a product, written with coprime factors.
Factors that are proved nonzero are left out, unless nothing else remains.
"""
function refined(p::Problem, k::Condition)
    k.requirement.relation === :nonzero && k.status !== :assumed || return k
    c = p.ctx
    factors = try
        is_long(c, k.reduced) && return k
        f = normal(c, shortest(c, k.reduced)).num
        isconst(f) ? [] : coprime_factors(c, f)[2]
    catch e
        e isa Union{LimitError,UndefinedExpression} || rethrow()
        return k
    end
    bases = Ex[poly_ex(c, b) for (b, _) in factors]
    open = filter(b -> strong_sign(p, b)[1] & ZERO != 0x00, bases)
    isempty(open) || (bases = open)
    isempty(bases) && return k
    Condition(k.requirement, reduce(*, sort(bases; by=b -> (length(text(b)), text(b)))), k.status, k.everywhere, k.witness, k.rules)
end
"A quantity with its conditions written by `refined` and the open ones examined by R1 to R4."
function settle(q::Quantity)
    ks = Tuple(unique(condition_key, Condition[improve(q.problem, refined(q.problem, k)) for k in q.conditions]))
    status = q.value === nothing ? q.status : all(holds, ks) ? :valid_on_domain : :conditional
    Quantity(q.name, q.problem, status, q.value, ks, q.convention, q.rules, q.reason)
end
