# The scalar equation y' = a*y + b with constant real coefficients, solved exactly.
#
# Derivation. Put h = t - t0. The function exp(-a h) has no zero, so the equation is
# equivalent to (exp(-a h) y)' = b exp(-a h). Integration from t0 to t gives
#
#   y(t) = y0 exp(a h) + b (exp(a h) - 1)/a   if a != 0,
#   y(t) = y0 + b h                           if a = 0.
#
# Every step is an equivalence, so these are the only solutions of the initial value problem
# on an interval that contains t0. The formulas are nevertheless substituted into the
# original equation and the initial condition each time. The class of linear equations is
# treated in the Appendix to Chapter 4 of do Carmo, pp. 315-316 as a special case of the
# existence theorem. The formulas are derived here and are not taken from the book.

"""
One case of an [`ExactSolution`](@ref). `case` says for which constants it applies, or is
empty. `value` is the solution as an expression in the independent variable, and `check` is
the [`SolutionCheck`](@ref) of its substitution into the equation and the initial data.
"""
struct SolutionBranch
    case::String
    value::Ex
    check::SolutionCheck
end
"""
Result of [`exact_solution`](@ref). `coefficient` and `forcing` are a and b in y' = a*y + b,
and `branches` holds one [`SolutionBranch`](@ref) for each case that the hypotheses leave.

`status` is `:verified`, `:conditional` or `:unresolved`, as for the weakest check of a
branch. It is `:unsupported` with a `reason` if the problem is not of this class. There is
then no formula, and nothing is computed numerically instead. Otherwise `reason` can name a
case that the problem excludes. It has no branch.
"""
struct ExactSolution
    problem::InitialValueProblem
    interval::Interval
    status::Symbol
    coefficient::Union{Nothing,Ex}
    forcing::Union{Nothing,Ex}
    branches::Tuple{Vararg{SolutionBranch}}
    reason::String
end
function Base.show(io::IO, r::ExactSolution)
    q = r.problem; t = parameter(q)
    print(io, "Exact solution of ", equations_text(q.system), ", ", start_text(q), "   [", r.status, "]")
    for b in r.branches
        print(io, "\n    ", isempty(b.case) ? "" : "if $(b.case): ", only(unknowns(q)), "(", t, ") = ", b.value, "   [", b.check.status, "]")
        show_residuals(io, b.check; indent="        ")
        show_conditions(io, filter(!holds, b.check.conditions); indent="        ")
    end
    isempty(r.reason) || print(io, "\n    reason: ", r.reason)
    r.status in (:unsupported, :unresolved) &&
        print(io, "\n    The equation stays as stated. numerical_solution integrates it on request, with a method of your choice.")
end

"""
    exact_solution(q::InitialValueProblem; on)

Exact solution of a scalar problem y' = a*y + b whose coefficients do not contain the
unknown or the independent variable. Without a hypothesis that decides whether `a` vanishes,
both cases are returned, except for one that the problem itself excludes. `on` is the interval
for the check, by default the declared one.

Every branch keeps the conditions of the right side and of the initial values as they were
written. If (a - 1)/(a - 1) occurs in the equation, there is no solution for a = 1.

Any other problem gives the status `:unsupported` with the reason. No approximation takes
the place of a formula.
"""
function exact_solution(q::InitialValueProblem; on::Interval=domain(q)[1])
    s = q.system; p = s.problem; c = p.ctx; t = parameter(s)
    unsupported(why) = ExactSolution(q, on, :unsupported, nothing, nothing, (), why)
    n = length(unknowns(s))
    n == 1 || return unsupported("only one equation y' = a*y + b with constant a and b is solved exactly, and this system has $n unknowns")
    y = only(unknowns(s)); f = only(s.rates)
    known(e) = isdisjoint(variables(e), (t, y))
    a = short(c, derivative_ex(f, y))
    known(a) || return unsupported("the right side is not a*y + b with constant a and b: its derivative with respect to $y is $(brief(text(a)))")
    b = short(c, f - a * var(y))
    known(b) || return unsupported("the right side is not a*y + b with constant a and b: without the term in $y it is $(brief(text(b)))")
    same(c, f, a * var(y) + b) || return unsupported("the right side could not be written as a*y + b")
    signs = within_limits(() -> strong_sign(p, a)[1], _ -> ANY); branches = SolutionBranch[]; excluded = String[]
    if signs & ZERO == 0x00
        push!(branches, growing(q, a, b, on, ""))
    elseif signs == ZERO
        push!(branches, constant_rate(q, b, on, ""; rates=a == num(0) ? s.rates : (b,)))
    else
        factor = text(decide(p, Requirement(:nonzero, a, :operation, true, "coefficient of $y")).reduced)     # without a constant factor
        open = open_factors(c, a); cases = factor .* (" != 0", " = 0")
        found = filter(!isnothing, [vanishing(q, f, b, on, cases[2]) for f in open])
        for (case, branch) in zip(cases, (growing(q, a, b, on, cases[1], open),
                length(found) > 1 ? constant_rate(q, b, on, cases[2]; rates=(b,)) : isempty(found) ? nothing : only(found)))
            branch === nothing ? push!(excluded, case) : push!(branches, branch)
        end
    end
    isempty(branches) && return unsupported("the hypotheses leave no case")
    states = [k.check.status for k in branches]
    status = all(==(:verified), states) ? :verified : all(in((:verified, :conditional)), states) ? :conditional : :unresolved
    ExactSolution(q, on, status, a, b, Tuple(branches), status === :unresolved ? "a branch could not be verified" :
        isempty(excluded) ? "" : "the problem excludes the case $(only(excluded))")
end
"The factors of `a` that can vanish. One of them is zero exactly where `a` is."
open_factors(c::Ctx, a::Ex) =
    within_limits(() -> Ex[poly_ex(c, b) for (b, _) in factors(c, normal(c, a).num)[2] if sign_set(c, b)[1] & ZERO != 0x00], _ -> Ex[a])
elapsed(q::InitialValueProblem) = q.start == num(0) ? var(parameter(q)) : var(parameter(q)) - q.start
"A condition that fails for every choice of the constants and of the time rules out the case."
possible(z::SolutionBranch) = !any(k -> k.everywhere && k.requirement.necessary, z.check.conditions)
"The statement in the time with the hypotheses of a case, or without them if they are not accepted."
case_statement(s::FirstOrderSystem, on::Interval, given) = try time_statement(s, on; assumptions=(s.problem.assumptions..., given...)) catch e
    e isa NO_STATEMENT || rethrow()
    time_statement(s, on)
end
"The branch for a != 0, which holds if no factor in `open` vanishes. Nothing if the problem excludes this case."
function growing(q::InitialValueProblem, a::Ex, b::Ex, on::Interval, case::String, open=Ex[])
    y0 = only(q.state); E = exp(a * elapsed(q)); line = case_statement(q.system, on, [Relation(f, :!=, 0) for f in open])
    value = b == num(0) ? y0 * E : y0 == num(0) ? b * (E - 1) / a : y0 * E + b * (E - 1) / a
    z = SolutionBranch(case, shorter(value, readable(line.ctx, value)), check_functions(q.system, q, (only(unknowns(q)) => value,), on; line))
    isempty(case) || possible(z) ? z : nothing
end
"The solution y0 + b (t - t0), which belongs to a = 0."
function constant_rate(q::InitialValueProblem, b::Ex, on::Interval, case::String; kw...)
    y0 = only(q.state); h = elapsed(q)
    value = b == num(0) ? y0 : y0 == num(0) ? b * h : y0 + b * h
    SolutionBranch(case, shorter(value, readable(q.system.problem.ctx, value)), check_functions(q.system, q, (only(unknowns(q)) => value,), on; kw...))
end
"""
The branch for a = 0 where the factor `f` of a vanishes, or nothing if the problem excludes
this case. If `f = 0` determines a constant, its value is put into the original problem.
Otherwise the case is a hypothesis. The equation is then y' = b, because the right side has
been proved equal to a*y + b, but the conditions are still those of the original one.
"""
function vanishing(q::InitialValueProblem, f::Ex, b::Ex, on::Interval, case::String)
    s = q.system; fixed = determined(s.problem.ctx, f)
    if fixed !== nothing
        at(e) = substitute(e, Dict(fixed))
        r = try specialize(q, fixed) catch e
            e isa NO_STATEMENT || rethrow()
            nothing                                     # not admissible, or not decided
        end
        r === nothing || return constant_rate(r, short(r.system.problem.ctx, at(b)), map_interval(at, on), case)
        rules_out(q, Dict(fixed)) && return nothing
    end
    z = constant_rate(q, b, on, case; line=case_statement(s, on, (Relation(f, :>=, 0), Relation(f, :<=, 0))), rates=(b,))
    possible(z) ? z : nothing
end
"A constant and its value if `f = 0` determines it, such as `a => 1` for `1 - a`, or nothing. The value can contain other constants."
function determined(c::Ctx, f::Ex)::Union{Nothing,Pair{Symbol,Ex}}
    for k in sort!(collect(variables(f)))
        slope = short(c, derivative_ex(f, k))
        isempty(variables(slope)) && constant_sign(slope) in (POS, NEG) || continue
        rest = short(c, f - slope * var(k))
        k in variables(rest) || return k => short(c, -rest / slope)
    end
    nothing
end
"Is it proved that the problem does not admit the values `env` of constants? A hypothesis or a condition then fails for them."
function rules_out(q::InitialValueProblem, env)::Bool
    p = q.system.problem; relations = (p.assumptions..., p.joint...)
    ends = Ex[e for i in p.domain for e in (i.lo, i.hi) if e !== nothing]
    widths = Ex[i.hi - i.lo for i in p.domain if i.lo !== nothing && i.hi !== nothing]
    needs = Requirement[as_requirement.(relations)...; (Requirement(:positive, w, :domain, true, "length of an interval") for w in widths)...;
        (r for e in (ends..., (x for r in relations for x in (r.lhs, r.rhs))...) for r in input_conditions(e))...;
        (k.requirement for k in (q.system.conditions..., q.conditions...))...]
    any(r -> outcome(p.ctx, at_values(r, env)) === :fails, needs)
end

"""
    evaluate_at(r::ExactSolution, t => 1, :a => 0, ...)

Exact value of the solution. Constants may stay symbolic if they leave no doubt about the
case. The value belongs to the solution that starts at the initial point. The constants have
to admit this point, and the result is `:undecided` if the solution is not known to stay in
the domain between the start and the given time, even if the formula satisfies the equation
there.
"""
evaluate_at(r::ExactSolution, xs::Pair...) = evaluate_branch(r, M0.read_point(branch_statement(r), xs))[1]
branch_statement(r::ExactSolution) = time_statement(r.problem.system, r.interval)
function evaluate_branch(r::ExactSolution, pt; line=branch_statement(r))
    isempty(r.branches) && return PointResult(:not_established, nothing, r.reason), nothing
    s = r.problem.system
    signs = within_limits(() -> defined(() -> sign_set(line.ctx, substitute(r.coefficient, pt))[1], ANY), _ -> ANY)
    fits(b) = isempty(b.case) || (endswith(b.case, "!= 0") ? signs & ZERO == 0x00 : signs == ZERO)
    i = findfirst(fits, r.branches)
    i === nothing && return no_branch(r, line, pt), nothing
    b = r.branches[i]; proved = b.check.status
    proved in (:verified, :conditional) || return PointResult(:not_established, nothing, "the formula could not be verified"), nothing
    needs = (b.check.conditions..., r.problem.conditions...)      # the way starts at admissible initial data
    found = evaluate_checked(Quantity(string(only(unknowns(s))), line, :valid_on_domain, b.value, needs, "", (), ""), pt)
    found.status === :valid && proved === :conditional && !stays_inside(r, b, pt) &&
        return PointResult(:undecided, nothing, "the solution is not known to stay in the domain between the start and this time"), nothing
    found, b
end
"""
The answer where no branch applies: the condition of the original problem that excludes the
values, or the remark that the sign of the coefficient is not decided.
"""
function no_branch(r::ExactSolution, line::Problem, pt)::PointResult
    ks = filter(!holds, (r.problem.system.conditions..., r.problem.conditions...))
    found = evaluate_checked(Quantity("", line, :conditional, num(0), ks, "", (), ""), pt)
    found.status in (:valid, :undecided) ? PointResult(:undecided, nothing, "$(text(r.coefficient)) = 0 or not") : found
end
"""
Is the solution known to stay in the domain between the start and the point `pt`? It is
monotone in t, so an interval of the unknown that contains both ends contains the whole way.
What the right side and the joint relations need is decided again between the two times.
"""
function stays_inside(r::ExactSolution, b::SolutionBranch, pt)::Bool
    t = parameter(r.problem); given = Dict{Symbol,Ex}(k => v for (k, v) in pt if k != t)
    s = try specialize(r.problem.system, given...) catch e
        e isa NO_STATEMENT || rethrow()
        return false
    end
    p = s.problem
    from, to = substitute(r.problem.start, given), pt[t]; order = sign_set(p.ctx, to - from)[1]
    order == ZERO && return true
    order in (POS, NEG) || return false
    way = statement(:curve, [t], fill(num(0), 3), [order == POS ? closed_interval(from, to) : closed_interval(to, from)];
        constants=p.constants, assumptions=p.assumptions, limits=WIDE)
    all(holds, decide_all(way, along_requirements(s, Dict(only(unknowns(s)) => substitute(b.value, given)))))
end

"""
    linear_flow(a, b, y0, h)

The value at t0 + h of the solution of y' = a*y + b, y(t0) = y0 in floating-point numbers. With
x = a*h and phi(x) = expm1(x)/x, phi(0) = 1, it is

    y0*exp(x) + b*h*phi(x) = y0 + h*(a*y0 + b)*phi(x).

Of these two sums the one with the smaller terms loses less to cancellation. `expm1` keeps
the forcing accurate for small `x`, where exp(x) - 1 would lose all digits.
"""
function linear_flow(a::T, b::T, y0::T, h::T)::T where {T<:AbstractFloat}
    x = a * h; phi = iszero(x) ? one(T) : expm1(x) / x
    grown = iszero(y0) ? zero(T) : y0 * exp(x); forced = b * h * phi
    change = h * fma(a, y0, b) * phi
    abs(y0) + abs(change) < abs(grown) + abs(forced) || !isfinite(grown) ? y0 + change : grown + forced
end
linear_flow(a, b, y0, h) = linear_flow(promote(float(a), float(b), float(y0), float(h))...)

"The number of type `T` nearest to a constant, up to the width of an enclosure with 64 further bits."
function rounded(::Type{T}, e::Ex)::T where {T<:AbstractFloat}
    digits_ = precision(T)
    z = setprecision(() -> enclose(e, NOWHERE), BigFloat, max(M0.REFERENCE_BITS, digits_ + 64))
    middle_ = setprecision(() -> (z.lo + z.hi) / 2, BigFloat, max(M0.REFERENCE_BITS, digits_ + 64))
    T === BigFloat ? BigFloat(middle_; precision=digits_) : T(middle_)
end
"""
    sample(r::ExactSolution, points; constants, T=Float64, tolerance=sqrt(eps(T)))

Floating-point values of an exact solution at exact values of the independent variable. They
are computed with a form of the solution that stays accurate where `a` is close to zero. Each
value is compared with an enclosure of the exact formula, whose precision is raised until the
enclosure is narrow. A value with a larger relative error than `tolerance` is withheld.
`constants` gives every constant an exact value.
"""
function sample(r::ExactSolution, points; constants=Dict{Symbol,Any}(), T::Type{<:AbstractFloat}=Float64,
                tolerance=Float64(sqrt(eps(T))))
    r.status === :unsupported && throw(ProblemError("there is no exact solution to sample: $(r.reason)"))
    line = branch_statement(r); named = M0.named_constants(line, constants); q = r.problem; t = parameter(q)
    length(points) > M0.LIMITS.max_points && throw(LimitError("more than $(M0.LIMITS.max_points) sample points"))
    map(points) do x
        pt = M0.sample_point(line, named, x isa Union{Tuple,AbstractVector} ? x : (x,)); at = NamedTuple(pt)
        found, branch = evaluate_branch(r, pt; line)
        found.status === :valid || return M0.Sample{T}(at, found.status, nothing, missing, NaN)
        put(e) = rounded(T, substitute(e, pt))
        value = linear_flow(put(r.coefficient), put(r.forcing), put(only(q.state)), put(var(t) - q.start))
        e = relative_error(value, substitute(branch.value, pt))
        e <= tolerance ? M0.Sample{T}(at, :valid, found.value, value, e) : M0.Sample{T}(at, :numerically_unresolved, found.value, missing, e)
    end
end
"Relative error of `x` against the constant `e`, or infinity if an enclosure with $(4096) bits does not decide it."
function relative_error(x::AbstractFloat, e::Ex)::Float64
    isfinite(x) || return Inf
    bits = max(M0.REFERENCE_BITS, precision(x) + 64)
    while bits <= max(4096, precision(x) + 64)
        z, gap = setprecision(BigFloat, bits) do
            z = enclose(e, NOWHERE); m = (z.lo + z.hi) / 2
            z, abs(BigFloat(x) - m) / abs(m)
        end
        iszero(z.lo) && iszero(z.hi) && return iszero(x) ? 0.0 : Inf
        isfinite(z.lo) && isfinite(z.hi) && z.hi - z.lo <= max(abs(z.lo), abs(z.hi)) * BigFloat(2)^-(precision(x) + 8) && return Float64(gap)
        bits *= 2
    end
    Inf
end
