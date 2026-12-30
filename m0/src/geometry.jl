# Geometry. Each operation lists its requirements, then forms a quotient or root.
#
# Source of formulas: M. P. do Carmo, Differential Geometry of Curves and
# Surfaces, revised and updated 2nd ed., Dover, 2016, ISBN 978-0-486-80699-0.
# Locations are given at each operation.

struct Quantity
    name::String
    problem::Problem
    status::Symbol            # :valid_on_domain, :conditional, :undefined, :not_established
    value::Union{Nothing,Ex}
    conditions::Tuple{Vararg{Condition}}
    convention::String
    rules::Tuple{Vararg{String}}     # sign facts used to simplify the formula
    reason::String
end
Quantity(name, p, status, value, conds::Vector, convention, rules::Vector, reason) =
    Quantity(name, p, status, value, Tuple(conds), convention, Tuple(rules), reason)
function Base.show(io::IO, q::Quantity)
    print(io, q.name, " = ", q.value === nothing ? "undefined" : text(q.value), "   [", q.status, "]")
    isempty(q.convention) || print(io, "\n    convention: ", q.convention)
    isempty(q.reason) || print(io, "\n    reason: ", q.reason)
    for k in q.conditions
        print(io, "\n    ", k)
        isempty(k.witness) || print(io, " fails at ", join(("$v = $x" for (v, x) in k.witness), ", "))
    end
end

function finish(p::Problem, name, reqs, value; convention="")
    conds = Condition[]
    seen = Set{Tuple{Symbol,String,Bool}}()
    for r in reqs
        k = decide(p, r)
        key = (r.relation, text(k.reduced), r.necessary)
        key in seen || (push!(seen, key); push!(conds, k))
    end
    dead(nec) = findfirst(k -> k.everywhere && k.requirement.necessary == nec, conds)
    blocked(st, i) = Quantity(name, p, st, nothing, conds, convention, String[],
        "fails everywhere: " * relation_text(conds[i].requirement.relation, conds[i].reduced) * " (" * brief(conds[i].requirement.detail) * ")")
    i = dead(true); i === nothing || return blocked(:undefined, i)
    i = dead(false); i === nothing || return blocked(:not_established, i)
    status = all(holds, conds) ? :valid_on_domain : :conditional
    raw = value()
    try
        r = normal(p.ctx, raw)
        Quantity(name, p, status, rat_ex(p.ctx, r), conds, convention, r.why, "")
    catch e
        e isa UndefinedExpression &&
            return Quantity(name, p, :undefined, nothing, conds, convention, String[], e.msg)
        e isa LimitError || rethrow()       # keep the longer exact formula
        Quantity(name, p, status, raw, conds, convention, String[], "formula left unsimplified: " * e.msg)
    end
end

"Derivatives through `order`, as backend vectors, with the requirements so far."
function jets(p::Problem, order::Int)
    reqs = reduce(vcat, input_conditions.(p.components))
    order >= 1 && append!(reqs, reduce(vcat, derivative_conditions.(p.components, Ref(p.parameters))))
    b = get!(() -> Backend(collect(p.parameters)), p.cache, :backend)
    d = get!(() -> Dict{Vector{Int},Vector{Symbolics.Num}}(), p.cache, :jets)
    get!(() -> Symbolics.Num[to_num(b, x) for x in p.components], d, Int[])
    b, d, reqs
end
function partial(p::Problem, b, d, idx::Vector{Int})
    get!(d, idx) do
        derive(partial(p, b, d, idx[1:end-1]), symbol!(b, p.parameters[idx[end]]))
    end
end
need(p, k) = p.kind === k || throw(ProblemError("this operation needs a $k"))
operation(rel, e, why) = Requirement(rel, e, :operation, true, why)

"Undefined input (for example a literal division by zero) becomes a result, not a crash."
function guarded(f, p::Problem, name; convention="")
    try f() catch e
        e isa UndefinedExpression || rethrow()
        finish(p, name, reduce(vcat, input_conditions.(p.components)), () -> throw(e); convention)
    end
end

# §1-5, p. 17, and §1-5 Exercise 12(b), pp. 26-27 (printed as an exercise).
function curve_invariants(p::Problem, order)
    need(p, :curve)
    b, d, reqs = jets(p, order)
    v = partial(p, b, d, [1])
    out = (; reqs, v2=from_num(b, dot(v, v)))
    order == 1 && return out
    a = partial(p, b, d, [1, 1]); w = cross(v, a)
    out = (; out..., w2=from_num(b, dot(w, w)))
    order == 2 && return out
    (; out..., w3=from_num(b, dot(w, partial(p, b, d, [1, 1, 1]))))
end
"Speed |x'| with respect to the given parameter."
speed(p::Problem) = guarded(p, "speed") do
    i = curve_invariants(p, 1)
    finish(p, "speed", i.reqs, () -> sqrt(i.v2))
end
regular(i) = operation(:nonzero, i.v2, "squared speed")
"""
Unsigned curvature |x' x x''| / |x'|^3 for an arbitrary regular parameter.
"""
curvature(p::Problem) = guarded(p, "curvature"; convention="unsigned") do
    i = curve_invariants(p, 2)
    finish(p, "curvature", vcat(i.reqs, regular(i)), () -> sqrt(i.w2 / i.v2^3); convention="unsigned")
end
# §1-5, p. 19, and Exercise 12(c), pp. 26-27.
const TORSION_TEXT = Dict(:DoCarmo2016 => "DoCarmo2016: B = T x N, dB/ds = tau N",
                          :C3 => "C3: B = T x N, dB/ds = -tau N")
"""
Torsion with the sign convention stored in the problem. DoCarmo2016 has
dB/ds = tau N. C3 has dB/ds = -tau N. Both use B = T x N.
"""
torsion(p::Problem) = guarded(p, "torsion"; convention=TORSION_TEXT[p.torsion]) do
    i = curve_invariants(p, 3)
    reqs = vcat(i.reqs, regular(i), operation(:nonzero, i.w2, "squared norm of x' x x'' (nonzero curvature)"))
    finish(p, "torsion", reqs, () -> (t = i.w3 / i.w2; p.torsion === :C3 ? t : -t);
        convention=TORSION_TEXT[p.torsion])
end

# §2-2, pp. 54-56, §2-3, p. 80 (rank), §2-5, pp. 95-97 (first form).
function first_form(p::Problem)
    need(p, :surface)
    get!(p.cache, :first_form) do
        b, d, reqs = jets(p, 1)
        xu = partial(p, b, d, [1]); xv = partial(p, b, d, [2])
        w = cross(xu, xv)
        # |Xu x Xv|^2 = EG - F^2, kept as a sum of squares so its sign is visible.
        (; reqs, E=from_num(b, dot(xu, xu)), F=from_num(b, dot(xu, xv)), G=from_num(b, dot(xv, xv)),
            D=from_num(b, dot(w, w)))
    end
end
rank_two(f) = operation(:nonzero, f.D, "squared area factor (rank two)")
"Metric coefficients E, F, G and determinant. They are defined without rank two."
function metric(p::Problem)
    f = try first_form(p) catch e
        e isa UndefinedExpression || rethrow()
        return [guarded(() -> throw(e), p, "metric.$n") for n in ("E", "F", "G", "det")]
    end
    [finish(p, "metric.$n", f.reqs, () -> x) for (n, x) in (("E", f.E), ("F", f.F), ("G", f.G), ("det", f.D))]
end
# pp. 89-90, 97.
"Area factor |Xu x Xv| on the set where the chart has rank two."
area_density(p::Problem) = guarded(p, "area_density") do
    f = first_form(p)
    finish(p, "area_density", vcat(f.reqs, rank_two(f)), () -> sqrt(f.D))
end
# §3-2, pp. 143, 148, chart method pp. 156-158. With A_ij = (Xu x Xv).X_ij and
# D = EG - F^2, K = (A_uu A_vv - A_uv^2) / D^2. No unit normal is needed, so an
# unresolved radical sign cannot affect K.
gaussian_curvature(p::Problem) = guarded(p, "gaussian_curvature") do
    f = first_form(p)
    b, d, _ = jets(p, 2)
    w = cross(partial(p, b, d, [1]), partial(p, b, d, [2]))
    A(i, j) = from_num(b, dot(w, partial(p, b, d, [i, j])))
    finish(p, "gaussian_curvature", vcat(f.reqs, rank_two(f)),
        () -> (A(1, 1) * A(2, 2) - A(1, 2)^2) / f.D^2)
end
# §4-3, pp. 235-236. Uses the metric and its first derivatives alone.
"Christoffel symbols of the ordered metric. `Gamma^k_ij` is symmetric in i, j."
function christoffel(p::Problem)
    names = [(k, i, j) for k in 1:2 for (i, j) in ((1, 1), (1, 2), (2, 2))]
    f = try first_form(p) catch e
        e isa UndefinedExpression || rethrow()
        return [guarded(() -> throw(e), p, "Gamma^$(k)_$i$j") for (k, i, j) in names]
    end
    short(e) = try simplify_ex(p.ctx, e) catch err; err isa LimitError ? e : rethrow() end
    g = [short(f.E) short(f.F); short(f.F) short(f.G)]
    det = g[1, 1] * g[2, 2] - g[1, 2]^2
    inverse = [g[2, 2] -g[1, 2]; -g[1, 2] g[1, 1]]        # times 1/det
    dg = Dict((l, i, j) => derivative_ex(g[i, j], p.parameters[l]) for l in 1:2, i in 1:2, j in 1:2)
    first_kind(l, i, j) = dg[(i, j, l)] + dg[(j, i, l)] - dg[(l, i, j)]
    [finish(p, "Gamma^$(k)_$i$j", vcat(f.reqs, rank_two(f)),
        () -> (inverse[k, 1] * first_kind(1, i, j) + inverse[k, 2] * first_kind(2, i, j)) / (2 * det))
     for (k, i, j) in names]
end

const OPERATIONS = Dict{String,Tuple{Symbol,Function}}(
    "speed" => (:curve, speed), "curvature" => (:curve, curvature), "torsion" => (:curve, torsion),
    "metric" => (:surface, metric), "area_density" => (:surface, area_density),
    "gaussian_curvature" => (:surface, gaussian_curvature), "christoffel" => (:surface, christoffel))
"Compute named quantities, for example `compute(p, \"curvature\", \"torsion\")`."
function compute(p::Problem, names::AbstractString...)
    out = Quantity[]
    for n in names
        haskey(OPERATIONS, n) || throw(ProblemError("unknown quantity '$n'"))
        r = OPERATIONS[n][2](p)
        r isa Quantity ? push!(out, r) : append!(out, r)
    end
    out
end
equivalent(q::Quantity, a) = q.value !== nothing && equivalent(q.problem.ctx, q.value, Ex(a))
