# Primitives of the speed on an interval.
#
# A candidate is proposed by class. It is accepted only after two exact checks:
# it is defined and differentiable on the closed interval, and its derivative
# equals the speed. Finding none does not mean that none exists.
#
#   P1  t^n, with a logarithm for n = -1
#   P2  t^n exp(L)^j            L = k t + m with k nonzero
#   P3  t^n sin(L)^i cos(L)^j
#   P4  polynomial times sqrt(q) or 1/sqrt(q), q of degree one or two in t
#
# An absolute value of an expression that changes sign splits the interval at its
# zeros. This is done only if all interior zeros are known exactly.

"`e = k t + m` with `k`, `m` free of `t` and `k` proved nonzero, or nothing."
function linear_parts(c::Ctx, e::Ex, t::Symbol)
    r = normal(c, e)
    t in variables(rat_ex(c, Rat(r.den, M0.cpoly(1), String[]))) && return nothing
    cs = coefficients_in(c, r.num, t)
    (cs === nothing || length(cs) != 2) && return nothing
    k, m = (rat_ex(c, fraction(c, x, r.den)) for x in (cs[2], cs[1]))
    sign_set(c, k)[1] & ZERO == 0 ? (k, m) : nothing
end
is_moving(c::Ctx, v, t) = t in variables(c.info[v].ex)
"Coefficients of `f` as a polynomial in `t`, constant term first, or nothing if `t` also occurs inside a function."
function coefficients_in(c::Ctx, f::Poly, t::Symbol)::Union{Nothing,Vector{Poly}}
    out = Poly[]
    for (q, m) in terms_of(f)
        n = 0; rest = m
        for (v, e) in monomial_powers(m)
            is_moving(c, v, t) || continue
            c.info[v].kind === :var || return nothing
            n = e; rest = MP.div_multiple(rest, v^e)
        end
        while length(out) <= n; push!(out, M0.cpoly(0)); end
        out[n+1] = M0.add(out[n+1], M0.topoly(MP.term(q, rest)))
    end
    out
end
"Terms of `f` grouped by the powers of `atoms`. The coefficients are free of `t`."
function by_powers(c::Ctx, f::Poly, atoms)
    out = Dict{Vector{Int},Poly}()
    for (q, m) in terms_of(f)
        es = [Int(MP.degree(m, v)) for v in atoms]
        rest = MP.div_multiple(m, prod(v^e for (v, e) in zip(atoms, es); init=one(m)))
        out[es] = M0.add(get(out, es, M0.cpoly(0)), M0.topoly(MP.term(q, rest)))
    end
    out
end

# ---- P1 to P3 ----
function power_primitive(p::Problem, t::Symbol, n::Int)
    T = var(t)
    n == -1 || return T^(n + 1) / (n + 1)
    s = strong_sign(p, T)[1]
    s == POS ? log(T) : s == NEG ? log(-T) : nothing
end
"Integral of t^n E^j with E = exp(k t + m), by n partial integrations."
function exp_primitive(p::Problem, t::Symbol, E::Ex, k::Ex, n::Int, j::Int)
    j == 0 && return power_primitive(p, t, n)
    n < 0 && return nothing
    sum_ = num(0)
    for r in 0:n
        sum_ += num((-1)^r * factorial(big(n)) // factorial(big(n - r))) * var(t)^(n - r) / (j * k)^(r + 1)
    end
    E^j * sum_
end
"Integral of t^n S^i C^j with S = sin(k t + m), C = cos(k t + m), j = 0 or 1. Keys are (n, i, j, r) for t^n S^i C^j / k^r."
function wave_primitive(n::Int, i::Int, j::Int)::Dict{NTuple{4,Int},Q}
    n > 0 && i == 0 && j == 0 && return Dict((n + 1, 0, 0, 0) => Q(1, n + 1))
    out = Dict{NTuple{4,Int},Q}()
    put(key, q) = (out[key] = get(out, key, Q(0)) + q)
    if n == 0
        if j == 1
            put((0, i + 1, 0, 1), Q(1, i + 1))
        elseif i == 0
            put((1, 0, 0, 0), Q(1))
        else
            put((0, i - 1, 1, 1), Q(-1, i))
            i >= 2 && for (key, q) in wave_primitive(0, i - 2, 0); put(key, q * Q(i - 1, i)); end
        end
        return out
    end
    for ((n1, a, b, r), q) in wave_primitive(0, i, j)          # t^n G - n * integral of t^(n-1) G
        put((n + n1, a, b, r), q)
        for ((n2, a2, b2, r2), q2) in wave_primitive(n - 1 + n1, a, b)
            put((n2, a2, b2, r + r2), -n * q * q2)
        end
    end
    out
end

# ---- P4 ----
# With q = A t^2 + B t + C and R a polynomial, look for P and L such that
# (P sqrt(q))' + L / sqrt(q) = R / sqrt(q), that is P' q + P q'/2 + L = R.
function root_primitive(c::Ctx, t::Symbol, q::Vector{Ex}, R::Vector{Ex}, root::Ex)
    tidy(e) = simplify_ex(c, e)
    zero(e) = iszero(normal(c, e).num)
    n = length(R) - 1; T = var(t)
    get0(xs, i) = 1 <= i <= length(xs) ? xs[i] : num(0)
    P = Dict{Int,Ex}(); at(i) = get(P, i, num(0))
    if length(q) == 2
        C, B = q
        sign_set(c, B)[1] & ZERO == 0 || return nothing
        for j in n:-1:0
            P[j] = tidy((get0(R, j + 1) - (j + 1) * C * at(j + 1)) / (num(2j + 1) / 2 * B))
        end
        return reduce(+, (P[j] * T^j for j in 0:n)) * root
    end
    C, B, A = q
    a = sign_set(c, A)[1]
    a & ZERO == 0 || return nothing
    for j in n:-1:1
        P[j-1] = tidy((get0(R, j + 1) - num(2j + 1) / 2 * B * at(j) - (j + 1) * C * at(j + 1)) / (j * A))
    end
    L = tidy(get0(R, 1) - B * at(0) / 2 - C * at(1))
    F = n >= 1 ? reduce(+, (P[j] * T^j for j in 0:n-1)) * root : num(0)
    zero(L) && return F
    # Integral of 1/sqrt(q). The argument of the logarithm is positive because
    # q - (sqrt(A) t + B/(2 sqrt(A)))^2 = (4AC - B^2)/(4A). Rule R3 proves it.
    a == POS && sign_set(c, 4 * A * C - B^2)[1] == POS || return nothing
    F + L / sqrt(A) * log(root + sqrt(A) * T + B / (2 * sqrt(A)))
end

"Propose a primitive of `f`, or nothing."
function propose(p::Problem, f::Ex)::Union{Nothing,Ex}
    c = p.ctx; t = only(p.parameters); T = var(t)
    r = normal(c, f)
    iszero(r.num) && return num(0)
    used(v) = MP.maxdegree(r.num, v) > 0 || MP.maxdegree(r.den, v) > 0
    present = [v for v in union(MP.variables(r.num), MP.variables(r.den)) if used(v) && is_moving(c, v, t)]
    special = [v for v in present if c.info[v].kind !== :var]
    tv = M0.atom!(c, :var, T; name=t)
    coefficient(n, d) = rat_ex(c, fraction(c, n, d))
    kinds = Set(c.info[v].kind for v in special)
    if kinds == Set([:sqrt])
        length(special) == 1 || return nothing
        return propose_root(c, t, only(special), r)
    end
    issubset(kinds, (:exp,)) || issubset(kinds, (:sin, :cos)) || return nothing
    arguments = unique(c.info[v].ex.args[1] for v in special)
    length(arguments) <= 1 || return nothing
    k = nothing
    if !isempty(arguments)
        parts = linear_parts(c, only(arguments), t)
        parts === nothing && return nothing
        k = parts[1]
    end
    wave = !isempty(kinds) && kinds != Set([:exp])
    S, C = wave ? (M0.atom!(c, h, M0.node(h, only(arguments))) for h in (:sin, :cos)) : (nothing, nothing)
    atoms = wave ? [tv, S, C] : vcat(tv, special)
    den = by_powers(c, r.den, atoms)
    length(den) == 1 || return nothing                 # a single term in t and E
    down, d = only(den)
    F = num(0)
    for (up, n) in sort!(collect(by_powers(c, r.num, atoms)); by=first)
        e = up .- down
        G = if wave
            any(<(0), e) && return nothing
            terms = sort!(collect(wave_primitive(e...)); by=first)
            reduce(+, (num(q) * T^a * c.info[S].ex^i * c.info[C].ex^j / k^m for ((a, i, j, m), q) in terms))
        elseif isempty(special)
            power_primitive(p, t, e[1])
        else
            exp_primitive(p, t, c.info[only(special)].ex, k, e[1], e[2])
        end
        G === nothing && return nothing
        F += coefficient(n, d) * G
    end
    F
end
function propose_root(c::Ctx, t::Symbol, v, r::Rat)
    square = c.info[v].square
    q = coefficients_in(c, square, t)
    (q === nothing || !(length(q) in (2, 3))) && return nothing
    den = r.den; e = 0
    while any(w -> MP.maxdegree(den, w) > 0 && is_moving(c, w, t), MP.variables(den))
        d1 = M0.pdiv(den, square)
        (d1 === nothing || e == 1) && return nothing
        den = d1; e += 1
    end
    parts = by_powers(c, r.num, [v])
    plain = get(parts, [0], M0.cpoly(0)); rooted = get(parts, [1], M0.cpoly(0))
    iszero(plain) || e == 0 || return nothing
    e == 0 && (rooted = M0.mul(rooted, square))         # B sqrt(q) = B q / sqrt(q)
    A, R = coefficients_in(c, plain, t), coefficients_in(c, rooted, t)
    (A === nothing || R === nothing) && return nothing
    coefficient(n) = rat_ex(c, fraction(c, n, den))
    F = root_primitive(c, t, [poly_ex(c, x) for x in q], coefficient.(R), c.info[v].ex)
    F === nothing && return nothing
    for (n, a) in enumerate(A); F += coefficient(a) * var(t)^n / n; end
    F
end

"Exact test of a proposed primitive on the closed domain of `p`."
function is_primitive(p::Problem, F::Ex, f::Ex)
    t = only(p.parameters)
    needs = vcat(input_conditions(F), derivative_conditions(F, (t,)))
    all(r -> holds(improve(p, decide(p, r))), needs) && same(p.ctx, derivative_ex(F, t), f)
end

# ---- absolute values ----
"Is the constant `x` strictly inside the interval? `nothing` if this cannot be decided."
function strictly_inside(i::Interval, x::Ex)
    for d in (i.lo === nothing ? num(1) : x - i.lo, i.hi === nothing ? num(1) : i.hi - x)
        s = constant_sign(d)
        s == ANY && return nothing
        s == POS || return false
    end
    true
end
const MAX_CUTS = 64
"""
All zeros of `e` strictly inside the interval, as exact values, or nothing if
they are not all known. With `near`, only the zeros closest to that value on
either side are required.
"""
function interior_zeros(c::Ctx, e::Ex, t::Symbol, i::Interval; near::Union{Nothing,Ex}=nothing)
    issubset(variables(e), (t,)) || return nothing
    any(x -> x !== nothing && !isempty(variables(x)), (i.lo, i.hi, near)) && return nothing
    for form in (term_count(c, normal(c, e)) > MAX_REWRITTEN ? FORMS[1:1] : FORMS)
        f = normal(c, form(c, e, t)).num
        iszero(f) && return nothing
        found = [factor_zeros(c, b, t, i, near) for (b, _) in factors(c, f)[2]]    # the zeros of a product
        any(isnothing, found) && continue
        zs = Ex[simplify_ex(Ctx(), z) for list in found for z in list]
        inside = [strictly_inside(i, z) for z in zs]
        any(isnothing, inside) || return increasing(zs[convert(Vector{Bool}, inside)])
    end
    nothing
end
const MAX_REWRITTEN = 30         # terms. Half angles make a longer sum too long to be useful.
"Ways to write the same expression, from the given one to one in half angles."
const FORMS = ((c, e, t) -> e, common_arguments, (c, e, t) -> common_arguments(c, e, t; halve=true))
"All real zeros of one factor that can lie in the interval. Zeros outside it may be included."
function factor_zeros(c::Ctx, f::Poly, t::Symbol, i::Interval, near)::Union{Nothing,Vector{Ex}}
    u = rational_polynomial(c, f, t)
    if u !== nothing
        roots, rest = rational_roots(squarefree(u))
        zs = Ex[num(x) for x in roots]
        if length(rest) == 3
            C, B, A = rest; D = B^2 - 4A * C
            D > 0 && for s in (-1, 1); push!(zs, (num(-B) + s * sqrt(num(D))) / num(2A)); end
        elseif length(rest) > 3
            range = real_range(i, :outer)
            (range === nothing || !isempty(polynomial_signs(rest, range).roots)) && return nothing
        end
        return zs
    end
    vs = [v for v in MP.variables(f) if MP.maxdegree(f, v) > 0 && is_moving(c, v, t)]
    isempty(vs) && return constant_sign(poly_ex(c, f)) in (POS, NEG) ? Ex[] : nothing
    length(vs) == 1 || return nothing
    info = c.info[only(vs)]
    info.kind === :exp && M0.topoly(only(vs)) == f && return Ex[]
    if info.kind in (:sin, :cos) && M0.topoly(only(vs)) == f
        parts = linear_parts(c, info.ex.args[1], t)
        parts === nothing && return nothing
        k, m = parts
        shift = info.kind === :sin ? num(0) : num(1 // 2)       # zeros at k t + m = (n + shift) pi
        turns(x) = enclose(at_value(info.ex.args[1], t, x) / PI - shift, NOWHERE)
        (near === nothing && (i.lo === nothing || i.hi === nothing)) && return nothing
        a, b = near === nothing ? (turns(i.lo), turns(i.hi)) : (turns(near), turns(near))
        lo, hi = floor(BigInt, min(a.lo, b.lo)) - 1, ceil(BigInt, max(a.hi, b.hi)) + 1
        return hi - lo > MAX_CUTS ? nothing : Ex[((num(n) + shift) * PI - m) / k for n in lo:hi]
    end
    parts = linear_parts(c, poly_ex(c, f), t)
    parts === nothing ? nothing : Ex[-parts[2] / parts[1]]
end
"Sort exact constants and drop repetitions, or nothing if two of them cannot be compared."
function increasing(xs::Vector{Ex})
    xs = sort(xs; by=x -> enclose(x, NOWHERE).lo)
    out = Ex[]
    for x in xs
        s = isempty(out) ? POS : constant_sign(x - out[end])
        s == POS ? push!(out, x) : s == ZERO || return nothing
    end
    out
end
function interior_point(i::Interval)
    i.lo === nothing && i.hi === nothing && return num(0)
    i.lo === nothing ? i.hi - 1 : i.hi === nothing ? i.lo + 1 : (i.lo + i.hi) / 2
end
"The interval split at interior points. Both neighbours contain a cut."
function split_at(i::Interval, cuts::Vector{Ex})
    ends = Any[i.lo; cuts; i.hi]
    [Interval(ends[k], ends[k+1], k == 1 && i.lo_open, k == length(ends) - 1 && i.hi_open) for k in 1:length(ends)-1]
end

"A primitive of the speed on one closed piece of the domain."
struct Piece
    interval::Interval
    primitive::Ex
end
"""
Primitives of `sqrt(v2)` on consecutive pieces that cover the domain of `p`, or
nothing. The hypotheses of `p` must already contain every condition of the curve.
"""
function primitive_pieces(p::Problem, v2::Ex)::Union{Nothing,Vector{Piece}}
    t = only(p.parameters); c = p.ctx
    for form in (is_long(c, v2) ? FORMS[1:1] : FORMS)
        found = try
            f = root(c, form(c, v2, t); sum_of_squares=true)
            is_long(c, f) ? nothing : pieces_of(p, simplify_ex(c, f))      # no class P1 to P4 is that long
        catch e
            e isa Union{LimitError,UndefinedExpression,ProblemError,BackendError} || rethrow()
            nothing
        end
        found === nothing || return found
    end
    nothing
end
function pieces_of(p::Problem, f::Ex)
    t = only(p.parameters); i = only(p.domain)
    inner = Ex[a.args[1] for a in calls!(Ex[], f, (:abs,), t)]
    cuts = Ex[]; known = Dict{Ex,UInt8}()
    for e in inner
        s = strong_sign(p, e)[1]
        if s & POS == 0 || s & NEG == 0
            known[e] = s & NEG == 0 ? POS : NEG
        else
            zs = interior_zeros(p.ctx, e, t, i)
            zs === nothing && return nothing
            append!(cuts, zs)
        end
    end
    cuts = increasing(cuts)
    cuts === nothing && return nothing
    out = Piece[]
    for j in split_at(i, cuts)
        q = isempty(cuts) ? p : restated(p; domain=j)
        x = interior_point(j)
        # No zero lies inside the piece, so one interior point gives the sign.
        signs = Dict(e => haskey(known, e) ? known[e] : constant_sign(at_value(e, t, x)) for e in inner)
        all(s -> s in (POS, NEG), values(signs)) || return nothing
        g = simplify_ex(q.ctx, replace_abs(f, signs))
        F = propose(q, g)
        F !== nothing && is_primitive(q, F, g) || return nothing
        push!(out, Piece(j, simplify_ex(q.ctx, F)))
    end
    out
end
replace_abs(a::Ex, signs) = isempty(a.args) ? a :
    a.head === :abs && haskey(signs, a.args[1]) ? (signs[a.args[1]] == POS ? a.args[1] : -a.args[1]) :
    M0.rebuild(a, map(b -> replace_abs(b, signs), a.args))
