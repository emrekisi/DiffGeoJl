# Explicit first-order systems y' = f(t, y), their initial value problems and the exact
# check of proposed solutions. Nothing here refers to a surface or to a numerical solver.
#
# Source: do Carmo, §4-7, Equations (1) and (2), pp. 302-303 for the reduction to a
# first-order system, and the Appendix to Chapter 4, System (1a), pp. 315-316 for the initial
# value problem of an explicit system. The existence and uniqueness theorem is quoted there
# without a proof and is local. No function of this file claims existence for a given time.

# ---- the statement of a system ----
function check_names(names)
    allunique(names) || throw(ProblemError("a name is used twice: $(join(names, ", "))"))
    for n in names
        occursin(r"^[A-Za-z][A-Za-z0-9_]*$", string(n)) && !(n in M0.RESERVED) && length(string(n)) <= M0.LIMITS.max_name ||
            throw(ProblemError("invalid name '$n'"))
    end
end
function only_names(e::Ex, allowed, what)
    extra = setdiff(variables(e), allowed)
    isempty(extra) || throw(ProblemError("$what uses undeclared or disallowed name(s): $(join(sort!(collect(extra)), ", "))"))
end
"The ends of an interval as relations for the name `v`."
function interval_relations(v::Symbol, i::Interval)
    out = Relation[]
    i.lo === nothing || push!(out, Relation(var(v), i.lo_open ? :> : :>=, i.lo))
    i.hi === nothing || push!(out, Relation(var(v), i.hi_open ? :< : :<=, i.hi))
    out
end
"""
The names, the domain and the hypotheses of a system as an M0 statement of the kind
`:system`. The independent variable comes first. The rules that decide conditions work for
any number of parameters, so a system uses the same ones as a curve or a surface patch.
"""
function system_statement(names, domain; constants=(), assumptions=(), joint=(), limits=M0.LIMITS)::Problem
    names = Tuple{Vararg{Symbol}}(names); joint = Tuple{Vararg{Relation}}(joint)
    check_names((names..., constants...))
    length(joint) + length(assumptions) <= limits.max_relations || throw(LimitError("more than $(limits.max_relations) relations"))
    for r in joint, e in (r.lhs, r.rhs)
        M0.check_size(e, limits); only_names(e, (names..., constants...), "a joint relation")
    end
    line = statement(:curve, [names[1]], fill(num(0), 3), [domain[1]]; constants, assumptions, limits)
    c = line.ctx; given = Relation[]
    try
        for (v, i) in zip(names[2:end], domain[2:end])
            for e in (i.lo, i.hi)
                e === nothing || (M0.check_size(e, limits); only_names(e, constants, "an interval end point"))
            end
            sound(() -> M0.check_interval(c, v, i))
            c.bounds[v] = i; append!(given, interval_relations(v, i))
        end
    catch e
        e isa UndefinedExpression && throw(ProblemError("a bound is undefined: $(e.msg)"))
        rethrow()
    end
    append!(given, joint); isempty(given) || add_hypotheses!(c, given, falses(length(given)), limits)
    Problem(:system, names, line.constants, line.components, Tuple(domain), joint, line.assumptions, line.torsion, c, Dict{Symbol,Any}())
end

"""
An explicit first-order system y_i' = f_i(t, y_1, ..., y_n) with its domain and hypotheses.
Build one with [`first_order_system`](@ref).

`conditions` lists where the right sides are defined. `status` is `:valid_on_domain` if that
is proved on the whole declared domain and `:conditional` otherwise. A solution then has to
stay where the open conditions hold.
"""
struct FirstOrderSystem
    problem::Problem                        # the independent variable first, then the unknowns
    rates::Tuple{Vararg{Ex}}
    status::Symbol
    conditions::Tuple{Vararg{Condition}}
end

"""
    first_order_system(rates, t => interval, y => interval, ...; constants, assumptions, joint)

The system y_i' = f_i(t, y_1, ..., y_n). `rates` lists the right sides in the order of the
unknowns. The first pair names the independent variable, the others the unknowns, each with
the interval of its admissible values.

- `constants` declares the other names, for example `[:a, :b, :y0]`.
- `assumptions` lists relations between constants.
- `joint` lists relations that restrict the variables together, for example
  `Relation(p^2 + q^2, :<, 1)`.

A higher-order equation is entered by naming its lower derivatives as unknowns. Right sides
that are defined nowhere on the domain raise `ProblemError`.
"""
function first_order_system(rates, time::Pair{Symbol,Interval}, unknowns::Pair{Symbol,Interval}...;
                            constants=Symbol[], assumptions=Relation[], joint=Relation[], limits=M0.LIMITS)
    fs = Ex[Ex(f) for f in rates]
    isempty(unknowns) && throw(ProblemError("a system needs at least one unknown with its interval"))
    length(fs) == length(unknowns) || throw(ProblemError("$(length(fs)) right sides for $(length(unknowns)) unknowns"))
    names = (time.first, first.(unknowns)...)
    p = system_statement(names, (time.second, last.(unknowns)...); constants, assumptions, joint, limits)
    for f in fs; M0.check_size(f, limits); only_names(f, (names..., constants...), "a right side"); end
    ks = decide_all(p, reduce(vcat, input_conditions.(fs)))
    k = findfirst(k -> k.everywhere, ks)
    k === nothing || throw(ProblemError("a right side is defined nowhere on the domain: $(describe(ks[k], time.first))"))
    FirstOrderSystem(p, Tuple(fs), all(holds, ks) ? :valid_on_domain : :conditional, Tuple(ks))
end

"""
    parameter(s)

Name of the independent variable of a system, a problem or a numerical solution.
"""
parameter(s::FirstOrderSystem) = s.problem.parameters[1]
"""
    unknowns(s)

Names of the unknown functions of a system, a problem or a numerical solution, in order.
"""
unknowns(s::FirstOrderSystem) = s.problem.parameters[2:end]
"""
    domain(s::FirstOrderSystem)

Declared intervals of the independent variable and of the unknowns, in order. Joint relations
restrict them further.
"""
domain(s::FirstOrderSystem) = s.problem.domain
"""
    rates(s)

The right sides of the equations as expressions, in the order of the unknowns.
"""
rates(s::FirstOrderSystem) = s.rates
Base.:(==)(a::FirstOrderSystem, b::FirstOrderSystem) = a.rates == b.rates && a.problem == b.problem
Base.hash(s::FirstOrderSystem, h::UInt) = hash(s.rates, hash(s.problem.parameters, h))

equation_text(name, rate) = "$name' = $(brief(text(rate), 400))"
equations_text(s::FirstOrderSystem) = join((equation_text(y, f) for (y, f) in zip(unknowns(s), rates(s))), ", ")
function show_hypotheses(io::IO, p::Problem)
    print(io, "\n    domain: ", join(("$v in $(text(i))" for (v, i) in zip(p.parameters, p.domain)), ", "))
    isempty(p.joint) || print(io, ", ", join(text.(p.joint), ", "))
    isempty(p.assumptions) || print(io, "\n    assuming ", join(text.(p.assumptions), ", "))
end
function Base.show(io::IO, s::FirstOrderSystem)
    print(io, "First-order system in ", parameter(s), "   [", s.status, "]")
    for (y, f) in zip(unknowns(s), rates(s)); print(io, "\n    ", equation_text(y, f)); end
    show_hypotheses(io, s.problem)
    show_conditions(io, filter(!holds, s.conditions))
end

"The same system with other hypotheses. Limits for derived statements apply."
rebuilt(s::FirstOrderSystem; rates=s.rates, domain=s.problem.domain, constants=s.problem.constants,
        assumptions=s.problem.assumptions, joint=s.problem.joint) =
    first_order_system(rates, (v => i for (v, i) in zip(s.problem.parameters, domain))...; constants, assumptions, joint, limits=WIDE)

"""
    specialize(s::FirstOrderSystem, :a => 2, ...)

The system with constants replaced by exact values, as for a curve.
"""
function specialize(s::FirstOrderSystem, values::Pair...)
    p = s.problem; env, rest = constant_values(p, values)
    isempty(env) && return s
    f(e) = substitute(e, env)
    rebuilt(s; rates=f.(s.rates), domain=map_interval.(f, p.domain), constants=rest,
        assumptions=remaining_assumptions(f, p), joint=map_relation.(f, p.joint))
end

"""
    derivative_along(s::FirstOrderSystem, e)

The rate of change of the expression `e` in the variables of the system along its solutions,
that is e_t + e_y1 f_1 + ... + e_yn f_n. If it is zero, `e` is constant along every solution.
"""
function derivative_along(s::FirstOrderSystem, e)
    p = s.problem; e = M0.check_size(Ex(e), WIDE); only_names(e, (p.parameters..., p.constants...), "the expression")
    scalar_quantity(p, "d/d$(parameter(s)) of $(brief(text(e)))") do _
        reqs = vcat(input_conditions(e), derivative_conditions(e, p.parameters), reduce(vcat, input_conditions.(s.rates)))
        reqs, () -> rate_of(s, e)
    end
end
rate_of(s::FirstOrderSystem, e::Ex) = reduce(+, (derivative_ex(e, y) * f for (y, f) in zip(unknowns(s), s.rates)); init=derivative_ex(e, parameter(s)))

# ---- initial value problems ----
"""
A first-order system with exact initial values. Build one with
[`initial_value_problem`](@ref) or [`geodesic_problem`](@ref).

`start` is the initial value of the independent variable and `state` holds those of the
unknowns, in order. `conditions` lists what the initial data still need, for example a sign
of a constant. `written` holds those requirements that come from the values as they were
written, such as a != 1 for 1/(a - 1) - 1/(a - 1). The simplified value 0 does not show them.
`kind` is `:general` or `:geodesic`.
"""
struct InitialValueProblem
    system::FirstOrderSystem
    start::Ex
    state::Tuple{Vararg{Ex}}
    status::Symbol                          # :valid_on_domain or :conditional
    conditions::Tuple{Vararg{Condition}}
    written::Tuple{Vararg{Requirement}}
    kind::Symbol
end
"""
    initial_value_problem(s::FirstOrderSystem, t => t0, y => y0, ...; constants, assumptions)

The system `s` with a value for the independent variable and for every unknown. The values
are exact and may contain declared constants. New constants, used in the data only, are
declared with `constants` and `assumptions`.

A start outside the declared domain, or where a right side is undefined, raises
`ProblemError`. What depends on a constant is recorded as a condition.
"""
function initial_value_problem(s::FirstOrderSystem, data::Pair...; constants=Symbol[], assumptions=Relation[], kind::Symbol=:general)
    p = s.problem
    isempty(constants) && isempty(assumptions) ||
        (s = rebuilt(s; constants=(p.constants..., constants...), assumptions=(p.assumptions..., assumptions...)); p = s.problem)
    pt = M0.read_point(p, data)
    fixed = [k for k in keys(pt) if k in p.constants]
    isempty(fixed) || throw(ProblemError("initial data name the variables only. Use specialize for the constant '$(first(fixed))'"))
    with_data(s, pt, kind)
end
"The problem with the values `pt`. `earlier` holds what a previous form of the values needed."
function with_data(s::FirstOrderSystem, pt, kind::Symbol, earlier=Requirement[])
    p = s.problem; state, why = check_values(p, pt)
    state === :invalid_point && throw(ProblemError("the initial data are undefined: $why"))
    written = decide_all(p, [earlier; reduce(vcat, input_conditions(pt[v]) for v in p.parameters)])
    reqs = Requirement[]
    for (v, i) in zip(p.parameters, p.domain); append!(reqs, interval_requirements(v, i, pt[v])); end
    append!(reqs, at_values.(joint_requirements(p), Ref(pt)))
    for f in s.rates; append!(reqs, at_values.(input_conditions(f), Ref(pt))); end
    ks = unique(condition_key, [written; decide_all(p, reqs)])
    k = findfirst(k -> k.status === :contradicted && (k.everywhere || isempty(variables(k.reduced))), ks)
    k === nothing || throw(ProblemError("the initial data are not admissible: $(describe(ks[k], parameter(s)))"))
    ks = filter(!holds, ks)
    InitialValueProblem(s, pt[parameter(s)], Tuple(pt[y] for y in unknowns(s)), isempty(ks) ? :valid_on_domain : :conditional, Tuple(ks),
        Tuple(k.requirement for k in written if !holds(k)), kind)
end
needs_as_written(q::InitialValueProblem) = [(r.relation, r.expr) for r in q.written]
Base.:(==)(a::InitialValueProblem, b::InitialValueProblem) = a.system == b.system && a.start == b.start && a.state == b.state &&
    a.kind === b.kind && needs_as_written(a) == needs_as_written(b)
Base.hash(q::InitialValueProblem, h::UInt) = hash(q.system, hash(q.start, hash(q.state, h)))
parameter(q::InitialValueProblem) = parameter(q.system)
unknowns(q::InitialValueProblem) = unknowns(q.system)
domain(q::InitialValueProblem) = domain(q.system)
rates(q::InitialValueProblem) = rates(q.system)
initial_data(q::InitialValueProblem) = (parameter(q) => q.start, (y => x for (y, x) in zip(unknowns(q), q.state))...)
start_text(q::InitialValueProblem) = join(("$y($(text(q.start))) = $(text(x))" for (y, x) in zip(unknowns(q), q.state)), ", ")

"""
    specialize(q::InitialValueProblem, :a => 2, ...)

The problem with constants replaced by exact values. The initial values are simplified. What
they need in their original form is kept, so the result does not depend on whether the
constants are replaced at once or one after the other.
"""
function specialize(q::InitialValueProblem, values::Pair...)
    env, _ = constant_values(q.system.problem, values)
    isempty(env) && return q
    s = specialize(q.system, values...); plain(x) = short(s.problem.ctx, x)
    pt = M0.read_point(s.problem, [v => substitute(x, env) for (v, x) in initial_data(q)])
    r = with_data(s, pt, q.kind, at_values.(collect(q.written), Ref(env)))
    InitialValueProblem(s, plain(r.start), plain.(r.state), r.status, r.conditions, r.written, r.kind)
end
"A remark on a geodesic whose initial velocity is zero or can be zero."
function velocity_note(q::InitialValueProblem)
    q.kind === :geodesic || return ""
    signs = [within_limits(() -> sign_set(q.system.problem.ctx, x)[1], _ -> ANY) for x in q.state[3:4]]
    all(==(ZERO), signs) && return "the initial velocity is zero. The solution is a constant point, which is no geodesic in the sense of do Carmo, §4-4, Definition 8, p. 247"
    any(s -> s & ZERO == 0x00, signs) ? "" : "a geodesic only if the initial velocity $(show_vector(q.state[3:4])) is not zero"
end
function Base.show(io::IO, q::InitialValueProblem)
    s = q.system
    print(io, q.kind === :geodesic ? "Geodesic" : "Initial value", " problem in ", parameter(s), "   [", q.status, "]")
    for (y, f) in zip(unknowns(s), rates(s)); print(io, "\n    ", equation_text(y, f)); end
    print(io, "\n    ", start_text(q))
    show_hypotheses(io, s.problem)
    note = velocity_note(q); isempty(note) || print(io, "\n    note: ", note)
    show_conditions(io, unique(condition_key, [filter(!holds, s.conditions)..., q.conditions...]))
end

# ---- the check of a proposed solution ----
"""
One residual of a [`SolutionCheck`](@ref): the left side minus the right side after the
substitution. `status` is `:zero` if that is proved, `:nonzero` if it is proved to differ from
zero, at the exact point `witness` or everywhere if there is none, and `:unresolved` otherwise.
A point where a condition of the functions fails is no witness.
"""
struct Residual
    equation::String
    value::Ex
    status::Symbol
    witness::Tuple{Vararg{Pair{Symbol,Ex}}}
end
Base.show(io::IO, r::Residual) = print(io, r.equation, ": residual ", brief(text(r.value), 400), "   [", r.status, "]",
    isempty(r.witness) ? "" : " at " * join(("$v = $x" for (v, x) in r.witness), ", "))

"""
Result of [`check_solution`](@ref). `functions` holds the proposed functions, `equations` and
`initial` the residuals and `conditions` what the functions need in order to be a solution in
the declared domain for every value of the independent variable in `interval`. What the
initial values need as they were written belongs to it.

- `:verified`: every residual is zero and every condition holds on the interval.
- `:conditional`: every residual is zero, but a condition is open or fails somewhere.
- `:refuted`: a residual is not zero, or a condition fails everywhere.
- `:unresolved`: a residual is neither proved to be zero nor proved to differ from zero.

`:verified` says that the functions solve the problem. It does not say that no other
functions do.
"""
struct SolutionCheck
    system::FirstOrderSystem
    interval::Interval
    functions::Tuple{Vararg{Pair{Symbol,Ex}}}
    status::Symbol
    equations::Tuple{Vararg{Residual}}
    initial::Tuple{Vararg{Residual}}
    conditions::Tuple{Vararg{Condition}}
    reason::String
end
function Base.show(io::IO, k::SolutionCheck)
    t = parameter(k.system)
    print(io, "Solution check for ", t, " in ", text(k.interval), "   [", k.status, "]")
    for (y, f) in k.functions; print(io, "\n    ", y, "(", t, ") = ", brief(text(f), 400)); end
    show_residuals(io, k)
    isempty(k.reason) || print(io, "\n    reason: ", k.reason)
    show_conditions(io, filter(!holds, k.conditions))
end

"The number of residuals that are zero, and each of the others."
function show_residuals(io::IO, k::SolutionCheck; indent="    ")
    for (rs, one, many) in ((k.equations, "equation", "equations"), (k.initial, "initial value", "initial values"))
        isempty(rs) && continue
        n = count(r -> r.status === :zero, rs)
        print(io, "\n", indent, "residual zero for ", n, " of ", length(rs), " ", length(rs) == 1 ? one : many)
        for r in rs; r.status === :zero || print(io, "\n", indent, r); end
    end
end

"""
    check_solution(q::InitialValueProblem, y => expression, ...; on)
    check_solution(s::FirstOrderSystem, y => expression, ...; on)

Substitute proposed functions of the independent variable into the equations and, for an
initial value problem, into the initial data. All calculations are exact. The result is a
[`SolutionCheck`](@ref).

`on` is the interval on which the functions are proposed. The default is the declared
interval of the independent variable. If an equation of the system says that an unknown is
the derivative of another one, as in u' = du, the function for `du` may be left out.
"""
check_solution(q::InitialValueProblem, functions::Pair...; on::Interval=domain(q)[1]) = check_functions(q.system, q, functions, on)
check_solution(s::FirstOrderSystem, functions::Pair...; on::Interval=domain(s)[1]) = check_functions(s, nothing, functions, on)

"The same requirement with the names in `env` replaced."
at_values(r::Requirement, env) = Requirement(r.relation, substitute(r.expr, env), r.origin, r.necessary, r.detail)
"What the right sides and the relations between several variables need along the functions `env` of the independent variable."
along_requirements(s::FirstOrderSystem, env) =
    at_values.([reduce(vcat, input_conditions.(s.rates)); joint_requirements(s.problem)], Ref(env))
"The statement in the independent variable alone, on the interval `on`, with the relations that `s` declares for this variable only."
function time_statement(s::FirstOrderSystem, on::Interval; assumptions=s.problem.assumptions)
    p = s.problem; t = parameter(s)
    check_inside(p.ctx, on, p.domain[1])
    own(r) = isdisjoint(union(variables(r.lhs), variables(r.rhs)), unknowns(s))
    statement(:curve, [t], fill(num(0), 3), [on]; constants=p.constants, assumptions, joint=filter(own, collect(p.joint)), limits=WIDE)
end
"The proposed functions in the order of the unknowns. A missing one is the derivative of a given one if an equation says so."
function complete_functions(s::FirstOrderSystem, line::Problem, functions)
    t = parameter(s); given = Dict{Symbol,Ex}()
    for (y, f) in functions
        y = Symbol(y); f = M0.check_size(Ex(f), WIDE)
        y in unknowns(s) || throw(ProblemError("'$y' is not an unknown of this system"))
        haskey(given, y) && throw(ProblemError("'$y' is given twice"))
        only_names(f, (t, s.problem.constants...), "the function for '$y'")
        given[y] = f
    end
    derived = Requirement[]
    for (y, f) in zip(unknowns(s), s.rates)
        f.head === :var && f.name in unknowns(s) && !haskey(given, f.name) && haskey(given, y) || continue
        append!(derived, derivative_conditions(given[y], (t,)))
        given[f.name] = short(line.ctx, derivative_ex(given[y], t))
    end
    absent = setdiff(unknowns(s), keys(given))
    isempty(absent) || throw(ProblemError("no function for $(join(absent, ", "))"))
    given, derived
end
"Decide whether a difference vanishes identically on the statement `line`, where the requirements `needs` hold."
function residual(line::Problem, equation, left::Ex, right::Ex, needs)::Residual
    c = line.ctx; nowhere = Pair{Symbol,Ex}[]
    result(value, status, at=nowhere) = Residual(equation, value, status, Tuple(at))
    same(c, left, right) && return result(num(0), :zero)
    r = short(c, left - right)
    within_limits(() -> defined(() -> strong_sign(line, r)[1], ANY), _ -> ANY) & ZERO == 0x00 && return result(r, :nonzero)
    at = nonzero_point(line, r, needs)
    at === nothing ? result(r, :unresolved) : result(r, :nonzero, at)
end
"""
An exact admissible point where `e` differs from zero and no requirement fails, or nothing. It
proves that `e` does not vanish identically.
"""
function nonzero_point(p::Problem, e::Ex, needs; budget=150)
    names = sort!(collect(variables(e)))
    for xs in Iterators.take(Iterators.product(trial_values.(Ref(p), names)...), budget)
        pt = M0.Point(zip(names, xs))
        inside = all(M0.domain_relations(p)) do q
            vs = union(variables(q.lhs), variables(q.rhs))
            isdisjoint(vs, names) && return true
            issubset(vs, names) && within_limits(() -> defined(() -> sign_set(p.ctx, substitute(q.lhs - q.rhs, pt))[1], ANY), _ -> ANY) & ~M0.relation_set(q.op) == 0x00
        end
        inside && constant_sign(substitute(e, pt)) & ZERO == 0x00 &&
            !any(r -> outcome(p.ctx, at_values(r, pt)) === :fails, needs) && return [v => pt[v] for v in names]
    end
    nothing
end
"""
The check behind [`check_solution`](@ref). `line` is the statement in the independent variable.
`rates` are the right sides for the residuals, which [`exact_solution`](@ref) replaces by equal
ones if a case is given by a hypothesis. All conditions come from the original right sides.
"""
function check_functions(s::FirstOrderSystem, q::Union{Nothing,InitialValueProblem}, functions, on::Interval;
                         line=time_statement(s, on), rates=s.rates)::SolutionCheck
    p = s.problem; t = parameter(s); c = line.ctx
    given, reqs = complete_functions(s, line, functions)
    env = Dict{Symbol,Ex}(given)
    for y in unknowns(s); append!(reqs, input_conditions(given[y]), derivative_conditions(given[y], (t,))); end
    append!(reqs, along_requirements(s, env))
    for (y, i) in zip(unknowns(s), p.domain[2:end]); append!(reqs, interval_requirements(y, i, given[y])); end
    q === nothing || append!(reqs, q.written)
    # Constants for which the initial data are not admissible are no witness.
    needs = q === nothing ? reqs : [reqs; Requirement[k.requirement for k in q.conditions]]
    equations = map(zip(unknowns(s), s.rates, rates)) do (y, f, g)
        try residual(line, equation_text(y, f), derivative_ex(given[y], t), substitute(g, env), needs) catch e
            e isa Union{UndefinedExpression,LimitError} || rethrow()
            Residual(equation_text(y, f), given[y], :unresolved, ())
        end
    end
    initial = Residual[]
    if q !== nothing
        there = Dict(t => q.start); inside = interval_requirements(t, on, q.start)
        any(r -> outcome(c, r) === :fails, inside) && throw(ProblemError("the interval $(text(on)) does not contain the start $t = $(text(q.start))"))
        for (y, x) in zip(unknowns(s), q.state)
            push!(initial, residual(line, "$y($(text(q.start))) = $(text(x))", substitute(given[y], there), x, needs))
        end
        append!(reqs, inside)
    end
    # The relations for the independent variable alone are hypotheses of `line`, and the interval has to satisfy them.
    own = isempty(line.joint) ? Condition[] : decide_all(restated(line; joint=()), joint_requirements(line))
    ks = unique(condition_key, [own; decide_all(line, reqs)]); all_residuals = [equations; initial]
    nowhere = findfirst(k -> k.everywhere && k.requirement.necessary, ks)
    status, reason = if any(r -> r.status === :nonzero, all_residuals)
        :refuted, "a residual is not zero"
    elseif nowhere !== nothing
        :refuted, describe(ks[nowhere], t)
    elseif any(r -> r.status === :unresolved, all_residuals)
        :unresolved, "a residual is neither proved to be zero nor proved to differ from zero"
    else
        all(holds, ks) ? :verified : :conditional, ""
    end
    SolutionCheck(s, on, Tuple(y => given[y] for y in unknowns(s)), status, Tuple(equations), Tuple(initial), Tuple(ks), reason)
end
