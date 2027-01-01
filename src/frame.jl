# Local geometry. Each operation lists its requirements before it divides.
#
# Source: M. P. do Carmo, Differential Geometry of Curves and Surfaces, revised
# and updated 2nd ed., Dover, 2016. Unit tangent, normal and binormal are defined
# in §1-5, pp. 17-20, for unit-speed curves. The formulas below use an arbitrary
# regular parameter. For curvature and torsion they are printed there as
# Exercise 12, pp. 26-27.

"""
A vector-valued result. All coordinates share the conditions. `v[i]` is the
`i`th coordinate as a `Quantity`, which can be sampled or evaluated by itself.
The statuses are those of a `Quantity`.
"""
struct VectorQuantity
    name::String
    problem::Problem
    dimension::Int
    status::Symbol            # :valid_on_domain, :conditional, :undefined, :not_established
    value::Union{Nothing,Tuple{Vararg{Ex}}}
    conditions::Tuple{Vararg{Condition}}
    convention::String
    rules::Tuple{Vararg{String}}
    reason::String
end
Base.length(v::VectorQuantity) = v.dimension
Base.firstindex(v::VectorQuantity) = 1
Base.lastindex(v::VectorQuantity) = v.dimension
Base.iterate(v::VectorQuantity, i=1) = i > v.dimension ? nothing : (v[i], i + 1)
Base.eltype(::Type{VectorQuantity}) = Quantity
function Base.getindex(v::VectorQuantity, i::Integer)
    1 <= i <= v.dimension || throw(BoundsError(v, i))
    Quantity("$(v.name)[$i]", v.problem, v.status, v.value === nothing ? nothing : v.value[i],
        v.conditions, v.convention, v.rules, v.reason)
end
show_vector(xs) = "(" * join(text.(xs), ", ") * ")"
witness_text(k::Condition) = join(("$v = $(simplify_ex(Ctx(), x))" for (v, x) in k.witness), ", ")
function show_conditions(io::IO, ks; indent="    ")
    for k in ks
        print(io, "\n", indent, k)
        isempty(k.witness) || print(io, " fails at ", witness_text(k))
        k.status === :contradicted && isempty(k.witness) && !isempty(k.rules) && print(io, " ", last(k.rules))
    end
end
function Base.show(io::IO, v::VectorQuantity)
    print(io, v.name, " = ", v.value === nothing ? "undefined" : show_vector(v.value), "   [", v.status, "]")
    isempty(v.convention) || print(io, "\n    convention: ", v.convention)
    isempty(v.reason) || print(io, "\n    reason: ", v.reason)
    show_conditions(io, v.conditions)
end

"Exact vector at an exact point, or the reason there is none. Statuses as in `PointResult`."
struct VectorResult
    status::Symbol
    value::Union{Nothing,Tuple{Vararg{Ex}}}
    reason::String
end
Base.show(io::IO, r::VectorResult) = print(io, r.status, r.value === nothing ? "" : ", " * show_vector(r.value),
    isempty(r.reason) ? "" : " (" * r.reason * ")")

evaluate_at(v::VectorQuantity, xs::Pair...) = evaluate_vector(v, M0.read_point(v.problem, xs))
evaluate_at(v::VectorQuantity, xs::AbstractDict) = evaluate_vector(v, M0.read_point(v.problem, xs))
function evaluate_vector(v::VectorQuantity, pt)
    rs = [evaluate_checked(q, pt) for q in v]
    i = findfirst(r -> r.status !== :valid, rs)
    i === nothing ? VectorResult(:valid, Tuple(r.value for r in rs), "") :
        VectorResult(rs[i].status, nothing, rs[i].reason)
end
"""
    equivalent(q, x)

True if the value of `q` is proved equal to `x` on the common domain, by the M0
normal form or the rules A1 to A7. `false` only means that no proof was found. A
vector is compared with a list of coordinates.
"""
equivalent(q::Quantity, x) = q.value !== nothing && same(q.problem.ctx, q.value, Ex(x))
equivalent(v::VectorQuantity, xs) = v.value !== nothing && length(xs) == v.dimension &&
    all(same(v.problem.ctx, a, Ex(b)) for (a, b) in zip(v.value, xs))

# ---- derivatives and products ----
over(xs, d::Ex) = Ex[x / d for x in xs]
times(k::Ex, xs) = Ex[k * x for x in xs]
inner(x, y) = x[1] * y[1] + x[2] * y[2] + x[3] * y[3]
wedge(x, y) = Ex[x[2] * y[3] - x[3] * y[2], x[3] * y[1] - x[1] * y[3], x[1] * y[2] - x[2] * y[1]]
regular(v2) = M0.operation(:nonzero, v2, "squared speed")
curved(w2) = M0.operation(:nonzero, w2, "squared norm of x' x x'' (nonzero curvature)")
"Length of a vector. One nonzero coordinate gives an absolute value, which stays shorter than a root."
magnitude(c::Ctx, w) = try
    parts = [x for x in w if !iszero(normal(c, x).num)]
    length(parts) == 1 ? abs(parts[1]) : root(c, short(c, inner(w, w)); sum_of_squares=true)
catch e
    e isa LimitError || rethrow()
    sqrt(inner(w, w))                               # too large to simplify, but still exact
end

"Simplify a tree, or keep it if that fails or gives a long result. Its conditions must be recorded already."
short(c::Ctx, e::Ex) = try
    r = normal(c, e)
    outgrows(c, r, e) ? e : is_long(c, r) ? shorter(e, simplify_ex(c, e)) :
        cancel_roots(c, shortest(c, simplify_ex(c, roots_out(c, e))))
catch err
    err isa Union{LimitError,UndefinedExpression} || rethrow()
    e
end
"""
Simplify each derivative before the next one is taken, which keeps the formulas
short. M0 reads its derivatives from the cache that is filled here. Conditions are
collected from the written coordinates, so a cancellation loses none of them.
"""
function prepared(p::Problem, order::Int)
    b, d, _ = M0.jets(p, order)
    for k in 1:order
        haskey(d, fill(1, k)) && continue
        d[fill(1, k)] = [M0.to_num(b, short(p.ctx, M0.from_num(b, z))) for z in M0.partial(p, b, d, fill(1, k))]
    end
    p
end
"Derivatives through `order` and their products as trees, with the requirements so far."
function local_trees(p::Problem, order::Int)
    b, d, reqs = M0.jets(prepared(p, order), order)
    D(k) = Ex[M0.from_num(b, z) for z in M0.partial(p, b, d, fill(1, k))]
    x1 = D(1)
    out = (; reqs, x1, v2=inner(x1, x1))
    order == 1 && return out
    x2 = D(2); w = Ex[short(p.ctx, x) for x in wedge(x1, x2)]
    out = (; out..., x2, w, w2=inner(w, w))
    order == 2 && return out
    x3 = D(3)
    (; out..., x3, w3=inner(w, x3))
end

"""
Tidy a quotient for reading. Factors that become visible only after factorization
are cancelled, also by A4, and `x*sqrt(q)/(q*d)` is written as `x/(d*sqrt(q))`. Denominators
are nonzero by the recorded conditions, so the domain does not change. The result
is used only if its normal form agrees with that of `e`.
"""
readable(c::Ctx, e::Ex)::Ex = try
    is_long(c, e) && return e
    e = drop_abs(c, cancel_roots(c, shortest(c, simplify_ex(c, roots_out(c, e)))))
    out = tidy_quotient(c, e)
    out == e || equal_forms(c, out, e) ? out : e
catch err
    err isa LimitError || rethrow()                 # keep the longer formula
    e
end
"Write `|q|` in a denominator as `q` beside `sqrt(k*q)` with `k > 0`, a root that is real only where `q >= 0`."
function drop_abs(c::Ctx, e::Ex)
    r = normal(c, e); d = r.den
    roots = [c.info[v].square for v in MP.variables(r.num) if c.info[v].kind === :sqrt && M0.pdiv(r.num, M0.topoly(v)) !== nothing]
    for v in MP.variables(d)
        c.info[v].kind === :abs || continue
        q = normal(c, c.info[v].ex.args[1]).num; rest = M0.pdiv(d, M0.topoly(v))
        positive(k) = k !== nothing && isconst(k) && constval(k) > 0
        rest !== nothing && any(root -> positive(M0.pdiv(root, q)), roots) && (d = M0.mul(rest, q))
    end
    d == r.den ? e : rat_ex(c, fraction(c, r.num, d))
end
function tidy_quotient(c::Ctx, e::Ex)
    r = normal(c, e); n, d = r.num, r.den; roots = Ex[]
    isconst(d) && return e
    (kn, fn), (kd, fd) = factors(c, n), factors(c, d)
    shared = Dict(b => min(j, k) for (b, j) in fn for (b2, k) in fd if b == b2)
    rest(k, fs) = M0.scale(k, reduce(M0.mul, (M0.ppow(b, j - get(shared, b, 0)) for (b, j) in fs); init=M0.cpoly(1)))
    isempty(shared) || ((n, d) = (rest(kn, fn), rest(kd, fd)))
    for v in sort!(collect(MP.variables(n)); by=v -> text(c.info[v].ex))
        q = c.info[v].square
        c.info[v].kind === :sqrt && !isconst(q) || continue
        n1 = M0.pdiv(n, M0.topoly(v)); d1 = M0.pdiv(d, q)
        (n1 === nothing || d1 === nothing) && continue
        n, d = n1, d1; push!(roots, c.info[v].ex)
    end
    isempty(roots) && isempty(shared) && return e
    k, d = primitive(c, d)                          # constants go to the numerator
    q = rat_ex(c, Rat(M0.scale(1 / k, n), d, String[]))
    isempty(roots) && return q
    bottom = reduce(*, roots)
    q.head === :/ ? q.args[1] / (q.args[2] * bottom) : q / bottom
end
readable(e::Ex) = (c = Ctx(); readable(c, simplify_ex(c, e)))
"A scalar result with its open conditions examined again and its formula tidied."
function presented(q::Quantity)
    q = settle(q)
    q.value === nothing ? q : Quantity(q.name, q.problem, q.status, tidy(q), q.conditions,
        q.convention, q.rules, q.reason)
end
"""
The readable form of a result. On a patch, `cancel_waves` looks for one more kind of common
factor. A formula that `finish` left unsimplified is long, so nothing more is tried.
"""
function tidy(q::Quantity)
    startswith(q.reason, UNSIMPLIFIED) && return q.value
    c = q.problem.ctx
    readable(c, q.problem.kind === :surface ? cancel_waves(c, q.value) : q.value)
end

"Build a vector from `f(p) = (requirements, () -> coordinates)`, in the way `M0.finish` builds a scalar."
function vector_quantity(f, p::Problem, name, n::Int; convention="")
    reqs, trees = try f(p) catch e
        e isa UndefinedExpression || rethrow()      # for example a literal division by zero
        reduce(vcat, input_conditions.(p.components)), () -> throw(e)
    end
    whole = settle(finish(p, name, reqs, () -> num(0); convention))
    result(status, value, rules, reason) =
        VectorQuantity(name, p, n, status, value, whole.conditions, convention, rules, reason)
    whole.value === nothing && return result(whole.status, nothing, whole.rules, whole.reason)
    parts = try [finish(p, name, Requirement[], () -> x) for x in trees()] catch e
        e isa UndefinedExpression || rethrow()
        return result(:undefined, nothing, (), e.msg)
    end
    i = findfirst(q -> q.value === nothing, parts)
    i === nothing || return result(:undefined, nothing, (), parts[i].reason)
    result(whole.status, Tuple(tidy.(parts)), Tuple(unique(r for q in parts for r in q.rules)),
        join(unique(q.reason for q in parts if !isempty(q.reason)), "; "))
end

"""
    evaluate_at(c::Curve, :t => 1, ...)

Exact position of the point with the given parameter value.
"""
function evaluate_at(c::Curve, xs::Pair...)
    place = vector_quantity(c.problem, "position", c.dimension) do p
        reduce(vcat, input_conditions.(p.components)), () -> collect(coordinates(c))
    end
    evaluate_at(place, xs...)
end

"""
    velocity(c)

First derivative of the coordinates (do Carmo, §1-2, p. 2).
"""
velocity(c::Curve) = velocity(c, c.dimension)
velocity(c::Curve, n) = vector_quantity(c.problem, "velocity", n) do p
    i = local_trees(p, 1); i.reqs, () -> i.x1[1:n]
end
"""
    acceleration(c)

Second derivative with respect to the given parameter.
"""
acceleration(c::Curve) = acceleration(c, c.dimension)
acceleration(c::Curve, n) = vector_quantity(c.problem, "acceleration", n) do p
    i = local_trees(p, 2); i.reqs, () -> i.x2[1:n]
end
"""
    third_derivative(c)

Third derivative with respect to the given parameter.
"""
third_derivative(c::Curve) = third_derivative(c, c.dimension)
third_derivative(c::Curve, n) = vector_quantity(c.problem, "third derivative", n) do p
    i = local_trees(p, 3); i.reqs, () -> i.x3[1:n]
end
velocity_cross_acceleration(c::Curve) = vector_quantity(c.problem, "velocity x acceleration", 3) do p
    i = local_trees(p, 2); i.reqs, () -> i.w
end

"""
    tangent(c)

Unit tangent T = x'/|x'| where the speed is nonzero (do Carmo, §1-5, p. 17).
"""
tangent(c::Curve) = tangent(c, c.dimension)
tangent(c::Curve, n) = vector_quantity(c.problem, "tangent", n) do p
    i = local_trees(p, 1); vcat(i.reqs, regular(i.v2)), () -> over(i.x1[1:n], magnitude(p.ctx, i.x1))
end

const FRAME_TEXT = "right-handed frame, B = T x N"
# For w = x' x x'' the vector w x x' equals |x'|^2 x'' - (x'.x'') x', which is
# |x'|^4 dT/ds. It is orthogonal to x' and has length |w| |x'|.
"""
    principal_normal(c)

Principal normal N, the direction of dT/ds. It exists where the speed and the
curvature are nonzero (do Carmo, §1-5, p. 18).
"""
principal_normal(c::Curve) = principal_normal(c, c.dimension)
principal_normal(c::Curve, n) = vector_quantity(c.problem, "principal normal", n; convention=FRAME_TEXT) do p
    i = local_trees(p, 2)
    vcat(i.reqs, regular(i.v2), curved(i.w2)),
        () -> over(wedge(i.w, i.x1)[1:n], magnitude(p.ctx, i.w) * magnitude(p.ctx, i.x1))
end
"""
    binormal(c)

Binormal B = T x N (do Carmo, §1-5, pp. 18-19), with the same conditions as the
principal normal. It always has three coordinates. A plane curve lies in z = 0,
so its binormal is (0, 0, 1) or (0, 0, -1) and records the sense of turning.
"""
binormal(c::Curve) = vector_quantity(c.problem, "binormal", 3; convention=FRAME_TEXT) do p
    i = local_trees(p, 2)
    vcat(i.reqs, regular(i.v2), curved(i.w2)), () -> over(i.w, magnitude(p.ctx, i.w))
end

"""
    speed(c)

Speed |x'| with respect to the given parameter (do Carmo, §1-3, p. 6). It is zero at a stationary point.
"""
speed(c::Curve) = presented(speed_of(c.problem))
speed_of(p::Problem) = guarded(p, "speed") do
    i = local_trees(p, 1)
    finish(p, "speed", i.reqs, () -> magnitude(p.ctx, i.x1))
end
"""
    curvature(c)

Unsigned curvature |x' x x''| / |x'|^3 at regular points. It may be zero (do
Carmo, §1-5, p. 17, and Exercise 12(b), pp. 26-27).
"""
curvature(c::Curve) = presented(guarded(c.problem, "curvature"; convention="unsigned") do
    p = c.problem; i = local_trees(p, 2)
    finish(p, "curvature", vcat(i.reqs, regular(i.v2)),
        () -> magnitude(p.ctx, i.w) / (i.v2 * magnitude(p.ctx, i.x1)); convention="unsigned")
end)
"""
    torsion(c; convention)

Torsion where the speed and the curvature are nonzero (do Carmo, §1-5, p. 19, and
Exercise 12(c), pp. 26-27). `:DoCarmo2016` has dB/ds = tau N and `:C3` has
dB/ds = -tau N, with the same frame. The default is the convention of the curve.
"""
function torsion(c::Curve; convention::Symbol=c.problem.torsion)
    p = with_convention(c.problem, convention); label = M0.TORSION_TEXT[convention]
    presented(guarded(p, "torsion"; convention=label) do
        i = local_trees(p, 3); twist = i.w3 / i.w2          # dB/ds = -twist N
        finish(p, "torsion", vcat(i.reqs, regular(i.v2), curved(i.w2)),
            () -> convention === :C3 ? twist : -twist; convention=label)
    end)
end

# ---- the frame ----
"""
Speed, curvature, torsion and the frame T, N, B in three-space, each with its own
conditions. A part that is undefined does not invalidate the others: on a
straight line only the tangent, the speed and the curvature exist.
"""
struct FrenetFrame
    curve::Curve
    tangent::VectorQuantity
    normal::VectorQuantity
    binormal::VectorQuantity
    speed::Quantity
    curvature::Quantity
    torsion::Quantity
end
const FRAME_PARTS = (:tangent, :normal, :binormal, :speed, :curvature, :torsion)
"""
    frenet_frame(c; convention)

The right-handed frame T, N, B = T x N with curvature and torsion (do Carmo,
§1-5, pp. 17-20). A plane curve is placed in the plane z = 0, so all three
vectors have three coordinates. `evaluate_at` returns every part at a point.
"""
function frenet_frame(c::Curve; convention::Symbol=c.problem.torsion)
    d = Curve(with_convention(c.problem, convention), c.dimension)
    FrenetFrame(d, tangent(d, 3), principal_normal(d, 3), binormal(d), speed(d), curvature(d), torsion(d))
end
function Base.show(io::IO, f::FrenetFrame)
    print(io, "Frenet frame of ", f.curve)
    for s in FRAME_PARTS; print(io, "\n  ", replace(string(getfield(f, s)), "\n" => "\n  ")); end
end
evaluate_at(f::FrenetFrame, xs::Pair...) =
    NamedTuple{FRAME_PARTS}(evaluate_at(getfield(f, s), xs...) for s in FRAME_PARTS)

"""
    frame_identities(f)

Check the frame by exact algebra: lengths, right angles, T x N = B and the Frenet
equations with respect to the given parameter,

    T' = |x'| k N,   N' = |x'| (-k T - tau B),   B' = |x'| tau N   (DoCarmo2016).

For `:C3` the sign of tau changes (do Carmo, §1-5, pp. 19-20). Each identity is
`:proved` or `:unresolved`. An identity holds where the frame is defined.
`:unresolved` means that the algebra is too weak, not that the identity fails.
"""
function frame_identities(f::FrenetFrame)
    p = f.curve.problem; t = only(p.parameters)
    f.binormal.value === nothing && throw(ProblemError("the curve has no Frenet frame: $(f.binormal.reason)"))
    i = local_trees(p, 3)
    T, N, B = collect.((f.tangent.value, f.normal.value, f.binormal.value))
    turn = magnitude(p.ctx, i.w) / i.v2            # |x'| k
    tau = -i.w3 / i.w2                             # dB/ds = tau N
    twist = magnitude(p.ctx, i.x1) * tau           # |x'| tau
    same(p.ctx, f.torsion.value, p.torsion === :C3 ? -tau : tau) || return ["torsion" => :unresolved]
    d(X) = [derivative_ex(x, t) for x in X]
    check(a, b) = all(same(p.ctx, x, y) for (x, y) in zip(a, b)) ? :proved : :unresolved
    one, zero = num(1), num(0)
    ["T.T = 1" => check([inner(T, T)], [one]), "N.N = 1" => check([inner(N, N)], [one]),
     "B.B = 1" => check([inner(B, B)], [one]), "T.N = 0" => check([inner(T, N)], [zero]),
     "T.B = 0" => check([inner(T, B)], [zero]), "N.B = 0" => check([inner(N, B)], [zero]),
     "T x N = B" => check(wedge(T, N), B),
     "T' = |x'| k N" => check(d(T), times(turn, N)),
     (p.torsion === :C3 ? "N' = |x'| (-k T + tau B)" : "N' = |x'| (-k T - tau B)") =>
         check(d(N), [-turn * a - twist * b for (a, b) in zip(T, B)]),
     (p.torsion === :C3 ? "B' = -|x'| tau N" : "B' = |x'| tau N") => check(d(B), times(twist, N))]
end

# ---- the whole local calculation ----
"Every step of the local calculation, for reading or for checking by hand."
struct CurveReport
    curve::Curve
    velocity::VectorQuantity
    acceleration::VectorQuantity
    third_derivative::VectorQuantity
    velocity_cross_acceleration::VectorQuantity
    frame::FrenetFrame
end
"""
    curve_report(c; convention)

The derivatives, the product x' x x'', the frame, the speed, the curvature and
the torsion in one printable object. Every part keeps its own conditions.
"""
curve_report(c::Curve; kw...) = CurveReport(c, velocity(c), acceleration(c), third_derivative(c),
    velocity_cross_acceleration(c), frenet_frame(c; kw...))
function Base.show(io::IO, r::CurveReport)
    print(io, r.curve)
    for q in (r.velocity, r.acceleration, r.third_derivative, r.velocity_cross_acceleration,
              (getfield(r.frame, s) for s in (:speed, :tangent, :normal, :binormal, :curvature, :torsion))...)
        print(io, "\n  ", replace(string(q), "\n" => "\n  "))
    end
end
