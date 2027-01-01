include("setup.jl")
const y, y0, k, x = var.((:y, :y0, :k, :x))
linear(; kw...) = first_order_system([a * y + b], :t => line, :y => line; constants=[:a, :b, :y0], kw...)
problem(; kw...) = initial_value_problem(linear(; kw...), :t => 0, :y => y0)
single(f, when=0, value=1; i=line, kw...) = initial_value_problem(first_order_system([f], :t => line, :y => i; kw...), :t => when, :y => value)
cases(r) = [z.case for z in r.branches]
zero_residuals(r) = all(z -> all(w -> w.status === :zero, (z.check.equations..., z.check.initial...)), r.branches)

"Central difference of a formula in 512-bit arithmetic. No symbolic derivative takes part."
function slope(e, at, constants)
    setprecision(BigFloat, 512) do
        env = Dict{Symbol,BigFloat}(k => number(v) for (k, v) in constants); h = big(2.0)^-80
        f(z) = (env[:t] = z; number(e, env))
        (f(number(at) + h) - f(number(at) - h)) / 2h, f(number(at))
    end
end

@testset "both branches with symbolic constants" begin
    r = exact_solution(problem())
    @test r.status === :verified && cases(r) == ["a != 0", "a = 0"] && zero_residuals(r)
    @test (r.coefficient, r.forcing) == (a, b)
    c = r.problem.system.problem.ctx
    @test DG.same(c, r.branches[1].value, y0 * exp(a * t) + b * (exp(a * t) - 1) / a)
    @test DG.same(c, r.branches[2].value, y0 + b * t)
    # The formulas against numerical derivatives, also for negative times.
    for (values, branch) in (((:a => -2, :b => 1, :y0 => 2), 1), ((:a => 3 // 7, :b => -5, :y0 => 1 // 3), 1), ((:a => 0, :b => 1, :y0 => 2), 2)), at in (-1, 0, 1 // 3, 3)
        d, z = slope(r.branches[branch].value, at, values); A, B, Y = number.(last.(values))
        @test close_to(d, A * z + B)
        at == 0 && @test close_to(z, Y; tolerance=1e-70)
    end
end

@testset "the hypotheses choose the branch" begin
    @test cases(exact_solution(problem(; assumptions=[Relation(a, :>, 0)]))) == [""]
    @test cases(exact_solution(problem(; assumptions=[Relation(a, :!=, 0)]))) == [""]
    r = exact_solution(specialize(problem(), :a => -2, :b => 1, :y0 => 2))
    @test cases(r) == [""] && DG.same(r.problem.system.problem.ctx, r.branches[1].value, num(1 // 2) + num(3 // 2) * exp(-2 * t))
    r = exact_solution(specialize(problem(), :a => 0, :b => 1, :y0 => 2))
    @test cases(r) == [""] && r.branches[1].value == 2 + t && r.status === :verified
    @test exact_solution(specialize(problem(), :a => 0, :b => 0)).branches[1].value == y0
    # Another start, and a coefficient that is a longer expression.
    r = exact_solution(single((k - 1) * y + k, 1, 3; constants=[:k]))
    @test cases(r) == ["1 - k != 0", "1 - k = 0"] && r.status === :verified && r.branches[2].value == 2 + t      # 3 + k(t - 1) for k = 1
    d, z = slope(r.branches[1].value, 2, (:k => 5,)); @test close_to(d, 4z + 5)
    # The equation excludes a = 0 itself.
    @test cases(exact_solution(single(a * y + 1 / a; constants=[:a]))) == ["a != 0"]
end

@testset "a case that the problem excludes" begin
    # The right sides equal a*y + b after a simplification, but they do not exist where a = 0.
    root2 = sqrt(num(2)); excluded(r) = "the problem excludes the case $r = 0"
    for (f, name, bad, good) in (((a - 1) * y + (a - 1) / (a - 1), "1 - a", 1, 2), ((a - 1) * y + 1 / (a - 1), "1 - a", 1, 2), ((a - 1)^2 * y + 1 / (a - 1) - 1 / (a - 1), "1 - a", 1, 0),
                                 ((3 - 3a) * y + (a^2 - 1) / (a - 1), "1 - a", 1, -1), ((a^2 - 2) * y + 1 / (a^2 - 2), "2 - a^2", root2, 1))
        r = exact_solution(single(f, 0, 2; constants=[:a]))
        @test r.status === :verified && cases(r) == [name * " != 0"] && r.reason == excluded(name) && occursin(excluded(name), repr(r))
        @test evaluate_at(r, :t => 1, :a => bad).status === :undefined && evaluate_at(r, :t => 1, :a => good).status === :valid
        z = only(sample(r, [1]; constants=(:a => bad,)))
        @test z.status === :undefined && z.value === missing && z.exact === nothing
    end
    # The initial value or the initial time can exclude the case as well.
    gone = 1 / (a - 1) - 1 / (a - 1)
    for (when, value) in ((0, gone), (gone, 0))
        r = exact_solution(single((a - 1) * y + 1, when, value; constants=[:a]))
        @test cases(r) == ["1 - a != 0"] && r.status === :verified && evaluate_at(r, :t => 1, :a => 1).status === :undefined
    end
    # Where nothing excludes it, the case stays and is verified.
    for (f, name, zero_) in (((a - 1)^2 * y + 1, "1 - a", 1), ((a^2 - 2) * y + 1, "2 - a^2", root2), ((a - 1) * y + 1 / (a + 1), "1 - a", 1))
        r = exact_solution(single(f, 0, 2; constants=[:a]))
        @test cases(r) == name .* [" != 0", " = 0"] && r.branches[2].check.status === :verified && zero_residuals(r) && isempty(r.reason)
        @test evaluate_at(r, :t => 3, :a => zero_).value == (zero_ == 1 && occursin("a + 1", repr(f)) ? num(7 // 2) : num(5))
    end
    # A product vanishes with either factor. The equation admits b = 0 and not a = 0.
    r = exact_solution(single(a * b * y + 1 / a, 0, 0; constants=[:a, :b])); at(A, B) = evaluate_at(r, :t => 1, :a => A, :b => B)
    @test cases(r) == ["a*b != 0", "a*b = 0"] && at(2, 0).value == num(1 // 2) && at(0, 0).status === at(0, 3).status === :undefined
    r = exact_solution(single(a * b * y + 1, 0, 0; constants=[:a, :b]))
    @test r.status === :verified && at(2, 0).value == at(0, 3).value == at(0, 0).value == num(1)
    # A condition that the case leaves open is reported and decided at the point.
    r = exact_solution(single((a - 1) * y + 1 / (a - b), 0, 0; constants=[:a, :b]))
    @test r.branches[2].check.status === :conditional && at(1, 3).value == num(-1 // 2) && at(1, 1).status === :undefined
end

@testset "a gap in the time belongs to both cases" begin
    # At a = 1 the solution of y' = (a - 1)*y + (t - 1)/(t - 1) from t = 0 is t, up to t = 1.
    r = exact_solution(single((a - 1) * y + (t - 1) / (t - 1), 0, 0; constants=[:a]))
    @test cases(r) == ["1 - a != 0", "1 - a = 0"] && r.status === :conditional
    for A in (1, 2)
        @test [evaluate_at(r, :t => x, :a => A).status for x in (-1, 1 // 2, 1, 2)] == [:valid, :valid, :undefined, :undecided]
        @test [z.status for z in sample(r, (-1, 1 // 2, 1, 2); constants=(:a => A,))] == [:valid, :valid, :undefined, :undecided]
    end
    @test evaluate_at(r, :t => 1 // 2, :a => 1).value == num(1 // 2)
    # The gap can move with the constant that decides the case.
    r = exact_solution(single((a - 1) * y + (t - 3a) / (t - 3a), 0, 0; constants=[:a]))
    @test [evaluate_at(r, :t => x, :a => 1).status for x in (2, 3, 4)] == [:valid, :undefined, :undecided]
end

@testset "a start that the constants do not admit" begin
    # 1 + (k - 1)exp(-t) is positive at t = 2 also for k = -1, but the problem requires y(0) = k > 0.
    r = exact_solution(single(1 - y, 0, k; i=open_interval(0, Inf), constants=[:k]))
    @test evaluate_at(r, :t => 2, :k => 1 // 2).status === :valid
    for bad in (-1, 0)
        z = evaluate_at(r, :t => 2, :k => bad)
        @test z.status === :undefined && occursin("k > 0", z.reason) && only(sample(r, [2]; constants=(:k => bad,))).value === missing
    end
    # The same for a start in the time, and for one that is not defined.
    r = exact_solution(initial_value_problem(first_order_system([num(1)], :t => open_interval(0, Inf), :y => line; constants=[:k]), :t => k, :y => 0))
    @test evaluate_at(r, :t => 2, :k => 1).value == num(1) && evaluate_at(r, :t => 2, :k => -1).status === :undefined
    r = exact_solution(single(a * y, 1 / (a - 2) - 1 / (a - 2), 1; i=open_interval(0, Inf), constants=[:a]))
    @test evaluate_at(r, :t => 1, :a => 2).status === :undefined && evaluate_at(r, :t => 1, :a => 0).value == num(1)
end

@testset "every exclusion counts, wherever it stands" begin
    # Parts of a problem with the constants and the times that they exclude, stated by hand. The
    # expected value is computed in numbers and uses nothing of the package.
    gone(e) = 1 / e - 1 / e
    coefficients = ((a - 1, (A, B) -> A - 1), ((a - 1)^2, (A, B) -> (A - 1)^2), (a * b, (A, B) -> A * B), (a - b, (A, B) -> A - B))
    forcings = (((a - 1) / (a - 1), (A, B, X) -> A != 1), (1 + gone(b - 2), (A, B, X) -> B != 2), (a * b / (a * b), (A, B, X) -> A * B != 0),
        ((t - 1) / (t - 1), (A, B, X) -> X < 1), ((t - b) / (t - b), (A, B, X) -> B < 0 || X < B))
    starts = ((gone(a), (A, B) -> 0, (A, B) -> A != 0), (sqrt(b)^2, (A, B) -> B, (A, B) -> B >= 0), (b / b, (A, B) -> 1, (A, B) -> B != 0))
    for (c, C) in coefficients, (f, fine) in forcings, (y0, Y, known) in starts
        r = exact_solution(single(c * y + f, 0, y0; constants=[:a, :b]))
        for (A, B) in ((1, 0), (1, 2), (0, 1), (1, 1), (2, 2), (2, -1)), X in (1 // 2, 2)
            z = evaluate_at(r, :t => X, :a => A, :b => B); admitted = fine(A, B, X) && known(A, B)
            x = big(C(A, B)) * X; expected = Y(A, B) * exp(x) + (x == 0 ? big(X) : X * expm1(x) / x)
            @test admitted ? z.status === :valid && close_to(number(z.value), expected; tolerance=1e-60) : z.status in (:undefined, :undecided)
        end
    end
end

@testset "outside the class" begin
    for (f, words) in ((y^2, "derivative with respect to y is 2*y"), (t * y, "derivative with respect to y is t"), (y + t, "without the term in y it is t"),
                       (sin(y), "cos(y)"), (exp(t) * y, "exp(t)"))
        r = exact_solution(single(f))
        @test r.status === :unsupported && isempty(r.branches) && occursin(words, r.reason)
        @test evaluate_at(r, :t => 1).status === :not_established
        @test_throws ProblemError sample(r, [1])
        @test occursin("The equation stays as stated", repr(r))
    end
    p, q = var(:p), var(:q)
    z = initial_value_problem(first_order_system([q, -p], :t => line, :p => line, :q => line), :t => 0, :p => 1, :q => 0)
    @test exact_solution(z).status === :unsupported && occursin("2 unknowns", exact_solution(z).reason)
end

@testset "a restricted domain" begin
    # y' = -1 on y > 0: the solution 1 - t stays there for t < 1 only.
    z = single(-num(1); i=open_interval(0, Inf))
    r = exact_solution(z)
    @test r.status === :conditional && r.branches[1].value == 1 - t
    @test exact_solution(z; on=closed_interval(0, 1 // 2)).status === :verified
    @test evaluate_at(r, :t => 1 // 2).value == num(1 // 2) && evaluate_at(r, :t => 2).status === :undefined
end

@testset "a formula beyond a gap" begin
    # 1 - t also satisfies y' = -y/y for t > 1, but the solution from t = 0 ends at t = 1, where
    # the right side is undefined. Its formula gives no value of this solution at t = 2.
    r = exact_solution(single(-y / y))
    @test r.status === :conditional && r.branches[1].value == 1 - t
    at(x) = (z = evaluate_at(r, :t => x); (z.status, z.value))
    @test at(-3) == (:valid, num(4)) && at(1 // 2) == (:valid, num(1 // 2)) && at(1) == (:undefined, nothing) && at(2) == (:undecided, nothing)
    z = sample(r, [-3, 1 // 2, 1, 2])
    @test [w.status for w in z] == [:valid, :valid, :undefined, :undecided] && z[4].value === missing && z[4].exact === nothing
    # The same for gaps in the time, in the right side and as a relation.
    for r in (exact_solution(single(t / t, -1, 0)), exact_solution(single(num(1), -1, 0; joint=[Relation(t, :!=, 0)])))
        @test r.status === :conditional && evaluate_at(r, :t => -1 // 2).value == num(1 // 2) && evaluate_at(r, :t => 1).status === :undecided
    end
    # A joint relation holds up to t = sqrt(1/2).
    r = exact_solution(single(num(1), 0, 0; joint=[Relation(y^2 + t^2, :<, 1)]))
    @test evaluate_at(r, :t => 7 // 10).value == num(7 // 10) && evaluate_at(r, :t => 71 // 100).status === :undefined
    # The constants decide where the gap lies. The interval y > 0 needs both ends only, because the solution is monotone.
    r = exact_solution(single(a * y / y, 0, y0; constants=[:a, :y0], assumptions=[Relation(y0, :>, 0)]))
    @test evaluate_at(r, :t => 1, :a => 1).value == 1 + y0 && evaluate_at(r, :t => 1, :a => -3, :y0 => 1).status === :undecided
    r = exact_solution(single(a * y + b, 0, 1 // 4; i=open_interval(0, Inf), constants=[:a, :b]))
    @test r.status === :conditional && evaluate_at(r, :t => 1, :a => -2, :b => 1).status === :valid && evaluate_at(r, :t => 1, :a => -2, :b => -1).status === :undefined
    # A branch whose check failed gives no value.
    r = exact_solution(single(y)); k_ = r.branches[1].check
    open_ = DG.SolutionCheck(k_.system, k_.interval, k_.functions, :unresolved, k_.equations, k_.initial, k_.conditions, "")
    @test evaluate_at(ExactSolution(r.problem, r.interval, :unresolved, r.coefficient, r.forcing, (SolutionBranch("", r.branches[1].value, open_),), ""), :t => 1).status === :not_established
end

@testset "values at a point" begin
    r = exact_solution(problem())
    @test evaluate_at(r, :t => 1, :a => 0, :b => 3, :y0 => 2).value == num(5)
    z = evaluate_at(r, :t => 1, :a => 2, :b => 3, :y0 => 2)
    @test z.status === :valid && close_to(number(z.value), 2exp(big(2)) + 3 * (exp(big(2)) - 1) / 2; tolerance=1e-60)
    @test evaluate_at(r, :t => 0, :a => 7).value == y0
    undecided = evaluate_at(r, :t => 1, :b => 3, :y0 => 2)
    @test undecided.status === :undecided && occursin("a = 0 or not", undecided.reason)
end

@testset "accurate values near a = 0" begin
    r = exact_solution(problem()); forcing(e, T=Float64) = only(sample(r, [1]; constants=(:a => e, :b => 1, :y0 => 0), T))
    # The naive formula fails: exp(1e-18) - 1 is zero in Float64.
    @test (exp(1e-18) - 1) / 1e-18 == 0.0
    for e in (1 // 10^18, -1 // 10^18)
        z = forcing(e)
        @test z.status === :valid && z.value == 1.0 && z.relative_error < 1e-17
    end
    @test forcing(0).value == 1.0 && forcing(0).status === :valid
    # Both signs over many sizes, against b(t + a t^2/2 + a^2 t^3/6 + ...).
    for m in 1:20, sign_ in (1, -1), T in (Float32, Float64)
        e = sign_ // big(10)^m; z = forcing(e, T)
        series = sum(big(e)^(n - 1) / factorial(big(n)) for n in 1:40)
        @test z.status === :valid && abs(z.value - series) <= 2 * eps(T) * series
    end
    # In BigFloat the first term of the series beyond 1 is visible.
    setprecision(BigFloat, 128) do
        z = only(sample(r, [1]; constants=(:a => 1 // 10^18, :b => 1, :y0 => 0), T=BigFloat))
        @test precision(z.value) == 128 && abs(z.value - 1 - big(1) / (2 * big(10)^18)) < 1e-35
    end
end

@testset "samples of an exact solution" begin
    r = exact_solution(problem()); times = [0, 1 // 2, 1, 3]
    for (values, f) in (((:a => -2, :b => 1, :y0 => 2), z -> 1 // 2 + 3 * exp(-2big(z)) / 2), ((:a => 0, :b => 1, :y0 => 2), z -> 2 + z))
        for (z, at) in zip(sample(r, times; constants=values), times)
            @test z.status === :valid && abs(z.value - f(at)) <= 4 * eps(Float64(f(at)))
        end
    end
    # A value next to a zero of the solution keeps its digits.
    z = only(sample(r, [1 // 10^9]; constants=(:a => 1, :b => 1, :y0 => 0))); tiny = expm1(big(1) / 10^9)
    @test abs(z.value - tiny) <= 2 * eps() * tiny
    # What cannot be computed accurately is withheld, and nothing is replaced by zero.
    z = only(sample(r, [1]; constants=(:a => 1, :b => 1, :y0 => 1), tolerance=1e-30))
    @test z.status === :numerically_unresolved && z.value === missing
    z = only(sample(r, [1000]; constants=(:a => 1, :b => 0, :y0 => 1)))         # larger than any Float64
    @test z.status === :numerically_unresolved && z.value === missing
    left = exact_solution(single(-num(1); i=open_interval(0, Inf)))
    z = sample(left, [1 // 2, 2])
    @test z[1].value == 0.5 && z[2].value === missing
    @test_throws ProblemError sample(r, [1]; constants=(:a => 1,))
    @test_throws ProblemError sample(r, [0.5]; constants=(:a => 1, :b => 1, :y0 => 1))
end

@testset "the flow formula" begin
    for a in (0.0, 1e-300, -1e-18, 1e-9, -0.5, 2.0, -30.0), b in (0.0, 1.0, -3.0), y in (0.0, 1.0, 0.7), h in (1e-6, -0.25, 1.0)
        A, B, Y, H = big.((a, b, y, h)); grown = Y * exp(A * H); forced = A == 0 ? B * H : B * expm1(A * H) / A
        # The rounding of x = a h changes exp(x) by the relative amount |x| eps.
        @test abs(DG.linear_flow(a, b, y, h) - (grown + forced)) <= (4 + 2abs(a * h)) * eps() * (abs(grown) + abs(forced))
    end
    # Near the constant solution y = -b/a of a growing equation the terms y0 exp(x) and b h phi(x)
    # are about 3e6 and cancel. The other sum has the terms 1 and 3e-6.
    @test DG.linear_flow(3.0, -3.0, 1.0, 5.0) == 1.0
    @test abs(DG.linear_flow(3.0, -3.0, 1 + 2.0^-40, 5.0) - (1 + exp(big(15)) / big(2)^40)) <= 2 * eps()
end

@testset "what Symbolics.jl does with this class" begin
    # Without further packages its solver has no answer for a numerical or a symbolic coefficient. The
    # guide describes the results with Nemo and SymPy. This was recorded for three versions, the one that
    # the manifests of this repository fix and two that Julia chose in new projects. Another project can
    # contain a version that behaves differently. That is no fault of this package and is only reported.
    S = M0.Symbolics; version = pkgversion(S); recorded = (v"7.0.2", v"7.56.5", v"7.56.11")
    here = normpath(@__DIR__, ".."); own = startswith(normpath(Base.active_project()), here)
    own && @test version == recorded[1]
    τ, A, B, Y = S.variable.((:t, :a, :b, :y))
    message(p, q) = try string(S.symbolic_solve_ode(S.SymbolicLinearODE(Y, τ, [p], q))) catch e; sprint(showerror, e) end
    numerical = occursin("Nemo is required", message(2, 1)) && occursin("Nemo is required", message(0, 1))
    symbolic = occursin("sympy_integrate", message(-A, B))
    # Its test for a homogeneous equation asks for variables, so a constant forcing passes as zero.
    forcing = S.is_homogeneous(S.SymbolicLinearODE(Y, τ, [2], 1)) && !S.is_homogeneous(S.SymbolicLinearODE(Y, τ, [2], B))
    if version in recorded
        @test numerical
        @test symbolic
        @test forcing
    else
        @info "Symbolics.jl $version was not examined for M3.md. Does it behave as recorded?" numerical symbolic forcing
    end
end
