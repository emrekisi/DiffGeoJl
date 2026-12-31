include("setup.jl")

@testset "C1, a straight line" begin
    p, v = var.((:p1, :p2, :p3)), var.((:v1, :v2, :v3))
    c = curve([p[i] + t * v[i] for i in 1:3], :t => line; constants=[:p1, :p2, :p3, :v1, :v2, :v3],
        assumptions=[Relation(v[1]^2 + v[2]^2 + v[3]^2, :>, 0)])
    q = sqrt(v[1]^2 + v[2]^2 + v[3]^2)
    f = frenet_frame(c)
    @test equivalent(f.speed, q) && equivalent(f.tangent, [v[1] / q, v[2] / q, v[3] / q])
    @test status(f.tangent) === :valid_on_domain
    @test status(f.curvature) === :valid_on_domain && equivalent(f.curvature, 0)
    for part in (f.normal, f.binormal, f.torsion)
        @test status(part) === :undefined && value(part) === nothing
        @test occursin("nonzero curvature", part.reason)
    end
    r = evaluate_at(frenet_frame(curve([1 + 2t, 3 - t, 2t], :t => line)), :t => 5)
    @test rationals(r.tangent.value) == (2 // 3, -1 // 3, 2 // 3)
    @test (r.speed.value, r.curvature.value) == (num(3), num(0))
    @test (r.normal.status, r.binormal.status, r.torsion.status) == (:undefined, :undefined, :undefined)
    @test_throws ProblemError frame_identities(f)
end

@testset "C2, a circle with a nonlinear parameter" begin
    w = u + u^3
    c = curve([R * cos(w), R * sin(w)], :u => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    f = frenet_frame(c)
    @test equivalent(f.speed, R * (1 + 3u^2))
    @test equivalent(f.curvature, 1 / R)
    @test equivalent(f.torsion, 0)
    @test equivalent(f.tangent, [-sin(w), cos(w), 0])
    @test equivalent(f.normal, [-cos(w), -sin(w), 0])
    @test equivalent(f.binormal, [0, 0, 1])
    @test all(q -> status(q) === :valid_on_domain, (f.tangent, f.normal, f.binormal, f.speed, f.curvature, f.torsion))
    @test all_proved(frame_identities(f))
    @test equivalent(velocity(c), [-R * (1 + 3u^2) * sin(w), R * (1 + 3u^2) * cos(w)])
    # Without the sign of R the answer keeps |R| and the case R = 0 stays open.
    d = curve([R * cos(w), R * sin(w)], :u => line; constants=[:R])
    k = curvature(d)
    @test status(k) === :conditional && equivalent(k, 1 / abs(R))
    @test evaluate_at(k, :u => 1, :R => -2).value == num(1 // 2)
    @test evaluate_at(k, :u => 1, :R => 0).status === :undefined
end

@testset "C3, the helix in both conventions" begin
    q = sqrt(a^2 + b^2)
    c = curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
    for (convention, sign) in ((:DoCarmo2016, -1), (:C3, 1))
        f = frenet_frame(c; convention)
        @test equivalent(f.tangent, [-a * sin(t) / q, a * cos(t) / q, b / q])
        @test equivalent(f.normal, [-cos(t), -sin(t), 0])
        @test equivalent(f.binormal, [b * sin(t) / q, -b * cos(t) / q, a / q])
        @test equivalent(f.curvature, a / q^2)
        @test equivalent(f.torsion, sign * b / q^2)
        @test all_proved(frame_identities(f))
        @test occursin(string(convention), f.torsion.convention)
    end
    @test equivalent(torsion(c), -b / q^2)                                   # the default
    @test equivalent(torsion(c; convention=:C3), b / q^2)
    d = curve(coordinates(c), :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0)], torsion=:C3)
    @test equivalent(torsion(d), b / q^2) && equivalent(frenet_frame(d).torsion, b / q^2)
    @test_throws ProblemError torsion(c; convention=:other)
    @test equivalent(acceleration(c), [-a * cos(t), -a * sin(t), 0])
    @test equivalent(third_derivative(c), [a * sin(t), -a * cos(t), 0])
    flat = specialize(c, :b => 0)                                            # b = 0 recovers the circle
    @test equivalent(curvature(flat), 1 / a) && equivalent(torsion(flat), 0)
end

@testset "varying curvature and torsion, e = $e" for e in (1, -1)
    c = curve([3t - t^3, 3t^2, 4e * (t + t^3 / 3)], :t => line)
    f = frenet_frame(c)
    @test all_proved(frame_identities(f))
    @test all_proved(frame_identities(frenet_frame(c; convention=:C3)))
    for x in (-2, -1, -1 // 2, 0, 1 // 3, 1, 2)
        r = evaluate_at(f, :t => x)
        D = 1 + x^2 // 1; k, h = (1 - x^2) // D, 2x // D
        @test rationals(r.tangent.value) == (3k // 5, 3h // 5, 4e // 5)
        @test rationals(r.normal.value) == (-h, k, 0)
        @test rationals(r.binormal.value) == (-4e * k // 5, -4e * h // 5, 3 // 5)
        @test r.speed.value == num(5D)
        @test r.curvature.value == num(6 // (25D^2))
        @test r.torsion.value == num(-8e // (25D^2))
    end
end

@testset "an inflection" begin
    c = curve([t, t^3], :t => line)
    f = frenet_frame(c)
    @test equivalent(f.speed, sqrt(1 + 9t^4)) && status(f.tangent) === :valid_on_domain
    @test status(f.curvature) === :valid_on_domain
    @test status(f.normal) === :conditional && status(f.torsion) === :conditional
    @test only(unsettled(f.normal)).witness == (:t => num(0),)
    r = evaluate_at(f, :t => 0)
    @test rationals(r.tangent.value) == (1, 0, 0)
    @test r.curvature.status === :valid && r.curvature.value == num(0)
    @test (r.normal.status, r.binormal.status, r.torsion.status) == (:undefined, :undefined, :undefined)
    # The binormal of a plane curve records the sense of turning and jumps at the inflection.
    @test rationals(evaluate_at(f.binormal, :t => 1).value) == (0, 0, 1)
    @test rationals(evaluate_at(f.binormal, :t => -1).value) == (0, 0, -1)
    @test evaluate_at(f.torsion, :t => 1).value == num(0)
    @test length(tangent(c)) == 2 && length(f.tangent) == 3 && length(binormal(c)) == 3
end

@testset "stationary parameters" begin
    c = curve([t^3, 0, 0], :t => line)                                       # B1
    f = frenet_frame(c); r = evaluate_at(f, :t => 0)
    @test equivalent(f.speed, 3t^2) && r.speed.value == num(0)
    @test (r.tangent.status, r.curvature.status) == (:undefined, :undefined)
    @test status(f.tangent) === :conditional && status(f.normal) === :undefined
    r = evaluate_at(f, :t => 2)
    @test rationals(r.tangent.value) == (1, 0, 0) && r.curvature.value == num(0)
    cusp = curve([t^2, t^3], :t => line)
    @test evaluate_at(tangent(cusp), :t => 0).status === :undefined
    @test evaluate_at(velocity(cusp), :t => 0).value == (num(0), num(0))
    @test agrees(cusp, 1 // 2) && agrees(cusp, -3 // 4)
    c = curve([t - sin(t), 1 - cos(t)], :t => open_interval(0, 2PI))         # cycloid arch
    @test status(curvature(c)) === :valid_on_domain                          # the cusps are the excluded ends
    @test equivalent(curvature(c), 1 / (4 * abs(sin(t / 2))))
    k = curvature(curve([t - sin(t), 1 - cos(t)], :t => open_interval(0, 7)))
    @test status(k) === :conditional && only(unsettled(k)).witness == (:t => 2PI,)
    @test status(speed(curve([2, 3, 5], :t => line))) === :valid_on_domain   # a constant map
    @test status(tangent(curve([2, 3, 5], :t => line))) === :undefined
end

@testset "natural and restricted domains" begin
    c = curve([t, (3t - 1) / (3t - 1)], :t => line)
    @test equivalent(speed(c), 1) && status(speed(c)) === :conditional       # simplified, with the hole kept
    @test evaluate_at(speed(c), :t => 1 // 3).status === :undefined
    @test evaluate_at(tangent(c), :t => 1 // 3).status === :undefined
    @test status(speed(restrict(c, open_interval(-1, 1 // 3)))) === :valid_on_domain
    c = curve([t, abs(t)], :t => line)
    @test evaluate_at(velocity(c), :t => 0).status === :not_established      # the rule needs t != 0
    @test evaluate_at(velocity(c), :t => -2).value == (num(1), num(-1))
    c = curve([t, sqrt(t)], :t => closed_interval(0, 1))
    @test evaluate_at(c, :t => 0).status === :valid
    @test evaluate_at(speed(c), :t => 0).status === :not_established
    @test evaluate_at(speed(c), :t => 2).status === :outside_domain
    c = curve([t, t^2], :t => line; joint=[Relation(t^2, :>, 1 // 4)])
    @test evaluate_at(curvature(c), :t => 0).status === :outside_domain
    @test evaluate_at(curvature(c), :t => 1).status === :valid
    c = curve([1 / (t - t), t], :t => line)
    @test status(speed(c)) === :undefined && status(tangent(c)) === :undefined
    @test status(velocity(c)) === :undefined && status(torsion(c)) === :undefined
end

@testset "the report shows every step" begin
    c = curve([t, t^2, t^3], :t => line)
    r = curve_report(c; convention=:C3)
    out = string(r)
    for part in ("velocity = (1, 2*t, 3*t^2)", "acceleration = (0, 2, 6*t)", "third derivative = (0, 0, 6)",
                 "velocity x acceleration = (6*t^2, -6*t, 2)", "torsion = 3/(1 + 9*t^2 + 9*t^4)", "C3: B = T x N")
        @test occursin(part, out)
    end
    points = sample(curvature(c), [(x // 2,) for x in -4:4])
    @test all(p -> p.status === :valid, points) && points[5].value == 2.0
end
