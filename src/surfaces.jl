# Ordered surface patches.
#
# A patch is an M0 problem statement with two parameters in a fixed order, together
# with a choice of unit normal. The order decides the sign of the cross product
# X_u x X_v. The normal points along it unless the reversed one is asked for.
#
# Source: do Carmo, §2-3, Definition 2, p. 80 for a parametrized surface and its
# singular points, §2-2, pp. 54-56 for the rank condition.

"""
An ordered surface patch X(u, v) in Euclidean three-space with its domain, its
hypotheses and a choice of unit normal. Build one with [`surface`](@ref).
`Surface(p)` accepts an M0 problem.

`normal` is `:ordered` for X_u x X_v / |X_u x X_v| or `:reversed` for the opposite
vector. Neither choice is called outward. That depends on the surface.
"""
struct Surface
    problem::Problem
    normal::Symbol
    function Surface(p::Problem, normal::Symbol=:ordered)
        p.kind === :surface || throw(ProblemError("a surface patch has exactly two parameters"))
        normal in (:ordered, :reversed) || throw(ProblemError("the normal must be :ordered or :reversed"))
        new(p, normal)
    end
end

"""
    surface(coordinates, u => interval, v => interval; constants, assumptions, joint, normal)

Surface patch with three coordinates, written with `var`, `num` and `PI`. The order
of the two pairs is the order of the parameters.

- `constants` declares the other names, for example `[:R]`.
- `assumptions` lists relations between constants, for example `Relation(R, :>, 0)`.
- `joint` lists relations that restrict both parameters, for example
  `Relation(x^2 + y^2, :<, R^2)`.
- `normal` is `:ordered` (default, along X_u x X_v) or `:reversed`.

A patch may have singular points. Each result lists the condition that excludes
them. Nothing is said about self-intersections.
"""
function surface(coordinates, a::Pair{Symbol,Interval}, b::Pair{Symbol,Interval}; normal::Symbol=:ordered,
                 constants=Symbol[], assumptions=Relation[], joint=Relation[])
    xs = Any[x for x in coordinates]
    length(xs) == 3 || throw(ProblemError("a surface patch needs three coordinates"))
    Surface(statement(:surface, [a.first, b.first], xs, [a.second, b.second]; constants, assumptions, joint), normal)
end

"""
    parameters(s::Surface)

Names of the two parameters, in order.
"""
parameters(s::Surface) = s.problem.parameters
"""
    domain(s::Surface)

Declared intervals of the two parameters, in order. Joint relations restrict them further.
"""
domain(s::Surface) = s.problem.domain
coordinates(s::Surface) = s.problem.components
Base.:(==)(a::Surface, b::Surface) = a.normal === b.normal && a.problem == b.problem
Base.hash(s::Surface, h::UInt) = hash(s.problem.components, hash(s.problem.parameters, hash(s.normal, h)))

"The derivative X_u, X_uv and so on as a name."
partial_name(p::Problem, idx) = "X_" * join(p.parameters[k] for k in idx)
"Direction of the unit normal, for example `X_u x X_v`."
function normal_text(s::Surface)
    a, b = partial_name(s.problem, 1), partial_name(s.problem, 2)
    s.normal === :ordered ? "N along $a x $b" : "N along $b x $a (reversed)"
end
"`x` for the ordered normal and `-x` for the reversed one."
signed(s::Surface, x::Ex) = s.normal === :ordered ? x : -x

function Base.show(io::IO, s::Surface)
    p = s.problem
    print(io, "Surface patch ", show_vector(p.components))
    for (t, i) in zip(p.parameters, p.domain); print(io, ", ", t, " in ", text(i)); end
    isempty(p.joint) || print(io, ", ", join(text.(p.joint), ", "))
    isempty(p.assumptions) || print(io, ", assuming ", join(text.(p.assumptions), ", "))
    print(io, ", ", normal_text(s))
end

# ---- changes of the statement ----
"""
    reverse_normal(s)

The same patch with the opposite unit normal. The second fundamental form, the shape
operator, the normal curvature and the mean curvature change sign. The Gaussian
curvature and the mean curvature vector do not (do Carmo, §3-2, pp. 144 and 148).
"""
reverse_normal(s::Surface) = Surface(s.problem, s.normal === :ordered ? :reversed : :ordered)

"""
    specialize(s::Surface, :R => 2, ...)

The patch with constants replaced by exact values, as for a curve.
"""
specialize(s::Surface, values::Pair...) = Surface(specialized(s.problem, values), s.normal)

"""
    restrict(s::Surface, :u => interval, ...; joint)

The same patch on a smaller domain. Each new interval must be known to lie inside the
declared one. `joint` adds relations between the parameters.
"""
function restrict(s::Surface, changes::Pair{Symbol,Interval}...; joint=Relation[])
    p = s.problem; new = collect(Interval, p.domain)
    allunique(first.(changes)) || throw(ProblemError("a parameter is given twice"))
    for (t, i) in changes
        k = findfirst(==(t), p.parameters)
        k === nothing && throw(ProblemError("'$t' is not a parameter of this patch"))
        check_inside(p.ctx, i, p.domain[k])
        new[k] = i
    end
    Surface(restated(p; domain=new, joint=(p.joint..., joint...)), s.normal)
end

# ---- results with several indices ----
"""
A result with several indices, such as the metric. `q[i, j]` is one entry as a
`Quantity`, and `value` is an array of expressions, or `nothing`. All entries share the
conditions. The statuses are those of a `Quantity`.
"""
struct ArrayQuantity{N}
    name::String
    problem::Problem
    dimensions::NTuple{N,Int}
    status::Symbol            # :valid_on_domain, :conditional, :undefined, :not_established
    value::Union{Nothing,Array{Ex,N}}
    conditions::Tuple{Vararg{Condition}}
    convention::String
    rules::Tuple{Vararg{String}}
    reason::String
end
Base.size(q::ArrayQuantity) = q.dimensions
entry_name(q::ArrayQuantity, I...) = "$(q.name)[$(join(I, ","))]"
entry_name(q::ArrayQuantity{3}, k, i, j) = "$(q.name)^$(k)_$i$j"
function Base.getindex(q::ArrayQuantity{N}, I::Vararg{Integer,N}) where {N}
    all(1 .<= I .<= q.dimensions) || throw(BoundsError(q, I))
    Quantity(entry_name(q, I...), q.problem, q.status, q.value === nothing ? nothing : q.value[I...],
        q.conditions, q.convention, q.rules, q.reason)
end
# ---- printing ----
show_value(x::Ex) = text(x)
show_value(x::Tuple) = show_vector(x)
"Rows are separated by semicolons and entries by commas."
show_value(m::AbstractMatrix) = "[" * join((join(text.(m[i, :]), ", ") for i in axes(m, 1)), "; ") * "]"
show_value(m::AbstractArray{Ex,3}) = "[" * join((show_value(m[k, :, :]) for k in axes(m, 1)), ", ") * "]"
show_value(::Nothing) = "undefined"
function Base.show(io::IO, q::ArrayQuantity)
    print(io, q.name, " = ", show_value(q.value), "   [", q.status, "]")
    show_details(io, q)
end
function Base.show(io::IO, q::ArrayQuantity{3})
    print(io, "Christoffel symbols   [", q.status, "]")
    foreach(x -> print(io, "\n    ", x), entry_lines(q))
    show_details(io, q)
end
"One line for each entry that is not zero. The lower indices are symmetric."
function entry_lines(q::ArrayQuantity{3})
    q.value === nothing && return ["undefined"]
    kept = [(k, i, j) for k in 1:2 for i in 1:2 for j in i:2 if q.value[k, i, j] != num(0)]
    out = [string(entry_name(q, k, i, j), i == j ? "" : " = " * entry_name(q, k, j, i), " = ", q.value[k, i, j]) for (k, i, j) in kept]
    length(kept) == 6 ? out : push!(out, isempty(kept) ? "all are zero" : "the others are zero")
end
function show_details(io::IO, q)
    isempty(q.convention) || print(io, "\n    convention: ", q.convention)
    isempty(q.reason) || print(io, "\n    reason: ", q.reason)
    show_conditions(io, q.conditions)
end

"Exact array at an exact point, or the reason there is none. Statuses as in `PointResult`."
struct ArrayResult{N}
    status::Symbol
    value::Union{Nothing,Array{Ex,N}}
    reason::String
end
Base.show(io::IO, r::ArrayResult) = print(io, r.status, r.value === nothing ? "" : ", " * show_value(r.value),
    isempty(r.reason) ? "" : " (" * r.reason * ")")

evaluate_at(q::ArrayQuantity, xs::Pair...) = evaluate_array(q, M0.read_point(q.problem, xs))
evaluate_at(q::ArrayQuantity, xs::AbstractDict) = evaluate_array(q, M0.read_point(q.problem, xs))
function evaluate_array(q::ArrayQuantity{N}, pt) where {N}
    entry(x) = evaluate_checked(Quantity(q.name, q.problem, q.status, x, q.conditions, q.convention, q.rules, q.reason), pt)
    found = Dict{Any,PointResult}(x => entry(x) for x in (q.value === nothing ? [nothing] : unique(q.value)))
    for r in values(found)
        r.status === :valid || return ArrayResult{N}(r.status, nothing, r.reason)
    end
    ArrayResult{N}(:valid, Ex[found[x].value for x in q.value], "")
end
equivalent(q::ArrayQuantity, xs) = q.value !== nothing && size(xs) == q.dimensions &&
    all(same(q.problem.ctx, a, Ex(b)) for (a, b) in zip(q.value, xs))

"Build an array from its distinct entries. `pattern` holds the position of each entry in the list."
function array_quantity(f, p::Problem, name, pattern::Array{Int,N}; convention="") where {N}
    v = vector_quantity(f, p, name, maximum(pattern); convention)
    ArrayQuantity{N}(name, p, size(pattern), v.status, v.value === nothing ? nothing : Ex[v.value[k] for k in pattern],
        v.conditions, convention, v.rules, v.reason)
end
const SYMMETRIC = [1 2; 2 3]
const GENERAL = [1 2; 3 4]
"A scalar from `f(p) = (requirements, () -> tree)`."
scalar_quantity(f, p::Problem, name; convention="") = presented(guarded(p, name; convention) do
    reqs, tree = f(p)
    finish(p, name, reqs, tree; convention)
end)

"""
Cancel a factor that numerator and denominator share only because of sin^2 + cos^2 = 1. The
normal form writes cos^2 as 1 - sin^2, which hides 2 + cos(v) in 1 + 2*cos(v) - sin(v)^2.
The factor divides the denominator, so it has no zero where the quotient is defined.
"""
function cancel_waves(c::Ctx, e::Ex)::Ex
    within_limits(function ()
        r = normal(c, e)
        (isconst(r.den) || is_long(c, r)) && return e
        n, d = sine_squares_out(c, r.num), sine_squares_out(c, r.den); g = common_divisor(n, d)
        isconst(g) && return e
        out = rat_ex(c, fraction(c, divided(n, g), divided(d, g)))
        equal_forms(c, out, e) ? out : e
    end, _ -> e)
end

# ---- shared calculations ----
"Partial derivatives through `order`, each simplified before the next one is taken, with the requirements."
function patch_jets(p::Problem, order::Int)
    b, d, reqs = M0.jets(p, order)
    for idx in ([1], [2], [1, 1], [1, 2], [2, 2])
        (length(idx) > order || haskey(d, idx)) && continue
        d[idx] = [M0.to_num(b, short(p.ctx, M0.from_num(b, z))) for z in M0.partial(p, b, d, idx)]
    end
    idx -> Ex[M0.from_num(b, z) for z in M0.partial(p, b, d, idx)], reqs
end
"""
First derivatives, metric and cross product W = X_u x X_v as trees. `D` is |W|^2 as a sum
of squares, so its sign is visible. It equals EG - F^2 (do Carmo, §2-5, p. 100). `area` is
|W|. The trees belong to the statement and do not depend on the choice of the normal.
"""
first_order(p::Problem) = get!(p.cache, :first_order) do
    X, reqs = patch_jets(p, 1); c = p.ctx
    xu, xv = X([1]), X([2]); w = Ex[short(c, x) for x in wedge(xu, xv)]
    foreach(t -> learn_signs(c, var(t)), p.constants)
    learn_signs(c, inner(w, w))
    (; reqs, xu, xv, w, E=short(c, inner(xu, xu)), F=short(c, inner(xu, xv)), G=short(c, inner(xv, xv)),
        D=inner(w, w), area=magnitude(c, w))
end
"""
Second derivatives and the products `A_ij = W . X_ij`, which contain no root. Then
`m = E A22 - 2 F A12 + G A11` and `d = A11 A22 - A12^2`.
"""
second_order(p::Problem) = get!(p.cache, :second_order) do
    i = first_order(p); X, reqs = patch_jets(p, 2); c = p.ctx
    xuu, xuv, xvv = X([1, 1]), X([1, 2]), X([2, 2])
    A11, A12, A22 = (short(c, inner(i.w, x)) for x in (xuu, xuv, xvv))
    (; i..., reqs, xuu, xuv, xvv, A11, A12, A22, m=short(c, i.E * A22 - 2 * i.F * A12 + i.G * A11),
        d=short(c, A11 * A22 - A12^2))
end
rank_two(i) = M0.operation(:nonzero, i.D, "rank two, X_u and X_v independent")

"""
Components of the coordinate velocity a X_u + b X_v, with their input conditions. They
may contain the parameters and the declared constants.
"""
function coordinate_velocity(p::Problem, w)
    xs = Any[x for x in w]
    length(xs) == 2 || throw(ProblemError("a coordinate velocity has two components"))
    ws = Ex[M0.check_size(Ex(x), M0.LIMITS) for x in xs]
    issubset(union(variables.(ws)...), (p.parameters..., p.constants...)) ||
        throw(ProblemError("a coordinate velocity may use the parameters and declared constants only"))
    ws, reduce(vcat, input_conditions.(ws))
end
"The components of a velocity and the basis they refer to."
velocity_text(p::Problem, w) = "$(show_vector(w)) in the basis $(partial_name(p, 1)), $(partial_name(p, 2))"

"""
    evaluate_at(s::Surface, :u => 1, :v => 2, ...)

Exact position of the point with the given parameter values.
"""
evaluate_at(s::Surface, xs::Pair...) = evaluate_at(position_of(s.problem), xs...)
position_of(p::Problem) = vector_quantity(p, "X", 3) do p
    reduce(vcat, input_conditions.(p.components)), () -> collect(p.components)
end

# ---- rank ----
"""
    rank_at(s::Surface, :u => 0, :v => 1, ...; T=nothing)

Exact rank of the two first derivatives at a point (do Carmo, §2-2, pp. 54-56). The report
says separately whether the point lies in the declared domain. A chart can lose rank where
the surface itself is regular, as polar coordinates do at a pole.

With `T=Float64` a floating-point diagnostic is added. It does not change when the unit of
length changes, and it never turns lost precision into a statement about the rank.
"""
function rank_at(s::Surface, xs::Pair...; T::Union{Nothing,Type{<:AbstractFloat}}=nothing)
    p = s.problem; pt = M0.read_point(p, xs)
    point_signs(p, pt)                                  # M0 finds the results that are computed here
    defined(function ()
        f = sound(() -> M0.first_form(p))
        ahead(e -> sign_set(p.ctx, e), Ex[(substitute(r.expr, pt) for r in f.reqs)...; substitute(f.D, pt)])
    end, nothing)
    within_limits(() -> sound(() -> M0.rank_at(p, xs...; T)), why -> RankReport(membership(p, pt), :undecided, nothing,
        :not_requested, NaN, NaN, NaN, :not_requested, nothing, why))
end
