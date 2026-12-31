include("setup.jl")

# Trajectories against exact solutions at common times. The tolerance controls single steps,
# so the bounds for the error of the whole path below are observations and no theorem.

@testset "the scalar equation" begin
    z = initial_value_problem(first_order_system([a * y + b], :t => line, :y => line; constants=[:a, :b, :y0]), :t => 0, :y => var(:y0))
    times = [0, 1 // 4, 1, 2, 3]; exact = exact_solution(z)
    # a = -2, b = 1, y0 = 2 on [0, 3] against 1/2 + (3/2) exp(-2t), at four tolerances.
    given = (:a => -2, :b => 1, :y0 => 2)
    errors = only.(history(z, 3, :y => num(1 // 2) + num(3 // 2) * exp(-2t); method=Tsit5(), at=times, constants=given))
    @test issorted(errors; rev=true) && all(errors .<= 10 .* (1e-6, 1e-8, 1e-10, 1e-12))
    # The same numbers from the exact formula.
    r = numerical_solution(z, 3; method=Tsit5(), at=times, constants=given, abstol=1e-12)
    @test all(abs(only(x.state) - w.value) <= 1e-11 for (x, w) in zip(r.samples, sample(exact, times; constants=given)))
    # a = 0 is a run of its own, and so are the smallest coefficients of either sign.
    r = numerical_solution(z, 3; method=Tsit5(), at=times, constants=(:a => 0, :b => 1, :y0 => 2), abstol=1e-10)
    @test r.status === :completed && only(compare_along(r, :y => 2 + t).largest) <= 1e-14
    for e in (1 // 10^18, -1 // 10^18)
        r = numerical_solution(z, 1; method=Tsit5(), constants=(:a => e, :b => 1, :y0 => 0), abstol=1e-10)
        @test abs(only(r.last.state) - 1) <= 1e-15
    end
end

@testset "the oscillator" begin
    times = [k_ * PI / 4 for k_ in 0:8]
    for (method, factor) in ((Tsit5(), 10), (Vern7(), 100), (Vern9(), 100))
        errors = history(oscillator(), 2PI, :p => cos(t), :q => -sin(t), p^2 + q^2 => 1; method, at=times)
        @test all(maximum(e) <= factor * w for (e, w) in zip(errors, (1e-6, 1e-8, 1e-10, 1e-12)))
        @test maximum(errors[1]) > maximum(errors[2]) > maximum(errors[3])
    end
    # The norm alone does not show an error of the phase. The path of p' = 2q, q' = -2p keeps it, too.
    fast = initial_value_problem(first_order_system([2q, -2p], :t => line, :p => line, :q => line), :t => 0, :p => 1, :q => 0)
    r = numerical_solution(fast, 2PI; method=Vern9(), at=times, abstol=1e-12)
    norm_, phase = compare_along(r, p^2 + q^2 => 1, :p => cos(t)).largest
    @test norm_ < 1e-10 && phase > 1
end

@testset "other precisions and directions" begin
    z = initial_value_problem(first_order_system([a * y + b], :t => line, :y => line; constants=[:a, :b]), :t => 0, :y => 2)
    given = (:a => -2, :b => 1); exact = num(1 // 2) + num(3 // 2) * exp(-2t)
    r = numerical_solution(z, -3; method=Tsit5(), constants=given, at=(-1, -2, -3), abstol=1e-10)
    @test r.status === :completed && only(compare_along(r, :y => exact).largest) <= 1e-7      # the value there is about 606
    r = numerical_solution(z, 3; method=Tsit5(), constants=given, T=Float32)
    @test r isa NumericalSolution{Float32} && r.diagnostics.abstol ≈ 100 * eps(Float32) && only(compare_along(r, :y => exact).largest) <= 1e-4
    setprecision(BigFloat, 128) do
        r = numerical_solution(oscillator(), PI; method=Vern9(), T=BigFloat, abstol=1e-25)
        k_ = compare_along(r, :p => cos(t), :q => -sin(t))
        @test r.diagnostics.precision == 128 && maximum(k_.largest) <= 1e-24
    end
    # The same request gives the same numbers.
    runs = [numerical_solution(oscillator(), 2PI; method=Tsit5(), abstol=1e-10) for _ in 1:2]
    @test [w.state for w in runs[1].steps] == [w.state for w in runs[2].steps]
end
