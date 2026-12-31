# Changes of parameter. For x(t) on I and a map t = f(u) on J the new curve is
# x(f(u)). It has the same trace orientation where f' > 0 and the opposite one
# where f' < 0. The change is regular if f is differentiable, f' has no zero and
# f(J) lies in the domain of x. Restrictions are carried to the new parameter by
# composition of the written expressions, so a hole of x stays a hole.
#
# Source: do Carmo, §1-3, p. 7 for the change of orientation x(-s) and §1-5,
# p. 22, Remark 2 for the reparametrization by arc length. The definition for a
# general map is the usual one and is stated here for this package.

"""
Result of a change of parameter. `curve` is the curve in the new parameter and
`map` gives the old parameter as a function of the new one.

`status` is `:valid_on_domain` if the change is proved regular on the whole new
interval with respect to the original interval and joint constraints. The
coordinates of `curve` can still have holes inherited from `original`.
Otherwise the change is `:conditional`. The open conditions are listed and
imposed on `curve`, whose domain excludes the points where they fail. `orientation` is `:preserved`, `:reversed`, or `:undecided` if the sign of
the derivative depends on a constant or differs between parts of the domain.
"""
struct ParameterChange
    original::Curve
    map::Ex
    derivative::Ex
    orientation::Symbol
    status::Symbol
    curve::Curve
    conditions::Tuple{Vararg{Condition}}
end
function Base.show(io::IO, r::ParameterChange)
    old, new = parameter(r.original), parameter(r.curve)
    print(io, "Change of parameter ", old, old === new ? " (old) = " : " = ", r.map, "   [", r.status, "], orientation ", r.orientation,
        "\n    derivative ", r.derivative, "\n    ", r.curve)
    show_conditions(io, r.conditions)
end

"""
    reparametrize(c, f, u => interval; constants, assumptions)

The curve x(f(u)) for the change of parameter t = f(u) on `interval`. New
constants of `f` are declared with `constants` and `assumptions`.

The conditions are that `f` is defined and differentiable, that its derivative
has no zero and that its values lie in the domain of the curve. A map that
violates one of them everywhere raises `ProblemError`.
"""
function reparametrize(c::Curve, f, d::Pair{Symbol,Interval}; constants=Symbol[], assumptions=Relation[])
    p = c.problem; t = only(p.parameters); u, J = d
    f = Ex(f)
    names = (p.constants..., constants...); given = (p.assumptions..., assumptions...)
    issubset(variables(f), (u, names...)) ||
        throw(ProblemError("the map may use the new parameter '$u' and declared constants only"))
    line = statement(:curve, [u], [f, num(0), num(0)], [J]; constants=names, assumptions=given, limits=WIDE)
    pull(e) = substitute(e, Dict(t => f))
    slope_ = try simplify_ex(line.ctx, local_trees(line, 1).x1[1]) catch e
        e isa UndefinedExpression || rethrow()
        throw(ProblemError("the map $(brief(text(f))) is undefined: $(e.msg)"))
    end
    inside = vcat(interval_requirements(p, f), Requirement[at_value(r, t, f) for r in joint_requirements(p)])
    ks = decide_all(line, vcat(curve_requirements(line),
        Requirement(:nonzero, slope_, :operation, true, "derivative of the map"), inside))
    k = findfirst(k -> k.everywhere, ks)
    k === nothing || throw(ProblemError("the change of parameter is nowhere regular: $(describe(ks[k], u))"))
    new = statement(:curve, [u], pull.(p.components), [J]; constants=names, assumptions=given,
        torsion=p.torsion, limits=WIDE)
    s = strong_sign(assuming(line, ks), slope_)[1]
    ParameterChange(c, f, slope_, s == POS ? :preserved : s == NEG ? :reversed : :undecided,
        all(holds, ks) ? :valid_on_domain : :conditional, Curve(assuming(new, ks), c.dimension), Tuple(ks))
end
"""
    reverse_orientation(c; parameter)

The curve traversed backwards, x(-u) on the reflected interval (do Carmo, §1-3,
p. 7). The name of the parameter is kept unless another one is given. T and B
change sign at corresponding points, N, the curvature and the torsion do not.
Compare [`reflect`](@ref), which reflects the ambient space.
"""
function reverse_orientation(c::Curve; parameter::Symbol=parameter(c))
    i = domain(c); back(x) = x === nothing ? nothing : -x
    reparametrize(c, -var(parameter), parameter => Interval(back(i.hi), back(i.lo), i.hi_open, i.lo_open))
end
