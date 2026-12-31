# Numerical integration on request.
#
# This file prepares the calculation, watches the domain and assembles the result. The steps
# themselves come from a solver that a package extension provides through the functions
# `solver_name`, `start_solver`, `solver_step!`, `solver_point` and `solver_counts`. Without
# such a solver everything else in the package works, and a request ends with an error.
#
# The declared domain and the set where the right sides may be evaluated are kept apart.
#
#   regular boundary    The equations continue smoothly beyond it. A step may cross it, and the
#                       crossing is located afterwards by integrating again from the last state
#                       inside.
#   protected boundary  No such continuation is proved. The right sides are never evaluated on
#                       it or beyond it. A trial step that would need such a point is refused
#                       and repeated with a smaller step size.

# ---- evaluation in floating-point numbers ----
"""
A list of expressions prepared for repeated evaluation in the type `T`. Equal parts are
evaluated once. Constant parts are rounded once, from a narrow enclosure.
"""
struct Program{T<:AbstractFloat}
    registers::Vector{T}                # the variables, then constants and results
    code::Vector{NTuple{4,Int}}         # operation, result, operand, second operand or exponent
    outputs::Vector{Int}
end
const OPERATIONS = (:+, :-, :*, :/, :neg, :^, :sin, :cos, :tan, :sqrt, :abs, :exp, :log)
function Program(::Type{T}, es, names) where {T<:AbstractFloat}
    registers = zeros(T, length(names)); code = NTuple{4,Int}[]
    place = Dict{Ex,Int}(var(v) => k for (k, v) in enumerate(names))
    fixed(e) = e.head !== :var && all(fixed, e.args)
    function put(e::Ex)
        haskey(place, e) && return place[e]
        if fixed(e)
            push!(registers, rounded(T, e))
        else
            a = put(e.args[1]); b = e.head === :^ ? M0.exponent_of(e) : length(e.args) == 2 ? put(e.args[2]) : 0
            push!(registers, zero(T)); push!(code, (findfirst(==(e.head), OPERATIONS), length(registers), a, b))
        end
        place[e] = length(registers)
    end
    outputs = Int[put(e) for e in es]
    Program{T}(registers, code, outputs)
end
"Evaluate into `out`. False if a variable or a result on the way is not finite, or a root or logarithm is not real."
function evaluate!(out, q::Program{T}, t, y)::Bool where {T}
    r = q.registers
    r[1] = t; isfinite(r[1]) || return false
    for k in eachindex(y)
        r[k+1] = y[k]; isfinite(r[k+1]) || return false
    end
    for (op, at, a, b) in q.code
        x = r[a]
        (op == 10 && x < 0 || op == 13 && x <= 0) && return false
        z::T = op == 1 ? x + r[b] : op == 2 ? x - r[b] : op == 3 ? x * r[b] : op == 4 ? x / r[b] : op == 5 ? -x : op == 6 ? x^b :
            op == 7 ? sin(x) : op == 8 ? cos(x) : op == 9 ? tan(x) : op == 10 ? sqrt(x) : op == 11 ? abs(x) : op == 12 ? exp(x) : log(x)
        isfinite(z) || return false
        r[at] = z
    end
    for k in eachindex(q.outputs)
        out[k] = r[q.outputs[k]]; isfinite(out[k]) || return false
    end
    true
end

# ---- regions ----
"A restriction written as `value > 0`, or `value >= 0` if not `strict`."
struct Barrier
    value::Ex
    strict::Bool
    text::String
end
"An interval for the independent variable and for each unknown, in numbers of type `T`, with further restrictions."
struct Region{T}
    names::Tuple{Vararg{Symbol}}
    lo::Vector{T}                       # the least number of each interval, or -Inf
    hi::Vector{T}
    ends::Vector{NTuple{2,String}}      # the relations behind them
    barriers::Vector{Barrier}
end
"The number of type `T` next to the end `e` on the inner side, or `e` itself if the interval contains it."
function inner_end(::Type{T}, e::Union{Nothing,Ex}, open::Bool, lower::Bool)::T where {T<:AbstractFloat}
    e === nothing && return lower ? T(-Inf) : T(Inf)
    inward, outward = lower ? (nextfloat, prevfloat) : (prevfloat, nextfloat)
    x = outward(outward(rounded(T, e)))
    setprecision(BigFloat, max(M0.REFERENCE_BITS, precision(T) + 64)) do
        z = enclose(e, NOWHERE)                             # a single number if `e` is a number of type T
        inside(x) = (lower ? x > z.hi : x < z.lo) || !open && z.lo == z.hi == x
        while !inside(x); x = inward(x); end
        x
    end
end
"The region of the exact `intervals`. The first one belongs to the time and ends at the numbers `times`."
function region(::Type{T}, names, intervals, barriers, times) where {T}
    ends = map(zip(names, intervals)) do (v, i)
        (i.lo === nothing ? "" : text(interval_relations(v, i)[1]), i.hi === nothing ? "" : text(interval_relations(v, i)[end]))
    end
    lo, hi = (T[inner_end(T, lower ? i.lo : i.hi, lower ? i.lo_open : i.hi_open, lower) for i in intervals] for lower in (true, false))
    lo[1], hi[1] = minmax(times...)
    Region{T}(Tuple(names), lo, hi, ends, barriers)
end
"Does a restriction hold on the whole box between `lo` and `hi`? The answer is rigorous if it is yes."
function respected(b::Barrier, names, lo::AbstractVector{T}, hi::AbstractVector{T})::Bool where {T}
    setprecision(BigFloat, max(128, precision(T) + 64)) do
        z = enclose(b.value, Dict{Symbol,Enclosure}(v => Enclosure(BigFloat(l), BigFloat(h)) for (v, l, h) in zip(names, lo, hi)))
        b.strict ? z.lo > 0 : z.lo >= 0
    end
end
const NOT_FINITE = "finite values"
"The first restriction that the point violates, as text, or nothing."
function violation(r::Region{T}, t, y)::Union{Nothing,String} where {T}
    x = T[t; y]
    all(isfinite, x) || return NOT_FINITE
    for k in eachindex(x)
        x[k] < r.lo[k] && return r.ends[k][1]
        x[k] > r.hi[k] && return r.ends[k][2]
    end
    for b in r.barriers; respected(b, r.names, x, x) || return b.text; end
    nothing
end

# ---- the boundary of the domain ----
"""
One restriction of the declared domain, as [`numerical_solution`](@ref) treats it. `kind` is
`:regular` if the equations are proved to continue smoothly beyond the boundary and
`:protected` otherwise. A restriction that is not declared, such as `y != 0` for a right side
`1/y`, is protected as well.
"""
struct DomainBoundary
    restriction::String
    kind::Symbol
end
Base.show(io::IO, b::DomainBoundary) = print(io, b.restriction, " (", b.kind, ")")

"""
Classify the ends of the domain for an integration over `segment`. Each end is moved outward,
first without a bound and then by finite amounts, while the others stay where they are. It
is regular if every condition for a continuously differentiable right side that is proved on
the domain is still proved on the larger one.

Returns the enlarged intervals and relations, the kinds, the conditions that are not proved
on the declared domain, and a function `continues`. It says whether the proved conditions
also hold on another interval of the independent variable.
"""
function examine_boundary(s::FirstOrderSystem, segment::Interval)
    p = s.problem; names = p.parameters
    needs = unique(r -> (r.relation, r.expr), Requirement[r for f in s.rates for r in (input_conditions(f)..., derivative_conditions(f, unknowns(s))...)])
    holds_on(q, r) = all(holds, decide_all(q, (r,)))
    intervals = Interval[segment; p.domain[2:end]...]; joint = Vector{Union{Nothing,Relation}}(collect(p.joint))
    statement_for(is, js) = system_statement(names, is; joint=filter(!isnothing, js), limits=WIDE)
    base = statement_for(intervals, joint)
    proved = filter(r -> holds_on(base, r), needs)
    open = filter(r -> r.necessary && !(r in proved), needs)
    fits(is, js) = isempty(proved) || within_limits(function ()
        q = try statement_for(is, js) catch e
            e isa ProblemError || rethrow(); return false
        end
        all(r -> holds_on(q, r), proved)
    end, _ -> false)
    kinds = DomainBoundary[]
    keep(relation, regular) = push!(kinds, DomainBoundary(text(relation), regular ? :regular : :protected))
    for k in 2:length(intervals), lower in (true, false)
        i = intervals[k]; e = lower ? i.lo : i.hi
        e === nothing && continue
        relation = interval_relations(names[k], p.domain[k])[lower ? 1 : end]
        width = i.lo === nothing || i.hi === nothing ? num(1) : i.hi - i.lo
        moved(m) = m === nothing ? nothing : lower ? e - m * width : e + m * width
        new = nothing
        for m in (nothing, 1, 1 // 4, 1 // 16, 1 // 64, 1 // 256, 1 // 1024)
            wide = lower ? Interval(moved(m), i.hi, true, i.hi_open) : Interval(i.lo, moved(m), i.lo_open, true)
            trial = copy(intervals); trial[k] = wide
            fits(trial, joint) && (new = trial; break)
        end
        keep(relation, new !== nothing); new === nothing || (intervals = new)
    end
    for j in eachindex(joint)
        r = joint[j]; found = false
        for m in (r.op === :!= ? (nothing,) : (nothing, 1, 1 // 4, 1 // 16, 1 // 64, 1 // 256, 1 // 1024))
            trial = copy(joint)
            trial[j] = m === nothing ? nothing : Relation(r.lhs, r.op, r.op in (:<, :<=) ? r.rhs + m : r.rhs - m)
            fits(intervals, trial) && (joint = trial; found = true; break)
        end
        keep(r, found)
    end
    for r in open; push!(kinds, DomainBoundary(M0.relation_text(r.relation, r.expr), :protected)); end
    (; intervals, joint, kinds, open, continues=wide -> fits([wide; intervals[2:end]], joint))
end

# ---- the prepared calculation ----
"Everything a solver needs, in numbers of type `T`."
struct IntegrationPlan{T<:AbstractFloat}
    problem::InitialValueProblem
    start::T
    finish::T
    state::Vector{T}
    times::Vector{Ex}
    grid::Vector{T}
    program::Program{T}                 # the right sides
    declared::Region{T}                 # the declared domain
    safe::Region{T}                     # where the right sides may be evaluated
    boundaries::Vector{DomainBoundary}
    watch::Program{T}                   # for each boundary a function that is positive inside, and its rate
end
"The exact sign that orders two values of the independent variable, or an error."
function order_of(a::Ex, b::Ex)
    s = constant_sign(b - a)
    s in (POS, NEG, ZERO) || throw(ProblemError("the order of $(text(a)) and $(text(b)) is not decided"))
    s
end
"The exact orders of neighbouring times. Only the first and the last request may repeat a time, which is then an end."
function orders_of(exact, way)
    last_ = length(exact) - 1
    map(1:last_) do k
        a, b = exact[k], exact[k+1]; o = order_of(a, b)
        o in (way, ZERO) || throw(ProblemError("the requested times must run from $(text(exact[1])) to $(text(exact[end])). $(text(a)) and $(text(b)) do not"))
        o == way || k in (1, last_) || throw(ProblemError("the time $(text(b)) is requested twice"))
        o
    end
end
"""
The number of type `T` for the lower or upper end of the interval `segment` of integration.

The nearest number can lie outside of the segment by a rounding error. The segment is chosen by the
caller, so that alone is no reason to leave it. The nearest number is used if the declared
interval `whole` contains it, the relations between times in `barriers` hold there and
everything that is proved on the segment remains so up to it, which `continues` decides.
Otherwise the end is the next number inside.
"""
function end_number(::Type{T}, segment::Interval, whole::Interval, lower::Bool, barriers, t, continues)::T where {T}
    e = lower ? segment.lo : segment.hi; x, inner = rounded(T, e), inner_end(T, e, false, lower)
    isfinite(x) && isfinite(inner) || throw(ProblemError("the time $(text(e)) is too large for the type $T"))
    x == inner && return x
    held(b, z) = respected(b, (t,), T[z], T[z]); exact = num(Rational{BigInt}(x))
    inner_end(T, whole.lo, whole.lo_open, true) <= x <= inner_end(T, whole.hi, whole.hi_open, false) &&
        all(b -> held(b, x) || !held(b, inner), filter(b -> variables(b.value) == Set([t]), barriers)) &&
        continues(lower ? closed_interval(exact, segment.hi) : closed_interval(segment.lo, exact)) ? x : inner
end
"""
Raise an error unless the numbers `x` and `y` for the times `a` and `b` are in the order `way`,
which is that of the exact times. Two ends that move inward change places if no number lies
between them.
"""
function check_order(a::Ex, b::Ex, x::T, y::T, way) where {T}
    (way == POS ? x < y : x > y) && return
    times = "the times $(text(a)) and $(text(b))"
    throw(ProblemError(x == y ? "$times are the same number of type $T" : "no number of type $T lies between $times"))
end
"""
Prepare the integration of a problem without free constants from its start to `to`. The times
in `at` must lie between them, in the direction of the integration.
"""
function integration_plan(q::InitialValueProblem, to, at, ::Type{T}) where {T<:AbstractFloat}
    s = q.system; p = s.problem; t = parameter(s); names = p.parameters
    isempty(p.constants) || throw(ProblemError("a numerical solution needs a value for $(join(p.constants, ", ")). Use constants=(:$(first(p.constants)) => ...,)"))
    q.status === :valid_on_domain || throw(ProblemError("the initial data are not known to be admissible: $(text(first(q.conditions)))"))
    to = Ex(to); times = Ex[Ex(x) for x in at]
    for x in (to, times...)
        M0.check_size(x, M0.LIMITS); only_names(x, (), "a time")
        all(r -> outcome(p.ctx, r) === :holds, input_conditions(x)) || throw(ProblemError("the time $(text(x)) is not defined"))
    end
    way = order_of(q.start, to)
    way == ZERO && throw(ProblemError("the integration ends where it starts, at $t = $(text(to))"))
    segment = way == POS ? closed_interval(q.start, to) : closed_interval(to, q.start)
    check_inside(p.ctx, segment, p.domain[1])
    exact = Ex[q.start; times; to]; orders = orders_of(exact, way)

    b = examine_boundary(s, segment); env = Dict(initial_data(q))
    "The requirement as a function that is positive at the start."
    function barrier(r::Requirement, words)
        sign_ = constant_sign(substitute(r.expr, env))
        r.relation === :nonzero && !(sign_ in (POS, NEG)) && throw(ProblemError("the sign of $(brief(text(r.expr))) at the start is not decided"))
        Barrier(r.relation === :nonzero && sign_ == NEG ? -r.expr : r.expr, r.relation !== :nonnegative, words)
    end
    declared = Barrier[barrier(as_requirement(r), text(r)) for r in p.joint]
    needed = Barrier[barrier(r, M0.relation_text(r.relation, r.expr)) for r in b.open]
    kept = Barrier[barrier(as_requirement(r), text(old)) for (r, old) in zip(b.joint, p.joint) if r !== nothing]
    gaps = Ex[]                                             # in the order of the boundaries
    for (v, i) in zip(names[2:end], p.domain[2:end])
        i.lo === nothing || push!(gaps, var(v) - i.lo)
        i.hi === nothing || push!(gaps, i.hi - var(v))
    end
    append!(gaps, (x.value for x in declared), (x.value for x in needed))

    ends = [end_number(T, segment, p.domain[1], lower, [declared; needed], t, b.continues) for lower in (way == POS, way == NEG)]
    check_order(q.start, to, ends..., way)                  # before a request is put between them
    numbers = [ends[1]; [clamp(rounded(T, x), extrema(ends)...) for x in times]; ends[2]]
    isempty(times) || orders[1] != ZERO || (numbers[2] = ends[1])
    isempty(times) || orders[end] != ZERO || (numbers[end-1] = ends[2])
    for k in eachindex(orders)
        orders[k] == ZERO || check_order(exact[k], exact[k+1], numbers[k], numbers[k+1], way)
    end
    plan = IntegrationPlan{T}(q, ends..., T[rounded(T, x) for x in q.state], times, numbers[2:end-1], Program(T, s.rates, names),
        region(T, names, [segment; p.domain[2:end]...], declared, ends), region(T, names, b.intervals, [needed; kept], ends), b.kinds,
        Program(T, Ex[y for g in gaps for y in (g, short(p.ctx, rate_of(s, g)))], names))
    for r in (plan.declared, plan.safe)
        why = violation(r, plan.start, plan.state)
        why === nothing || throw(ProblemError("the start does not satisfy $why after rounding to $T"))
    end
    plan
end

# ---- protection of the stages ----
"""
The right side as a solver sees it. A point outside the safe region is never evaluated. It
gets the last value instead and marks the trial step, which [`refuse!`](@ref) then rejects.
"""
mutable struct Guard{T}
    plan::IntegrationPlan{T}
    point::Vector{T}                    # the last accepted time and state
    low::Vector{T}                      # the box that contains all points of the current trial step
    high::Vector{T}
    rate::Vector{T}
    fresh::Vector{T}
    flag::String                        # the restriction that the current trial step violates
    reason::String                      # why the last trial step was refused, or empty
    evaluations::Int
    refused::Int
end
function Guard(plan::IntegrationPlan{T}, t::T, y::Vector{T}) where {T}
    x = T[t; y]; n = length(y)
    Guard{T}(plan, x, copy(x), copy(x), zeros(T, n), zeros(T, n), "", "", 0, 0)
end
"Restrict the box to the last accepted point."
function fresh_step!(g::Guard)
    g.flag = ""; copyto!(g.low, g.point); copyto!(g.high, g.point)
    nothing
end
function widen!(g::Guard, t, y)
    g.low[1] = min(g.low[1], t); g.high[1] = max(g.high[1], t)
    for k in eachindex(y); g.low[k+1] = min(g.low[k+1], y[k]); g.high[k+1] = max(g.high[k+1], y[k]); end
end
"A time that passes an end of the segment by rounding only is moved back to it."
function clamped(g::Guard{T}, t)::T where {T}
    a, b = g.plan.safe.lo[1], g.plan.safe.hi[1]; slack = 8 * eps(T) * max(abs(a), abs(b))
    a - slack <= t <= b + slack ? clamp(T(t), a, b) : T(t)
end
function (g::Guard)(dy, y, t)
    g.evaluations += 1; t = clamped(g, t)
    why = violation(g.plan.safe, t, y)
    if why === nothing
        if evaluate!(g.fresh, g.plan.program, t, y)
            copyto!(g.rate, g.fresh); widen!(g, t, y)
        else
            why = NOT_FINITE
        end
    end
    why === nothing || !isempty(g.flag) || (g.flag = why)
    copyto!(dy, g.rate)
    nothing
end
"""
    refuse!(guard, y, t)

End a trial step that leads to the state `y` at `t`. True if it must not be accepted. Besides
the single points, the box spanned by all of them must satisfy every protected relation. A
step therefore cannot jump over a zero of a denominator between its stages.
"""
function refuse!(g::Guard, y, t)::Bool
    if isempty(g.flag)
        t = clamped(g, t); why = violation(g.plan.safe, t, y)
        if why === nothing
            widen!(g, t, y)
            k = findfirst(b -> !respected(b, g.plan.safe.names, g.low, g.high), g.plan.safe.barriers)
            k === nothing || (why = g.plan.safe.barriers[k].text)
        end
        why === nothing || (g.flag = why)
    end
    refused = !isempty(g.flag); g.reason = g.flag; g.refused += refused
    fresh_step!(g)
    refused
end
function accept!(g::Guard, t, y)
    g.point[1] = t; copyto!(view(g.point, 2:length(g.point)), y)
    g.reason = ""; fresh_step!(g)
end

# ---- the solver, provided by an extension ----
const NO_SOLVER = "no solver is loaded for a method of the type "
"The method and the versions of the packages behind it, as text. Raises `ProblemError` if the method is not supported."
solver_name(method) = throw(ProblemError(NO_SOLVER * "$(typeof(method)). Add OrdinaryDiffEqTsit5 to the environment, load it and pass method=Tsit5(), for example"))
"""
    start_solver(method, guard, t0, y0, t1, stops; abstol, reltol, max_steps, minimum_step)

Prepare the integration of `guard(dy, y, t)`. The solver must call `refuse!(guard, y, t)` once
at the end of every trial step and reject the step if the result is true. It must reach the
times in `stops` and `t1` exactly. Such a step may be shorter than `minimum_step`, also the first one.
"""
function start_solver end
"`:accepted` after one accepted step, or the reason for the failure as the solver names it."
function solver_step! end
"The time and a copy of the state after the last accepted step."
function solver_point end
"The numbers of accepted and rejected steps so far."
function solver_counts end

# ---- results ----
"A state `state` at the number `t`, with the unknowns in their order."
struct TrajectoryPoint{T<:AbstractFloat}
    t::T
    state::Vector{T}
end
"""
The state at a requested time. `time` is the exact value, and `t` is the number the solver
stopped at. `status` is

- `:valid` if the state lies in the declared domain and none of the reasons below applies.
  This says nothing about the size of its error.
- `:at_exit` if the time differs from that of a located exit by no more than the event
  tolerance. The state is given, but rounding decides on which side of the boundary it lies.
- `:unresolved` if the state is too close to a protected boundary for the tolerances, or its
  time too close to the one at which the solver failed. Whether the solution exists at this
  time is not known. The state is kept for a diagnosis and is no value of the solution.
- `:not_reached` with a missing `state` if the integration ended before.
"""
struct TrajectorySample{T<:AbstractFloat}
    time::Ex
    t::T
    status::Symbol
    state::Union{Missing,Vector{T}}
end
"""
A located exit from the declared domain through a regular boundary. The trajectory satisfies
`restriction` at `inside` and violates it at `outside`. The times differ by at most the event
tolerance unless the reason of the solution says otherwise.
"""
struct DomainExit{T<:AbstractFloat}
    restriction::String
    inside::TrajectoryPoint{T}
    outside::TrajectoryPoint{T}
end
"""
What a numerical solution was computed with. `attempts` counts trial steps, `rejected` the
ones that were repeated with a smaller step, and `refused` those of them that would have left
the region where the equations may be evaluated. `located` counts the additional steps for
the location of an exit. `code` is the last answer of the solver.
"""
Base.@kwdef struct SolverReport
    solver::String
    type::DataType
    precision::Int
    abstol::Float64
    reltol::Float64
    max_steps::Int
    minimum_step::Float64
    event_tolerance::Float64
    accepted::Int
    rejected::Int
    refused::Int
    located::Int
    evaluations::Int
    smallest_step::Float64
    largest_step::Float64
    code::Symbol
end
attempts(d::SolverReport) = d.accepted + d.rejected
function Base.show(io::IO, d::SolverReport)
    print(io, d.solver, ", ", d.type, " with ", d.precision, " bits, abstol ", d.abstol, ", reltol ", d.reltol, "\n    ",
        attempts(d), " of at most ", d.max_steps, " trial steps: ", d.accepted, " accepted, ", d.rejected, " rejected, ",
        d.refused, " of them at a boundary; ", d.evaluations, " evaluations")
end

"""
Result of [`numerical_solution`](@ref). All states are raw results of the solver. None is
projected or corrected afterwards.

- `status` is `:completed`, `:chart_exit` (the trajectory left the declared domain through a
  regular boundary), `:unresolved_exit` (it came close to a protected boundary, and nothing is
  claimed about a crossing), `:step_budget`, `:interrupted` or `:failed`. `reason` explains it.
- `samples` holds one [`TrajectorySample`](@ref) for each requested time.
- `steps` holds every valid state after an accepted step as a [`TrajectoryPoint`](@ref), and
  `last` is the last of them.
- `event` is a [`DomainExit`](@ref) if one was located, or nothing.
- `unresolved` is the last computed point if it is not valid, because it is too close to a
  protected boundary or the solver failed there, and nothing otherwise. It belongs to the
  diagnosis and not to the trajectory.
- `boundaries` lists the restrictions and how they were treated, `diagnostics` is a
  [`SolverReport`](@ref), and `constants` holds the values that were put in.

The tolerances control the estimated error of single steps. They are no bound for the error
of the trajectory. Shortly before the end of a solution, where its rate is unbounded, the
error of a valid state can be much larger. `:completed` says that the solver reached the end.
It does not prove that the solution exists up to there.
"""
struct NumericalSolution{T<:AbstractFloat}
    problem::InitialValueProblem
    constants::Dict{Symbol,Ex}
    target::Ex
    status::Symbol
    reason::String
    samples::Vector{TrajectorySample{T}}
    steps::Vector{TrajectoryPoint{T}}
    last::TrajectoryPoint{T}
    event::Union{Nothing,DomainExit{T}}
    unresolved::Union{Nothing,TrajectoryPoint{T}}
    boundaries::Vector{DomainBoundary}
    diagnostics::SolverReport
end
parameter(r::NumericalSolution) = parameter(r.problem)
unknowns(r::NumericalSolution) = unknowns(r.problem)
function Base.show(io::IO, r::NumericalSolution)
    t = parameter(r)
    print(io, "Numerical solution of ", equations_text(r.problem.system), "\n    for ", t, " from ", r.problem.start, " to ", r.target, "   [", r.status, "]")
    isempty(r.reason) || print(io, "\n    reason: ", r.reason)
    r.event === nothing || print(io, "\n    exit between ", t, " = ", r.event.inside.t, " and ", t, " = ", r.event.outside.t)
    for (words, x) in (("last valid state", r.last), ("unresolved state", r.unresolved))
        x === nothing || print(io, "\n    ", words, " at ", t, " = ", x.t, ": ", join(("$y = $z" for (y, z) in zip(unknowns(r), x.state)), ", "))
    end
    print(io, "\n    valid states at ", count(x -> x.status === :valid, r.samples), " of ", length(r.samples), " requested times")
    isempty(r.boundaries) || print(io, "\n    boundaries: ", join(string.(r.boundaries), ", "))
    print(io, "\n    ", r.diagnostics)
end

# ---- the integration ----
"""
    numerical_solution(q::InitialValueProblem, to; method, at, constants, T, abstol, reltol,
                       max_steps, minimum_step, event_tolerance, stop)

Integrate an initial value problem numerically from its start to `to`. This is the only
function of the package that calls a numerical solver, and `method` has no default. With
OrdinaryDiffEqTsit5 or OrdinaryDiffEqVerner loaded it can be `Tsit5()` or `Vern9()`.

- `to` and the requested times `at` are exact. The default for `at` is the end alone. The
  solver stops at each of them, so no value is interpolated. Every time becomes a number of
  the type `T`, the nearest one unless the problem ends there. Different times are refused
  if they become the same number or change places.
- `constants` gives every constant an exact value, for example `(:R => 2,)`.
- `T` is the number type, for example `Float64` or `BigFloat` in its current precision.
- `abstol` and `reltol` are the tolerances for the estimated error of a step. The default is
  `1e-8`, or `100*eps(T)` if that is larger, for both.
- `max_steps` limits the trial steps (default 10000), rejected ones included.
- `minimum_step` ends the integration when the solver asks for smaller steps (default
  `1e-12` of the time span). Only the step to a requested time can be shorter.
  `event_tolerance` is the width in time to which a regular exit is located (default `1e-10`
  of the time span).
- `stop(t, state)` is called with the start and with every further valid state. It ends the
  integration if it returns `true`. An interrupt from the keyboard also returns the part that
  was computed.

The result is a [`NumericalSolution`](@ref). Its status says whether the end was reached. The
integration stops at the boundary of the declared domain and never continues in another chart.
It also stops when a state can no longer be told from one on a protected boundary. That state
is reported as unresolved and is not among the valid ones. The same holds for the states right
before a failure of the solver, because the solution may have ended there.
"""
function numerical_solution(q::InitialValueProblem, to; method, at=(to,), constants=(), T::Type{<:AbstractFloat}=Float64,
                            abstol::Real=max(1e-8, 100 * eps(T)), reltol::Real=abstol, max_steps::Integer=10_000,
                            minimum_step::Union{Nothing,Real}=nothing, event_tolerance::Union{Nothing,Real}=nothing, stop=nothing)
    name = solver_name(method); values = [Symbol(k) => Ex(x) for (k, x) in constants]
    for (word, x) in (("abstol", abstol), ("reltol", reltol), ("minimum_step", minimum_step), ("event_tolerance", event_tolerance))
        x === nothing || isfinite(x) && x > 0 || throw(ProblemError("$word must be positive and finite"))
    end
    max_steps > 0 || throw(ProblemError("max_steps must be positive"))
    plan = integration_plan(specialize(q, values...), to, at, T)
    span = abs(plan.finish - plan.start); noise = 8 * eps(T) * max(abs(plan.start), abs(plan.finish))
    options = (; abstol=T(abstol), reltol=T(reltol), max_steps=Int(max_steps),
        minimum_step=minimum_step === nothing ? max(span * T(1e-12), noise) : T(minimum_step))
    width = event_tolerance === nothing ? max(span * T(1e-10), noise) : T(event_tolerance)
    status, reason, event, steps, doubtful, guard, counts, code, extra = follow(plan, method, options, width, stop)
    reached, unclear = (Dict(x.t => x for x in xs) for xs in (steps, doubtful))
    samples = map(zip(plan.times, plan.grid)) do (time, t)
        haskey(unclear, t) && return TrajectorySample{T}(time, t, :unresolved, copy(unclear[t].state))
        haskey(reached, t) || return TrajectorySample{T}(time, t, :not_reached, missing)
        there = event !== nothing && abs(t - event.inside.t) <= width
        TrajectorySample{T}(time, t, there ? :at_exit : :valid, copy(reached[t].state))
    end
    sizes = Float64[abs(steps[k+1].t - steps[k].t) for k in 1:length(steps)-1]
    report = SolverReport(; solver=name, type=T, precision=precision(T), abstol=options.abstol, reltol=options.reltol, max_steps,
        minimum_step=options.minimum_step, event_tolerance=width, counts..., refused=guard.refused, located=extra.steps,
        evaluations=guard.evaluations + extra.evaluations, smallest_step=minimum(sizes; init=Inf), largest_step=maximum(sizes; init=0.0), code)
    NumericalSolution{T}(plan.problem, Dict(values), Ex(to), status, reason, samples, steps, steps[end], event,
        isempty(doubtful) ? nothing : doubtful[end], plan.boundaries, report)
end

"Steps and evaluations that were spent on the location of an exit."
mutable struct ExtraWork
    steps::Int
    evaluations::Int
end
"""
Integrate the prepared problem. The valid states are in `steps`. The points that were computed
after them and are not valid are in `doubtful`.
"""
function follow(plan::IntegrationPlan{T}, method, options, width, stop) where {T}
    t = parameter(plan.problem); steps = [TrajectoryPoint{T}(plan.start, copy(plan.state))]; doubtful = TrajectoryPoint{T}[]
    status, reason, event, code, extra = :completed, "", nothing, :none, ExtraWork(0, 0)
    guard = Guard(plan, plan.start, plan.state); solver = nothing
    finer = merge(options, (; minimum_step=min(options.minimum_step, width / 8)))   # to locate an exit
    try
        stops = filter(x -> x != plan.start && x != plan.finish, plan.grid)
        solver = start_solver(method, guard, plan.start, copy(plan.state), plan.finish, stops; options...)
        accept!(guard, plan.start, plan.state)              # forget the trial for the first step size
        new = steps[1]; near = too_close(plan, options, new)                        # the given start itself stays valid
        while true
            if near !== nothing
                status, reason = :unresolved_exit, "at $t = $(new.t) $near. $NOT_DECIDED"
                break
            end
            old = steps[end]
            if stop !== nothing && stop(old.t, copy(old.state)) === true
                status, reason = :interrupted, "the function given as stop ended the integration at $t = $(old.t)"
                break
            end
            old.t == plan.finish && break
            code = solver_step!(solver)
            if code !== :accepted
                status, reason = failure(plan, guard, options, old, code)
                status === :step_budget || (doubtful = next_to_failure!(steps, plan, options))
                break
            end
            new = TrajectoryPoint{T}(solver_point(solver)...)
            accept!(guard, new.t, new.state)
            event = find_exit(plan, method, finer, width, old, new, extra)
            event === nothing || (new = event.inside)
            fresh = new.t != old.t; near = fresh ? too_close(plan, options, new) : nothing
            if near !== nothing
                push!(doubtful, new); event = nothing
                continue
            end
            fresh && push!(steps, new)
            event === nothing && continue
            status, reason = :chart_exit, "the trajectory leaves the declared domain, which requires $(event.restriction)"
            abs(event.outside.t - event.inside.t) <= width || (reason *= ". The exit could not be located to the event tolerance")
            break
        end
    catch e
        e isa InterruptException || rethrow()
        status, reason, event = :interrupted, "the integration was interrupted after $t = $(steps[end].t)", nothing
    end
    accepted, rejected = solver === nothing ? (0, 0) : solver_counts(solver)
    status, reason, event, steps, doubtful, guard, (; accepted, rejected), code, extra
end

# Two times are not told apart if they differ by less than these multiples of reltol, relative
# to the time since the start: at a protected boundary, and where the solver has given up. Both
# are choices. The error in the time adds up along the way, and nothing here bounds it.
const AT_BOUNDARY, AT_FAILURE = 10, 100
indistinct(plan::IntegrationPlan, options, t, multiple) = multiple * options.reltol * abs(t - plan.start)
"""
Take the last states out of `steps` after the solver has given up. The solution may have ended
already, as for y' = y^2, whose computed solutions often end a little late. The start stays.
"""
function next_to_failure!(steps, plan::IntegrationPlan, options)
    x = steps[end].t; k = findfirst(z -> abs(x - z.t) <= indistinct(plan, options, x, AT_FAILURE), steps)
    splice!(steps, max(k, 2):lastindex(steps))
end

"""
Why the point `x` is too close to a protected boundary for the tolerances, as text, or nothing.
The box with the half-widths abstol + reltol |y_k| must lie in the safe region. A state closer
to the boundary cannot be told from one on it, and a solver can stay there for any length of
time without an error of its own. The boundary must also be farther away in time than
[`indistinct`](@ref) times are. Where a solution such as sqrt(1 - t) ends, its rate is
unbounded, and a small error in the time is a large one in the state. Neither rule bounds the
error of a state.
"""
function too_close(plan::IntegrationPlan{T}, options, x::TrajectoryPoint{T}) where {T}
    r = plan.safe; w = options.abstol .+ options.reltol .* abs.(x.state); lo, hi = T[x.t; x.state .- w], T[x.t; x.state .+ w]
    touching(name) = "the state is closer to the boundary of $name than the tolerance of a step"
    for k in 2:length(lo)
        lo[k] < r.lo[k] && return touching(r.ends[k][1])
        hi[k] > r.hi[k] && return touching(r.ends[k][2])
    end
    k = findfirst(b -> !respected(b, r.names, lo, hi), r.barriers)
    k === nothing || return touching(r.barriers[k].text)
    name = approached(plan, x, indistinct(plan, options, x.t, AT_BOUNDARY))
    name === nothing ? nothing : "the trajectory would reach the boundary of $name at its present rate sooner than the tolerances can resolve"
end
const NOT_DECIDED = "The equations are not known to continue beyond it, and whether the solution reaches it is not decided"
"The status and the reason after the solver has given up at the point `x`."
function failure(plan::IntegrationPlan, guard::Guard, options, x::TrajectoryPoint, code::Symbol)
    t = parameter(plan.problem); answer = "The solver reports $code"
    code === :MaxIters && return :step_budget, "the budget of $(options.max_steps) trial steps is used up at $t = $(x.t)"
    why = approached(plan, x, 10^4 * options.minimum_step)
    why === nothing || return :unresolved_exit,
        "the step size fell below the minimum close to the boundary of $why. $NOT_DECIDED. $answer"
    :failed, (guard.reason == NOT_FINITE ? "the right side has no finite value in the next trial step after $t = $(x.t)" :
        "the step size fell below the minimum at $t = $(x.t), and no boundary is near") *
        ". The solution may end there, or the tolerances need smaller steps. $answer"
end
"A protected boundary that the trajectory would reach at its present rate within the time `within`, or nothing."
function approached(plan::IntegrationPlan{T}, x::TrajectoryPoint, within) where {T}
    z = watched(plan, x)
    z === nothing && return nothing
    for (k, b) in enumerate(plan.boundaries)
        b.kind === :protected || continue
        gap, rate = z[2k-1], sign(plan.finish - plan.start) * z[2k]
        rate < 0 && gap <= -rate * within && return b.restriction
    end
    nothing
end
"For each boundary the function that is positive inside and its rate, or nothing if one is not finite."
function watched(plan::IntegrationPlan{T}, x::TrajectoryPoint) where {T}
    z = zeros(T, length(plan.watch.outputs))
    evaluate!(z, plan.watch, x.t, x.state) ? z : nothing
end

"""
Integrate again from the point `x` to the time `t`, for the location of an exit. Returns the
point there, or nothing if the solver does not reach it.
"""
function carried(plan::IntegrationPlan{T}, method, options, x::TrajectoryPoint{T}, t::T, extra::ExtraWork) where {T}
    guard = Guard(plan, x.t, x.state)
    solver = start_solver(method, guard, x.t, copy(x.state), t, T[]; options...)
    accept!(guard, x.t, x.state)
    while true
        code = solver_step!(solver)
        code === :accepted || (extra.evaluations += guard.evaluations; return nothing)
        extra.steps += 1; at, y = solver_point(solver)
        at == t && (extra.evaluations += guard.evaluations; return TrajectoryPoint{T}(at, y))
        accept!(guard, at, y)
    end
end
"""
The exit from the declared domain between the accepted points `a` and `b`, or nothing. If `b`
lies inside, a short excursion between them is looked for.
"""
function find_exit(plan::IntegrationPlan{T}, method, options, width, a, b, extra) where {T}
    inside(x) = violation(plan.declared, x.t, x.state) === nothing
    near, far = a, inside(b) ? excursion(plan, method, options, a, b, extra) : b
    far === nothing && return nothing
    while true
        while abs(far.t - near.t) > width
            m = near.t + (far.t - near.t) / 2
            x = m == near.t || m == far.t ? nothing : carried(plan, method, options, near, m, extra)
            x === nothing && break
            inside(x) ? (near = x) : (far = x)
        end
        near.t == a.t && break
        earlier = excursion(plan, method, options, a, near, extra)
        earlier === nothing && break
        near, far = a, earlier
    end
    DomainExit{T}(violation(plan.declared, far.t, far.state), near, far)
end
"""
A point outside the declared domain between two points inside, or nothing. Between them each
boundary function is replaced by the cubic polynomial with the same values and rates at both
ends. If twice the predicted drop would reach zero, the lowest point is computed with the
solver and the search goes on from there.
"""
function excursion(plan::IntegrationPlan{T}, method, options, a, b, extra) where {T}
    first_, last_ = watched(plan, a), watched(plan, b)
    (first_ === nothing || last_ === nothing) && return nothing
    for (k, boundary) in enumerate(plan.boundaries)
        boundary.kind === :regular || continue
        l, r, zl, zr = a, b, first_, last_
        for _ in 1:12
            h = r.t - l.t; x = lowest(zl[2k-1], zl[2k] * h, zr[2k-1], zr[2k] * h)
            x === nothing && break
            m = l.t + x * h
            (m == l.t || m == r.t) && break
            at = carried(plan, method, options, l, m, extra)
            at === nothing && break
            violation(plan.declared, at.t, at.state) === nothing || return at
            z = watched(plan, at)
            z === nothing && break
            z[2k] * h < 0 ? ((l, zl) = (at, z)) : ((r, zr) = (at, z))
        end
    end
    nothing
end
"""
The place in (0, 1) where the cubic with the values `g0`, `g1` and the slopes `r0`, `r1` at the
ends is lowest, or nothing if it has no minimum there or stays well above zero.
"""
function lowest(g0::T, r0::T, g1::T, r1::T)::Union{Nothing,T} where {T}
    c2, c3 = 3 * (g1 - g0) - 2 * r0 - r1, 2 * (g0 - g1) + r0 + r1
    value(x) = g0 + x * (r0 + x * (c2 + x * c3))
    d = c2^2 - 3 * c3 * r0                                  # the slope is r0 + 2 c2 x + 3 c3 x^2
    d >= 0 || return nothing
    w = -(c2 + (c2 < 0 ? -sqrt(d) : sqrt(d)))
    places = filter(x -> isfinite(x) && 0 < x < 1, T[w / (3 * c3), r0 / w])
    isempty(places) && return nothing
    x = places[argmin(value.(places))]; low = value(x); drop = min(g0, g1) - low
    drop > 0 && low <= drop ? x : nothing
end

# ---- quantities along a trajectory ----
"An expression in the variables of the solution, with the constants replaced. An unknown can be given by its name."
function along(r::NumericalSolution, e)::Ex
    x = M0.check_size(e isa Symbol ? var(e) : Ex(e), WIDE); x = substitute(x, r.constants)
    only_names(x, (parameter(r), unknowns(r)...), "the expression")
    x
end
"""
    evaluate_along(r::NumericalSolution, e; at=:samples)

Values of an expression in the independent variable, the unknowns and the constants, computed
from the raw states at the requested times, or at every accepted step with `at=:steps`. `e`
can be the name of an unknown or a tuple of expressions, such as `coordinates(s)` for a
geodesic on the patch `s`. A value is `missing` where the sample is `:unresolved` or
`:not_reached` and where the expression is not defined.
"""
function evaluate_along(r::NumericalSolution{T}, es::Union{Tuple,AbstractVector}; at::Symbol=:samples) where {T}
    at in (:samples, :steps) || throw(ProblemError("at must be :samples or :steps"))
    q = Program(T, Ex[along(r, e) for e in es], (parameter(r), unknowns(r)...))
    given(x) = !(x isa TrajectorySample) || x.status in (:valid, :at_exit)
    map(at === :samples ? r.samples : r.steps) do x
        out = zeros(T, length(es))
        given(x) && evaluate!(out, q, x.t, x.state) ? out : missing
    end
end
evaluate_along(r::NumericalSolution, e::Union{Symbol,M0.ExLike}; kw...) = [x === missing ? missing : only(x) for x in evaluate_along(r, (e,); kw...)]

"""
Result of [`compare_along`](@ref). `errors[i]` holds the deviation of the `i`th quantity at
each of the `times`, `largest` the greatest absolute value of each and `final` the last one.
"""
struct TrajectoryComparison
    names::Vector{String}
    times::Vector{Ex}
    errors::Vector{Vector{Float64}}
    largest::Vector{Float64}
    final::Vector{Float64}
end
"A number with three significant digits."
three_digits(x) = sprint(show, round(x; sigdigits=3); context=:compact => true)
function Base.show(io::IO, k::TrajectoryComparison)
    print(io, "Deviation at ", length(k.times), " common times, absolute values")
    for (n, l, f) in zip(k.names, k.largest, k.final); print(io, "\n    ", n, ": largest ", three_digits(l), ", last ", three_digits(abs(f))); end
end
"""
    compare_along(r::NumericalSolution, quantity => reference, ...)

Deviation of quantities from exact references at the requested times whose sample is `:valid`.
A quantity is the name of an unknown or an expression in the variables. The reference may use
the independent variable and the constants. Use it for a known solution, `:u => t`, or for a
number that should not change, `p^2 + q^2 => 1`.

The state is taken as it is, and the reference is evaluated at the exact time with 256 bits.
The deviation therefore contains no rounding error of the comparison itself.
"""
function compare_along(r::NumericalSolution{T}, pairs::Pair...) where {T}
    kept = filter(x -> x.status === :valid, r.samples); t = parameter(r); names = (t, unknowns(r)...)
    isempty(kept) && throw(ProblemError("no requested time has a valid state"))
    quantities = Ex[along(r, e) for (e, _) in pairs]; references = Ex[along(r, e) for (_, e) in pairs]
    foreach(e -> only_names(e, (t,), "the reference"), references)
    errors = map(zip(quantities, references)) do (e, f)
        map(kept) do x
            setprecision(BigFloat, max(M0.REFERENCE_BITS, precision(T) + 64)) do
                exactly(z) = (w = BigFloat(z); Enclosure(w, w)); box = Dict(zip(names, exactly.([x.t; x.state])))
                box[t] = enclose(x.time, NOWHERE)
                d = enclose(e, box) - enclose(f, box)
                isfinite(d.lo) && isfinite(d.hi) ? Float64((d.lo + d.hi) / 2) : NaN
            end
        end
    end
    TrajectoryComparison([e isa Symbol ? string(e) : text(along(r, e)) for (e, _) in pairs], [x.time for x in kept], errors,
        [maximum(abs, e) for e in errors], [e[end] for e in errors])
end
