include("setup.jl")

"Printed output of a script, run in a module of its own."
function printed(path)
    mktemp() do file, io
        redirect_stdout(() -> Base.include(Module(:Example), path), io)
        flush(io)
        read(file, String)
    end
end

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
    "undefined (requires u != 0, denominator of u/u)"))

@testset "$name" for (name, lines) in PRINTED
    out = printed(joinpath(@__DIR__, "..", "examples", name)); place = 1
    for line in lines
        r = findnext(line, out, place)
        @test r !== nothing
        r === nothing ? println("missing: ", line) : (place = last(r) + 1)
    end
end
