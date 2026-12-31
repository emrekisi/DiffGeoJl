include("setup.jl")

@testset "the extension" begin
    ext = Base.get_extension(DiffGeoJl, :DiffGeoJlOrdinaryDiffEqCoreExt)
    @test ext isa Module
    # The report names the method and the versions that were used.
    core = pkgversion(ext.Solver); r = numerical_solution(oscillator(), 1; method=Tsit5())
    @test r.diagnostics.solver == "Tsit5 (OrdinaryDiffEqTsit5 $(pkgversion(parentmodule(Tsit5))), OrdinaryDiffEqCore $core)"
    # `using` both packages leaves no exported name ambiguous.
    used = (parentmodule(Tsit5), parentmodule(Vern9))
    clash = [n for m in used for n in names(m) if n in names(DiffGeoJl) && isdefined(m, n) && getfield(m, n) !== getfield(DiffGeoJl, n)]
    @test isempty(clash)
end

@testset "why the solver is used in this way" begin
    # Two observations on the pinned versions that `M3.md` reports. They do not involve this package.
    S = Base.get_extension(DiffGeoJl, :DiffGeoJlOrdinaryDiffEqCoreExt).SciMLBase
    # The first step of the integrator, 0.1, is cut by a stop time at 0.05. Its end is accurate. Its
    # interpolation is not, because it still divides by 0.1. Requested times are therefore stop
    # times, and exits are not interpolated. The dense output of `solve` is not affected.
    swing!(d, y, _, _) = (d[1] = y[2]; d[2] = -y[1]; nothing)
    gap(y, t) = maximum(abs, y - [cos(t), -sin(t)])
    for m in (Tsit5(), Vern7(), Vern9())
        i = S.init(S.ODEProblem(swing!, [1.0, 0.0], (0.0, 1.0)), m; abstol=1e-6, reltol=1e-6, dt=0.1, tstops=[0.05], save_everystep=false, calck=true)
        S.step!(i)
        @test i.t == 0.05 && gap(i.u, 0.05) < 1e-11 && 1e-5 < gap(i(0.025), 0.025) < 1e-3 && i.dt == 0.1
        r = S.solve(S.ODEProblem(swing!, [1.0, 0.0], (0.0, 1.0)), m; abstol=1e-6, reltol=1e-6, dt=0.1, tstops=[0.05])
        @test 0.05 in r.t && gap(r(0.025), 0.025) < 1e-10
    end
    # The geodesic u = sin(t) of the hemisphere in the graph chart, u'' = -u u'^2/(1 - u^2), with the
    # end of each step kept in |u| < 1. All runs report success at t = 2, and none of them is right.
    rim!(d, y, _, _) = (d[1] = y[2]; d[2] = -y[1] * y[2]^2 / (1 - y[1]^2); nothing)
    for m in (Tsit5(), Vern7(), Vern9()), e in (1e-6, 1e-8, 1e-10)
        r = S.solve(S.ODEProblem(rim!, [0.0, 1.0], (0.0, 2.0)), m; abstol=e, reltol=e, isoutofdomain=(y, _, _) -> !(abs(y[1]) < 1), verbose=false)
        @test S.successful_retcode(r) && r.t[end] == 2 && abs(r.u[end][1] - sin(2)) > 0.01
    end
end

@testset "methods that are not accepted" begin
    # The protection of the stages needs one-step methods with explicit stages and an error estimate.
    @test occursin("not supported", message(() -> numerical_solution(oscillator(), 1; method=AutoTsit5(Tsit5()))))
    for method in (:Tsit5, "Tsit5", Tsit5, nothing)
        @test occursin("no solver is loaded for a method of the type", message(() -> numerical_solution(oscillator(), 1; method)))
    end
    @test_throws UndefKeywordError numerical_solution(oscillator(), 1)
end

@testset "requests outside of the problem" begin
    z = problem(k * y, 0, 1; constants=[:k])
    @test occursin("needs a value for k", message(() -> numerical_solution(z, 1; method=Tsit5())))
    @test occursin("no value", message(() -> numerical_solution(oscillator(), 1; method=Tsit5(), constants=(:k => 1,)))) ||
        message(() -> numerical_solution(oscillator(), 1; method=Tsit5(), constants=(:k => 1,))) != "no error"
    for (to, at_) in ((0, (0,)), (1, (2,)), (1, (1 // 2, 1 // 4)), (1.0, (1,)), (1, (0.5,)))
        @test message(() -> numerical_solution(oscillator(), to; method=Tsit5(), at=at_)) != "no error"
    end
    for option in ((; abstol=0), (; reltol=-1), (; max_steps=0), (; minimum_step=0), (; event_tolerance=0))
        @test message(() -> numerical_solution(oscillator(), 1; method=Tsit5(), option...)) != "no error"
    end
end

@testset "budget, interruption and failure" begin
    # The budget counts trial steps, and it is exact.
    for (n, method) in ((20, Tsit5()), (1, Vern9()))
        r = numerical_solution(oscillator(), 200; method, max_steps=n)
        @test r.status === :step_budget && DG.attempts(r.diagnostics) == n && r.last.t < 200 && statuses(r) == [:not_reached]
    end
    r = numerical_solution(oscillator(), 200; method=Tsit5(), at=(1 // 100, 200), max_steps=20)
    @test statuses(r) == [:valid, :not_reached] && only(compare_along(r, :p => cos(t)).largest) <= 1e-8
    r = numerical_solution(oscillator(), 200; method=Tsit5(), stop=(t, w) -> t > 1)
    @test r.status === :interrupted && 1 < r.last.t < 2
    # What the keyboard interrupt raises, after a step. The computed part is returned.
    r = numerical_solution(oscillator(), 200; method=Tsit5(), stop=(t, w) -> t > 1 && throw(InterruptException()))
    @test r.status === :interrupted && 1 < r.last.t < 2 && length(r.steps) > 1 && abs(r.last.state[1] - cos(r.last.t)) <= 1e-6
    # The solution 1/(1 - t) of y' = y^2 ends at t = 1. No value is invented after it.
    r = numerical_solution(problem(y^2, 0, 1), 2; method=Tsit5(), at=(1 // 2, 2))
    @test r.status === :failed && statuses(r) == [:valid, :not_reached] && abs(r.unresolved.t - 1) <= 1e-6 && r.unresolved.state[1] > 1e6
    @test 1 - 1e-5 < r.last.t < 1 && all(w -> w.t < 1, r.steps)
    @test isempty(r.boundaries) && occursin("no boundary is near", r.reason) || occursin("no finite value", r.reason)
    # A minimum step that is too large for the tolerance.
    r = numerical_solution(oscillator(), 200; method=Tsit5(), abstol=1e-10, minimum_step=1)
    @test r.status === :failed && r.diagnostics.minimum_step == 1.0
end

@testset "requested times are reached exactly" begin
    times = [k_ // 7 for k_ in 0:14]; r = numerical_solution(oscillator(), 2; method=Vern7(), at=times)
    @test [w.time for w in r.samples] == num.(times) && [w.t for w in r.samples] == Float64.(times)
    @test all(w -> any(x -> x.t == w.t && x.state == w.state, r.steps), r.samples)
    # They do not change the tolerance of the steps, and the result agrees with a run without them.
    direct = numerical_solution(oscillator(), 2; method=Vern7())
    @test maximum(abs.(direct.last.state - r.last.state)) <= 1e-7
    # Ends that are no binary fractions, in both directions. Rounding them is no exit from the line.
    for T in (Float32, Float64, BigFloat), (from, to) in ((0, 1 // 10), (1, 1 // 3), (1 // 3, 1), (PI, 4))
        r = numerical_solution(problem(num(1), from, 0), to; method=Tsit5(), at=(from, to), T)
        @test r.status === :completed && statuses(r) == [:valid, :valid] && abs(r.last.state[1] - (r.last.t - r.steps[1].t)) <= 8eps(T)
    end
    for T in (Float32, Float64), at_ in ((1 + 1 // 10^18,), (1 + 1 // 10^18, 2), (1, 2 - 1 // 10^18))
        @test occursin("the same number of type $T", message(() -> numerical_solution(problem(num(1), 1, 0), 2; method=Tsit5(), at=at_, T)))
    end
end

@testset "requested times that are closer than the smallest step" begin
    # Only a step that the method chooses has to be as long as `minimum_step`. The step to a requested
    # time can be shorter, also the first one, and it says nothing about the step after it.
    for T in (Float32, Float64, BigFloat), way in (1, -1)
        e = Rational{BigInt}(eps(one(T)))
        for (from, to, at_) in ((1, 1 + way, (1 + way * e, 1 + way)), (1, 1 + way * e, (1 + way * e,)),     # next to the start
                                (0, 2way, (way, way * (1 + e), way * (1 + 2e), 2way)), (0, way * (1 + e), (way, way * (1 + e))))
            r = numerical_solution(problem(-y, from, 1), to; method=Tsit5(), at=at_, T)
            @test r.status === :completed && all(==(:valid), statuses(r)) && only(compare_along(r, :y => exp(from - t)).largest) <= 1000 * r.diagnostics.abstol
        end
    end
    for way in (1, -1)
        # The rounding of the times is 0.001 here, and the requests are closer to each other.
        r = numerical_solution(problem(num(1), 0, 0), 1000way; method=Tsit5(), at=[k_ * way // 3000 for k_ in 1:30], T=Float32)
        @test r.status === :completed && all(==(:valid), statuses(r)) && r.diagnostics.minimum_step > 1 / 3000
        # The distance of the requests is the minimum step or a third of it.
        for least in (0.01, 0.03)
            r = numerical_solution(problem(-y, 0, 1), way; method=Tsit5(), at=[k_ * way // 100 for k_ in 1:100], minimum_step=least)
            @test r.status === :completed && all(==(:valid), statuses(r)) && r.diagnostics.accepted == 100 && only(compare_along(r, :y => exp(-t)).largest) <= 1e-7
        end
        # Between the requests the minimum step still counts.
        r = numerical_solution(oscillator(), 200way; method=Tsit5(), at=(way // 100, 200way), abstol=1e-10, minimum_step=1)
        @test r.status === :failed && statuses(r)[2] === :not_reached && r.diagnostics.minimum_step == 1.0
    end
end
