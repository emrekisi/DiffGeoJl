# Arc length as an integral along a path.
#
# Source: do Carmo, §1-3, p. 6. For a base t0 the arc coordinate is the integral
# of |x'| from t0 to t. The integral needs a continuously differentiable curve on
# the whole closed segment between the two parameter values. Each condition is
# therefore decided on that segment and not only at its ends. Zero speed is
# allowed: the length exists across a stationary point.

"""
The integral of the speed, left as it stands. The derivative with respect to the
upper end is the speed there, because the speed is continuous along the path.
"""
struct FormalIntegral
    integrand::Ex
    variable::Symbol
    lower::Ex
    upper::Ex
end
Base.show(io::IO, i::FormalIntegral) =
    print(io, "integral of ", i.integrand, " for ", i.variable, " from ", i.lower, " to ", i.upper)
function fresh_name(p::Problem)
    taken = (p.parameters..., p.constants...)
    for s in Iterators.flatten((("xi", "eta"), ("xi_$k" for k in 1:100)))
        Symbol(s) in taken || return Symbol(s)
    end
end
function formal_integral(p::Problem, from::Ex, to::Ex)
    x = fresh_name(p); rate = local_trees(p, 1).x1
    f = readable(p.ctx, magnitude(p.ctx, rate))
    # Expanded under one root, a polynomial can be far longer than the sum of squares,
    # and its enclosures are much wider.
    square(r) = (q = rational_value(r); q === nothing ? r^2 : num(q^2))
    squares = Ex[square(r) for r in rate if r != num(0)]
    plain = isempty(squares) ? f : sqrt(reduce(+, squares))
    M0.node_count(plain) < M0.node_count(f) && (f = plain)
    FormalIntegral(at_value(f, only(p.parameters), var(x)), x, from, to)
end

# ---- conditions along a path ----
"A joint inequality as a requirement. The path must stay in the declared domain."
function as_requirement(r::Relation)
    d = r.op in (:<, :<=) ? r.rhs - r.lhs : r.lhs - r.rhs
    relation = r.op === :!= ? :nonzero : r.op in (:<, :>) ? :positive : :nonnegative
    Requirement(relation, d, :domain, true, "declared domain, $(text(r))")
end
"Requirements for a value `x` of the parameter to lie in the declared interval."
interval_requirements(p::Problem, x::Ex) = interval_requirements(only(p.parameters), only(p.domain), x)
function interval_requirements(name::Symbol, i::Interval, x::Ex)
    out = Requirement[]
    why = "$name = $(brief(text(x))) must lie in $(text(i))"
    i.lo === nothing || push!(out, Requirement(i.lo_open ? :positive : :nonnegative, x - i.lo, :domain, true, why))
    i.hi === nothing || push!(out, Requirement(i.hi_open ? :positive : :nonnegative, i.hi - x, :domain, true, why))
    out
end
joint_requirements(p::Problem) = Requirement[as_requirement(r) for r in p.joint]
"What the curve and its first derivative need, without the joint inequalities."
curve_requirements(p::Problem) = vcat(reduce(vcat, input_conditions.(p.components)),
    reduce(vcat, derivative_conditions.(p.components, Ref(p.parameters))))

"Decide requirements and drop repetitions."
function decide_all(p::Problem, reqs)
    unique(condition_key, Condition[improve(p, refined(p, decide(p, r))) for r in reqs])
end
"The hypotheses extended by conditions: relations on constants become assumptions, the others joint inequalities."
function assuming(p::Problem, ks)
    ks = filter(!holds, collect(ks))
    isempty(ks) && return p
    ops = Dict(:nonzero => :!=, :positive => :>, :nonnegative => :>=)
    rs = [Relation(k.reduced, ops[k.requirement.relation], num(0)) for k in ks]
    fixed(r) = isdisjoint(variables(r.lhs), p.parameters)
    restated(p; assumptions=(p.assumptions..., filter(fixed, rs)...), joint=(p.joint..., filter(!fixed, rs)...))
end

struct PathReport
    status::Symbol                  # as in ArcValue
    conditions::Vector{Condition}
    reason::String
    segment::Union{Nothing,Problem} # the curve on the closed segment, if its ends are ordered
    order::UInt8                    # signs that `to - from` may take
end
PathReport(status::Symbol, reason::String, ks=Condition[]) = PathReport(status, ks, reason, nothing, ANY)

"Fails for every admissible choice of the constants, not only for some."
definite(p::Problem, k::Condition) = k.status === :contradicted &&
    (k.everywhere || all(((v, _),) -> v in p.parameters, k.witness) && issubset(variables(k.reduced), p.parameters))
undecided(k::Condition) = Condition(k.requirement, k.reduced, :unresolved, false, (), ("not decided on the segment",))
function describe(k::Condition, t::Symbol)
    where_ = isempty(k.witness) ? (k.everywhere ? "" : last(k.rules)) : "at " * witness_text(k)
    string(brief(M0.relation_text(k.requirement.relation, k.reduced)), " fails", isempty(where_) ? "" : " ", where_,
        " (", brief(k.requirement.detail), ")")
end

"Decide whether the curve is defined and continuously differentiable on the whole segment between two values."
function examine_path(p::Problem, from::Ex, to::Ex)
    t = only(p.parameters)
    for x in (from, to)
        issubset(variables(x), p.constants) ||
            throw(ProblemError("an end point may use declared constants only: $(brief(text(x)))"))
        state, why = check_values(p, Dict(t => x))
        state === :invalid_point && return PathReport(:invalid_point, why)
        state === :undecided && return PathReport(:undecided, why)
    end
    ends = decide_all(p, unique(vcat(interval_requirements(p, from), interval_requirements(p, to))))
    k = findfirst(k -> definite(p, k), ends)
    k === nothing || return PathReport(:outside_domain, describe(ends[k], t), [ends[k]])
    filter!(!holds, ends)

    order = sign_set(p.ctx, to - from)[1]
    joint = joint_requirements(p); needs = curve_requirements(p)
    leaves(along) = (k = findfirst(k -> definite(p, k), along); k === nothing ? nothing :
        PathReport(:outside_domain, "the path leaves the declared domain: " * describe(along[k], t), along))
    segment = nothing
    if order == ZERO                                   # a single point
        there(r) = at_value(r, t, from)
        along = decide_all(p, there.(joint))
        out = leaves(along)
        out === nothing || return out
        ks = decide_all(p, there.(needs))
    elseif order in (POS, NEG)
        i = order == POS ? closed_interval(from, to) : closed_interval(to, from)
        free = restated(p; domain=i, joint=())
        along = decide_all(free, joint)
        out = leaves(along)
        out === nothing || return out
        segment = isempty(p.joint) ? free : try restated(p; domain=i) catch e
            e isa NO_STATEMENT || rethrow()             # contradictory only if a joint inequality is open
            free
        end
        ks = decide_all(segment, needs)
    else                                               # ends that cannot be ordered
        soften(k) = holds(k) || k.everywhere ? k : undecided(k)
        along = soften.(decide_all(restated(p; joint=()), joint)); ks = soften.(decide_all(p, needs))
    end
    all_ = vcat(ends, along, ks)
    for necessary in (true, false)
        k = findfirst(k -> k.requirement.necessary == necessary && definite(p, k), all_)
        k === nothing || return PathReport(necessary ? :undefined : :not_established, all_, describe(all_[k], t), segment, order)
    end
    open = filter(!holds, all_)
    isempty(open) && return PathReport(:valid, all_, "", segment, order)
    # Constants can still satisfy a condition that names them. Otherwise its truth is fixed but unknown.
    names = union(variables(from), variables(to))
    k = findfirst(k -> issubset(variables(k.reduced), p.parameters) && isempty(names), open)
    k === nothing ? PathReport(:conditional, all_, "", segment, order) :
        PathReport(:undecided, all_, "cannot decide $(text(open[k])) on the whole segment", segment, order)
end

# ---- definite values ----
"""
Length of a path or signed increment of the arc coordinate.

| status | meaning |
|---|---|
| `:valid` | every condition is proved or assumed on the whole closed segment |
| `:conditional` | the listed conditions on constants remain |
| `:undecided` | a condition could not be decided on the segment, so no value is given |
| `:undefined` | the curve is undefined somewhere on the segment |
| `:not_established` | the derivative rule does not apply somewhere on the segment |
| `:outside_domain` | an end point or part of the segment is outside the declared domain |
| `:invalid_point` | an end point is itself undefined |

`value` is an exact closed form. It is `nothing` if no primitive was found, and
then `integral` still holds the exact answer.
"""
struct ArcValue
    curve::Curve
    from::Ex
    to::Ex
    signed::Bool
    status::Symbol
    value::Union{Nothing,Ex}
    integral::Union{Nothing,FormalIntegral}
    conditions::Tuple{Vararg{Condition}}
    rules::Tuple{Vararg{String}}
    reason::String
end
function Base.show(io::IO, v::ArcValue)
    print(io, v.signed ? "arc coordinate" : "arc length", " from ", parameter(v.curve), " = ", v.from, " to ", v.to, ": ")
    bar = !v.signed && v.integral !== nothing && v.integral.lower == v.from && v.from != v.to &&
        sign_set(v.curve.problem.ctx, v.to - v.from)[1] & NEG != 0 ? "|" : ""
    v.status in (:valid, :conditional) ? print(io, v.value === nothing ? "$bar$(v.integral)$bar" : text(v.value)) :
        v.integral === nothing ? print(io, "no value") : print(io, "no value, formally the ", v.integral)
    print(io, "   [", v.status, "]")
    isempty(v.reason) || print(io, "\n    reason: ", v.reason)
    show_conditions(io, v.conditions)
end
equivalent(v::ArcValue, x) = v.value !== nothing && same(v.curve.problem.ctx, v.value, Ex(x))

function arc_value(c::Curve, from::Ex, to::Ex, signed::Bool)
    p = c.problem; t = only(p.parameters)
    r = examine_path(p, from, to)
    result(value, integral; rules=(), reason=r.reason, status=r.status) =
        ArcValue(c, from, to, signed, status, value, integral, Tuple(r.conditions), Tuple(rules), reason)
    r.status in (:invalid_point, :outside_domain, :undefined, :not_established) && return result(nothing, nothing)
    flip = r.order == NEG && !signed
    integral = formal_integral(r.segment === nothing ? p : r.segment, flip ? to : from, flip ? from : to)
    r.order == ZERO && return result(r.status === :undecided ? nothing : num(0), integral)
    r.status === :undecided && return result(nothing, integral)
    q = try assuming(r.segment === nothing ? p : r.segment, r.conditions) catch e
        e isa NO_STATEMENT || rethrow()
        return result(nothing, integral)
    end
    pieces = primitive_pieces(q, local_trees(q, 1).v2)
    (pieces === nothing || r.segment === nothing && length(pieces) > 1) &&
        return result(nothing, integral; rules=("no primitive found in classes P1 to P4",))
    rules = ("primitive checked by exact differentiation",)
    if r.segment === nothing                            # one primitive on the whole domain
        F = only(pieces).primitive
        d = at_value(F, t, to) - at_value(F, t, from)
        return result(shortest(p.ctx, simplify_ex(p.ctx, signed ? d : abs(d))), integral; rules)
    end
    total = num(0)
    for x in pieces
        total += at_value(x.primitive, t, x.interval.hi) - at_value(x.primitive, t, x.interval.lo)
    end
    result(shortest(p.ctx, simplify_ex(p.ctx, signed && r.order == NEG ? -total : total)), integral; rules)
end

"""
    arc_length(c, a, b)
    arc_length(c)

Length of the curve between two parameter values, in either order. It is never
negative. With one argument the declared interval must be closed and bounded.

The curve must be defined and continuously differentiable on the whole closed
segment. Valid end points alone are not enough. Zero speed on the way is allowed.
"""
arc_length(c::Curve, a, b) = arc_value(c, Ex(a), Ex(b), false)
function arc_length(c::Curve)
    i = domain(c)
    i.lo === nothing || i.hi === nothing || i.lo_open || i.hi_open ||
        return arc_value(c, i.lo, i.hi, false)
    throw(ProblemError("the declared interval $(text(i)) is not closed and bounded. Give two end points."))
end

"""
    evaluate_at(v::ArcValue, :a => 2, ...)

The same length or increment with constants replaced. The path is examined again.
"""
function evaluate_at(v::ArcValue, values::Pair...)
    isempty(values) && return v
    env, _ = constant_values(v.curve.problem, values)
    arc_value(specialize(v.curve, values...), substitute(v.from, env), substitute(v.to, env), v.signed)
end

# ---- the arc coordinate as a function ----
"""
Arc coordinate from a base, as a function of the parameter. It is negative before
the base and positive after it.

`interval` is an interval around the base on which every condition is proved. It
may be smaller than the declared one: a hole or a gap ends it. `pieces` holds the
closed formula on consecutive parts of `interval`, and `value` the formula if one
part suffices. `integral` is always present for a valid base. The statuses are
`:valid_on_domain`, `:conditional` and those of an [`ArcValue`](@ref) at the base.
"""
struct ArcCoordinate
    curve::Curve
    base::Ex
    status::Symbol
    interval::Interval
    value::Union{Nothing,Ex}
    pieces::Tuple{Vararg{Piece}}
    integral::Union{Nothing,FormalIntegral}
    conditions::Tuple{Vararg{Condition}}
    reason::String
end
function Base.show(io::IO, s::ArcCoordinate)
    t = parameter(s.curve)
    print(io, "arc coordinate from ", t, " = ", s.base, "   [", s.status, "]")
    isempty(s.reason) || print(io, "\n    reason: ", s.reason)
    s.integral === nothing && return
    if isempty(s.pieces)
        print(io, "\n    s(", t, ") = ", s.integral, ", ", t, " in ", text(s.interval))
    end
    for x in s.pieces; print(io, "\n    s(", t, ") = ", x.primitive, ", ", t, " in ", text(x.interval)); end
    show_conditions(io, s.conditions)
end

"""
The part of the domain around the base that ends at the nearest zeros of the open
conditions, or nothing. A closed end where a condition is not known to hold is left out.
"""
function component(p::Problem, base::Ex, open)
    t = only(p.parameters); i = only(p.domain)
    lo, hi, lo_open, hi_open = i.lo, i.hi, i.lo_open, i.hi_open
    for k in open
        isdisjoint(variables(k.reduced), p.constants) && isempty(variables(base)) || return nothing
        holds_at(x) = outcome(p.ctx, at_value(k.requirement, t, x)) === :holds
        holds_at(base) || return nothing
        zs = interior_zeros(p.ctx, k.reduced, t, Interval(lo, hi, true, true); near=base)
        zs === nothing && return nothing
        for z in zs
            s = constant_sign(z - base)
            s == NEG ? ((lo, lo_open) = (z, true)) : s == POS ? ((hi, hi_open) = (z, true); break) : return nothing
        end
        lo_open = lo_open || lo !== nothing && !holds_at(lo)
        hi_open = hi_open || hi !== nothing && !holds_at(hi)
    end
    Interval(lo, hi, lo_open, hi_open)
end

"""
    arc_coordinate(c, base)

Signed arc coordinate s(t), the integral of the speed from `base` to `t` (do
Carmo, §1-3, p. 6). `evaluate_at(s, :t => 2)` returns the exact increment after
examining the whole path from the base to that value.
"""
function arc_coordinate(c::Curve, base)
    p = c.problem; t = only(p.parameters); b = Ex(base)
    here = examine_path(p, b, b)
    none(status, ks, reason) = ArcCoordinate(c, b, status, domain(c), nothing, (), nothing, Tuple(ks), reason)
    here.status in (:valid, :conditional) || return none(here.status, here.conditions, "at the base, " * here.reason)
    integral = formal_integral(p, b, var(t))
    examine(q) = vcat(decide_all(restated(q; joint=()), joint_requirements(q)), decide_all(q, curve_requirements(q)))
    at_base = filter(!holds, here.conditions)
    ks = vcat(at_base, examine(p))
    status = all(holds, ks) ? :valid_on_domain : :conditional
    # Shrink to the part around the base where the conditions on the parameter hold.
    moving = filter(k -> !holds(k) && t in variables(k.reduced), ks)
    q = p
    if !isempty(moving)
        i = component(p, b, moving)
        q = i === nothing ? nothing : try restated(p; domain=i) catch e; e isa NO_STATEMENT ? nothing : rethrow() end
        q !== nothing && any(k -> !holds(k) && t in variables(k.reduced), examine(q)) && (q = nothing)
    end
    interval = q === nothing ? domain(c) : only(q.domain)
    formal(reason="") = ArcCoordinate(c, b, status, interval, nothing, (), integral, Tuple(ks), reason)
    q === nothing && return formal("the part of the domain around the base is not known exactly. Evaluate at a point instead.")
    pieces = try
        q = assuming(q, vcat(at_base, filter(k -> !holds(k) && !(t in variables(k.reduced)), ks)))
        primitive_pieces(q, local_trees(q, 1).v2)
    catch e
        e isa NO_STATEMENT || rethrow()
        nothing
    end
    pieces === nothing && return formal()
    pieces = from_base(pieces, t, b)
    pieces === nothing && return formal()
    ArcCoordinate(c, b, status, interval, length(pieces) == 1 ? pieces[1].primitive : nothing, Tuple(pieces),
        integral, Tuple(ks), "")
end
"Add constants to the primitives so that the formula vanishes at the base and is continuous."
function from_base(pieces::Vector{Piece}, t::Symbol, base::Ex)
    ctx = Ctx()
    shifted(F, constant) = simplify_ex(ctx, F + constant)
    n = length(pieces)
    k = n == 1 ? 1 : findfirst(x -> begin
        s = x.interval.hi === nothing ? POS : constant_sign(x.interval.hi - base)
        s & NEG == 0 && s != ANY
    end, pieces)
    k === nothing && return nothing
    out = Vector{Piece}(undef, n)
    F = pieces[k].primitive
    out[k] = Piece(pieces[k].interval, shifted(F, -at_value(F, t, base)))
    for j in k+1:n
        z = pieces[j].interval.lo; F = pieces[j].primitive
        out[j] = Piece(pieces[j].interval, shifted(F, at_value(out[j-1].primitive, t, z) - at_value(F, t, z)))
    end
    for j in k-1:-1:1
        z = pieces[j].interval.hi; F = pieces[j].primitive
        out[j] = Piece(pieces[j].interval, shifted(F, at_value(out[j+1].primitive, t, z) - at_value(F, t, z)))
    end
    out
end

"""
    evaluate_at(s::ArcCoordinate, :t => 2, :a => 1, ...)

Exact signed increment from the base to a parameter value, as an [`ArcValue`](@ref).
Constants may be fixed at the same time.
"""
function evaluate_at(s::ArcCoordinate, values::Pair...)
    p = s.curve.problem; t = only(p.parameters)
    M0.read_point(p, values)                            # names, repetitions, missing parameter
    fixed = [k => v for (k, v) in values if Symbol(k) !== t]
    env, _ = constant_values(p, fixed)
    x = Ex(only(v for (k, v) in values if Symbol(k) === t))
    arc_value(specialize(s.curve, fixed...), substitute(s.base, env), substitute(x, env), true)
end
