# Geodesic equations of a surface patch in an affine parameter.
#
# Source: do Carmo, §4-4, Equation (4), p. 257 for the equations
#
#   u'' + Gamma^1_11 u'^2 + 2 Gamma^1_12 u' v' + Gamma^1_22 v'^2 = 0,
#   v'' + Gamma^2_11 u'^2 + 2 Gamma^2_12 u' v' + Gamma^2_22 v'^2 = 0,
#
# and §4-7, Equations (1) and (2), pp. 302-303 for the reduction to a first-order system. The
# right sides are not written out in §4-7. They are derived here from Equation (4) with
# du = u' and dv = v'. The factor 2 counts Gamma^k_12 and Gamma^k_21. Proposition 5, p. 257
# gives a geodesic for a short time only, and only for a nonzero initial velocity.

"""
The geodesic equations of a patch, as [`geodesic_equations`](@ref) returns them. `system` is
the first-order system for the coordinates and their derivatives. `connection` holds the
Christoffel symbols, and `conditions` lists where they exist. The domain of `system`
excludes the points where an open condition fails.
"""
struct GeodesicEquations
    surface::Surface
    connection::ArrayQuantity{3}
    system::FirstOrderSystem
    status::Symbol
    conditions::Tuple{Vararg{Condition}}
end

"""
    geodesic_equations(s::Surface; parameter=:t, velocity=(:du, :dv))

The equations q_k'' + sum Gamma^k_ij q_i' q_j' = 0 for the coordinates of a geodesic in an
affine parameter (do Carmo, §4-4, Equation (4), p. 257), from [`christoffel`](@ref).

`parameter` names the affine parameter and `velocity` the derivatives of the two coordinates.
The default names are the coordinates with a leading `d`. The names must differ from those of
the patch. No solver is involved.
"""
function geodesic_equations(s::Surface; parameter::Symbol=:t, velocity=Symbol.(:d, s.problem.parameters))
    p = s.problem; G = christoffel(s)
    G.value === nothing && throw(ProblemError("the patch has no Christoffel symbols: $(G.reason)"))
    t, (du, dv) = parameter, velocity; taken = (p.parameters..., p.constants...)
    for (name, word) in ((t, "parameter=:s"), (du, "velocity=(:p, :q)"), (dv, "velocity=(:p, :q)"))
        name in taken && throw(ProblemError("the name '$name' is used by the patch. Choose another one, for example $word"))
    end
    # An open condition of the symbols restricts the domain, as `assuming` does for a curve.
    ops = Dict(:nonzero => :!=, :positive => :>, :nonnegative => :>=)
    open = Relation[Relation(k.reduced, ops[k.requirement.relation], 0) for k in G.conditions if !holds(k)]
    fixed(r) = isdisjoint(variables(r.lhs), p.parameters)
    rate(k) = quadratic(p.ctx, [-G.value[k, 1, 1], -2 * G.value[k, 1, 2], -G.value[k, 2, 2]], var(du), var(dv))
    line = real_line()
    system = first_order_system([var(du), var(dv), rate(1), rate(2)], t => line, (v => i for (v, i) in zip(p.parameters, p.domain))...,
        du => line, dv => line; constants=p.constants, assumptions=(p.assumptions..., filter(fixed, open)...),
        joint=(p.joint..., filter(!fixed, open)...), limits=WIDE)
    GeodesicEquations(s, G, system, G.status, G.conditions)
end
"`a x^2 + b x y + c y^2` without the terms whose coefficient is zero, added to `start`."
function quadratic(c::Ctx, coefficients, x::Ex, y::Ex, start::Union{Nothing,Ex}=nothing)::Ex
    out = start
    for (k, factors_) in zip(coefficients, ((x^2,), (x, y), (y^2,)))
        k = readable(c, k)
        k == num(0) && continue
        minus = M0.starts_negative(k) && out !== nothing
        minus && (k = readable(c, -k))
        m = foldl(*, factors_)
        term = k == num(1) ? m : k == num(-1) ? -m : foldl(*, factors_; init=k)
        out = out === nothing ? term : minus ? out - term : out + term
    end
    out === nothing ? num(0) : out
end

parameter(e::GeodesicEquations) = parameter(e.system)
unknowns(e::GeodesicEquations) = unknowns(e.system)
domain(e::GeodesicEquations) = domain(e.system)
rates(e::GeodesicEquations) = rates(e.system)

"The two equations of second order as text, with primes for the derivatives."
function second_order_text(e::GeodesicEquations)
    names = e.surface.problem.parameters; G = e.connection.value; c = e.surface.problem.ctx
    first_, second_ = var.(Symbol.(names, "'"))
    map(1:2) do k
        text(quadratic(c, [G[k, 1, 1], 2 * G[k, 1, 2], G[k, 2, 2]], first_, second_, var(Symbol(names[k], "''")))) * " = 0"
    end
end
function Base.show(io::IO, e::GeodesicEquations)
    print(io, "Geodesic equations, affine parameter ", parameter(e), "   [", e.status, "]")
    for line in second_order_text(e); print(io, "\n    ", line); end
    print(io, "\n    first-order system ", equations_text(e.system))
    show_hypotheses(io, e.system.problem)
    show_conditions(io, e.conditions)
end

"""
    squared_speed(e::GeodesicEquations)

The expression E du^2 + 2 F du dv + G dv^2 in the names of the first-order system. It is
constant along every geodesic in an affine parameter (do Carmo, §4-4, p. 248), which
[`derivative_along`](@ref) proves for a given patch.
"""
function squared_speed(e::GeodesicEquations)
    i = first_order(e.surface.problem); _, _, du, dv = unknowns(e)
    quadratic(e.surface.problem.ctx, [i.E, 2 * i.F, i.G], var(du), var(dv))
end

"""
    geodesic_problem(s::Surface, w, u => u0, v => v0; start=0, parameter, velocity, constants, assumptions)
    geodesic_problem(e::GeodesicEquations, w, u => u0, v => v0; start=0, constants, assumptions)

The initial value problem for the geodesic through the point with the coordinates `u0` and
`v0` whose initial velocity is `w[1]*X_u + w[2]*X_v`. The components of `w` refer to the
coordinate basis, not to arc length. Constants that occur in the data only are declared with
`constants` and `assumptions`.

The result is an [`InitialValueProblem`](@ref). Use [`check_solution`](@ref) for a proposed
solution and [`numerical_solution`](@ref) for a numerical one. A zero velocity is accepted.
The solution is then a constant point, which do Carmo does not call a geodesic. Nothing is
claimed about shortest paths.
"""
function geodesic_problem(e::GeodesicEquations, w, data::Pair...; start=0, constants=Symbol[], assumptions=Relation[])
    p = e.surface.problem; xs = Any[x for x in w]
    length(xs) == 2 || throw(ProblemError("a coordinate velocity has two components"))
    Set(Symbol.(first.(data))) == Set(p.parameters) && length(data) == 2 ||
        throw(ProblemError("a geodesic starts at a value for each of $(join(p.parameters, " and "))"))
    at = Dict{Symbol,Ex}(Symbol(v) => Ex(x) for (v, x) in data)
    ws = Ex[M0.check_size(Ex(x), M0.LIMITS) for x in xs]
    foreach(x -> only_names(x, (p.parameters..., p.constants..., constants...), "the initial velocity"), ws)
    _, _, du, dv = unknowns(e)
    initial_value_problem(e.system, parameter(e) => start, at..., du => substitute(ws[1], at), dv => substitute(ws[2], at);
        constants, assumptions, kind=:geodesic)
end
geodesic_problem(s::Surface, w, data::Pair...; start=0, constants=Symbol[], assumptions=Relation[], kw...) =
    geodesic_problem(geodesic_equations(s; kw...), w, data...; start, constants, assumptions)
