include("setup.jl")
# Expected values are derived by hand from tangent turning rates and Frenet
# frames, not from the product formulas used in src/geometry.jl.

@testset "C2 circle with t = u + u^3" begin
    p = circle(); k = curvature(p)
    # Tangent angle turns at 1+3u^2 while the speed is R(1+3u^2).
    @test M0Trial.text(k.value) == "1/R"
    @test k.status === :valid_on_domain
    @test equivalent(speed(p), R * (1 + 3u^2))
    @test all(k -> k.status === :proved, k.conditions)
    @test any(contains("R > 0"), k.rules)
    # Without the sign of R the absolute value must stay and R = 0 must be excluded.
    free = curvature(circle(assumptions=Relation[]))
    @test M0Trial.text(free.value) == "1/abs(R)"
    @test !equivalent(free, 1 / R)
    @test free.status === :conditional
    @test evaluate_at(free, :u => 1, :R => -2).value == num(1 // 2)
    @test evaluate_at(free, :u => 1, :R => 0).status === :undefined
    @test evaluate_at(curvature(circle(assumptions=[Relation(R, :<, 0)])), :u => 0).value |> M0Trial.text == "-1/R"
end

@testset "C3 helix, both torsion conventions" begin
    q2 = a^2 + b^2
    # From the frame: dT/ds = (a/q^2) N and dB/ds = -(b/q^2) N.
    @test equivalent(curvature(helix(:DoCarmo2016)), a / q2)
    dc, c3 = torsion(helix(:DoCarmo2016)), torsion(helix(:C3))
    @test equivalent(dc, -b / q2)
    @test equivalent(c3, b / q2)
    @test !equivalent(dc, b / q2)
    @test contains(dc.convention, "dB/ds = tau N") && contains(c3.convention, "dB/ds = -tau N")
    @test helix(:DoCarmo2016) == curve([a * cos(t), a * sin(t), 1 * b * t], :t => line();
        constants=[:a, :b], assumptions=[Relation(a, :>, 0)])           # DoCarmo2016 is the default
    @test evaluate_at(dc, :t => 7, :a => 2, :b => 1).value == num(-1 // 5)
    @test evaluate_at(c3, :t => 7, :a => 2, :b => 1).value == num(1 // 5)
    @testset "reflection z -> -z reverses torsion" begin
        @test equivalent(torsion(helix(:DoCarmo2016; sgn=-1)), b / q2)
        @test equivalent(torsion(helix(:C3; sgn=-1)), -b / q2)
    end
    # Independent frame check at a = 2, b = 1: differentiate the hand-written B.
    s5 = sqrt(num(5))
    B = [sin(t) / s5, -cos(t) / s5, num(2) / s5]; N = [-cos(t), -sin(t), Z]
    dBds = [M0Trial.derivative_ex(z, :t) / s5 for z in B]
    c = dc.problem.ctx
    @test all(equivalent(c, dBds[i], num(-1 // 5) * N[i]) for i in 1:3)
end

@testset "C1 line and B1 stationary point" begin
    p = curve([1 + 2t, 3 - t, 2t], :t => line())
    @test curvature(p).value == Z && curvature(p).status === :valid_on_domain
    τ = torsion(p)
    @test τ.status === :undefined && τ.value === nothing
    @test evaluate_at(τ, :t => 0).status === :undefined

    k = curvature(curve([t^3, Z, Z], :t => line()))
    @test k.value == Z                       # numerator vanishes identically
    @test k.status === :conditional          # the speed requirement survives
    c = only(k.conditions)
    @test M0Trial.text(c) == "t != 0" && c.witness == (:t => Z,)
    @test M0Trial.text(c.requirement.expr) |> contains("t^4")
    @test evaluate_at(k, :t => 0).status === :undefined
    @test evaluate_at(k, :t => 1 // 10^6).value == Z
    @test evaluate_at(speed(curve([t^3, Z, Z], :t => line())), :t => 0).value == Z   # speed exists there
end

@testset "t/t input hole" begin
    k = curvature(hole())
    @test k.value == Z && k.status === :conditional
    @test statuses(k, :input) == [:contradicted]
    @test evaluate_at(k, :t => 0).status === :undefined
    @test evaluate_at(k, :t => 1 // 2).value == Z
    @test evaluate_at(k, :t => 1).status === :outside_domain
    s = sample(k, [-3//4, -1//4, 0, 1//4, 3//4])
    @test [z.status for z in s] == [:valid, :valid, :undefined, :valid, :valid]
    @test ismissing(s[3].value) && s[2].value === 0.0
    @test connected_edges(k, s) == [true, false, false, true]
    # No node at zero: the segment that crosses the hole must still be broken.
    @test connected_edges(k, sample(k, [-3//4, -1//4, 1//4, 3//4])) == [true, false, true]
    # A joint inequality can also remove part of the interval between two samples.
    gap = curve([t, t^2, Z], :t => open_interval(-1, 1); joint=[Relation(t^2, :>, 1 // 4)])
    s = sample(curvature(gap), [-7//8, -3//4, 3//4, 7//8])
    @test all(z -> z.status === :valid, s) && connected_edges(curvature(gap), s) == [true, false, true]
    # Nested, multiplied by zero, and inside a function.
    for w in (0 * (1 / t), sin(t / t), (t^2 - t^2) * t^-1, exp((t - 0) / t))
        q = curvature(curve([t, w, Z], :t => open_interval(-1, 1)))
        @test evaluate_at(q, :t => 0).status === :undefined
        @test evaluate_at(q, :t => 1 // 3).status === :valid
    end
    shifted = curvature(curve([t, (t - 1 // 3) / (t - 1 // 3), Z], :t => open_interval(-1, 1)))
    @test only(filter(k -> k.requirement.origin === :input, shifted.conditions)).status === :unresolved
    @test evaluate_at(shifted, :t => 1 // 3).status === :undefined
end

@testset "conditions of roots, logs, abs, tan" begin
    q = curvature(curve([t, log(t), Z], :t => line()))
    @test evaluate_at(q, :t => 0).status === :undefined
    @test evaluate_at(q, :t => -1).status === :undefined
    @test evaluate_at(q, :t => 1).status === :valid
    # |t| is differentiated by a method that needs t != 0. That is reported as a
    # limit of the method, not as a mathematical statement.
    q = curvature(curve([t, abs(t), Z], :t => line()))
    @test evaluate_at(q, :t => 0).status === :not_established
    @test evaluate_at(q, :t => -2).value == Z
    q = speed(curve([t, sqrt(t^2), Z], :t => line()))
    @test evaluate_at(q, :t => 0).status === :not_established
    @test evaluate_at(q, :t => -1).value |> M0Trial.text == "sqrt(2)"
    q = speed(curve([t, tan(t), Z], :t => line()))
    @test evaluate_at(q, :t => PI / 2).status === :undefined
    @test evaluate_at(q, :t => 0).value |> M0Trial.text == "sqrt(2)"
    # Curvature of y = t^2 at 0 is 2 and of y = exp(t) at 0 is 1/(2 sqrt 2).
    @test evaluate_at(curvature(curve([t, t^2, Z], :t => line())), :t => 0).value == num(2)
    q = curvature(curve([t, exp(t), Z], :t => line()))
    r = evaluate_at(q, :t => 0).value
    @test equivalent(q.problem.ctx, r, 1 / (2 * sqrt(num(2))))
end
@testset "twisted cubic, generic input" begin
    # x' = (1,2t,3t^2), x'' = (0,2,6t), x''' = (0,0,6). At 0: kappa = 2, triple = 12, |w|^2 = 4.
    p = curve([t, t^2, t^3], :t => line())
    @test evaluate_at(curvature(p), :t => 0).value == num(2)
    @test evaluate_at(torsion(p), :t => 0).value == num(-3)
    @test equivalent(torsion(p), -num(3) / (9t^4 + 9t^2 + 1))
end
