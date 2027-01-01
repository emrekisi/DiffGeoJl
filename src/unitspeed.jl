# Reparametrization by arc length.
#
# Source: do Carmo, §1-5, Remark 2, pp. 22-23. On an interval where the speed has
# no zero, s(t) is strictly increasing and has a differentiable inverse t(s) on
# its image, with dt/ds = 1/|x'|. The curve beta(s) = x(t(s)) has unit speed. The
# second derivative of the inverse is that of Exercise 12(a), pp. 26-27.
#
# The inverse always exists there, but a formula for it may not. Three cases give
# a formula for beta:
#
#   I1  s is a polynomial in t, and every polynomial in t that occurs in the
#       coordinates is a polynomial in s. The inverse itself can stay implicit.
#   I2  s has degree two in t. The speed fixes the branch of the root.
#   I3  s = p E + q/E + d with E = exp(k t + m). The speed fixes the branch.
#
# A candidate is accepted only if exact algebra proves beta(s(t)) = x(t),
# |beta'| = 1, beta(0) = x(t0) and, for a stated inverse, t(s(t)) = t. Otherwise
# the inverse stays implicit.

"""
A curve with arc length as parameter.

- `:explicit`: `curve` is the unit-speed curve on the interval `image` of s.
  `inverse` is t as a function of s, or `nothing` if only the curve has a formula.
- `:implicit`: the inverse exists and is unique, but no formula was found.
  `dt_ds` and `d2t_ds2` are exact in terms of t, and [`parameter_at`](@ref) finds t
  for a given s with a certified bracket.
- `:not_available`: check `reason` for an invalid base point, a failed condition
  or a regularity check that the program could not settle.

`arc` is the arc coordinate s(t). `checks` lists the identities that were proved.
Open `conditions` on constants are hypotheses of the result.
"""
struct ArcLengthParametrization
    original::Curve
    arc::ArcCoordinate
    parameter::Symbol
    status::Symbol
    curve::Union{Nothing,Curve}
    image::Union{Nothing,Interval}
    inverse::Union{Nothing,Ex}
    dt_ds::Quantity
    d2t_ds2::Quantity
    conditions::Tuple{Vararg{Condition}}
    checks::Tuple{Vararg{Pair{String,Symbol}}}
    reason::String
end
function Base.show(io::IO, q::ArcLengthParametrization)
    t = parameter(q.original); s = q.parameter
    line(xs...) = print(io, "\n    ", xs...)
    print(io, "Arc-length parametrization of ", q.original, " from ", t, " = ", q.arc.base, "   [", q.status, "]")
    isempty(q.reason) || line("reason: ", q.reason)
    if q.status !== :not_available
        q.curve === nothing || line("beta(", s, ") = ", show_vector(coordinates(q.curve)))
        line(s, " in ", q.image === nothing ? "an interval that was not determined" : text(q.image))
        for x in q.arc.pieces; line(s, "(", t, ") = ", x.primitive); end
        isempty(q.arc.pieces) && line(s, "(", t, ") = ", q.arc.integral)
        line(t, "(", s, ") = ", q.inverse === nothing ? "the unique solution, no formula" : text(q.inverse))
        for r in (q.dt_ds, q.d2t_ds2); line(r.name, " = ", r.value); end
        for (name, state) in q.checks; line(name, " [", state, "]"); end
    end
    show_conditions(io, q.conditions)
end

"dt/ds = 1/|x'| and d2t/ds2 = -(x'.x'')/|x'|^4 as quantities in the old parameter t."
function inverse_derivatives(p::Problem, s::Symbol)
    t = only(p.parameters)
    rate(f, name, order) = presented(guarded(p, name) do
        i = local_trees(p, order)
        finish(p, name, vcat(i.reqs, regular(i.v2)), () -> f(i))
    end)
    rate(i -> 1 / magnitude(p.ctx, i.x1), "d$t/d$s", 1), rate(i -> -inner(i.x1, i.x2) / i.v2^2, "d2$t/d$(s)2", 2)
end

"""
    arc_length_parametrization(c, base; parameter=:s)

Parametrize a regular curve by arc length measured from `base`. The speed must be
nonzero on the whole declared domain, and the domain must be one interval. Use
[`restrict`](@ref) to leave out a stationary point or a hole.
"""
function arc_length_parametrization(c::Curve, base; parameter::Symbol=:s)
    p = c.problem; t = only(p.parameters); s = parameter
    (s === t || s in p.constants || s in M0.RESERVED || !occursin(r"^[A-Za-z][A-Za-z0-9_]*$", string(s))) &&
        throw(ProblemError("the name '$s' cannot be used for arc length here. Pass another one, for example parameter=:sigma."))
    arc = arc_coordinate(c, base)
    rates = inverse_derivatives(p, s)
    result(status, ks; curve=nothing, image=nothing, inverse=nothing, checks=(), reason="") =
        ArcLengthParametrization(c, arc, s, status, curve, image, inverse, rates..., Tuple(ks), Tuple(checks), reason)
    arc.integral === nothing && return result(:not_available, arc.conditions; reason=arc.reason)

    v2 = local_trees(p, 1).v2
    ks = vcat(collect(Condition, arc.conditions), improve(p, decide(p, regular(v2))))
    moving = filter(k -> !holds(k) && (k.everywhere || t in variables(k.reduced)), ks)
    isempty(moving) || return result(:not_available, ks; reason=refusal(p, arc.base, moving))
    # Only conditions on constants are left. They become hypotheses of the result.
    q = assuming(p, ks)
    increasing_ = "d$s/d$t = |x'($t)| > 0" => :proved
    for (comps, inverse, limits) in candidates(q, arc.value, s)
        found = attempt(() -> accept(q, arc, s, comps, inverse, limits))
        found === nothing && continue
        return result(:explicit, ks; curve=Curve(found.beta, c.dimension), found.image, inverse,
            checks=(increasing_, found.checks...))
    end
    result(:implicit, ks; image=image_interval(q, arc.value, v2), checks=(increasing_,),
        reason="no formula was found in the classes I1 to I3. The inverse exists and is unique.")
end
"Run an exact trial that may meet a limit or an undefined expression. A failure only means no formula."
attempt(f) = try f() catch e
    e isa Union{LimitError,UndefinedExpression,ProblemError,BackendError} || rethrow()
    nothing
end
"Why the theorem does not apply, and where it does."
function refusal(p::Problem, base::Ex, moving)
    k = moving[1]
    need = k.requirement.origin === :operation ? "the speed must be nonzero on the whole domain" :
        k.requirement.origin === :domain ? "the declared domain must be one interval" :
        "the curve must be defined and differentiable on the whole domain"
    what = k.status === :unresolved ? "$(text(k)) is not decided" : describe(k, only(p.parameters))
    any(k -> k.everywhere, moving) && return "$need. $what."
    any(k -> outcome(p.ctx, at_value(k.requirement, only(p.parameters), base)) === :fails, moving) &&
        return "$need. $what. The base is such a point. Choose another one."
    i = component(p, base, moving)
    advice = i === nothing ? "Use restrict to choose an interval around the base without such points." :
        "Around the base it holds on $(text(i)). Use restrict to choose that interval."
    "$need. $what. $advice"
end

# ---- the interval of s ----
"Value of `S` at a constant, or nothing if it is not known to be defined there."
function defined_value(c::Ctx, S::Ex, t::Symbol, x::Ex)
    all(r -> outcome(c, at_value(r, t, x)) === :holds, input_conditions(S)) ? at_value(S, t, x) : nothing
end
"""
Image of the domain under the increasing function `S`, or nothing if an end is
not known. `limits` are the limits of `S` at minus and plus infinity.
"""
function image_interval(q::Problem, S::Union{Nothing,Ex}, v2::Ex; limits=nothing)
    t = only(q.parameters); i = only(q.domain)
    if limits === nothing && (i.lo === nothing || i.hi === nothing)
        # A positive lower bound of the speed makes s unbounded on an unbounded interval.
        end_(x, side) = x === nothing ? BigFloat(side * Inf) : (z = enclose(x, NOWHERE); side < 0 ? z.lo : z.hi)
        box = Dict(t => Enclosure(end_(i.lo, -1), end_(i.hi, 1)))
        enclose(short(q.ctx, v2), box).lo > 0 || return nothing
        limits = (nothing, nothing)
    end
    out = map((i.lo, i.hi), (1, 2)) do x, k
        x === nothing && return Some(limits[k])
        value = S === nothing ? nothing : defined_value(q.ctx, S, t, x)
        value === nothing ? nothing : Some(short(q.ctx, value))
    end
    any(isnothing, out) ? nothing : Interval(something(out[1]), something(out[2]), i.lo_open, i.hi_open)
end

# ---- candidates ----
"Proposed `(coordinates in s, inverse or nothing, limits of s at infinity)`. Nothing is proved here."
function candidates(q::Problem, S::Union{Nothing,Ex}, s::Symbol)
    S === nothing && return []
    out = [attempt(() -> f(q, S, s)) for f in (through_polynomial, by_square_root, by_logarithm)]
    filter(!isnothing, out)
end

"True if `t` occurs in `e` only through sums, products, natural powers and division by constants."
is_polynomial_tree(e::Ex, t::Symbol) = !(t in variables(e)) || e.head === :var ||
    e.head in (:+, :-, :*, :neg) && all(a -> is_polynomial_tree(a, t), e.args) ||
    e.head === :^ && e.value >= 0 && is_polynomial_tree(e.args[1], t) ||
    e.head === :/ && !(t in variables(e.args[2])) && is_polynomial_tree(e.args[1], t)

"Coefficients in `t` as trees without trailing zeros, constant term first, or nothing."
function tree_coefficients(c::Ctx, e::Ex, t::Symbol)::Union{Nothing,Vector{Ex}}
    r = normal(c, e)
    any(v -> MP.maxdegree(r.den, v) > 0 && is_moving(c, v, t), MP.variables(r.den)) && return nothing
    cs = coefficients_in(c, r.num, t)
    cs === nothing && return nothing
    out = Ex[rat_ex(c, fraction(c, x, r.den)) for x in cs]
    while !isempty(out) && iszero(normal(c, out[end]).num); pop!(out); end
    out
end
"Digits of the polynomial `f` in base `S`: `f = d0 + d1 S + d2 S^2 + ...` with constants `dk`, or nothing."
function in_powers_of(c::Ctx, f::Vector{Ex}, S::Vector{Ex})
    out = Ex[]; f = copy(f); n = length(S)
    drop!(xs) = while !isempty(xs) && iszero(normal(c, xs[end]).num); pop!(xs); end
    while !isempty(f)
        quotient = fill(num(0), max(length(f) - n + 1, 0))
        while length(f) >= n
            k = length(f) - n; x = simplify_ex(c, f[end] / S[end])
            quotient[k+1] = x
            for i in 1:n-1; f[i+k] = simplify_ex(c, f[i+k] - x * S[i]); end
            pop!(f); drop!(f)
        end
        length(f) > 1 && return nothing                   # the remainder still contains t
        push!(out, isempty(f) ? num(0) : f[1])
        f = quotient
    end
    out
end

"I1."
function through_polynomial(q::Problem, S::Ex, s::Symbol)
    c = q.ctx; t = only(q.parameters)
    is_polynomial_tree(S, t) || return nothing
    cs = tree_coefficients(c, S, t)
    (cs === nothing || length(cs) < 2 || sign_set(c, cs[end])[1] & ZERO != 0) && return nothing
    function visit(e::Ex)
        t in variables(e) || return e
        if is_polynomial_tree(e, t)
            f = tree_coefficients(c, e, t)
            ds = f === nothing ? nothing : in_powers_of(c, f, cs)
            ds === nothing && return nothing
            terms = [k == 1 ? d : d * var(s)^(k - 1) for (k, d) in enumerate(ds) if !iszero(normal(c, d).num)]
            return isempty(terms) ? num(0) : readable(reduce(+, terms))
        end
        args = map(visit, e.args)
        any(isnothing, args) ? nothing : M0.rebuild(e, args)
    end
    comps = map(visit, q.components)
    any(isnothing, comps) && return nothing
    inverse = length(cs) == 2 ? readable((var(s) - cs[1]) / cs[2]) :
        length(cs) == 3 ? quadratic_inverse(c, cs, s) : nothing
    collect(readable.(comps)), inverse, (nothing, nothing)
end

"I2. From s'(t) = 2 A t + B > 0 it follows that 2 A t + B = +sqrt(B^2 + 4 A (s - C))."
function by_square_root(q::Problem, S::Ex, s::Symbol)
    c = q.ctx; t = only(q.parameters)
    cs = tree_coefficients(c, S, t)
    (cs === nothing || length(cs) != 3 || sign_set(c, cs[3])[1] & ZERO != 0) && return nothing
    inverse = quadratic_inverse(c, cs, s)
    [substitute(x, Dict(t => inverse)) for x in q.components], inverse, (nothing, nothing)
end
function quadratic_inverse(c::Ctx, cs::Vector{Ex}, s::Symbol)
    C, B, A = cs
    simplify_ex(c, (sqrt(simplify_ex(c, B^2 + 4 * A * (var(s) - C))) - B) / (2 * A))
end

"I3. The sign of s'(t) = k (p E - q/E) > 0 fixes the root of p E^2 - (s - d) E + q = 0."
function by_logarithm(q::Problem, S::Ex, s::Symbol)
    c = q.ctx; t = only(q.parameters)
    moving(r) = [v for v in union(MP.variables(r.num), MP.variables(r.den))
        if is_moving(c, v, t) && MP.maxdegree(r.num, v) + MP.maxdegree(r.den, v) > 0]
    r = normal(c, common_arguments(c, S, t)); vs = moving(r)
    length(vs) == 1 && c.info[vs[1]].kind === :exp || return nothing
    bottom = by_powers(c, r.den, vs); length(bottom) == 1 || return nothing
    (down,), below = only(bottom)
    parts = Dict(e[1] - down => rat_ex(c, fraction(c, x, below)) for (e, x) in by_powers(c, r.num, vs))
    issubset(keys(parts), -1:1) || return nothing
    a, b, d = (get(parts, k, num(0)) for k in (1, -1, 0))
    L = c.info[vs[1]].ex.args[1]
    km = linear_parts(c, L, t); km === nothing && return nothing
    k, m = km; up = sign_set(c, k)[1]
    up in (POS, NEG) || return nothing
    shifted = simplify_ex(c, var(s) - d)
    present(x) = !iszero(normal(c, x).num)
    if present(a) && present(b)
        root = sqrt(simplify_ex(c, shifted^2 - 4 * a * b)); root = up == POS ? root : -root
        E, inverse_E = (shifted + root) / (2 * a), (shifted - root) / (2 * b)
    else
        E = present(a) ? shifted / a : b / shifted; inverse_E = present(a) ? a / shifted : shifted / b
    end
    E, inverse_E = simplify_ex(c, E), simplify_ex(c, inverse_E)
    time = simplify_ex(Ctx(), (log(E) - m) / k)
    power(j) = j == 1 ? E : j == -1 ? inverse_E : j >= 0 ? E^j : inverse_E^(-j)
    "n for exp(n L), or nothing."
    function multiple(x::Ex)
        n = rational_ratio(c, x, L)
        n !== nothing && isinteger(n) ? Int(n) : nothing
    end
    function swap(e::Ex)
        t in variables(e) || return e
        e.head === :var && return time
        n = e.head === :exp ? multiple(e.args[1]) : nothing
        n === nothing ? M0.rebuild(e, map(swap, e.args)) : power(n)
    end
    # A polynomial in t, E and 1/E is rebuilt term by term. Others are substituted into.
    function visit(e::Ex)
        f = normal(c, e); T = M0.atom!(c, :var, var(t); name=t)
        others = setdiff(moving(f), [T])
        length(others) <= 1 && all(v -> c.info[v].kind === :exp, others) || return readable(swap(e))
        n = isempty(others) ? 0 : multiple(c.info[others[1]].ex.args[1])
        atoms = vcat(T, others); bottom = by_powers(c, f.den, atoms)
        n !== nothing && length(bottom) == 1 || return readable(swap(e))
        low, under = only(bottom)
        low[1] == 0 || return readable(swap(e))
        terms = Ex[]
        for (up_, x) in sort!(collect(by_powers(c, f.num, atoms)); by=first)
            es = up_ .- low; j = isempty(others) ? 0 : n * es[2]
            fs = Ex[rat_ex(c, fraction(c, x, under))]
            es[1] > 0 && push!(fs, es[1] == 1 ? time : time^es[1])
            j != 0 && push!(fs, power(j))
            push!(terms, reduce(*, fs))
        end
        isempty(terms) ? num(0) : readable(reduce(+, terms))
    end
    comps = [visit(common_arguments(c, x, t)) for x in q.components]
    ends = (present(b) ? nothing : d, present(a) ? nothing : d)      # limits for E -> 0 and E -> infinity
    comps, time, up == POS ? ends : reverse(ends)
end

"""
Build beta and prove beta(s(t)) = x(t), |beta'| = 1, beta(0) = x(t0) and
t(s(t)) = t, or return nothing. The arc coordinate maps the domain onto the
image, so a condition on s holds on the image if it holds at s = s(t) for every t.
"""
function accept(q::Problem, arc::ArcCoordinate, s::Symbol, comps, inverse, limits)
    t = only(q.parameters); S = arc.value; back = Dict(s => S)
    image = image_interval(q, S, num(0); limits)
    image === nothing && return nothing
    # The speed is positive on the domain, which resolves roots of its square.
    r = something(attempt(() -> restated(q; joint=(q.joint..., Relation(speed_of(q).value, :>, num(0))))), q)
    along(k::Requirement) = holds(improve(r, decide(r, at_value(k, s, S))))
    inverse === nothing || all(along, input_conditions(inverse)) || return nothing

    beta = statement(:curve, [s], comps, [image]; constants=q.constants, assumptions=q.assumptions,
        torsion=q.torsion, limits=WIDE)
    v = settle(speed_of(beta))
    v.value === nothing && return nothing
    open = filter(!holds, v.conditions)
    if !isempty(open)
        all(k -> along(k.requirement), open) || return nothing
        beta = assuming(beta, open)                 # true on the whole image, stated for later use
        v = speed_of(beta)
        v.status === :valid_on_domain || return nothing
    end
    same(beta.ctx, v.value, num(1)) || return nothing
    pairs_ = zip(beta.components, q.components)
    all(same(r.ctx, substitute(x, back), y) for (x, y) in pairs_) || return nothing
    all(same(beta.ctx, at_value(x, s, num(0)), at_value(y, t, arc.base)) for (x, y) in pairs_) || return nothing
    checks = ["beta(s($t)) = x($t)" => :proved, "|beta'($s)| = 1" => :proved, "beta(0) = x($(arc.base))" => :proved]
    if inverse !== nothing
        same(r.ctx, substitute(inverse, back), var(t)) || return nothing
        push!(checks, "$t(s($t)) = $t" => :proved)
    end
    (; beta, image, checks)
end

# ---- values of the inverse ----
"""
Parameter value that belongs to an arc length, from [`parameter_at`](@ref).

| status | meaning |
|---|---|
| `:exact` | `value` solves s(value) = s1 exactly |
| `:enclosed` | the unique solution lies strictly between the fractions `lower` and `upper` |
| `:outside_image` | the curve does not reach this arc length on its domain |
| `:undecided` | no certified answer was found |
| `:invalid_point` | the given arc length is itself undefined |
"""
struct InverseValue
    parameter::Symbol
    status::Symbol
    value::Union{Nothing,Ex}
    lower::Union{Nothing,Q}
    upper::Union{Nothing,Q}
    reason::String
end
function Base.show(io::IO, v::InverseValue)
    print(io, v.parameter)
    v.value === nothing || print(io, " = ", v.value)
    v.lower === nothing || print(io, " between ", text(num(v.lower)), " and ", text(num(v.upper)),
        ", near ", decimal((v.lower + v.upper) / 2))
    print(io, "   [", v.status, "]")
    isempty(v.reason) || print(io, "\n    reason: ", v.reason)
end

"""
    specialize(q::ArcLengthParametrization, :a => 2, ...)

The same parametrization with constants replaced by exact values. Everything is examined again.
"""
function specialize(q::ArcLengthParametrization, values::Pair...)
    isempty(values) && return q
    env, _ = constant_values(q.original.problem, values)
    arc_length_parametrization(specialize(q.original, values...), substitute(q.arc.base, env); q.parameter)
end

"""
    parameter_at(q, s1, :a => 2, ...; tolerance=1//10^9)

The parameter t with s(t) = `s1`. A known inverse is used directly. Otherwise t is
bracketed by exact rational numbers on which the sign of s(t) - s1 is certified,
until the bracket is shorter than `tolerance`. This needs a value for every
constant. Fractions and multiples of pi in the bracket are then tested exactly.
"""
function parameter_at(q::ArcLengthParametrization, at, constants::Pair...; tolerance=1 // 10^9)
    tolerance isa Union{Integer,Rational} && tolerance >= 1 // big(10)^30 ||
        throw(ProblemError("the tolerance must be an exact number of at least 1//10^30"))
    env, _ = constant_values(q.original.problem, constants)
    target = substitute(Ex(at), env); q = specialize(q, constants...)
    q.status === :not_available && throw(ProblemError("there is no arc-length parametrization here: $(q.reason)"))
    c = q.original; p = assuming(c.problem, q.conditions); t = parameter(c); s = q.parameter
    answer(status, reason=""; value=nothing, lower=nothing, upper=nothing) =
        InverseValue(t, status, value, lower, upper, reason)
    issubset(variables(target), p.constants) ||
        throw(ProblemError("an arc length may use declared constants only: $(brief(text(target)))"))
    state, why = check_values(p, Dict(s => target))
    state === :defined || return answer(state === :invalid_point ? state : :undecided, why)
    iszero(normal(p.ctx, target).num) && return answer(:exact; value=q.arc.base)
    if q.image !== nothing
        for r in interval_requirements(s, q.image, target)
            o = outcome(p.ctx, r)
            o === :fails && return answer(:outside_image, "$s = $(brief(text(target))) is not in $(text(q.image))")
            o === :undecided && return answer(:undecided, "cannot decide that " * r.detail)
        end
        q.inverse === nothing || return answer(:exact; value=readable(p.ctx, simplify_ex(p.ctx, at_value(q.inverse, s, target))))
    end
    isempty(p.constants) ||
        throw(ProblemError("no formula for the inverse is known. Give a value for every constant."))
    status, x = locate(q, target, Q(tolerance))
    status === :exact ? answer(status; value=x) :
        status === :enclosed ? answer(status, x[3]; lower=x[1], upper=x[2]) : answer(status, x)
end

"Function that finds the sign of s(x) - target: exactly from a formula, otherwise from a rigorous enclosure."
function side_of(q::ArcLengthParametrization, target::Ex, tolerance::Q)
    t = parameter(q.original); S = q.arc.value
    S === nothing || return x -> constant_sign(at_value(S, t, x) - target)
    i = q.arc.integral
    measure = integral_enclosure(i.integrand, i.variable)
    goal = enclose(target, NOWHERE)
    # Points with a known arc coordinate, roughly and accurately. The rough values
    # decide every point that is not close to the solution.
    levels = [(e // 1000, [(q.arc.base, middle(q.arc.base), Enclosure(0, 0))]) for e in (max(tolerance, Q(1, 10^4)), tolerance)]
    function side(x::Ex)
        z = middle(x)
        for (accuracy, known) in levels
            y, w, value = argmin(k -> abs(k[2] - z), known)        # integrate from the nearest one
            value += z >= w ? measure(y, x; tolerance=accuracy) : -measure(x, y; tolerance=accuracy)
            push!(known, (x, z, value))
            gap = value - goal
            gap.lo > 0 && return POS
            gap.hi < 0 && return NEG
        end
        ANY
    end
end

"Bracket the solution of s(t) = target. The arc coordinate is strictly increasing, so signs decide."
function locate(q::ArcLengthParametrization, target::Ex, tolerance::Q)
    i = domain(q.original); base = q.arc.base; S = q.arc.value
    side = side_of(q, target, tolerance)
    way = constant_sign(target)                         # POS: the solution is after the base
    way in (NEG, POS) || return :undecided, "the sign of the arc length is not decided"
    after = way == POS; e, is_open = after ? (i.hi, i.hi_open) : (i.lo, i.lo_open)
    # Rational bounds of the base and the end. The slack is far below any later step.
    function rounded(x, up)
        r = rational_value(x); slack = tolerance / 16
        r === nothing || return r
        z = enclose(x, NOWHERE)
        up ? simplest(exact(z.hi), exact(z.hi) + slack) : simplest(exact(z.lo) - slack, exact(z.lo))
    end
    near = rounded(base, !after)                        # the solution is beyond `near`
    far = nothing
    if e !== nothing
        known_there = S === nothing || defined_value(Ctx(), S, parameter(q.original), e) !== nothing
        z = known_there ? side(e) : ANY
        z == ZERO && !is_open && return :exact, e
        (z == ZERO || z == M0.flipset(way)) && return :outside_image,
            "the whole arc on that side of the base is $(z == ZERO ? "exactly this long, without its end point" : "shorter")"
        z == way && (far = rounded(e, after))
    end
    first_ = near; unclear = 0
    for k in 0:60                                       # walk towards the end of the domain
        (far === nothing && unclear < 3) || break
        x = e === nothing ? (after ? first_ + big(2)^k : first_ - big(2)^k) :
            first_ + (rounded(e, !after) - first_) * (1 - Q(1, big(2)^(k + 1)))
        z = side(num(x))
        z == ZERO && return :exact, num(x)
        z == ANY ? (unclear += 1) : z == way ? (far = x) : (near = x)      # an unclear point is skipped
    end
    far === nothing && return :undecided, "no parameter value beyond the solution was found"

    l, r = minmax(near, far)
    while r - l > tolerance
        w = r - l; before = (l, r)
        # The middle half first. If the solution is too close to that point, try both sides of it.
        for (a, b) in ((l + w / 4, r - w / 4), (l + w / 8, l + w / 4), (r - w / 4, r - w / 8))
            m = simplest(a, b); z = side(num(m))
            z == ZERO && return :exact, num(m)
            z == NEG && (l = m); z == POS && (r = m)
            z == ANY || break
        end
        (l, r) == before && return :enclosed, (l, r, "the enclosures are too wide for a shorter bracket")
    end
    if S !== nothing
        for x in simple_values(l, r); side(x) == ZERO && return :exact, x; end
    end
    :enclosed, (l, r, "")
end

"""
    evaluate_at(q::ArcLengthParametrization, :s => s1, ...)

Exact point of the curve at arc length `s1` from the base. If the parameter value
is only enclosed, there is no exact point and the bracket is given as the reason.
"""
function evaluate_at(q::ArcLengthParametrization, values::Pair...)
    q.curve === nothing || return evaluate_at(q.curve, values...)
    at = [v for (k, v) in values if Symbol(k) === q.parameter]
    length(at) == 1 || throw(ProblemError("give one value for the arc length '$(q.parameter)'"))
    constants = [k => v for (k, v) in values if Symbol(k) !== q.parameter]
    v = parameter_at(q, only(at), constants...)
    v.status === :exact && return evaluate_at(q.original, parameter(q.original) => v.value, constants...)
    v.status === :outside_image && return VectorResult(:outside_domain, nothing, v.reason)
    VectorResult(v.status === :invalid_point ? v.status : :undecided, nothing,
        v.status === :enclosed ? "no exact parameter value is known: " * first(split(string(v), "   ")) : v.reason)
end
