"""
    DiffGeoJlEngine

The calculations behind the local web calculator of DiffGeoJl (milestone M5). A request is data: its
formulas are texts in the grammar of the package. [`calculate`](@ref) returns a record, also data,
with the interpretation of the request, exact results with their conditions, sampled tables,
figures and the environment. [`replay`](@ref) computes the request of a saved record again and
compares the results.

The module contains no geometry of its own. Every formula, condition and number comes from
DiffGeoJl and from the solvers of OrdinaryDiffEq.
"""
module DiffGeoJlEngine

import DiffGeoJl, DiffGeoJl.M0Trial as M0
import DiffGeoJl: curvature, torsion, speed, metric
using DiffGeoJl: Curve, Surface, InitialValueProblem, Quantity, VectorQuantity, ArrayQuantity, PrincipalCurvatures, FrenetFrame, SampleGrid, FigureDescription,
    PatchLayer, PathLayer, ArrowLayer, PointLayer, Panel, NumericalSolution, SolutionCheck, ExactSolution, GeodesicEquations, FormalIntegral, ArcCoordinate, ArcValue,
    curve, surface, first_order_system, initial_value_problem, Ex, Relation, Interval, num, var, text, parse_expression, parse_relation, closed_interval,
    ProblemError, LimitError, ParseError, BackendError, UndefinedExpression, evaluate_at, sample_grid
using DiffGeoJl.M0Trial: Problem, Condition, Requirement, variables, brief, holds, substitute, isconst
using OrdinaryDiffEqTsit5: Tsit5
using OrdinaryDiffEqVerner: Vern9
using PrecompileTools: @compile_workload

include("records.jl")
include("archive.jl")
include("export.jl")
include("typeset.jl")
include("requests.jl")
include("describe.jl")
include("figures.jl")
include("environment.jl")
include("calculate.jl")
include("replay.jl")
include("worker.jl")
__init__() = (LOADED[] = nothing)                 # what the precompilation saw is not kept

# The calculator starts several processes. What they need is compiled once, with small versions of
# some presets, so that a new process answers within seconds.
const PRESETS = joinpath(dirname(@__DIR__), "..", "presets")
@compile_workload begin
    for (name, nodes) in (("sphere", 4), ("cylinder", 4), ("helix", 5), ("removed-point", 4), ("linear", 0), ("oscillator", 0))
        path = joinpath(PRESETS, "$name.json"); isfile(path) || continue
        d = read_json(read(path); most=LIMITS.request_bytes); nodes > 0 && (d["figure"]["nodes"] = Any[nodes for _ in d["parameters"]])
        out = IOBuffer(); answer(Data("id" => 1, "task" => "calculate"), codeunits(write_json(d)), out); answer(Data("id" => 1, "task" => "review"), codeunits(write_json(d)), out)
        name == "helix" && replay(write_zip(archive_files(calculate(d))))
    end
end

end
