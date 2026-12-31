# Changes of coordinates on a patch, exact identities and the printed report.
#
# For X(u, v) and (u, v) = f(p, q) the new patch is Y = X(f(p, q)). With the matrix J of
# the derivatives of f, a velocity w in the new coordinates has the old components J w. So
#
#   [Y_p Y_q] = [X_u X_v] J,   Y_p x Y_q = det J (X_u x X_v),   g' = J' g J.
#
# For the same unit normal h' = J' h J and S' = J^-1 S J. The order of the parameters
# decides which normal is the ordered one, so a map with det J < 0 changes it unless
# the old one is kept on purpose.
#
# do Carmo treats changes of parameters in §2-3, Proposition 1, pp. 72-74, and the sign of
# the chart normal in §2-6, Equation (2), p. 107. The formulas for g', h' and S' are the
# usual rules of linear algebra for a change of basis. They are derived for this package.

"""
Result of a change of coordinates on a patch. `surface` is the patch in the new parameters
and `map` gives the old parameters as functions of the new ones.

- `jacobian` is the matrix J of the map. It sends the components of a velocity in the new
  coordinates to those in the old ones. `determinant` is det J.
- `orientation` is `:preserved` where det J > 0 is proved, `:reversed` where det J < 0 is
  proved, and `:undecided` otherwise.
- `normal` compares the unit normals of `surface` and `original` as vectors in space:
  `:preserved`, `:reversed` or `:undecided`.
- `status` is `:valid_on_domain` if the map is proved regular with values in the old
  domain. Otherwise it is `:conditional`, and the open conditions are imposed on `surface`.

A nonzero determinant makes the map locally invertible. It is not checked that different
new parameters give different points.
"""
struct ChartChange
    original::Surface
    map::Tuple{Ex,Ex}
    jacobian::Matrix{Ex}
    determinant::Ex
    orientation::Symbol
    normal::Symbol
    status::Symbol
    surface::Surface
    conditions::Tuple{Vararg{Condition}}
end
function Base.show(io::IO, r::ChartChange)
    old = parameters(r.original)
    print(io, "Change of coordinates ", join(("$t$(t in parameters(r.surface) ? " (old)" : "") = $f" for (t, f) in zip(old, r.map)), ", "),
        "   [", r.status, "], orientation ", r.orientation, ", unit normal ", r.normal,
        "\n    Jacobian ", show_value(r.jacobian), ", determinant ", r.determinant, "\n    ", r.surface)
    show_conditions(io, r.conditions)
end

"""
    reparametrize(s::Surface, (f, g), p => interval, q => interval; constants, assumptions, joint, normal)

The patch X(f(p, q), g(p, q)) in the new coordinates. The conditions are that the map is
defined and differentiable, that its determinant has no zero and that its values lie in the
domain of the patch. The result is a [`ChartChange`](@ref).

`normal` selects the unit normal of the new patch: `:ordered` (default) or `:reversed` in
the order of the new parameters, or `:kept` for the same vectors in space as before. To
exchange the parameters of X(u, v), write

    reparametrize(s, (u, v), :v => J, :u => I; normal=:kept)
"""
function reparametrize(s::Surface, map, a::Pair{Symbol,Interval}, b::Pair{Symbol,Interval}; constants=Symbol[],
                       assumptions=Relation[], joint=Relation[], normal::Symbol=:ordered)
    p = s.problem; fs = Ex[Ex(f) for f in map]; new = [a.first, b.first]
    normal in (:ordered, :reversed, :kept) || throw(ProblemError("the normal must be :ordered, :reversed or :kept"))
    length(fs) == 2 || throw(ProblemError("a change of coordinates gives both old parameters"))
    names = (p.constants..., constants...); given = (p.assumptions..., assumptions...)
    issubset(union(variables.(fs)...), (new..., names...)) ||
        throw(ProblemError("the map may use the new parameters $(join(new, " and ")) and declared constants only"))
    build(xs) = statement(:surface, new, xs, [a.second, b.second]; constants=names, assumptions=given, joint, limits=WIDE)
    chart = build([fs; num(0)]); env = Dict(zip(p.parameters, fs))
    i = try first_order(chart) catch e
        e isa UndefinedExpression || rethrow()
        throw(ProblemError("the map ($(join(brief.(text.(fs)), ", "))) is undefined: $(e.msg)"))
    end
    J = readable.(Ref(chart.ctx), Ex[i.xu[1] i.xv[1]; i.xu[2] i.xv[2]]); det = readable(chart.ctx, i.w[3])
    inside = Requirement[]
    for (t, range, f) in zip(p.parameters, p.domain, fs); append!(inside, interval_requirements(t, range, f)); end
    for r in joint_requirements(p); push!(inside, Requirement(r.relation, substitute(r.expr, env), r.origin, r.necessary, r.detail)); end
    ks = decide_all(chart, vcat(curve_requirements(chart), M0.operation(:nonzero, det, "determinant of the change of coordinates"), inside))
    k = findfirst(k -> k.everywhere, ks)
    k === nothing || throw(ProblemError("the change of coordinates is nowhere regular: $(describe(ks[k], a.first))"))
    turn = within_limits(() -> strong_sign(assuming(chart, ks), det)[1], _ -> ANY)
    turn in (POS, NEG) || normal !== :kept ||
        throw(ProblemError("the sign of the determinant $(brief(text(det))) is not decided, so the normal cannot be kept. Restrict the new domain."))
    flip(x) = x === :ordered ? :reversed : :ordered
    label = normal === :kept ? (turn == POS ? s.normal : flip(s.normal)) : normal
    word(x) = x == POS ? :preserved : x == NEG ? :reversed : :undecided
    patch = Surface(assuming(build([substitute(x, env) for x in p.components]), ks), label)
    ChartChange(s, Tuple(fs), J, det, word(turn), word(label === s.normal ? turn : M0.flipset(turn)),
        all(holds, ks) ? :valid_on_domain : :conditional, patch, Tuple(ks))
end

"""
    surface_identities(s)

Check the local calculation by exact algebra: the length and the right angles of the
normal, S = -dN by differentiating the normal, g S = h, det S = K, trace S = 2H, the
quadratic equation of the principal curvatures and K from the metric alone. Each identity
is `:proved` or `:unresolved`. It holds where the patch has rank two. `:unresolved` means
that the algebra is too weak, not that the identity fails.
"""
function surface_identities(s::Surface)
    p = s.problem; c = p.ctx; u, v = partial_name(p, 1), partial_name(p, 2)
    normal_ = unit_normal(s)
    normal_.value === nothing && throw(ProblemError("the patch has no unit normal: $(normal_.reason)"))
    i = second_order(p); N = collect(normal_.value); zero = num(0)
    g, h, S = metric(s).value, second_form(s).value, shape_operator(s).value
    K, H = gaussian_curvature(s).value, mean_curvature(s).value
    k = principal_curvatures(s)
    check(xs, ys) = all(same(c, x, y) for (x, y) in zip(xs, ys)) ? :proved : :unresolved
    derived(t) = Ex[derivative_ex(x, t) for x in N]
    image(j) = Ex[-(S[1, j] * x + S[2, j] * y) for (x, y) in zip(i.xu, i.xv)]
    ["N.N = 1" => check([inner(N, N)], [num(1)]),
     "N.$u = 0" => check([inner(N, i.xu)], [zero]), "N.$v = 0" => check([inner(N, i.xv)], [zero]),
     "dN/d$(p.parameters[1]) = -dX(S (1, 0))" => check(derived(p.parameters[1]), image(1)),
     "dN/d$(p.parameters[2]) = -dX(S (0, 1))" => check(derived(p.parameters[2]), image(2)),
     "g S = h" => check([g[a, 1] * S[1, b] + g[a, 2] * S[2, b] for a in 1:2, b in 1:2], h),
     "det S = K" => check([S[1, 1] * S[2, 2] - S[1, 2] * S[2, 1]], [K]),
     "trace S = 2 H" => check([S[1, 1] + S[2, 2]], [2 * H]),
     "k^2 - 2 H k + K = 0" => check([q.value^2 - 2 * H * q.value + K for q in (k.k1, k.k2)], [zero, zero]),
     "K from the metric alone" => (m = gaussian_curvature(s; method=:metric).value; m === nothing ? :unresolved : check([m], [K]))]
end

"""
Every step of the local calculation for a patch. The fields are `surface`, `first` (X_u,
X_v), `second` (X_uu, X_uv, X_vv) and the results under the names of their functions.
"""
struct SurfaceReport
    surface::Surface
    first::Tuple{Vararg{VectorQuantity}}
    second::Tuple{Vararg{VectorQuantity}}
    metric::ArrayQuantity{2}
    area_density::Quantity
    unit_normal::VectorQuantity
    second_form::ArrayQuantity{2}
    shape_operator::ArrayQuantity{2}
    gaussian_curvature::Quantity
    mean_curvature::Quantity
    mean_curvature_vector::VectorQuantity
    principal_curvatures::PrincipalCurvatures
    christoffel::ArrayQuantity{3}
end
"""
    surface_report(s)

The derivatives, both fundamental forms, the normal, the shape operator, all curvatures and
the Christoffel symbols in one printable object. Every part keeps its own conditions.
"""
function surface_report(s::Surface)
    u, v = parameters(s); X(ts...) = partial_derivative(s, ts...)
    SurfaceReport(s, (X(u), X(v)), (X(u, u), X(u, v), X(v, v)), metric(s), area_density(s), unit_normal(s), second_form(s),
        shape_operator(s), gaussian_curvature(s), mean_curvature(s), mean_curvature_vector(s), principal_curvatures(s), christoffel(s))
end
function Base.show(io::IO, r::SurfaceReport)
    line(xs...) = print(io, "\n  ", xs...)
    print(io, r.surface)
    results = (r.first..., r.second..., r.metric, r.area_density, r.unit_normal, r.second_form, r.shape_operator,
        r.gaussian_curvature, r.mean_curvature, r.mean_curvature_vector)
    for q in results
        line(q.name, " = ", show_value(q.value), "   [", q.status, "]")
        isempty(q.reason) || line("    reason: ", q.reason)
    end
    foreach(line, principal_lines(r.principal_curvatures))
    foreach(line, entry_lines(r.christoffel))
    ks = unique(text, Condition[k for q in results for k in q.conditions])
    isempty(ks) || line("conditions. The derivatives and g need only those of the kind input and derivative.")
    show_conditions(io, ks)
end
