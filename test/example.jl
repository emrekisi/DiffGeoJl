include("setup.jl")

include("script_setup.jl")

"Statements that each script prints, in this order."
const PRINTED = (
"curves.jl" => (
    "speed = R*(1 + 3*u^2)   [valid_on_domain]", "curvature = 1/R   [valid_on_domain]",
    "arc coordinate from u = 1 to -1: -8   [valid]", "arc length from u = 1 to -1: 4*R   [valid]",
    "arc length from u = -1 to 1: 4*R   [valid]", "[explicit]", "|beta'(s)| = 1 [proved]", "speed = 1   [valid_on_domain]",
    "third derivative = (a*sin(t), -a*cos(t), 0)", "curvature = a/(a^2 + b^2)", "torsion = -b/(a^2 + b^2)",
    "T x N = B                       proved", "torsion = b/(a^2 + b^2)",
    "reversed   T = (0, -3/5, -4/5)", "curvature 3/25, torsion -4/25", "reflected  T = (0, 3/5, -4/5)", "curvature 3/25, torsion 4/25",
    "curvature = 6/25/(1 + t^2)^2", "torsion = -8/25/(1 + t^2)^2", "arc length from t = 2 to -1: 30   [valid]",
    "tangent   valid, (1, 0, 0)", "normal    undefined", "curvature valid, 0",
    "arc length from t = -1 to 1: -2/27*(8 - 13*sqrt(13))   [valid]", "not_available", "on (0, inf): implicit",
    "arc length from t = 0 to 1: no value   [undefined]", "arc length from t = 0 to 1/4: 1/4   [valid]", "t in (-inf, 1/3)",
    "integral of sqrt(1 + 9*xi^4) for xi from 0 to 1   [valid]", "lower = 1.54786565468", "upper = 1.54786565468",
    "[implicit]", "t = 2   [exact]", "[enclosed]", "valid, (-2, 12, 56/3)"),
"surfaces.jl" => (
    "X_v = (-R*sin(u)*sin(v), R*cos(v)*sin(u), 0)   [valid_on_domain]", "g = [R^2, 0; 0, R^2*sin(u)^2]   [valid_on_domain]",
    "area density = R^2*sin(u)   [valid_on_domain]", "N = (cos(v)*sin(u), sin(u)*sin(v), cos(u))   [valid_on_domain]",
    "S = [-1/R, 0; 0, -1/R]   [valid_on_domain]", "Gaussian curvature = 1/R^2   [valid_on_domain]", "mean curvature = -1/R   [valid_on_domain]",
    "multiplicity: repeated, every tangent direction is principal", "Gamma^2_12 = Gamma^2_21 = cos(u)/sin(u)",
    "g S = h                           proved", "K from the metric alone           proved", "N = X/R: true",
    "second_form\n  ordered    h = [-R, 0; 0, -R*sin(u)^2]\n  reversed   h = [R, 0; 0, R*sin(u)^2]",
    "ordered    S = [-1/R, 0; 0, -1/R]\n  reversed   S = [1/R, 0; 0, 1/R]",
    "ordered    mean curvature = -1/R\n  reversed   mean curvature = 1/R",
    "ordered    Gaussian curvature = 1/R^2\n  reversed   Gaussian curvature = 1/R^2",
    "ordered    H N = (-cos(v)*sin(u)/R, -sin(u)*sin(v)/R, -cos(u)/R)\n  reversed   H N = (-cos(v)*sin(u)/R, -sin(u)*sin(v)/R, -cos(u)/R)",
    "area density = R^2*abs(sin(u))   [conditional]", "sin(u) != 0 [contradicted, operation] fails at u = 0",
    "Gaussian curvature = 1/R^2   [conditional]", "area density = R^2*sin(u)   [valid_on_domain]",
    "-> valid, 1/4", "Gaussian curvature = 1/4   [valid_on_domain]", "-> valid, 8", "-> valid, (-1/2, -1)",
    "u = 0*pi/3:  outside_domain, missing", "u = 1*pi/3:  valid, 3.46410161513775", "u = 3*pi/3:  outside_domain, missing",
    "-> exact: rank_deficient (point outside the declared domain)", "-> outside_domain", "-> exact: rank_two (point outside the declared domain)",
    "Gaussian curvature = 1/R^2   [valid_on_domain]", "N = (x/R, y/R, sqrt(R^2 - x^2 - y^2)/R)   [valid_on_domain]",
    "K at (x, y) = (0, 0):  valid, 1/R^2", "K at (x, y) = (R, 0):  outside_domain", "K at (x, y) = (3*R/4, 3*R/4):  outside_domain",
    "Gamma^1_22 = -cos(u)*sin(u)", "convention: from the metric alone, by the Gauss formula",
    "Jacobian [1, 1; 0, 1], determinant 1", "S = [-1/R, -1/R; 0, 0]", "S(w) = (0, 0)", "S(w) = (-1/R^2, 0)",
    "k1 = 0, direction (1, -1)", "k2 = -1/R, direction (1, 0)", "Gaussian curvature = -4/(1 + 4*u^2 + 4*v^2)^2   [valid_on_domain]",
    "equivalent(mean_curvature(saddle), 0)\n  -> false", "valid, k1 = 2, k2 = -2, distinct", "k = 2: direction (0, 1)", "k = -2: direction (1, 0)",
    "k1 = 1/sqrt(1 + u^2 + v^2), direction (v, -u)", "undecided, the directions hold where k1 != k2",
    "the directions need u^2 + v^2 != 0 [contradicted] fails at u = 0, v = 0", "valid, k1 = k2 = 1, repeated", "k = 1: every tangent direction",
    "e = 0\n  exact: rank_deficient", "exact: rank_two (point inside the declared domain); floating point: resolved_rank_two",
    "e = 1/1000000000000000000\n  exact: rank_two (point inside the declared domain); floating point: unresolved",
    "Gamma^2_11 = 2*a", "Gaussian curvature = 0   [valid_on_domain]", "g = [1, 0; 0, 1]   [conditional]",
    "undefined (requires u != 0, denominator of u/u)"),
"equations.jl" => (
    "if a != 0: y(t) = y0*exp(a*t) + b*(exp(a*t) - 1)/a   [verified]", "if a = 0: y(t) = y0 + b*t   [verified]",
    "y(t) = 1/2*(1 + 3*exp(-2*t))   [verified]", "Exact solution of y' = 0*y + 1, y(0) = 2   [verified]\n         y(t) = 2 + t   [verified]",
    "-> valid, 5", "-> undecided (a = 0 or not)", "in Float64 for a = 1e-18:  0.0",
    "a = 1/1000000000000000000    y(1) = 1.0   valid", "a = 0                        y(1) = 1.0   valid", "a = -1/1000000000000000000   y(1) = 1.0   valid",
    "Exact solution of y' = y^2, y(0) = 1   [unsupported]", "its derivative with respect to y is 2*y",
    "1 - t != 0 [contradicted, input] fails at t = 1", "Solution check for t in (-inf, 1)   [verified]",
    "residual zero for 2 of 2 equations", "d/dt of p^2 + q^2 = 0   [valid_on_domain]", "p' = q: residual -2*sin(t)   [nonzero]", "reason: a residual is not zero",
    "u'' - cos(u)*sin(u)*v'^2 = 0", "v'' + 2*cos(u)/sin(u)*u'*v' = 0", "d/dt of du^2 + sin(u)^2*dv^2 = 0", "d/dt of sin(u)^2*dv = 0",
    "Solution check for t in [0, pi/2]   [verified]", "Solution check for t in [0, pi/2]   [refuted]", "residual -1/4*sqrt(3)   [nonzero]",
    "note: a geodesic only if the initial velocity (c/R, d) is not zero", "Solution check for t in (-inf, inf)   [verified]\n         u(t) = u0 + c/R*t",
    "note: the initial velocity is zero. The solution is a constant point",
    "v(t) = d*t - a*b^2*t^2", "residual zero for 4 of 4 initial values", "dv' = -2*a*du^2: residual 2*a*b^2   [nonzero]",
    "Solution check for t in [0, pi]   [verified]", "Solution check for t in [0, 2*pi]   [conditional]", "[contradicted, domain] fails at t = 2*pi",
    "(u = 0 must lie in (0, pi))", "(v = 2*pi must lie in (0, 2*pi))"),
"samples.jl" => (
    "8 of 8 nodes valid, 6 of 7 edges connected", "excluded between t = -99/700 and 99/700, requires t != 0", "8 of 9 nodes valid, 6 of 8 edges connected",
    "N: 80 of 81 nodes valid, 78 of 80 edges connected", "excluded between t = -1/40 and 1/40, requires t != 0", "torsion: 80 of 81 nodes valid, 78 of 80 edges connected, constant 0",
    "t = 0:  curvature 0.0 [valid],  normal missing [undefined, requires t != 0]",
    "K = 1/4,  H = -1/2   N along X_u x X_v", "colours: Gaussian curvature K = 1/4 (constant)", "at 1681 nodes below 1e-14: true", "K = 1/4,  H = 1/2    N along X_v x X_u (reversed)",
    "1600 of 1600 cells connected, from -4 to -0.0493827", "K: Gaussian curvature K, sequential scale on [-4, -0.0493827]", "H: mean curvature H, N along X_u x X_v, diverging scale on [-0.384874, 0.384874]",
    "45 of 81 nodes valid, 32 of 64 cells connected", "32 cells excluded, requires x^2 + y^2 < 4", "  xxxxxxxx\n  xx++++xx\n  x++++++x",
    "same first fundamental form as Surface patch (2*u, v, 0), u in (-pi/4, 7*pi/4), v in (-inf, inf), N along X_u x X_v: true",
    "same first fundamental form as Surface patch (u, v, 0), u in (-pi/4, 7*pi/4), v in (-inf, inf), N along X_u x X_v: false",
    "400 of 400 cells drawn", "16 arrows: unit normal N along X_u x X_v, drawn at 1/5 of the true length", "statuses of the first line of nodes:  vvvvvvvvvvvvvvvvvvvvv",
    "ProblemError: an image of a figure in space needs GLMakie. Load it first with `import GLMakie`"))

@testset "$name" for (name, lines) in PRINTED
    check_script(name, lines)
end
