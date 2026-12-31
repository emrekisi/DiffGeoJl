include("setup.jl")

@testset "the seam of a cylinder" begin
    s = seam(); z = geodesic_problem(s, (1, 1), :u => 0, :v => 0); X = coordinates(s); e = geodesic_equations(s)
    # On [0, pi] everything lies in the chart. The end is (-2, 0, pi).
    r = numerical_solution(z, PI; method=Tsit5(), at=[k_ * PI / 4 for k_ in 0:4], abstol=1e-10)
    k_ = compare_along(r, :u => t, :v => t, X[1] => 2cos(t), X[2] => 2sin(t), X[3] => t, squared_speed(e) => 5, X[1]^2 + X[2]^2 => 4)
    @test r.status === :completed && maximum(k_.largest) <= 1e-13
    @test maximum(abs.(evaluate_along(r, X)[end] - [-2, 0, pi])) <= 1e-13
    # The request for [0, 2 pi] ends at the exact bound 7 pi/4. The samples before it are valid.
    for method in (Tsit5(), Vern9())
        r = numerical_solution(z, 2PI; method, at=[k_ * PI / 4 for k_ in 0:8], abstol=1e-10)
        @test r.status === :chart_exit && r.event.restriction == "u < 7*pi/4" && occursin("leaves the declared domain", r.reason)
        lo, hi = big(r.event.inside.t), big(r.event.outside.t)
        @test lo <= 7big(pi) / 4 + 1e-14 && hi >= 7big(pi) / 4 - 1e-14 && hi - lo <= 1e-9
        @test statuses(r) == [fill(:valid, 7); :at_exit; :not_reached] && ismissing(r.samples[end].state)
        @test r.last.t == r.event.inside.t && all(w -> w.state[1] < 7big(pi) / 4, r.steps)
        @test [string(b) for b in r.boundaries] == ["u > -pi/4 (regular)", "u < 7*pi/4 (regular)"]
    end
    # Without a requested time at the seam, and with a narrower event tolerance.
    r = numerical_solution(z, 2PI; method=Vern9(), at=(1, 2PI), abstol=1e-10, event_tolerance=1e-13)
    @test statuses(r) == [:valid, :not_reached] && abs(r.event.inside.t - 7pi / 4) <= 1e-12
    @test r.event.outside.t - r.event.inside.t <= 1e-13 && !occursin("could not be located", r.reason)
    # Closer than neighbouring numbers is impossible, and the reason says so.
    r = numerical_solution(z, 2PI; method=Vern9(), at=(1, 2PI), abstol=1e-10, event_tolerance=1e-17)
    @test r.status === :chart_exit && occursin("could not be located to the event tolerance", r.reason)
end

@testset "a great circle leaves the chart twice" begin
    # The circle through (pi/2, pi) with velocity (1, 1) returns to the equator at t = pi/sqrt(2),
    # where v = 2 pi. The seam is regular, and the poles are not touched.
    r = numerical_solution(geodesic_problem(unit_sphere(), (1, 1), :u => PI / 2, :v => PI), 6; method=Vern9(), abstol=1e-10)
    @test r.status === :chart_exit && r.event.restriction == "v < 2*pi" && abs(r.event.inside.t - pi / sqrt(2)) <= 1e-8
    @test [b.kind for b in r.boundaries] == [:protected, :protected, :regular, :regular]
end

@testset "a meridian runs into the pole" begin
    # u = 1 - t. The chart ends at u = 0, and cot(u) is singular there. The sphere is not.
    r = numerical_solution(geodesic_problem(unit_sphere(), (-1, 0), :u => 1, :v => PI), 2; method=Tsit5(), at=(1 // 2, 2), abstol=1e-9)
    @test r.status === :unresolved_exit && r.event === nothing && statuses(r) == [:valid, :not_reached]
    @test 0 < 1 - r.last.t < 1e-6 && r.last.state[1] > 0 && occursin("u > 0", r.reason)
end

@testset "a right side that does not exist at the boundary" begin
    # y' = -1/(2y), y(0) = 1 on y > 0 has the solution sqrt(1 - t), which ends at t = 1. The run
    # stops close to it, and the last valid state lies before it.
    for on in (positive, line), e in (1e-6, 1e-10)
        r = numerical_solution(problem(-1 / (2y), 0, 1; on), 2; method=Tsit5(), at=(1 // 2, 3 // 4, 2), abstol=e)
        @test r.status === :unresolved_exit && r.event === nothing && statuses(r) == [:valid, :valid, :not_reached]
        @test only(compare_along(r, :y => sqrt(1 - t)).largest) <= 10e && all(w -> w.state[1] > 0, r.steps)
        @test abs(1 - r.unresolved.t) <= 10e && 0 < 1 - r.last.t <= 100e && occursin("y > 0", r.reason) == (on == positive) && occursin("not decided", r.reason)
    end
    # Poles in the time.
    for f in (1 / (t - 1)^2, 1 / (t - 1))
        r = numerical_solution(problem(f, 0, 1), 2; method=Tsit5())
        @test r.status === :unresolved_exit && 0.99 < r.last.t < 1
    end
    # The solution y = t^2/4 of y' = sqrt(y) and the solution y = 0 start at the same point.
    r = numerical_solution(problem(sqrt(y), 0, 0; time=closed_interval(0, Inf), on=closed_interval(0, Inf)), 1; method=Tsit5())
    @test r.status === :unresolved_exit && r.last.t == 0 && length(r.steps) == 1
end

@testset "no valid state where the solution ends" begin
    # (1 - t)^(1/3) solves y' = -1/(3y^2) up to t = 1. A solver can reach this time with a small
    # positive state, which is no value of the solution. For y' = (y - 2)/(y - 2) the state at
    # t = 1 is 2 up to rounding, and the right side does not exist there.
    cubic = problem(-1 / (3y^2), 0, 1; on=positive); hole = problem((y - 2) / (y - 2), 0, 1); past = 1 + 1 // 10^7
    for (z, exact, e) in ((cubic, exp(log(1 - t) / 3), 1e-6), (hole, 1 + t, 1e-8)), method in (Tsit5(), Vern9()), to in (1, past, 2)
        r = numerical_solution(z, to; method, at=unique((1 // 2, 1, to)), abstol=e)
        @test r.status === :unresolved_exit && r.event === nothing && r.last.t < 1 && r.unresolved !== nothing
        @test r.samples[1].status === :valid && all(w -> w.status in (:unresolved, :not_reached), r.samples[2:end]) && all(ismissing, evaluate_along(r, :y)[2:end])
        k_ = compare_along(r, :y => exact); @test k_.times == [num(1 // 2)] && only(k_.largest) <= 10e
        # The end alone as the request.
        r = numerical_solution(z, to; method, abstol=e)
        @test only(statuses(r)) in (:unresolved, :not_reached) && r.last.t < 1 && occursin("no requested time has a valid state", message(() -> compare_along(r, :y => exact)))
    end
    # These runs do reach the requested time, and they keep the state.
    for to in (1, past, 2), T in (Float64, BigFloat)
        r = numerical_solution(cubic, to; method=Tsit5(), at=(min(to, past),), abstol=1e-6, T)
        @test statuses(r) == [:unresolved] && r.samples[1].state == r.unresolved.state && 0.01 < r.unresolved.state[1] < 0.02 && r.unresolved.t == T(min(to, past))
    end
    # A valid state need not be accurate. Next to the end the error is far larger than the tolerance.
    r = numerical_solution(cubic, 2; method=Tsit5(), abstol=1e-6)
    @test 0.1 < r.last.state[1] / cbrt(1 - big(r.last.t)) - 1 < 0.4
end

@testset "the end of a solution at a protected boundary" begin
    # Solutions that end at a known time, where the rate is unbounded. The run has to stop before
    # it, also if the end of the integration is that time itself. Each run is counted.
    w = var(:w)
    fall = initial_value_problem(first_order_system([w, -1 / x^2], :t => line, :x => positive, :w => line), :t => 0, :x => 1, :w => 0)
    cases = ((problem(-1 / (2y), 0, 1; on=positive), 2, 1.0), (problem(-1 / (3y^2), 0, 1; on=positive), 2, 1.0),
        (problem(-2 / (3sqrt(y)), 0, 1; on=positive), 2, 1.0), (problem(-t / y, 0, 1; on=positive), 2, 1.0),
        (fall, 2, pi / sqrt(8)), (problem(-1 / (2y), 0, 10; on=positive), 200, 100.0), (problem(1 / (2y), 1, 1; on=positive), 0, 0.0))
    late = 0
    for (z, to, last_) in cases, method in (Tsit5(), Vern7(), Vern9()), e in (1e-4, 1e-6, 1e-8, 1e-10)
        r = numerical_solution(z, to; method, abstol=e); passed = last_ - r.steps[1].t
        beyond(x) = (x.t - last_) / passed                              # in units of the time that has passed
        @test r.status === :unresolved_exit && r.event === nothing && abs(beyond(r.unresolved)) <= 10e
        @test -100e <= beyond(r.last) < 0
        late += beyond(r.unresolved) > 0
    end
    # One of the 84 unresolved points lies after the end, for y' = -1/(3y^2) with Tsit5() and the
    # tolerance 1e-6. No valid state does.
    @test late <= 1
end

@testset "the end of a solution that grows without a bound" begin
    # The equations exist everywhere, so no boundary announces the end. The computed solution often
    # ends a little late, and it then has a finite state at the end itself. Each run is counted.
    cases = ((y^2, 1, 1), (y^3 / 2, 1, 1), (2y * sqrt(y), 1, 1), (exp(y), 0, 1), (1 + y^2, 0, PI / 2)); latest = -Inf
    for (f, value, last_) in cases, method in (Tsit5(), Vern7(), Vern9()), e in (1e-3, 1e-4, 1e-6, 1e-8, 1e-10)
        r = numerical_solution(problem(f, 0, value), 2; method, at=(1 // 2, last_, 2), abstol=e); end_ = Float64(number(Ex(last_)))
        @test r.status === :failed && statuses(r)[1] === :valid && statuses(r)[2] in (:unresolved, :not_reached) && r.last.t < end_
        @test occursin("The solution may end there", r.reason) && !occursin("close to the boundary", r.reason) && length(compare_along(r, :y => 0).times) == 1
        latest = max(latest, (r.unresolved.t - end_) / (e * end_))
    end
    @test 1 < latest < 100                                              # recorded: 9 tolerances
    # A known limit: nothing is noticed if the run is asked to stop exactly there. A later end reveals it.
    r = numerical_solution(problem(y^2, 0, 1), 1; method=Tsit5(), abstol=1e-6)
    @test r.status === :completed && statuses(r) == [:valid] && r.last.state[1] > 1e6
    @test statuses(numerical_solution(problem(y^2, 0, 1), 1 + 1 // 100; method=Tsit5(), abstol=1e-6, at=(1,))) == [:unresolved]
end

@testset "a graph with a singular rim" begin
    # The hemisphere (u, v, sqrt(1 - u^2 - v^2)): u = sin(t) reaches the rim at t = pi/2 with
    # u' = 0. The solver itself would stay next to it for any length of time and report success.
    s = surface([u, v, sqrt(1 - u^2 - v^2)], :u => line, :v => line; joint=[Relation(u^2 + v^2, :<, 1)])
    z = geodesic_problem(s, (1, 0), :u => 0, :v => 0)
    for (e, gap) in ((1e-6, 1e-2), (1e-8, 1e-3), (1e-10, 1e-4)), to in (2, PI / 2)
        r = numerical_solution(z, to; method=Tsit5(), at=(1, to), abstol=e)
        @test r.status === :unresolved_exit && 0 < pi / 2 - r.last.t < gap && statuses(r) == [:valid, :not_reached]
        @test abs(r.samples[1].state[1] - sin(1)) <= 100e && occursin("closer to the boundary of u^2 + v^2 < 1 than the tolerance of a step", r.reason)
    end
    r = numerical_solution(z, 3 // 2; method=Tsit5(), abstol=1e-10)
    @test r.status === :completed && maximum(compare_along(r, :u => sin(t), :v => 0).largest) <= 1e-8
end

@testset "polar coordinates of the plane" begin
    s = surface([u * cos(v), u * sin(v), 0], :u => line, :v => line); X = coordinates(s); far = (1, 5)
    # The line x = 1, a line that misses the origin by 1/10000, and one that meets it.
    r = numerical_solution(geodesic_problem(s, (0, 1), :u => 1, :v => 0), 5; method=Vern9(), at=far, abstol=1e-11)
    @test r.status === :completed && maximum(compare_along(r, X[1] => 1, X[2] => t).largest) <= 1e-9
    r = numerical_solution(geodesic_problem(s, (-1, 1 // 10^4), :u => 1, :v => 0), 5; method=Vern9(), at=far, abstol=1e-11)
    @test r.status === :completed && maximum(compare_along(r, X[1] => 1 - t, X[2] => t / 10^4).largest) <= 1e-7
    r = numerical_solution(geodesic_problem(s, (-1, 0), :u => 1, :v => 0), 5; method=Vern9(), at=far, abstol=1e-11)
    @test r.status === :unresolved_exit && r.last.t < 1 + 1e-9 && r.last.state[1] > 0 && [string(b) for b in r.boundaries] == ["u != 0 (protected)"]
end

@testset "a short time outside" begin
    # cos(t) exceeds 999/1000 for |t| < 0.0447. Both ends of a long step can lie inside.
    z = initial_value_problem(first_order_system([q, -p], :t => line, :p => open_interval(-Inf, 999 // 1000), :q => line), :t => -1, :p => cos(num(1)), :q => sin(num(1)))
    r = numerical_solution(z, 1; method=Vern9(), abstol=1e-10)
    @test r.status === :chart_exit && r.event.inside.t <= -acos(big(999) / 1000) + 1e-9 <= r.event.outside.t + 2e-9
    # The largest value 1 stays below the bound 1001/1000.
    z = initial_value_problem(first_order_system([q, -p], :t => line, :p => open_interval(-Inf, 1001 // 1000), :q => line), :t => -1, :p => cos(num(1)), :q => sin(num(1)))
    @test numerical_solution(z, 1; method=Vern9(), abstol=1e-10).status === :completed
    # A joint relation: the line y = 1/2 leaves the unit disc at sqrt(3)/2.
    z = initial_value_problem(first_order_system([num(1), num(0)], :t => line, :x => line, :y => line; joint=[Relation(x^2 + y^2, :<, 1)]), :t => 0, :x => 0, :y => 1 // 2)
    r = numerical_solution(z, 3; method=Tsit5())
    @test r.status === :chart_exit && r.event.restriction == "x^2 + y^2 < 1" && abs(r.event.inside.t - sqrt(3) / 2) <= 1e-9
end
