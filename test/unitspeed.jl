include("setup.jl")

const s0 = num(0)
explicit(q) = q.status === :explicit && all_proved(q.checks)
moves_as(q, xs) = equal_vectors(coordinates(q.curve), xs)
equal_vectors(xs, ys) = all(DG.same(DG.Ctx(), Ex(x), Ex(y)) for (x, y) in zip(xs, ys))
"Unit speed and the point x(t), checked with finite differences and the Simpson rule only."
function numerically_right(q, t1; cuts=(), constants=())
    setprecision(BigFloat, 256) do
        base = q.arc.base; env = Dict{Symbol,BigFloat}(k => number(v) for (k, v) in constants)
        base1 = number(base, env); t2 = number(num(t1))
        l = numeric_length(q.original, base1, t2; cuts, constants)               # a signed integral
        d = differences(q.curve, l, constants)[1]
        x, y = position(q.curve, l, constants), position(q.original, t2, constants)
        close_to(norm3(d), 1; tolerance=1e-6) && all(close_to.(x, y; tolerance=1e-6))
    end
end

@testset "C2 has an explicit arc-length parametrization" begin
    c = curve([R * cos(u + u^3), R * sin(u + u^3)], :u => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    q = arc_length_parametrization(c, 0)
    @test explicit(q) && moves_as(q, [R * cos(s / R), R * sin(s / R)])
    @test text(q.image) == "(-inf, inf)" && text(domain(q.curve)) == "(-inf, inf)"
    @test q.inverse === nothing                          # u + u^3 = s/R has no formula here, the curve has one
    @test equivalent(speed(q.curve), 1) && equivalent(curvature(q.curve), 1 / R)
    @test first.(q.checks) == ("ds/du = |x'(u)| > 0", "beta(s(u)) = x(u)", "|beta'(s)| = 1", "beta(0) = x(0)")
    @test DG.same(DG.Ctx(), q.dt_ds.value, 1 / (R * (1 + 3u^2)))
    @test DG.same(DG.Ctx(), q.d2t_ds2.value, -6u / (R^2 * (1 + 3u^2)^3))
    one = arc_length_parametrization(c, 1)
    @test explicit(one) && moves_as(one, [R * cos(s / R + 2), R * sin(s / R + 2)])
    @test numerically_right(one, 3 // 2; constants=(:R => 2,))
    any_base = curve(coordinates(c), :u => line; constants=[:R, :u0], assumptions=[Relation(R, :>, 0)])
    w0 = var(:u0) + var(:u0)^3
    q = arc_length_parametrization(any_base, var(:u0))
    @test explicit(q) && moves_as(q, [R * cos(s / R + w0), R * sin(s / R + w0)])
    q = arc_length_parametrization(curve(coordinates(c), :u => line; constants=[:R]), 0)
    @test q.status === :explicit && moves_as(q, [R * cos(s / abs(R)), R * sin(s / abs(R))])
    @test [text(k) for k in unsettled(q)] == ["R != 0"]  # a hypothesis of the result
end

@testset "explicit cases" begin
    half = open_interval(0, Inf)
    helix = curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
    q = arc_length_parametrization(helix, 0); r = sqrt(a^2 + b^2)
    @test explicit(q) && moves_as(q, [a * cos(s / r), a * sin(s / r), b * s / r]) && DG.same(DG.Ctx(), q.inverse, s / r)
    @test equivalent(curvature(q.curve), a / (a^2 + b^2)) && equivalent(torsion(q.curve), -b / (a^2 + b^2))
    q = arc_length_parametrization(curve([1 + 2t, 2 - t, 2t], :t => closed_interval(-1, 2)), 1)
    @test explicit(q) && moves_as(q, [3 + 2s / 3, 1 - s / 3, 2 + 2s / 3]) && text(q.image) == "[-6, 3]"

    q = arc_length_parametrization(curve([t^3, 0, 0], :t => half), 1)
    @test explicit(q) && moves_as(q, [1 + s, 0, 0]) && text(q.image) == "(-1, inf)"
    involute = [cos(t) + t * sin(t), sin(t) - t * cos(t)]
    q = arc_length_parametrization(curve(involute, :t => half), 1)
    @test explicit(q) && DG.same(q.curve.problem.ctx, q.inverse, sqrt(1 + 2s)) && text(q.image) == "(-1/2, inf)"
    @test equivalent(curvature(q.curve), 1 / sqrt(1 + 2s)) && numerically_right(q, 2)
    q = arc_length_parametrization(curve(involute, :t => open_interval(-Inf, 0)), -1)
    @test explicit(q) && DG.same(q.curve.problem.ctx, q.inverse, -sqrt(1 - 2s)) && text(q.image) == "(-inf, 1/2)"
    @test numerically_right(q, -2)                       # the other branch of the root

    q = arc_length_parametrization(curve([t, (exp(t) + exp(-t)) / 2], :t => line), 0)
    @test explicit(q) && moves_as(q, [log(s + sqrt(1 + s^2)), sqrt(1 + s^2)])
    @test equivalent(curvature(q.curve), 1 / (1 + s^2)) && numerically_right(q, -1)
    q = arc_length_parametrization(curve([exp(-t) * cos(t), exp(-t) * sin(t)], :t => line), 0)
    @test explicit(q) && text(q.image) == "(-inf, sqrt(2))" && numerically_right(q, 1)
    q = arc_length_parametrization(curve([exp(t) * cos(t), exp(t) * sin(t), exp(t)], :t => line), 0)
    @test explicit(q) && text(q.image) == "(-sqrt(3), inf)" && equivalent(torsion(q.curve), -1 / (3 + s * sqrt(num(3))))
    spiral = curve([a * exp(b * t) * cos(t), a * exp(b * t) * sin(t)], :t => line; constants=[:a, :b],
        assumptions=[Relation(a, :>, 0), Relation(b, :>, 0)])
    q = arc_length_parametrization(spiral, 0)
    @test explicit(q) && equivalent(curvature(q.curve), 1 / (a * sqrt(1 + b^2) + b * s))
    @test numerically_right(q, 1; constants=(:a => 2, :b => 1 // 3))
    # The hole stays outside the domain.
    q = arc_length_parametrization(curve([t, (3t - 1) / (3t - 1)], :t => open_interval(-Inf, 1 // 3)), 0)
    @test explicit(q) && moves_as(q, [s, 1]) && text(q.image) == "(-inf, 1/3)"
end

@testset "an inverse without a formula" begin
    parabola = arc_length_parametrization(curve([t, t^2], :t => line), 0)
    @test parabola.status === :implicit && parabola.curve === nothing && parabola.inverse === nothing
    @test text(parabola.image) == "(-inf, inf)" && all_proved(parabola.checks)
    @test DG.same(DG.Ctx(), parabola.dt_ds.value, 1 / sqrt(1 + 4t^2))
    @test DG.same(DG.Ctx(), parabola.d2t_ds2.value, -4t / (1 + 4t^2)^2)
    v = parameter_at(parabola, sqrt(num(5)) / 2 + log(2 + sqrt(num(5))) / 4)
    @test (v.status, v.value) == (:exact, num(1))
    @test parameter_at(parabola, 0).value == num(0)
    twisted = arc_length_parametrization(curve([3t - t^3, 3t^2, 4 * (t + t^3 / 3)], :t => line), -1)
    @test twisted.status === :implicit
    @test parameter_at(twisted, 30).value == num(2) && parameter_at(twisted, 5 * (num(1 // 3) + num(1 // 81) + num(4 // 3))).value == num(1 // 3)
    @test evaluate_at(twisted, :s => 30).value == (num(-2), num(12), num(56 // 3))
    # Only a formal integral is known. The bracket is certified.
    cubic = arc_length_parametrization(curve([t, t^3], :t => line), 0)
    v = parameter_at(cubic, 15478656547 // 10^10)
    @test v.status === :enclosed && v.lower < v.upper && v.upper - v.lower <= 1 // 10^9 && abs(v.lower - 1) < 1 // 10^8
    @test close_to(numeric_length(cubic.original, 0, num(v.lower)), big"1.5478656547"; tolerance=1e-8)
    @test status(evaluate_at(cubic, :s => 1)) === :undecided
    @test parameter_at(cubic, 1; tolerance=1 // 100).status === :enclosed
    hyperbola = arc_length_parametrization(curve([1 / t, 0], :t => open_interval(0, Inf)), 1)
    @test parameter_at(hyperbola, 1 // 2).value == num(2) && parameter_at(hyperbola, -5).value == num(1 // 6)
    @test parameter_at(hyperbola, 1).status === :undecided           # the limit for t to infinity is not computed
end

@testset "bounded images" begin
    cycloid = curve([t - sin(t), 1 - cos(t)], :t => open_interval(0, 2PI))
    q = arc_length_parametrization(cycloid, PI)
    @test text(q.image) == "(-4, 4)"
    for (x, y) in ((2, 4PI / 3), (-2, 2PI / 3), (-2sqrt(num(2)), PI / 2))
        v = parameter_at(q, x)
        @test v.status === :exact && DG.same(DG.Ctx(), v.value, y)
    end
    @test all(x -> parameter_at(q, x).status === :outside_image, (4, -4, 5))
    ellipse = arc_length_parametrization(curve([2cos(t), sin(t)], :t => closed_interval(0, 2PI)), 0)
    @test parameter_at(ellipse, 97 // 10).status === :outside_image && parameter_at(ellipse, -1).status === :outside_image
    @test parameter_at(ellipse, 96 // 10; tolerance=1 // 100).status === :enclosed
    spiral = arc_length_parametrization(curve([exp(-t) * cos(t), exp(-t) * sin(t)], :t => line), 0)
    @test DG.same(DG.Ctx(), parameter_at(spiral, sqrt(num(2)) / 2).value, -log(num(1 // 2)))
    @test parameter_at(spiral, sqrt(num(2))).status === :outside_image && parameter_at(spiral, 2).status === :outside_image
    b1 = arc_length_parametrization(curve([t^3, 0, 0], :t => open_interval(0, Inf)), 1)
    @test parameter_at(b1, 7).value == num(2) && parameter_at(b1, -7 // 8).value == num(1 // 2)
    v = parameter_at(b1, 1)                                          # the cube root of 2 is not a tree of this package
    @test v.status === :enclosed && v.lower^3 < 2 < v.upper^3
    @test parameter_at(b1, -1).status === :outside_image && parameter_at(b1, -2).status === :outside_image
    @test status(evaluate_at(b1, :s => -1)) === :outside_domain
end

@testset "constants in the inverse" begin
    c = curve([R * cos(u + u^3), R * sin(u + u^3)], :u => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    q = arc_length_parametrization(c, 1)
    @test parameter_at(q, -8, :R => 2).value == num(-1)              # s(-1) = -8 for base 1
    @test parameter_at(q, 0, :R => 2).value == num(1)
    helix = arc_length_parametrization(curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b],
        assumptions=[Relation(a, :>, 0)]), 0)
    @test parameter_at(helix, 10, :a => 3, :b => 4).value == num(2)
    @test equal_vectors(evaluate_at(helix, :s => 5PI, :a => 3, :b => 4).value, [-3, 0, 4PI])
    @test DG.same(DG.Ctx(), parameter_at(helix, sqrt(a^2 + b^2)).value, num(1))
    @test_throws ProblemError parameter_at(q, 1)                     # no formula and no value for R
    @test_throws ProblemError parameter_at(q, 1, :R => -1)
    @test explicit(specialize(q, :R => 2)) && moves_as(specialize(q, :R => 2), [2cos(s / 2 + 2), 2sin(s / 2 + 2)])
end

@testset "where the theorem does not apply" begin
    gone(c, base) = (q = arc_length_parametrization(c, base); q.status === :not_available ? q.reason : "available")
    @test occursin("the speed must be nonzero", gone(curve([t^3, 0, 0], :t => line), 1)) &&
          occursin("Around the base it holds on (0, inf)", gone(curve([t^3, 0, 0], :t => line), 1))
    @test occursin("The base is such a point", gone(curve([t^3, 0, 0], :t => line), 0))
    @test occursin("(-inf, 1/3)", gone(curve([t, (3t - 1) / (3t - 1)], :t => line), 0))
    @test occursin("the declared domain must be one interval",
        gone(curve([t, t^2], :t => open_interval(-1, 1); joint=[Relation(t^2, :>, 1 // 4)]), 3 // 4))
    @test occursin("(0, 1]", gone(curve([t^2, t^3], :t => closed_interval(0, 1)), 1))
    @test gone(curve([2, 3], :t => line), 0) != "available"
    @test gone(curve([t, t], :t => closed_interval(0, 1)), 2) != "available"     # base outside the domain
    q = arc_length_parametrization(curve([t^3, 0, 0], :t => line), 1)
    @test q.curve === nothing && q.inverse === nothing && isempty(q.checks)
    @test_throws ProblemError parameter_at(q, 1)
    # A constant decides whether the speed vanishes somewhere.
    q = arc_length_parametrization(curve([t^2 / 2 - a * t, 0], :t => line; constants=[:a]), 0)
    @test q.status === :not_available
end

@testset "input" begin
    c = curve([t, t^2], :t => line; constants=[:s])
    @test_throws ProblemError arc_length_parametrization(c, 0)       # s is taken
    @test_throws ProblemError arc_length_parametrization(c, 0; parameter=:t)
    q = arc_length_parametrization(c, 0; parameter=:sigma)
    @test occursin("dt/dsigma", string(q))
    q = arc_length_parametrization(curve([t, t^3], :t => line), 0)
    @test parameter_at(q, num(1) / 0).status === :invalid_point
    @test_throws ProblemError parameter_at(q, 0.5)
    @test_throws ProblemError parameter_at(q, 1; tolerance=1e-3)
    @test_throws ProblemError parameter_at(q, a)
    @test_throws ProblemError parameter_at(q, 1, :a => 2)
    @test_throws ProblemError evaluate_at(q, :t => 1)
end
