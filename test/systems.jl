include("setup.jl")
const p, q, x, y, k = var.((:p, :q, :x, :y, :k))
const positive = open_interval(0, Inf)
system(f, i=line; kw...) = first_order_system([f], :t => line, :y => i; kw...)
oscillator(; kw...) = first_order_system([q, -p], :t => line, :p => line, :q => line; kw...)
start() = initial_value_problem(oscillator(), :t => 0, :p => 1, :q => 0)
shown(x) = repr(MIME"text/plain"(), x)
residuals(k) = [r.status for r in (k.equations..., k.initial...)]

@testset "an explicit system without any geometry" begin
    o = oscillator()
    @test (parameter(o), unknowns(o), rates(o), o.status) == (:t, (:p, :q), (q, -p), :valid_on_domain)
    @test domain(o) == (line, line, line) && isempty(o.conditions)
    @test o == oscillator() && hash(o) == hash(oscillator()) && o != first_order_system([q, p], :t => line, :p => line, :q => line)
    @test shown(o) == "First-order system in t   [valid_on_domain]\n    p' = q\n    q' = -p\n    domain: t in (-inf, inf), p in (-inf, inf), q in (-inf, inf)"
    # A nonautonomous one with constants, a hypothesis and a joint relation.
    m = first_order_system([a * t * x, x / y], :t => closed_interval(0, 1), :x => line, :y => positive;
        constants=[:a], assumptions=[Relation(a, :>, 0)], joint=[Relation(x^2 + y^2, :<, 4)])
    @test m.status === :valid_on_domain && m.problem.constants == (:a,)
    @test occursin("t in [0, 1], x in (-inf, inf), y in (0, inf), x^2 + y^2 < 4\n    assuming a > 0", shown(m))
    z = specialize(m, :a => 2)
    @test isempty(z.problem.constants) && isempty(z.problem.assumptions) && z.rates == (2 * t * x, x / y)
    @test specialize(m) === m
end

@testset "where the right sides are defined" begin
    s = system(1 / y)
    @test s.status === :conditional && occursin("y != 0 [contradicted, input] fails at y = 0", shown(s))
    @test system(1 / y, positive).status === :valid_on_domain
    @test system(sqrt(y), closed_interval(0, Inf)).status === :valid_on_domain
    # The hole of y/y stays.
    @test system(y / y).status === :conditional
    err = try system(1 / (y - y)) catch e; e end
    @test err isa ProblemError && occursin("defined nowhere", err.msg)
    @test_throws ProblemError system(log(-1 - y^2))
end

@testset "input that is not accepted" begin
    @test_throws ProblemError first_order_system([y], :t => line)
    @test_throws ProblemError first_order_system([y, y], :t => line, :y => line)
    @test_throws ProblemError first_order_system([y], :y => line, :y => line)
    @test_throws ProblemError system(k * y)                       # not declared
    @test_throws ProblemError system(y; constants=[:y])
    @test_throws ProblemError system(y; constants=[:sin])
    @test_throws ProblemError system(0.5 * y)
    @test_throws ProblemError system(y, open_interval(1, 1))
    @test_throws ProblemError system(y, open_interval(0, t))      # an end that moves
    @test_throws ProblemError system(y; joint=[Relation(k, :<, y)])
    @test_throws ProblemError system(y; constants=[:k], assumptions=[Relation(y, :>, 0)])
    @test_throws ProblemError system(y; joint=[Relation(y^2, :<, -1)])
    @test_throws ProblemError specialize(system(k * y; constants=[:k]), :y => 1)
end

@testset "initial data" begin
    s = system(a * y + b; constants=[:a, :b])
    z = initial_value_problem(s, :t => 0, :y => R; constants=[:R], assumptions=[Relation(R, :>, 0)])
    @test (z.start, z.state, z.status, z.kind) == (num(0), (R,), :valid_on_domain, :general)
    @test z.system.problem.constants == (:a, :b, :R)
    @test specialize(z, :R => 3).state == (num(3),) && specialize(z) === z
    @test z == initial_value_problem(z.system, :y => R, :t => 0) && hash(z) == hash(initial_value_problem(z.system, :y => R, :t => 0))
    @test_throws ProblemError initial_value_problem(s, :t => 0)
    @test_throws ProblemError initial_value_problem(s, :y => 0)
    @test_throws ProblemError initial_value_problem(s, :t => 0, :y => 1, :x => 1)
    @test_throws ProblemError initial_value_problem(s, :t => 0, :y => 1, :a => 1)      # a constant is no initial value
    @test_throws ProblemError initial_value_problem(s, :t => 0, :y => 0.5)
    @test_throws ProblemError initial_value_problem(s, :t => 0, :y => t)
    @test_throws ProblemError initial_value_problem(s, :t => 0, :y => num(1) / 0)
    @test_throws ProblemError initial_value_problem(s, :t => 0, :y => 1; constants=[:a])
    # Outside the interval of the unknown or of the time, on its open end, outside a joint
    # relation, and where the right side has no value.
    inside = first_order_system([y], :t => closed_interval(0, 1), :y => positive; joint=[Relation(y + t, :<, 5)])
    for (when, value) in ((2, 1), (0, 0), (0, -1), (1, 4))
        @test_throws ProblemError initial_value_problem(inside, :t => when, :y => value)
    end
    err = try initial_value_problem(system(1 / y), :t => 0, :y => 0) catch e; e end
    @test err isa ProblemError && occursin("the initial data are not admissible", err.msg)
    # What depends on a constant is a condition, and a value can settle it either way.
    open_ = initial_value_problem(system(1 / y; constants=[:k]), :t => 0, :y => k)
    @test open_.status === :conditional && [text(c) for c in open_.conditions] == ["k != 0"]
    @test specialize(open_, :k => 2).status === :valid_on_domain
    @test_throws ProblemError specialize(open_, :k => 0)
end

@testset "what the initial values need as they were written" begin
    gone(e) = 1 / e - 1 / e                                             # zero, except where e = 0
    s = system(num(1); constants=[:a, :b, :k]); open_conditions(r) = [text(c) for c in r.conditions if !DG.M0.holds(c)]
    z = initial_value_problem(s, :t => 0, :y => gone(a - 1)); part = specialize(z, :b => 2)
    # The function t starts at zero for every a except 1, for which the problem has no initial value.
    for w in (z, part)
        @test w.status === :conditional && open_conditions(w) == ["1 - a != 0"] && occursin("1 - a != 0", shown(w))
        r = check_solution(w, :y => t)
        @test r.status === :conditional && residuals(r) == [:zero, :zero] && open_conditions(r) == ["1 - a != 0"]
    end
    @test part.state == (num(0),) && part != initial_value_problem(part.system, :t => 0, :y => 0)
    @test_throws ProblemError specialize(part, :a => 1)
    @test specialize(part, :a => 2) == specialize(z, :a => 2, :b => 2) && check_solution(specialize(part, :a => 2), :y => t).status === :verified
    # Other expressions that lose a requirement when they are simplified, as the value and as the time.
    for (e, simple, bad, good) in (((a - 1) / (a - 1), 1, 1, 3), (sqrt(a)^2 - a, 0, -1, 2), (log(a) - log(a), 0, 0, 2), (abs(a) / abs(a), 1, 0, -1)), at_time in (true, false)
        z = initial_value_problem(s, :t => (at_time ? e : 0), :y => (at_time ? 0 : e)); part = specialize(z, :b => 1)
        @test z.status === part.status === :conditional
        @test check_solution(part, :y => (at_time ? t - simple : t + simple)).status === :conditional
        @test_throws ProblemError specialize(part, :a => bad)
        @test_throws ProblemError specialize(z, :a => bad)
        @test specialize(part, :a => good).status === :valid_on_domain && specialize(part, :a => good) == specialize(z, :a => good, :b => 1)
    end
    # Three constants in any order. The exclusions show up only with the last one.
    z = initial_value_problem(s, :t => gone(a * b * k - 2), :y => gone(a + b + k - 5))
    for order in ((1, 2, 3), (1, 3, 2), (2, 1, 3), (2, 3, 1), (3, 1, 2), (3, 2, 1))
        put(values...) = foldl((w, i) -> specialize(w, values[i]), order; init=z)
        @test_throws ProblemError put(:a => 1, :b => 2, :k => 1)        # no start
        @test_throws ProblemError put(:a => 1, :b => 1, :k => 3)        # no value
        w = put(:a => 1, :b => 1, :k => 1)
        @test w.status === :valid_on_domain && (w.start, w.state) == (num(0), (num(0),)) && w == specialize(z, :a => 1, :b => 1, :k => 1)
    end
    # y(0) = k on y > 0 admits k > 0 only, and there y = |k| + t is a solution. A negative k does not refute it.
    z = initial_value_problem(first_order_system([num(1)], :t => closed_interval(0, Inf), :y => positive; constants=[:k]), :t => 0, :y => k)
    @test check_solution(z, :y => abs(k) + t).status === :unresolved && check_solution(z, :y => k + 2t).status === :refuted
end

@testset "checking a proposed solution" begin
    r = check_solution(start(), :p => cos(t), :q => -sin(t))
    @test r.status === :verified && residuals(r) == fill(:zero, 4) && isempty(r.reason)
    # The second function follows from the first one, because p' = q is an equation of the system.
    @test Dict(check_solution(start(), :p => cos(t)).functions)[:q] == -sin(t)
    # A wrong phase conserves p^2 + q^2 and is refuted by the equations.
    wrong = check_solution(start(), :p => cos(t), :q => sin(t))
    @test wrong.status === :refuted && residuals(wrong) == [:nonzero, :nonzero, :zero, :zero]
    @test wrong.equations[1].value == -2 * sin(t) && !isempty(wrong.equations[1].witness)
    # The equations hold, and only the start is wrong.
    late = check_solution(start(), :p => cos(t + 1), :q => -sin(t + 1))
    @test late.status === :refuted && residuals(late)[1:2] == [:zero, :zero] && residuals(late)[3:4] == [:nonzero, :nonzero]
    # Without initial data there are only the equations.
    general = check_solution(oscillator(; constants=[:a, :b]), :p => a * cos(t) + b * sin(t), :q => b * cos(t) - a * sin(t))
    @test general.status === :verified && isempty(general.initial)
    @test_throws ProblemError check_solution(start(), :q => -sin(t))
    @test_throws ProblemError check_solution(start(), :p => cos(t), :p => cos(t))
    @test_throws ProblemError check_solution(start(), :x => t)
    @test_throws ProblemError check_solution(start(), :p => cos(t) + k)
    @test_throws ProblemError check_solution(start(), :p => q)
    @test_throws ProblemError check_solution(start(), :p => cos(t); on=closed_interval(1, 2))     # without the start
end

@testset "verified is a statement about one function" begin
    # y' = sqrt(y), y(0) = 0 has more than one solution. Both are verified, and no uniqueness is claimed.
    z = initial_value_problem(first_order_system([sqrt(y)], :t => closed_interval(0, Inf), :y => closed_interval(0, Inf)), :t => 0, :y => 0)
    @test check_solution(z, :y => 0).status === check_solution(z, :y => t^2 / 4).status === :verified
    # For negative t the root is -t/2, so the same formula is no solution there.
    both = initial_value_problem(system(sqrt(y), closed_interval(0, Inf)), :t => 0, :y => 0)
    @test check_solution(both, :y => t^2 / 4).status === :refuted
    @test check_solution(both, :y => t^2 / 4; on=closed_interval(0, 1)).status === :verified
end

@testset "the interval of a solution" begin
    # y = 1/(1 - t) solves y' = y^2, y(0) = 1 on any interval without t = 1.
    z = initial_value_problem(system(y^2), :t => 0, :y => 1)
    whole = check_solution(z, :y => 1 / (1 - t))
    @test whole.status === :conditional && any(c -> c.status === :contradicted, whole.conditions)
    @test check_solution(z, :y => 1 / (1 - t); on=open_interval(-Inf, 1)).status === :verified
    @test check_solution(z, :y => 1 / (1 - t); on=closed_interval(0, 1 // 2)).status === :verified
    # y = 1 - t leaves the declared domain y > 0 at t = 1.
    z = initial_value_problem(system(-num(1), positive), :t => 0, :y => 1)
    @test check_solution(z, :y => 1 - t).status === :conditional
    @test check_solution(z, :y => 1 - t; on=open_interval(-1, 1)).status === :verified
    # A joint relation counts as well.
    disc = first_order_system([num(1), num(0)], :t => line, :x => line, :y => line; joint=[Relation(x^2 + y^2, :<, 1)])
    z = initial_value_problem(disc, :t => 0, :x => 0, :y => 0)
    @test check_solution(z, :x => t, :y => 0).status === :conditional
    @test check_solution(z, :x => t, :y => 0; on=open_interval(-1, 1)).status === :verified
    @test check_solution(z, :x => t, :y => 2).status === :refuted
    # So does a relation for the time alone. Its gap at t = 1 separates t = 2 from the start.
    gap = initial_value_problem(system(num(1); joint=[Relation(t, :!=, 1)]), :t => 0, :y => 0)
    r = check_solution(gap, :y => t)
    @test r.status === :conditional && [text(c) for c in r.conditions if !DG.M0.holds(c)] == ["1 - t != 0"]
    @test check_solution(gap, :y => t; on=open_interval(-Inf, 1)).status === :verified
    # A time interval that is larger than the declared one is refused.
    z = initial_value_problem(first_order_system([y], :t => closed_interval(0, 1), :y => line), :t => 0, :y => 1)
    @test_throws ProblemError check_solution(z, :y => exp(t); on=line)
end

@testset "a residual that is not decided" begin
    # log(6) = log(2) + log(3) holds, but no rule of the package proves it. Enclosures of the
    # difference contain zero in every precision, and the check does not guess.
    z = initial_value_problem(system(log(num(6))), :t => 0, :y => 0); sum_ = log(num(2)) + log(num(3))
    r = check_solution(z, :y => sum_ * t)
    @test r.status === :unresolved && r.equations[1].status === :unresolved && !isempty(r.reason)
    @test occursin("neither proved to be zero nor proved to differ", shown(r))
    # A tiny difference is not taken for zero either.
    r = check_solution(z, :y => (sum_ + 1 // big(10)^30) * t)
    @test r.status === :refuted && r.equations[1].status === :nonzero
end

@testset "a witness lies where the functions are defined" begin
    # The residual (1 - t)/t of y = log(t) in y' = 1 is not zero at t = -1 either, but there is no log(-1).
    z = initial_value_problem(system(num(1)), :t => 1, :y => 0)
    r = check_solution(z, :y => log(t)); at = Dict(only(r.equations).witness)[:t]
    @test r.status === :refuted && number(at) > 0
    # y = log(t) + |t| - t solves y' = 1/t for t > 0, where it exists. A point outside does not refute it.
    f = log(t) + abs(t) - t
    @test check_solution(system(1 / t), :y => f).status === :unresolved
    @test check_solution(system(1 / t), :y => f; on=positive).status === :verified
    # Constants for which the function is undefined are no witness.
    r = check_solution(system(num(0); constants=[:a]), :y => sqrt(a) * t)
    @test r.status === :refuted && number(Dict(only(r.equations).witness)[:a]) > 0
end

@testset "rates along the solutions" begin
    o = oscillator()
    @test value(derivative_along(o, p^2 + q^2)) == num(0)
    @test equivalent(derivative_along(o, p), q) && equivalent(derivative_along(o, t * p), p + t * q)
    d = derivative_along(system(1 / y), log(y))
    @test equivalent(d, 1 / y^2) && d.status === :conditional
    @test_throws ProblemError derivative_along(o, k)
end
