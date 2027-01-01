"""
    M0Trial

Experimental feasibility trial (milestone M0). Exact local geometry of curves and
surface patches in Euclidean three-space, with every restriction kept next to
the formula it belongs to. The API may change.

Data flow: input tree (`Ex`) -> input conditions -> Symbolics.jl derivatives
-> operation conditions -> exact normal form -> `Quantity`.
"""
module M0Trial

using LinearAlgebra: dot, cross
import Symbolics
import SymbolicUtils
import MultivariatePolynomials as MP
import DynamicPolynomials as DP
import TOML
using PrecompileTools: @compile_workload

const SCHEMA = "diffgeojl-m0/1"
const RULES_VERSION = "m0-rules/2"
"""
The version in `m0/Project.toml`, as archives and records name it. DiffGeoJl includes these source
files, and there `pkgversion` would give the version of DiffGeoJl.
"""
const PROTOTYPE_VERSION = VersionNumber(TOML.parsefile(joinpath(@__DIR__, "..", "Project.toml"))["version"])
include_dependency("../Project.toml")

include("expr.jl")
include("parser.jl")
include("enclosure.jl")
include("normal.jl")
include("signs.jl")
include("problem.jl")
include("backend.jl")
include("geometry.jl")
include("evaluate.jl")
include("archive.jl")

export Ex, var, num, PI, parse_expression, parse_relation, text,
    Relation, Interval, open_interval, closed_interval, real_line,
    curve, surface, Problem, Limits,
    ProblemError, LimitError, ParseError, BackendError, UndefinedExpression,
    Quantity, Condition, compute, speed, curvature, torsion, metric,
    area_density, gaussian_curvature, christoffel,
    equivalent, evaluate_at, rank_at, sample, connected_edges,
    evaluate_float, float_reference_error,
    load_request, run_request, save_archive, replay, compare_responses, respond

# Compile the common paths once at installation, which shortens the first call.
@compile_workload begin
    let u = var(:u), v = var(:v), a = var(:a), line = real_line()
        c = curve([a * cos(u + u^3), a * sin(u), u / u], :u => open_interval(-1, 1);
            constants=[:a], assumptions=[Relation(a, :>, 0)])
        respond(Request("", c, ["speed", "curvature", "torsion"]; constants=(:a => 2,), points=[(0,), (1 // 2,), (1 // 3,)]))
        s = surface([u, v, sqrt(a^2 - u^2 - v^2)], :u => line, :v => line; constants=[:a],
            assumptions=[Relation(a, :>, 0)], joint=[Relation(u^2 + v^2, :<, a^2)])
        r = Request("", s, ["metric", "area_density", "gaussian_curvature", "christoffel"]; constants=(:a => 2,), points=[(0, 1)])
        d = run_request(r)
        rank_at(s, :u => 0, :v => 0, :a => 1; T=Float64)
        io = IOBuffer(); TOML.print(io, d; sorted=true)
        read_request(TOML.parse(String(take!(io)))["request"])
    end
end

end
