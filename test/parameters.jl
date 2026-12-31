include("setup.jl")

"Values of the frame with the vectors as rational or symbolic tuples."
parts(c, x) = evaluate_at(frenet_frame(c), parameter(c) => x)
negated(x, y) = all(DG.same(DG.Ctx(), -p, q) for (p, q) in zip(x, y))
equal(x, y) = all(DG.same(DG.Ctx(), p, q) for (p, q) in zip(x, y))

@testset "a nonlinear parameter on the circle" begin
    circle = curve([R * cos(t), R * sin(t)], :t => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    r = reparametrize(circle, u + u^3, :u => line)
    @test (r.status, r.orientation) == (:valid_on_domain, :preserved)
    @test DG.same(DG.Ctx(), r.derivative, 1 + 3u^2)
    @test r.curve == curve([R * cos(u + u^3), R * sin(u + u^3)], :u => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    @test equivalent(curvature(r.curve), 1 / R) && equivalent(speed(r.curve), R * (1 + 3u^2))
end

@testset "invariance under t = $f" for (f, sign) in ((u + u^3, 1), (-u, -1), (1 - 2u, -1), (2u + 1, 1))
    c = curve([t, t^2, t^3], :t => line)
    r = reparametrize(c, f, :u => line)
    @test r.status === :valid_on_domain && r.orientation === (sign == 1 ? :preserved : :reversed)
    @test equivalent(speed(r.curve), DG.substitute(speed(c).value, Dict(:t => f)) * sign * r.derivative)
    for x in (-1, 0, 1 // 2)
        old, new = parts(c, DG.substitute(f, Dict(:u => num(x)))), parts(r.curve, x)
        flip = sign == 1 ? equal : negated
        @test flip(old.tangent.value, new.tangent.value) && flip(old.binormal.value, new.binormal.value)
        @test equal(old.normal.value, new.normal.value)
        @test equal((old.curvature.value, old.torsion.value), (new.curvature.value, new.torsion.value))
        @test agrees(r.curve, x)
    end
end

@testset "arc coordinate under a change of parameter" begin
    c = curve([3t - t^3, 3t^2, 4 * (t + t^3 / 3)], :t => line)
    for (f, sign) in ((2u, 1), (1 - u, -1), (u + u^3, 1))
        d = reparametrize(c, f, :u => line).curve
        old, new = arc_coordinate(c, DG.substitute(f, Dict(:u => num(1)))), arc_coordinate(d, 1)
        for x in (-1, 0, 2)
            y = DG.substitute(f, Dict(:u => num(x)))
            @test evaluate_at(new, :u => x).value == num(sign * DG.rational_value(evaluate_at(old, :t => y).value))
            @test arc_length(d, 1, x).value == arc_length(c, DG.substitute(f, Dict(:u => num(1))), y).value
        end
    end
end

@testset "reversal and reflection differ" begin
    c = curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
    q = sqrt(a^2 + b^2)
    back = reverse_orientation(c)
    @test (back.status, back.orientation, text(back.derivative)) == (:valid_on_domain, :reversed, "-1")
    f = frenet_frame(back.curve)                                             # at u this is the point t = -u
    @test equivalent(f.tangent, [-a * sin(t) / q, -a * cos(t) / q, -b / q])  # minus T(-t)
    @test equivalent(f.normal, [-cos(t), sin(t), 0])                         # N(-t)
    @test equivalent(f.binormal, [b * sin(t) / q, b * cos(t) / q, -a / q])   # minus B(-t)
    @test equivalent(f.curvature, a / q^2) && equivalent(f.torsion, -b / q^2)
    @test all_proved(frame_identities(f))
    for axis in 1:3
        m = frenet_frame(reflect(c, axis))
        @test equivalent(m.curvature, a / q^2) && equivalent(m.torsion, b / q^2) && equivalent(m.speed, q)
    end
    d = curve([t, t^3], :t => Interval(num(-1), num(2), false, true))
    @test text(domain(reverse_orientation(d).curve)) == "(-2, 1]"
    @test reverse_orientation(d; parameter=:u).curve.problem.parameters == (:u,)
    @test arc_length(reverse_orientation(curve([t^2, 0], :t => closed_interval(-1, 2))).curve).value == num(5)
end

@testset "restrictions travel with the map" begin
    c = curve([t, (3t - 1) / (3t - 1)], :t => open_interval(-1, 1))
    d = reparametrize(c, u / 3, :u => open_interval(-3, 3))
    @test d.status === :valid_on_domain                                      # the map is regular, the hole is the curve's
    @test evaluate_at(d.curve, :u => 1).status === :undefined
    @test status(arc_length(d.curve, 0, 2)) === :undefined && arc_length(d.curve, 0, 1 // 2).value == num(1 // 6)
    d = reparametrize(c, 2u, :u => closed_interval(0, 1))                    # leaves the domain for u >= 1/2
    @test d.status === :conditional && d.orientation === :preserved
    @test evaluate_at(d.curve, :u => 3 // 4).status === :outside_domain
    @test evaluate_at(d.curve, :u => 1 // 4).status === :valid
    gap = curve([t, t^2], :t => line; joint=[Relation(t, :!=, 1)])
    d = reparametrize(gap, u - 1, :u => line)
    @test evaluate_at(d.curve, :u => 2).status === :outside_domain
    @test status(arc_length(d.curve, 0, 3)) === :outside_domain
end

@testset "changes that are regular only in part" begin
    c = curve([R * cos(t), R * sin(t)], :t => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    r = reparametrize(c, u^2, :u => line)
    @test (r.status, r.orientation) == (:conditional, :undecided)
    @test evaluate_at(r.curve, :u => 0).status === :outside_domain           # the stationary point is excluded
    @test status(arc_length(r.curve, -1, 1)) === :outside_domain
    @test equivalent(arc_length(r.curve, 1, 2), 3R)
    half = reparametrize(c, u^2, :u => open_interval(-Inf, 0))
    @test (half.status, half.orientation) == (:valid_on_domain, :reversed)
    r = reparametrize(c, 1 / u, :u => line)
    @test (r.status, r.orientation) == (:conditional, :reversed)
    r = reparametrize(c, sqrt(u), :u => closed_interval(0, 1))
    @test (r.status, r.orientation) == (:conditional, :preserved)
    @test evaluate_at(r.curve, :u => 0).status === :outside_domain
    r = reparametrize(c, a * u, :u => line; constants=[:a])
    @test (r.status, r.orientation) == (:conditional, :undecided)
    @test_throws ProblemError specialize(r.curve, :a => 0)                   # a != 0 became an assumption
    r = reparametrize(c, a * u, :u => line; constants=[:a], assumptions=[Relation(a, :<, 0)])
    @test (r.status, r.orientation) == (:valid_on_domain, :reversed)
end

@testset "maps that are refused" begin
    c = curve([t, t^2], :t => open_interval(-1, 1))
    refused(f, d; kw...) = @test_throws ProblemError reparametrize(c, f, d; kw...)
    refused(num(1 // 2), :u => line)                                         # constant
    refused(u^2 + 5, :u => line)                                             # never in the domain
    refused(1 / (u - u), :u => line)
    @test_throws ProblemError reparametrize(c, 0.5, :u => line)
    refused(t, :u => line)                                                   # the old parameter is not allowed
    refused(a * u, :u => line)                                               # undeclared constant
    refused(u, :u => closed_interval(1, 0))
end
