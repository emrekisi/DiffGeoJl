"""
    DiffGeoJl

Exact differential geometry of parametrized curves in the Euclidean plane and in
Euclidean three-space (milestone M1), of parametrized surface patches in
Euclidean three-space (milestone M2), explicit first-order systems with the
geodesic equations of a patch (milestone M3), and figures from checked samples
(milestone M4). Every result keeps the domain and the hypotheses it needs. The
module name and the API are provisional.

The expression trees, conditions and sign rules come from the M0 prototype. Its
source files in `m0/src` are part of this package, as the module
`DiffGeoJl.M0Trial`. The other files add moving frames, arc length, changes of
parameter, both fundamental forms, the shape operator, principal curvatures, the
Christoffel symbols, initial value problems and the check of their solutions.

Everything above is exact and needs no numerical solver. `numerical_solution`
integrates a system on request. It works after a package such as
OrdinaryDiffEqTsit5 has been loaded, through an extension of this package.

Samples for figures, with their validity, need no graphics package either.
`save_figure` and `show_figure` work after GLMakie or CairoMakie has been loaded.

Formulas follow M. P. do Carmo, Differential Geometry of Curves and Surfaces,
revised and updated 2nd ed., Dover, 2016, ISBN 978-0-486-80699-0. Each operation
gives its location. The guides are `M1.md` for curves, `M2.md` for surfaces,
`M3.md` for differential equations and `M4.md` for figures.
"""
module DiffGeoJl

import MultivariatePolynomials as MP
using PrecompileTools: @compile_workload

# The prototype in `m0/` is also a package of its own. It is not registered, and Julia cannot find such a
# dependency when this package is added from a Git revision. Therefore its files are included here.
include("../m0/src/M0Trial.jl")
import .M0Trial as M0
import .M0Trial: text, speed, curvature, torsion, metric, area_density, gaussian_curvature, christoffel, rank_at
using .M0Trial: Ex, var, num, PI, Relation, Interval, open_interval, closed_interval, real_line,
    parse_expression, parse_relation, connected_edges, Limits, Problem, Quantity,
    Condition, Requirement, PointResult, ProblemError, LimitError, ParseError, BackendError,
    UndefinedExpression, Enclosure, RankReport
using .M0Trial: Q, Ctx, Poly, Rat, POS, NEG, ZERO, ANY, substitute, variables, poly_ex, holds,
    input_conditions, derivative_conditions, derivative_ex, enclose, terms_of, monomial_powers,
    isconst, constval, brief, rational_value, because

include("names.jl")
include("divisors.jl")
include("algebra.jl")
include("curves.jl")
include("realline.jl")
include("frame.jl")
include("rewriting.jl")
include("primitives.jl")
include("arclength.jl")
include("bounds.jl")
include("parameters.jl")
include("unitspeed.jl")
include("patchsigns.jl")
include("surfaces.jl")
include("forms.jl")
include("principal.jl")
include("charts.jl")
include("systems.jl")
include("scalar.jl")
include("geodesics.jl")
include("trajectories.jl")
include("samples.jl")
include("figures.jl")

export Ex, var, num, PI, text, parse_expression, parse_relation, Relation, Interval,
    open_interval, closed_interval, real_line, Quantity, Condition, PointResult,
    ProblemError, LimitError, ParseError, BackendError, UndefinedExpression,
    Curve, curve, parameter, domain, coordinates, specialize, restrict, reflect,
    VectorQuantity, VectorResult, velocity, acceleration, third_derivative,
    speed, curvature, torsion, tangent, principal_normal, binormal,
    FrenetFrame, frenet_frame, frame_identities, CurveReport, curve_report,
    FormalIntegral, ArcCoordinate, ArcValue, arc_coordinate, arc_length, length_bounds,
    ParameterChange, reparametrize, reverse_orientation,
    ArcLengthParametrization, arc_length_parametrization, InverseValue, parameter_at,
    evaluate_at, equivalent, sample, connected_edges,
    Surface, surface, parameters, reverse_normal, ArrayQuantity, ArrayResult,
    partial_derivative, differential, metric, area_density, unit_normal, TangentPlane, tangent_plane,
    rank_at, RankReport, second_form, shape_operator, normal_curvature, gaussian_curvature,
    mean_curvature, mean_curvature_vector, PrincipalCurvatures, PrincipalSpace, PrincipalPoint,
    principal_curvatures, christoffel, ChartChange, surface_identities, SurfaceReport, surface_report,
    FirstOrderSystem, first_order_system, unknowns, rates, derivative_along, InitialValueProblem, initial_value_problem,
    SolutionCheck, Residual, check_solution, ExactSolution, SolutionBranch, exact_solution,
    GeodesicEquations, geodesic_equations, geodesic_problem, squared_speed,
    numerical_solution, NumericalSolution, TrajectoryPoint, TrajectorySample, DomainExit, DomainBoundary, SolverReport,
    evaluate_along, compare_along, TrajectoryComparison,
    SampledQuantity, SampleGrid, sample_grid, bounds, isometric, ColorScale, color_at,
    patch_layer, path_layer, arrow_layer, frame_layers, point_layer, FigureDescription, space_figure, plane_figure, side_by_side,
    figure_record, draw_figure, save_figure, show_figure

# Compile the common paths once at installation, which shortens the first call.
@compile_workload begin
    let t = var(:t), a = var(:a)
        c = curve([a * cos(t), a * sin(t), t], :t => real_line(); constants=[:a], assumptions=[Relation(a, :>, 0)])
        io = IOBuffer(); print(io, curve_report(c))
        frame_identities(frenet_frame(c))
        d = curve([t, t^3], :t => real_line())
        evaluate_at(frenet_frame(d), :t => 0)
        length_bounds(arc_length(d, 0, 1); tolerance=1 // 100)
        e = reparametrize(c, t + t^3, :t => real_line()).curve
        q = arc_length_parametrization(e, 1)
        print(io, arc_length(e, 1, -1), arc_coordinate(d, 0), q)
        parameter_at(q, -8, :a => 1)
        parameter_at(arc_length_parametrization(d, 0), 1; tolerance=1 // 100)
    end
    let u = var(:u), v = var(:v), R = var(:R), i = open_interval(0, 2PI)
        p = surface([R * sin(u) * cos(v), R * sin(u) * sin(v), R * cos(u)], :u => open_interval(0, PI), :v => i;
            constants=[:R], assumptions=[Relation(R, :>, 0)])
        io = IOBuffer(); print(io, p, surface_report(p), gaussian_curvature(p; method=:metric))
        q = surface([u, v, v^2 - u^2], :u => real_line(), :v => real_line())
        k = principal_curvatures(q); x = (:u => 1, :v => 2)
        print(io, k, evaluate_at(k, x...), evaluate_at(shape_operator(q), x...), rank_at(q, x...), tangent_plane(q))
        equivalent(normal_curvature(q, (1, 0)), 0)
        print(io, reparametrize(p, (v, u), :v => open_interval(0, PI), :u => i; normal=:kept))
    end
    let t = var(:t), y = var(:y), a = var(:a), b = var(:b), u = var(:u), v = var(:v), i = real_line()
        q = initial_value_problem(first_order_system([a * y + b], :t => i, :y => i; constants=[:a, :b]), :t => 0, :y => 2)
        r = exact_solution(q); io = IOBuffer(); print(io, q, r, evaluate_at(r, :t => 1, :a => 0, :b => 3))
        sample(r, [0, 1]; constants=(:a => 1 // 10^18, :b => 1))
        s = surface([sin(u) * cos(v), sin(u) * sin(v), cos(u)], :u => open_interval(0, PI), :v => open_interval(0, 2PI))
        e = geodesic_equations(s); z = geodesic_problem(e, (0, 1), :u => PI / 2, :v => PI)
        print(io, e, z, derivative_along(e.system, squared_speed(e)), check_solution(z, :u => PI / 2, :v => PI + t))
        integration_plan(z, 1, (1,), Float64)
    end
    let u = var(:u), v = var(:v), t = var(:t), i = closed_interval(-1, 1)
        s = surface([u, v, v^2 - u^2], :u => real_line(), :v => real_line()); c = curve([t, t^3], :t => i)
        g = sample_grid(s, :u => i, :v => i, :K => gaussian_curvature(s), :N => unit_normal(s); nodes=(5, 5)); h = sample_grid(c, frenet_frame(c); nodes=8)
        f = side_by_side(space_figure(patch_layer(g; color=:K), arrow_layer(g, :N)), plane_figure(path_layer(h), frame_layers(h, (:T, :N))))
        io = IOBuffer(); print(io, g, h, f); figure_record(f)
    end
end

end
