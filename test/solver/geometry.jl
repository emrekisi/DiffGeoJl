include("setup.jl")

# Geodesics and moving frames against exact curves at common times.

@testset "a great circle" begin
    # do Carmo, §4-4, Example 3, p. 249: c(t) = -(cos(w t), sin(w t)/w, sin(w t)/w) with w = sqrt(2).
    s = unit_sphere(); w = sqrt(num(2)); to = PI / (4w); times = [k_ * to / 8 for k_ in 0:8]; X = coordinates(s)
    z = geodesic_problem(s, (1, 1), :u => PI / 2, :v => PI); e = geodesic_equations(s)
    circle = (X[1] => -cos(w * t), X[2] => -sin(w * t) / w, X[3] => -sin(w * t) / w)
    errors = history(z, to, circle..., squared_speed(e) => 2, X[1]^2 + X[2]^2 + X[3]^2 => 1; method=Tsit5(), at=times)
    for (w_, bound) in zip(errors, (1e-7, 1e-9, 1e-11, 1e-13)); @test maximum(w_[1:4]) <= 100 * bound; end
    @test maximum(errors[1]) > maximum(errors[2]) > maximum(errors[3])
    # The position is computed from the coordinates, so it lies on the sphere in any case. The
    # surface residual measures rounding only and says nothing about the path.
    @test all(w_ -> w_[5] <= 1e-15, errors)
    # The end is the point c(pi/(4w)) = -(1, 1/w, 1/w)/w.
    r = numerical_solution(z, to; method=Vern9(), abstol=1e-12)
    @test maximum(abs.(evaluate_along(r, X)[end] - [-1 / sqrt(2), -1 / 2, -1 / 2])) <= 1e-12
    # Negative control: the circle of latitude u = pi/3 has constant speed. The geodesic with the
    # same start and velocity leaves it, by about sqrt(3) t^2/8 for small t.
    z = geodesic_problem(s, (0, 1), :u => PI / 3, :v => PI)
    r = numerical_solution(z, to; method=Vern9(), at=times, abstol=1e-12)
    drift, speed_ = compare_along(r, :u => PI / 3, squared_speed(e) => num(3) / 4).largest
    @test drift > 0.05 && speed_ < 1e-11
    small = numerical_solution(z, 1 // 100; method=Vern9(), abstol=1e-14)
    @test abs(small.last.state[1] - pi / 3 - sqrt(3) / 8 * 1e-4) < 1e-8
end

@testset "the acceleration is normal to the surface" begin
    # The definition of a geodesic, tested on the path in space: second differences of its points
    # against a numerical normal. No Christoffel symbol takes part in the comparison.
    ellipsoid = surface([3sin(u) * cos(v), 2sin(u) * sin(v), cos(u)], :u => open_interval(0, PI), :v => line)
    enneper = surface([u - u^3 / 3 + u * v^2, v - v^3 / 3 + v * u^2, u^2 - v^2], :u => line, :v => line)
    for (s, w, from) in ((torus(), (1 // 2, 1 // 3), (0, 0)), (ellipsoid, (1 // 2, 1), (PI / 2, 0)), (enneper, (1, 1 // 2), (0, 0)))
        r = numerical_solution(geodesic_problem(s, w, :u => from[1], :v => from[2]), 1; method=Vern9(), at=[k_ // 100 for k_ in 0:100], abstol=1e-13)
        X = evaluate_along(r, coordinates(s))
        for k_ in (2, 26, 51, 76, 100)
            bend = (X[k_+1] - 2X[k_] + X[k_-1]) * 10^4; N = numeric_patch(s, big.(r.samples[k_].state[1:2])...).unit_normal
            @test norm3(bend) > 0.1 && norm3(bend - dot3(bend, N) * N) <= 1e-3 * norm3(bend)
        end
    end
end

@testset "G1 and G2" begin
    s = surface([R * cos(u), R * sin(u), v], :u => line, :v => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    z = geodesic_problem(s, (c / R, d), :u => u0, :v => v0; constants=[:c, :d, :u0, :v0]); X = coordinates(s)
    for (C, D) in ((3, -1), (0, 2), (3, 0), (0, 0))
        given = (:R => 2, :c => C, :d => D, :u0 => 1 // 3, :v0 => -1)
        r = numerical_solution(z, 2; method=Tsit5(), at=(0, 1, 2), constants=given, abstol=1e-10)
        k_ = compare_along(r, :u => u0 + c / R * t, :v => v0 + d * t, squared_speed(geodesic_equations(s)) => c^2 + d^2, X[1]^2 + X[2]^2 => R^2)
        @test r.status === :completed && maximum(k_.largest) <= 1e-13
    end
    # The start of the tangent: X'(0) = (-c sin(u0), c cos(u0), d).
    @test equivalent(differential(cylinder(), (c / R, d)), (-c * sin(u), c * cos(u), d))
    s = surface([u, v + a * u^2, 0], :u => line, :v => line; constants=[:a])
    z = geodesic_problem(s, (b, d), :u => 0, :v => 0; constants=[:b, :d])
    r = numerical_solution(z, 2; method=Tsit5(), at=(0, 1, 2), constants=(:a => 3, :b => 2, :d => -1), abstol=1e-10)
    X = coordinates(s); k_ = compare_along(r, :u => b * t, :v => d * t - a * b^2 * t^2, X[1] => b * t, X[2] => d * t)
    @test maximum(k_.largest) <= 1e-12
    # The straight line in the coordinates themselves is far away.
    @test only(compare_along(r, :v => d * t).largest) ≈ 48
end

@testset "the Frenet equations" begin
    # A general system with twelve unknowns: position and frame of a curve with constant curvature
    # and torsion, X' = T, T' = k N, N' = -k T - tau B, B' = tau N (do Carmo's sign). The helix
    # (3 cos(s/5), 3 sin(s/5), 4s/5) has k = 3/25 and tau = -4/25.
    helix = curve([3cos(s / 5), 3sin(s / 5), 4s / 5], :s => line); f = frenet_frame(helix)
    K, W = value(f.curvature), value(f.torsion); @test (K, W) == (num(3 // 25), num(-4 // 25))
    names_ = [Symbol(l, i) for l in (:X, :T, :N, :B) for i in 1:3]; X, T_, N, B = (var.(names_[3j-2:3j]) for j in 1:4)
    system = first_order_system([T_; [K * n for n in N]; [-K * T_[i] - W * B[i] for i in 1:3]; [W * n for n in N]], :s => line, (n => line for n in names_)...)
    exact = [collect(coordinates(helix)); collect(value(f.tangent)); collect(value(f.normal)); collect(value(f.binormal))]
    start = [DG.substitute(e, Dict(:s => num(0))) for e in exact]
    z = initial_value_problem(system, :s => 0, (n => e for (n, e) in zip(names_, start))...)
    @test check_solution(z, (n => e for (n, e) in zip(names_, exact))...).status === :verified
    r = numerical_solution(z, 10PI; method=Vern9(), at=[k_ * 5PI for k_ in 0:2], abstol=1e-10)
    @test maximum(compare_along(r, (n => e for (n, e) in zip(names_, exact))...).largest) <= 1e-8
    # The drift of the frame from an orthonormal one is reported from the raw states. Nothing is
    # orthogonalized on the way.
    dot_(x, y) = sum(x .* y)
    drift = compare_along(r, dot_(T_, T_) => 1, dot_(N, N) => 1, dot_(B, B) => 1, dot_(T_, N) => 0, dot_(T_, B) => 0, dot_(N, B) => 0)
    @test 0 < maximum(drift.largest) <= 1e-9
end
