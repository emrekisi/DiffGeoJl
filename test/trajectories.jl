include("surface_setup.jl")

# The numerical driver without a solver package: evaluation, the boundary of the domain, the
# protection of the stages, the reports. The steps come from a small solver defined here.
const p, q, k = var.((:p, :q, :k))
const positive = open_interval(0, Inf)
problem(f, when, value; time=line, on=line, kw...) = initial_value_problem(first_order_system([f], :t => time, :y => on; kw...), :t => when, :y => value)
oscillator(; p_=line) = initial_value_problem(first_order_system([q, -p], :t => line, :p => p_, :q => line), :t => 0, :p => 1, :q => 0)
plan(z, to, at=(to,), T=Float64) = DG.integration_plan(z, to, at, T)
message(f) = try f(); "no error" catch e; e isa ProblemError ? e.msg : rethrow() end
kinds(z, to) = [b.restriction => b.kind for b in plan(z, to).boundaries]

# ---- a solver for the tests ----
"Heun's method of order two with the Euler step as its error estimate. `log_` records the points of evaluation."
Base.@kwdef struct Heun
    log_::Vector{Tuple{Float64,Vector{Float64}}} = []
    break_at::Float64 = Inf                             # raises an interrupt when it passes this time
end
mutable struct HeunState{T}
    guard; t::T; y::Vector{T}; ends::Vector{T}; h::T; options; accepted::Int; rejected::Int; log_; break_at::Float64
end
DG.solver_name(::Heun) = "Heun (test)"
function DG.start_solver(m::Heun, guard, t0::T, y0, t1, stops; minimum_step, options...) where {T}
    h = sign(t1 - t0) * max(abs(t1 - t0) / 100, minimum_step)
    HeunState{T}(guard, t0, y0, T[stops; t1], h, (; minimum_step, options...), 0, 0, m.log_, m.break_at)
end
function DG.solver_step!(x::HeunState{T}) where {T}
    k1, k2 = zero(x.y), zero(x.y); o = x.options
    x.t >= x.break_at && throw(InterruptException())
    while true
        x.accepted + x.rejected >= o.max_steps && return :MaxIters
        left = x.ends[1] - x.t; last_ = abs(x.h) >= abs(left); h = last_ ? left : x.h
        abs(h) < o.minimum_step && !last_ && return :DtLessThanMin
        x.guard(k1, x.y, x.t); trial = x.y + h * k1
        push!(x.log_, (Float64(x.t + h), Float64.(trial))); x.guard(k2, trial, x.t + h)
        new = x.y + h * (k1 + k2) / 2
        e = maximum(abs(h * (k2[i] - k1[i]) / 2) / (o.abstol + o.reltol * max(abs(x.y[i]), abs(new[i]))) for i in eachindex(new))
        if DG.refuse!(x.guard, new, x.t + h)
            x.rejected += 1; x.h = h / 5
        elseif e > 1
            x.rejected += 1; x.h = h * max(T(1 // 5), 9 / (10 * sqrt(e)))
        else
            x.accepted += 1; x.t = last_ ? x.ends[1] : x.t + h; x.y = new; last_ && popfirst!(x.ends)
            x.h = (last_ ? x.h : h) * min(T(5), 9 / (10 * sqrt(max(e, T(1 // 1000)))))
            return :accepted
        end
    end
end
DG.solver_point(x::HeunState) = (x.t, copy(x.y))
DG.solver_counts(x::HeunState) = (x.accepted, x.rejected)
solve(z, to; method=Heun(), kw...) = numerical_solution(z, to; method, abstol=1e-6, kw...)

@testset "no solver without a request" begin
    @test Base.get_extension(DiffGeoJl, :DiffGeoJlOrdinaryDiffEqCoreExt) === nothing
    @test !any(id -> id.name in ("OrdinaryDiffEqCore", "SciMLBase", "DiffEqBase"), keys(Base.loaded_modules))
    for method in (:Tsit5, "Tsit5", nothing)
        @test occursin("no solver is loaded for a method of the type $(typeof(method))", message(() -> numerical_solution(oscillator(), 1; method)))
    end
    @test_throws UndefKeywordError numerical_solution(oscillator(), 1)
end

@testset "evaluation in floating-point numbers" begin
    es = Ex[x * y + sin(x)^2, x / y - PI * sqrt(y), log(y) * exp(-x), abs(x)^3, tan(x) - cos(y), num(7), x]
    for T in (Float32, Float64, BigFloat)
        f = DG.Program(T, es, (:x, :y)); out = zeros(T, length(es)); X, Y = T(3) / 10, T(17) / 10
        @test DG.evaluate!(out, f, X, [Y])
        env = Dict(:x => big(X), :y => big(Y))
        @test all(abs(o - number(e, env)) <= 20 * eps(T) * max(1, abs(number(e, env))) for (o, e) in zip(out, es))
    end
    # Undefined values are reported and never returned.
    f = DG.Program(Float64, Ex[1 / x, sqrt(y), log(y)], (:x, :y)); out = zeros(3)
    @test DG.evaluate!(out, f, 1.0, [1.0]) && !DG.evaluate!(out, f, 0.0, [1.0]) && !DG.evaluate!(out, f, 1.0, [-1.0]) && !DG.evaluate!(out, f, 1.0, [0.0])
    @test !DG.evaluate!(out, f, NaN, [1.0]) && !DG.evaluate!(out, f, 1.0, [Inf])
    # Equal parts are computed once.
    @test length(DG.Program(Float64, Ex[sin(x) * y, sin(x) + y], (:x, :y)).code) == 3
end

@testset "the ends of an interval in numbers of a type" begin
    for T in (Float32, Float64, BigFloat), e in (7PI / 4, num(1 // 3), num(0), num(1), -PI)
        for lower in (true, false)
            z = DG.inner_end(T, e, true, lower); w = lower ? prevfloat(z) : nextfloat(z)
            exact = setprecision(() -> number(e), BigFloat, 1024)
            @test lower ? w <= exact < z : z < exact <= w
        end
    end
    @test DG.inner_end(Float64, num(1), false, false) == 1.0 && DG.inner_end(Float64, num(1), true, false) == prevfloat(1.0)
    @test DG.inner_end(Float64, nothing, true, true) == -Inf
end

"The number of type `T` nearest to an exact value, by the rounding of 1024-bit numbers."
nearest(::Type{T}, e) where {T} = (z = setprecision(() -> number(Ex(e)), BigFloat, 1024); T === BigFloat ? BigFloat(z; precision=precision(BigFloat)) : T(z))
exactly(x) = Rational{BigInt}(x)

@testset "the times become numbers" begin
    # The nearest number of 1/10, 1/3 or pi lies on one side of it, below or above. That is no exit:
    # the equation y' = 1 holds on the whole line.
    for T in (Float32, Float64, BigFloat), (from, to) in ((0, 1 // 10), (1 // 10, 0), (0, 1 // 3), (1, 1 // 3), (1 // 3, 1), (PI, 4), (4, PI), (0, -PI), (1 // 3, 1 // 10), (0, PI / (4sqrt(num(2)))))
        z = problem(num(1), from, 0); pl = plan(z, to, (from, to), T)
        @test (pl.start, pl.finish) == (nearest(T, from), nearest(T, to)) && pl.grid == [pl.start, pl.finish]
        r = solve(z, to; at=(from, to), T)
        @test r.status === :completed && [w.status for w in r.samples] == [:valid, :valid] && r.last.t == pl.finish && r.event === nothing
    end
    # The declared interval ends exactly there, so the end becomes the next number inside of it.
    for T in (Float32, Float64, BigFloat), e in (num(1 // 10), num(1 // 3), num(7 // 10), PI, -PI / 7, sqrt(num(2)))
        exact = setprecision(() -> number(e), BigFloat, 1024)
        pl = plan(problem(num(1), e - 1, 0; time=closed_interval(e - 1, e)), e, (e,), T)
        @test pl.finish <= exact < nextfloat(pl.finish) && pl.grid == [pl.finish]
        pl = plan(problem(num(1), e, 0; time=closed_interval(e, e + 1)), e + 1, (e,), T)
        @test prevfloat(pl.start) < exact <= pl.start && pl.grid == [pl.start]
        # The same for a relation that only restricts the time, here backward.
        pl = plan(problem(num(1), e + 1, 0; joint=[Relation(t, :>=, e)]), e, (e,), T)
        @test prevfloat(pl.finish) < exact <= pl.finish
    end
    r = solve(problem(num(1), 0, 0; time=closed_interval(0, 1 // 10)), 1 // 10)
    @test r.status === :completed && r.last.t == prevfloat(0.1) && only(r.samples).time == num(1 // 10)
    @test_throws ProblemError solve(problem(num(1), 0, 0; time=open_interval(-1, 1 // 10)), 1 // 10)
    @test_throws ProblemError solve(problem(num(1), 0, 0; time=open_interval(-1 // 10, 1)), -1 // 10)
end

@testset "rounding does not move a stage beyond a singular time" begin
    # The segment ends where the right side stops to exist, and the nearest number lies outside of it.
    @test exactly(nearest(Float64, 1 // 3)) < 1 // 3 && exactly(nearest(Float64, 1 // 10)) > 1 // 10
    for (f, from, to, inside) in ((sqrt(t^2 - 1 // 9), 1 // 3, 1, x -> x >= 1 // 3), (sqrt(1 // 100 - t^2), 0, 1 // 10, x -> x <= 1 // 10), (sqrt(t^2 - 1 // 9), 1, 1 // 3, x -> x >= 1 // 3),
                                  ((t - 1 // 3) / (t - 1 // 3), 1 // 3 + 1 // big(10)^20, 1, x -> x > 1 // 3), ((t - 1 // 3) / (t - 1 // 3), 1, 1 // 3 + 1 // big(10)^20, x -> x > 1 // 3),
                                  (log(t), 1 // big(10)^400, 1, x -> x > 0))
        method = Heun(); r = solve(problem(f, from, 0), to; method, abstol=1e-3)
        @test inside(exactly(r.steps[1].t)) && all(w -> inside(exactly(w[1])), method.log_) && all(w -> all(isfinite, w[2]), method.log_)
        @test r.status === :completed && r.last.t == plan(problem(f, from, 0), to).finish
    end
end

@testset "requested times that are the same number" begin
    tiny = 1 // big(10)^18; z(from) = problem(num(1), from, 0)
    for T in (Float32, Float64), (from, to, x) in ((1, 2, 1 + tiny), (1, 2, 2 - tiny), (2, 1, 1 + tiny), (2, 1, 2 - tiny), (0, 1, 1 - tiny), (1, 0, 1 - tiny), (0, 1 // 10, 1 // 10 - tiny))
        for at_ in ((x,), (from, x), (x, to), (from, x, to))
            @test occursin("the same number of type $T", message(() -> plan(z(from), to, at_, T)))
        end
    end
    # A BigFloat tells them apart.
    pl = plan(z(1), 2, (1, 1 + tiny, 2 - tiny, 2), BigFloat)
    @test pl.start == pl.grid[1] < pl.grid[2] < pl.grid[3] < pl.grid[4] == pl.finish
    @test only(solve(z(1), 2; at=(1 + tiny,), T=BigFloat).samples).status === :valid
    # A request that equals an end keeps its number, however it is written. Any other time counts once.
    @test plan(z(1), 2, (num(1 // 2) + 1 // 2, sqrt(num(4)))).grid == [1.0, 2.0] && plan(z(1 // 3), 1, (sqrt(num(1 // 9)), 1)).grid == [1 / 3, 1.0]
    for at_ in ((3 // 2, 3 // 2), (1, 1), (2, 2), (1, 1, 2), (1, 2, 2))
        @test occursin("is requested twice", message(() -> plan(z(1), 2, at_)))
    end
    # The two ends themselves, and a time that is no Float64.
    @test occursin("the same number", message(() -> plan(z(1), 1 + tiny))) && occursin("too large", message(() -> plan(z(0), big(10)^400)))
end

@testset "an interval without two numbers" begin
    # The ends of a declared interval move inward only. Without a number between them they would change places.
    for (T, lo, hi) in ((Float32, 100000001, 100000002), (Float64, 1 + 1 // big(10)^18, 1 + 2 // big(10)^18), (Float64, big(10)^17 + 1, big(10)^17 + 2))
        for (from, to) in ((lo, hi), (hi, lo)), at_ in ((), (to,), (from, to), ((lo + hi) // 2,))
            for time in (closed_interval(lo, hi), closed_interval(lo, Inf))
                @test occursin("no number of type $T lies between the times", message(() -> plan(problem(num(1), from, 0; time), to, at_, T)))
            end
            @test occursin("are the same number of type $T", message(() -> plan(problem(num(1), from, 0), to, at_, T)))
        end
    end
    # One number between the ends is not enough. Two are, also if they are neighbours.
    for (from, to) in ((100000001, 100000010), (100000010, 100000001))
        @test occursin("are the same number of type Float32", message(() -> plan(problem(num(1), from, 0; time=closed_interval(100000001, 100000010)), to, (), Float32)))
    end
    for (T, lo, hi) in ((Float32, 100000001, 100000017), (Float32, 1, exactly(nextfloat(1f0))), (Float64, 1, exactly(nextfloat(1.0)))), (from, to) in ((lo, hi), (hi, lo))
        r = solve(problem(num(1), from, 0; time=closed_interval(lo, hi)), to; at=(from, to), T)
        @test r.status === :completed && only(r.last.state) == r.last.t - r.steps[1].t && sign(only(r.last.state)) == sign(to - from)
    end
    # The numbers follow the exact times in both directions.
    for T in (Float32, Float64, BigFloat), (from, to) in ((1 // 3, 2), (2, 1 // 3)), time in (line, closed_interval(1 // 3, 2))
        at_ = sort([1 // 3, 1 // 3 + 1 // 10^6, 1 // 2, 7 // 10, 2 - 1 // 10^6, 2]; rev=to < from); pl = plan(problem(num(1), from, 0; time), to, at_, T)
        @test issorted([pl.start; pl.grid; pl.finish]; rev=to < from) && allunique(pl.grid)
    end
end

@testset "regular and protected boundaries" begin
    # The cylinder: the equations u'' = v'' = 0 do not see the end of the chart.
    s = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI / 4, 7PI / 4), :v => line)
    @test kinds(geodesic_problem(s, (1, 1), :u => 0, :v => 0), 1) == ["u > -pi/4" => :regular, "u < 7*pi/4" => :regular]
    # The sphere: the poles are singular for cot(u), and the seam is not.
    z = geodesic_problem(specialize(sphere(), :R => 1), (1, 1), :u => PI / 2, :v => PI)
    @test kinds(z, 1) == ["u > 0" => :protected, "u < pi" => :protected, "v > 0" => :regular, "v < 2*pi" => :regular]
    # A smaller band around the equator has regular ends.
    z = geodesic_problem(restrict(specialize(sphere(), :R => 1), :u => open_interval(PI / 4, 3PI / 4)), (1, 1), :u => PI / 2, :v => PI)
    @test all(b -> b.second === :regular, kinds(z, 1))
    # y > 0 is needed by 1/y and by the derivative of sqrt(y), but not by y^2.
    @test kinds(problem(1 / y, 0, 1; on=positive), 1) == ["y > 0" => :protected]
    @test kinds(problem(sqrt(y), 0, 1; on=closed_interval(0, Inf)), 1)[1] == ("y >= 0" => :protected)
    @test kinds(problem(y^2, 0, 1; on=positive), 1) == ["y > 0" => :regular]
    @test kinds(problem(abs(y), 0, 1; on=positive), 1) == ["y > 0" => :protected]     # continuous, but not differentiable at 0
    @test kinds(problem(1 / (y + 1), 0, 1; on=positive), 1) == ["y > 0" => :regular]
    # A restriction that nobody declared, in the unknown or in the time.
    @test kinds(problem(1 / y, 0, 1), 1) == ["y != 0" => :protected]
    @test kinds(problem(1 / (t - 1), 0, 1), 2) == ["t - 1 != 0" => :protected]
    @test kinds(problem(1 / (t - 1), 0, 1), 1 // 2) == []           # not reached by this segment
    # Joint relations.
    disc(f) = initial_value_problem(first_order_system([f, num(0)], :t => line, :x => line, :y => line; joint=[Relation(x^2 + y^2, :<, 1)]), :t => 0, :x => 0, :y => 0)
    @test kinds(disc(num(1)), 1) == ["x^2 + y^2 < 1" => :regular] && kinds(disc(sqrt(1 - x^2 - y^2)), 1)[1].second === :protected
end

@testset "requests that are refused" begin
    z = problem(k * y, 0, 1; constants=[:k])
    @test occursin("needs a value for k", message(() -> solve(z, 1))) && solve(z, 1; constants=(:k => 1,)).status === :completed
    for (to, at_) in ((0, (0,)), (1, (2,)), (1, (-1,)), (1, (1 // 2, 1 // 4)), (0.5, (0.5,)), (1, (0.5,)), (t, (t,)), (num(1) / 0, (1,)))
        @test message(() -> solve(oscillator(), to; at=at_)) != "no error"
    end
    for option in ((; abstol=0), (; abstol=-1), (; abstol=NaN), (; reltol=0), (; reltol=Inf), (; max_steps=0), (; minimum_step=0), (; event_tolerance=-1))
        @test message(() -> numerical_solution(oscillator(), 1; method=Heun(), option...)) != "no error"
    end
    # The end lies outside of the declared time.
    @test message(() -> solve(problem(y, 0, 1; time=closed_interval(0, 1)), 2)) != "no error"
    # Two times that are the same Float64.
    @test occursin("the same number", message(() -> solve(oscillator(), 1; at=(1 // 2, 1 // 2 + 1 // big(10)^30))))
    # Initial data that need more than their simplified values show, after one constant and after both.
    z = problem(num(1), 0, 1 / (k - 1) - 1 / (k - 1); constants=[:k, :q])
    @test_throws ProblemError solve(specialize(z, :q => 1), 1; constants=(:k => 1,))
    @test_throws ProblemError solve(z, 1; constants=(:k => 1, :q => 1))
    @test solve(specialize(z, :q => 1), 1; constants=(:k => 2,)).status === :completed
    # An initial value that is admissible, but not after rounding.
    @test occursin("after rounding", message(() -> solve(problem(num(1), 0, 1 - 1 // big(10)^30; on=open_interval(0, 1)), 1)))
    open_ = initial_value_problem(first_order_system([1 / y], :t => line, :y => line; constants=[:k]), :t => 0, :y => k)
    @test_throws ProblemError solve(open_, 1; constants=(:k => 0,))
end

@testset "a completed integration" begin
    r = solve(oscillator(), PI; at=(0, PI / 4, PI / 2, PI))
    @test r.status === :completed && isempty(r.reason) && r.event === nothing && r.diagnostics.solver == "Heun (test)"
    @test [w.status for w in r.samples] == fill(:valid, 4) && r.samples[1].state == [1.0, 0.0]
    @test r.last.t == Float64(pi) && r.steps[1].t == 0.0 && issorted([w.t for w in r.steps])
    k_ = compare_along(r, :p => cos(t), :q => -sin(t), p^2 + q^2 => 1)
    @test maximum(k_.largest) < 1e-3 && k_.names == ["p", "q", "p^2 + q^2"] && length(k_.times) == 4
    # Backward in time, with constants, in other precisions.
    z = problem(k * y, 0, 1; constants=[:k])
    r = solve(z, -1; constants=(:k => 2,), at=(-1 // 2, -1))
    @test r.status === :completed && compare_along(r, :y => exp(k * t)).largest[1] < 1e-4 && r.diagnostics.smallest_step > 0
    for T in (Float32, BigFloat)
        r = solve(z, 1; constants=(:k => 2,), T)
        @test r isa NumericalSolution{T} && r.diagnostics.precision == precision(T) && r.status === :completed
    end
    # The values along the path come from the raw states. A value that does not exist is missing.
    r = solve(oscillator(), PI; at=(0, PI / 2, PI))
    @test evaluate_along(r, :p) == [w.state[1] for w in r.samples] && length(evaluate_along(r, p^2; at=:steps)) == length(r.steps)
    @test evaluate_along(r, (p, q))[1] == [1.0, 0.0] && ismissing(evaluate_along(r, 1 / q)[1])
    @test_throws ProblemError evaluate_along(r, k)
    @test_throws ProblemError evaluate_along(r, p; at=:grid)
    @test_throws ProblemError compare_along(r, :p => q)
end

@testset "a regular exit" begin
    s = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI / 4, 7PI / 4), :v => line)
    r = solve(geodesic_problem(s, (1, 1), :u => 0, :v => 0), 2PI; at=[k * PI / 4 for k in 0:8])
    @test r.status === :chart_exit && occursin("u < 7*pi/4", r.reason) && r.event.restriction == "u < 7*pi/4"
    exit_ = DG.inner_end(Float64, 7PI / 4, true, false)               # the last Float64 below 7 pi/4
    @test r.event.inside.t <= exit_ < r.event.outside.t && r.event.outside.t - r.event.inside.t <= r.diagnostics.event_tolerance < 1e-9
    @test [w.status for w in r.samples] == [fill(:valid, 7); :at_exit; :not_reached] && ismissing(r.samples[9].state)
    # The reported path ends at the exit. Every state in it lies in the chart.
    @test r.last.t == r.event.inside.t && all(w -> -pi / 4 < w.state[1] <= exit_, r.steps) && r.diagnostics.located > 0
    @test length(compare_along(r, :u => t, :v => t).times) == 7
    @test ismissing(evaluate_along(r, :u)[9]) && !ismissing(evaluate_along(r, :u)[8])
    # The other end, backward in time.
    r = solve(geodesic_problem(s, (1, 1), :u => 0, :v => 0), -2)
    @test r.status === :chart_exit && r.event.restriction == "u > -pi/4" && abs(r.event.inside.t + pi / 4) <= 1e-8
    # A moment outside between two states inside: cos(t) is above 999/1000 only for |t| < 0.0448.
    z = initial_value_problem(first_order_system([q, -p], :t => line, :p => open_interval(-Inf, 999 // 1000), :q => line), :t => -1, :p => cos(num(1)), :q => sin(num(1)))
    r = solve(z, 1; event_tolerance=1e-6)
    @test r.status === :chart_exit && abs(r.event.inside.t + acos(0.999)) < 1e-3 && r.steps[end].state[1] < 0.999
    # A joint relation.
    z = initial_value_problem(first_order_system([num(1), num(0)], :t => line, :x => line, :y => line; joint=[Relation(x^2 + y^2, :<, 1)]), :t => 0, :x => 0, :y => 1 // 2)
    r = solve(z, 3)
    @test r.status === :chart_exit && r.event.restriction == "x^2 + y^2 < 1" && abs(r.event.inside.t - sqrt(3) / 2) < 1e-8
end

@testset "a protected boundary is never evaluated" begin
    # y y' = -1/2 on y > 0, y = sqrt(1 - t). The right side does not exist at t = 1.
    for on in (positive, line)
        method = Heun(); r = solve(problem(-1 / (2y), 0, 1; on), 2; method, at=(1 // 2, 3 // 4, 2))
        @test r.status === :unresolved_exit && r.event === nothing && occursin("whether the solution reaches it is not decided", r.reason)
        @test [w.status for w in r.samples] == [:valid, :valid, :not_reached] && r.last.t < 1.01 && r.last.state[1] > 0
        @test all(w -> w.state[1] > 0, r.steps) && r.last.t < 1 && occursin("sooner than the tolerances can resolve", r.reason)
        # The constant rate -y/y = -1 lets the steps grow, so trial stages beyond the boundary are
        # asked for. None of them is evaluated.
        method = Heun(); r = solve(problem(-y / y, 0, 1; on), 2; method)
        asked = count(w -> w[2][1] <= 0, method.log_); @test asked > 0 && r.diagnostics.refused >= 1
        @test r.status === :unresolved_exit && 1 - 1e-4 < r.last.t < 1 && all(w -> w.state[1] > 0, r.steps)
    end
    # A pole in the time: no stage at t = 1 or later is used.
    for g in (t - 1, (t - 1)^2)
        r = solve(problem(1 / g, 0, 1), 2; abstol=1e-5)
        @test r.status === :unresolved_exit && 0.999 < r.last.t < 1 && occursin("the boundary of $(text(g)) != 0", r.reason)
    end
    # A double zero of the denominator between two stages of one step: 1/(t - 1)^2 is positive on
    # both sides, so only the box of the stages can notice it. The interval of the time does.
    r = solve(problem(1 / (1000 * (3t - 1)^2), 0, 0), 1; abstol=1.0)
    @test r.status === :unresolved_exit && r.last.t < 1 / 3
end

@testset "a state next to a protected boundary is not a valid one" begin
    # y = 1 - t and y = 1 + t with a right side that does not exist at y = 0 or y = 2. The state at
    # t = 1 - 1e-7 is closer to it than the tolerance 1e-6.
    near = 1 - 1 // 10^7
    for (z, exact) in ((problem(-y / y, 0, 1; on=positive), 1 - t), (problem(-y / y, 0, 1), 1 - t), (problem((y - 2) / (y - 2), 0, 1), 1 + t)), to in (near, 1, 2)
        seen = Float64[]; r = solve(z, to; at=unique((1 // 2, near, to)), stop=(x, w) -> (push!(seen, x); false))
        @test r.status === :unresolved_exit && r.event === nothing && occursin("closer to the boundary of", r.reason)
        @test [w.status for w in r.samples] == [:valid; :unresolved; fill(:not_reached, length(r.samples) - 2)]
        # It is kept for a diagnosis, apart from the valid states and from the last of them.
        @test r.unresolved.t == r.samples[2].t == Float64(near) && r.unresolved.state == r.samples[2].state && abs(r.unresolved.state[1] - (exact == 1 - t ? 1e-7 : 2 - 1e-7)) < 1e-12
        @test r.last === r.steps[end] && r.last.t < r.unresolved.t && all(w -> w.t < r.unresolved.t, r.steps) && seen == [w.t for w in r.steps]
        # Neither the comparison nor the values of an expression use it.
        k_ = compare_along(r, :y => exact)
        @test k_.times == [num(1 // 2)] && only(k_.largest) < 1e-12
        @test evaluate_along(r, :y)[1] == r.samples[1].state[1] && all(ismissing, evaluate_along(r, :y)[2:end]) && length(evaluate_along(r, :y; at=:steps)) == length(r.steps)
        out = repr(r); @test occursin("unresolved state at t = 0.9999999", out) && occursin("valid states at 1 of $(length(r.samples)) requested times", out)
    end
    r = solve(problem(-y / y, 0, 1), 2; at=(near, 2))
    @test occursin("no requested time has a valid state", message(() -> compare_along(r, :y => 1 - t)))
    # The given start stays valid. A regular exit next to the protected boundary is not claimed.
    r = solve(problem(-y / y, 0, 1 // 10^7), 1; at=(0, 1))
    @test r.status === :unresolved_exit && r.unresolved === nothing && [w.status for w in r.samples] == [:valid, :not_reached] && length(r.steps) == 1
    both = initial_value_problem(first_order_system([num(1), -y / y], :t => line, :x => open_interval(-Inf, near), :y => positive), :t => 0, :x => 0, :y => 1)
    r = solve(both, 2)
    @test r.status === :unresolved_exit && r.event === nothing && r.unresolved !== nothing
    # The other ways to end leave no such state.
    @test solve(oscillator(), 1).unresolved === nothing && solve(oscillator(), 100; max_steps=20).unresolved === nothing
end

@testset "the guard" begin
    pl = plan(problem(1 / y, 0, 1), 1); g = DG.Guard(pl, 0.0, [1.0]); dy = [NaN]
    g(dy, [2.0], 0.5); @test dy == [0.5] && isempty(g.flag)
    # A point on or beyond the boundary gets the last rate and marks the step.
    for bad in (0.0, -1.0, NaN)
        g(dy, [bad], 0.5); @test dy == [0.5] && !isempty(g.flag)
        @test DG.refuse!(g, [2.0], 0.5) && isempty(g.flag)          # refused although its end is fine, and the next trial is fresh
    end
    @test g.refused == 3 && !DG.refuse!(g, [2.0], 0.5)
    @test DG.refuse!(g, [-2.0], 0.5)                                  # the end itself
    # Two harmless points on both sides of a double pole: the box between them contains it.
    pl = plan(initial_value_problem(first_order_system([1 / y^2], :t => line, :y => line), :t => 0, :y => 1), 1); g = DG.Guard(pl, 0.0, [1.0])
    g(dy, [-1.0], 0.5); @test DG.refuse!(g, [1.0], 0.5)
    # Values that overflow are not finite and are refused as well.
    pl = plan(problem(exp(y), 0, 1), 1); g = DG.Guard(pl, 0.0, [1.0]); g(dy, [1.0], 0.0); g(dy, [1e4], 0.5)
    @test dy == [exp(1.0)] && DG.refuse!(g, [1.0], 0.5) && g.reason == DG.NOT_FINITE
end

@testset "failures and interruptions keep the computed part" begin
    r = solve(oscillator(), 100; max_steps=20, at=(1 // 100, 100))
    @test r.status === :step_budget && DG.attempts(r.diagnostics) == 20 && occursin("budget of 20 trial steps", r.reason)
    @test [w.status for w in r.samples] == [:valid, :not_reached] && r.last.t == r.steps[end].t < 100 && r.diagnostics.code === :MaxIters
    r = solve(oscillator(), 100; stop=(t, w) -> t > 1)
    @test r.status === :interrupted && 1 < r.last.t < 1.5 && occursin("given as stop", r.reason)
    r = solve(oscillator(), 100; stop=(t, w) -> (w .= 0; false), max_steps=5)       # the state it sees is a copy
    @test r.last.state[1] > 0.5
    r = solve(oscillator(), 100; method=Heun(; break_at=0.5))
    @test r.status === :interrupted && r.last.t >= 0.5 && occursin("interrupted after", r.reason) && length(r.steps) > 1
    @test_throws ErrorException solve(oscillator(), 1; stop=(t, w) -> error("a mistake in the function"))
    # y' = y^2 from 1 has no solution beyond t = 1. The solver gives up, and nothing is claimed.
    r = solve(problem(y^2, 0, 1), 2)
    @test r.status in (:failed, :step_budget) && r.last.t < 1.01 && r.last.state[1] > 100 && ismissing(r.samples[1].state)
    # The computed solution passes t = 1. Its states there are kept as unresolved and are not among the valid ones.
    r = solve(problem(y^2, 0, 1), 2; at=(1 // 2, 1, 2), abstol=1e-4)
    @test r.status === :failed && [w.status for w in r.samples] == [:valid, :unresolved, :not_reached] && r.samples[2].state[1] > 1e4
    @test r.last === r.steps[end] && 0.98 < r.last.t < 1 <= r.unresolved.t && r.unresolved.state[1] > r.samples[2].state[1]
    @test compare_along(r, :y => 1 / (1 - t)).times == [num(1 // 2)] && ismissing(evaluate_along(r, :y)[2]) && occursin("The solution may end there", r.reason)
    # A right side that overflows although no boundary is near.
    r = solve(problem(exp(exp(y)), 0, 6), 1)
    @test r.status === :failed && length(r.steps) >= 1 && !isempty(r.reason)
    # A start next to a protected boundary: no step is made.
    r = solve(problem(sqrt(y), 0, 0; time=closed_interval(0, Inf), on=closed_interval(0, Inf)), 1)
    @test r.status === :unresolved_exit && length(r.steps) == 1 && r.last.t == 0
end

@testset "printed reports" begin
    s = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI / 4, 7PI / 4), :v => line)
    out = repr(solve(geodesic_problem(s, (1, 1), :u => 0, :v => 0), 2PI; at=(PI, 2PI)))
    for words in ("Numerical solution of u' = du, v' = dv, du' = 0, dv' = 0", "for t from 0 to 2*pi   [chart_exit]", "exit between t = ", "last valid state at t = ",
                  "valid states at 1 of 2 requested times", "boundaries: u > -pi/4 (regular), u < 7*pi/4 (regular)", "Heun (test), Float64 with 53 bits, abstol 1.0e-6")
        @test occursin(words, out)
    end
end
