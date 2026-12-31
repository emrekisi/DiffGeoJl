include("setup.jl")

@testset "base point, sign and order of the end points" begin
    c = curve([R * cos(u + u^3), R * sin(u + u^3)], :u => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
    s1 = arc_coordinate(c, 1)
    @test status(s1) === :valid_on_domain && DG.same(DG.Ctx(), s1.value, R * (u + u^3 - 2))
    v = evaluate_at(s1, :u => -1, :R => 2)
    @test (v.status, v.value, v.signed) == (:valid, num(-8), true)
    for ends in ((1, -1), (-1, 1))
        l = evaluate_at(arc_length(c, ends...), :R => 2)
        @test (l.status, l.value, l.signed) == (:valid, num(8), false)
        @test equivalent(arc_length(c, ends...), 4R)
    end
    @test evaluate_at(s1, :u => 1).value == num(0) && arc_length(c, 1, 1).value == num(0)
    s0 = arc_coordinate(c, 0)                                                # another base adds a constant
    @test DG.same(DG.Ctx(), s1.value - s0.value, -2R)
    free = arc_coordinate(curve(coordinates(c), :u => line; constants=[:R]), 0)
    @test DG.same(DG.Ctx(), free.value, abs(R) * (u + u^3))                  # the sign of R is not guessed
    c = curve([3t - t^3, 3t^2, 4 * (t + t^3 / 3)], :t => line)
    @test DG.same(DG.Ctx(), arc_coordinate(c, -1).value, 5 * (t + t^3 / 3 + num(4 // 3)))
    @test arc_length(c, -1, 2).value == num(30) == arc_length(c, 2, -1).value
end

@testset "length across a stationary parameter" begin
    b1 = curve([t^3, 0, 0], :t => line)
    @test arc_length(b1, -1, 1).value == num(2) == arc_length(b1, 1, -1).value
    @test DG.same(DG.Ctx(), arc_coordinate(b1, 0).value, t^3)
    @test evaluate_at(arc_coordinate(b1, 0), :t => -2).value == num(-8)
    turn = curve([t^2, 0], :t => line)                                       # runs back over itself
    @test arc_length(turn, -1, 1).value == num(2)
    pieces = arc_coordinate(turn, 0).pieces
    @test text.(getfield.(pieces, :interval)) == ("(-inf, 0]", "[0, inf)")
    @test DG.same(DG.Ctx(), pieces[1].primitive, -t^2) && DG.same(DG.Ctx(), pieces[2].primitive, t^2)
    fold = curve([t^3 / 3 - t, 0], :t => line)                               # t^3/3 - t itself would give 4/3
    @test arc_length(fold, -2, 2).value == num(4)
    @test evaluate_at(arc_coordinate(fold, -2), :t => 2).value == num(4)
    @test evaluate_at(arc_coordinate(fold, 0), :t => -2).value == num(-2)
    cusp = curve([t^2, t^3], :t => line)
    @test equivalent(arc_length(cusp, -1, 1), 2 * (13sqrt(num(13)) - 8) / 27)
    @test arc_length(curve([2, 3], :t => line), 0, 5).value == num(0)        # a constant map
end

@testset "closed forms" begin
    sq(x) = sqrt(num(x))
    e = exp(num(1))
    for (xs, i, lo, hi, cuts, expected) in (
            ([t, t^2], line, 0, 1, (), sq(5) / 2 + log(2 + sq(5)) / 4),
            ([t - sin(t), 1 - cos(t)], line, 0, 2PI, (), num(8)),
            ([t - sin(t), 1 - cos(t)], line, 0, 4PI, (2PI,), num(16)),
            ([2cos(t) - cos(2t), 2sin(t) - sin(2t)], line, 0, 2PI, (), num(16)),
            ([cos(t)^3, sin(t)^3], line, 0, 2PI, (PI / 2, PI, 3PI / 2), num(6)),
            ([cos(t) + t * sin(t), sin(t) - t * cos(t)], line, -1, 2, (0,), num(5 // 2)),
            ([sin(t) - t * cos(t), 0], line, 0, 2PI, (PI,), 4PI),
            ([(t - 1) * exp(t), 0], line, -1, 1, (0,), 2 - 2 / e),
            ([t / 2 - sin(2t) / 4, 0], line, 0, PI, (), PI / 2),
            ([t, (exp(t) + exp(-t)) / 2], line, 0, 1, (), (e - 1 / e) / 2),
            ([exp(2t), 2exp(t), t], line, 0, 1, (), e^2),
            ([log(t), 2 * sq(2) * sqrt(t), t], open_interval(0, Inf), 1, 2, (), 1 + log(num(2))),
            ([exp(-t) * cos(t), exp(-t) * sin(t)], line, 0, 1, (), sq(2) * (1 - 1 / e)),
            ([cos(t), sin(t), 2t], line, -1, 3, (), 4 * sq(5)),
            ([t, 2t^2 / 3, 4t^3 / 9 ], line, 0, 1, (), nothing))
        c = curve(xs, :t => i)
        for (x, y) in ((lo, hi), (hi, lo))
            l = arc_length(c, x, y)
            @test status(l) === :valid
            expected === nothing ? (@test value(l) === nothing && l.integral !== nothing) : (@test equivalent(l, expected))
        end
        l = arc_length(c, lo, hi); n = numeric_length(c, lo, hi; cuts)
        bounds = length_bounds(l; tolerance=1 // 10^7)
        @test bounds.lower - 1e-7 <= n <= bounds.upper + 1e-7                # Simpson error allowance
        @test 0 <= bounds.upper - bounds.lower <= 1e-5
    end
end

@testset "constants in the closed form" begin
    q = sqrt(a^2 + b^2)
    helix = curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
    @test equivalent(arc_length(helix, 0, 2PI), 2PI * q) && equivalent(arc_length(helix, 2PI, 0), 2PI * q)
    spiral = curve([a * exp(b * t) * cos(t), a * exp(b * t) * sin(t)], :t => line; constants=[:a, :b],
        assumptions=[Relation(a, :>, 0), Relation(b, :<, 0)])
    @test DG.same(DG.Ctx(), arc_coordinate(spiral, 0).value, a * sqrt(1 + b^2) * (exp(b * t) - 1) / b)
    unknown = curve(coordinates(spiral), :t => line; constants=[:a, :b])     # b = 0 would need another formula
    @test status(arc_length(unknown, 0, 1)) === :valid && value(arc_length(unknown, 0, 1)) === nothing
    parabola = curve([t, a * t^2], :t => line; constants=[:a], assumptions=[Relation(a, :>, 0)])
    l = arc_length(parabola, 0, 1)
    r = sqrt(1 + 4a^2)
    @test equivalent(l, r / 2 + log(2a + r) / (4a))
end

@testset "formal integrals" begin
    c = curve([t, t^3], :t => line)
    l = arc_length(c, 0, 1)
    @test status(l) === :valid && value(l) === nothing
    @test l.integral.variable !== :t && (l.integral.lower, l.integral.upper) == (num(0), num(1))
    x = var(l.integral.variable)
    @test DG.same(DG.Ctx(), l.integral.integrand, sqrt(1 + 9x^4))
    back = arc_length(c, 1, 0)
    @test (back.integral.lower, back.integral.upper) == (num(0), num(1))     # a length is never negative
    signed = evaluate_at(arc_coordinate(c, 1), :t => 0)
    @test (signed.integral.lower, signed.integral.upper) == (num(1), num(0))
    p, m = length_bounds(l), length_bounds(signed)
    @test (m.lower, m.upper) == (-p.upper, -p.lower)
    @test p.lower <= numeric_length(c, 0, 1) <= p.upper
    @test p.upper - p.lower < 1e-8
    ellipse = arc_length(curve([2cos(t), sin(t)], :t => line), 0, 2PI)
    p = length_bounds(ellipse; tolerance=1 // 10^7)
    @test value(ellipse) === nothing && p.lower <= big"9.68844822054767619842850319639" <= p.upper
    s0 = arc_coordinate(c, 0)
    @test s0.value === nothing && isempty(s0.pieces) && s0.integral.upper == t
    named = curve([var(:xi) * t, t^3], :t => line; constants=[:xi])
    @test arc_length(named, 0, 1).integral.variable === :eta                 # the dummy name is free
    @test_throws ProblemError length_bounds(arc_length(named, 0, 1))         # xi has no value
end

@testset "a hole on the path" begin
    c = curve([t, (3t - 1) / (3t - 1)], :t => line)
    for ends in ((0, 1), (1, 0))
        l = arc_length(c, ends...)
        @test status(l) === :undefined && value(l) === nothing && l.integral === nothing
        @test occursin("fails at t = 1/3", l.reason)
        @test_throws ProblemError length_bounds(l)
    end
    @test arc_length(c, 0, 1 // 4).value == num(1 // 4) && arc_length(c, 1 // 2, 3).value == num(5 // 2)
    @test status(arc_length(c, 1 // 3, 1)) === :undefined
    left, right = arc_coordinate(c, 0), arc_coordinate(c, 1)
    @test text(left.interval) == "(-inf, 1/3)" && text(right.interval) == "(1/3, inf)"
    @test status(left) === :conditional && DG.same(DG.Ctx(), left.value, t) && DG.same(DG.Ctx(), right.value, t - 1)
    @test status(evaluate_at(left, :t => 1)) === :undefined                  # valid end points are not enough
    @test evaluate_at(left, :t => -2).value == num(-2)
    @test status(arc_coordinate(c, 1 // 3)) === :undefined
    @test status(arc_length(curve([t / t, t], :t => line), -1, 1)) === :undefined
    # Holes that are not rational: a pole of tan, and roots known only by a sign change.
    @test occursin("t = 1/2*pi", arc_length(curve([t, tan(t)], :t => line), 0, 2).reason)
    l = arc_length(curve([t, 1 / (cos(t) - t)], :t => line), 0, 1)
    @test status(l) === :undefined && occursin("changes sign near t = 0.739", l.reason)
    l = arc_length(curve([t, 1 / (t^3 - 2)], :t => line), 0, 2)
    @test status(l) === :undefined && occursin("changes sign near t = 1.25", l.reason)
    @test status(arc_length(curve([t, 1 / (t^3 - 2)], :t => line), 0, 5 // 4)) === :valid
end

@testset "a gap in the declared domain" begin
    c = curve([t, t^2], :t => open_interval(-1, 1); joint=[Relation(t^2, :>, 1 // 4)])
    l = arc_length(c, -3 // 4, 3 // 4)
    @test status(l) === :outside_domain && occursin("the path leaves the declared domain", l.reason)
    @test status(arc_length(c, 1 // 2, 3 // 4)) === :outside_domain
    @test status(arc_length(c, 5 // 8, 3 // 4)) === :valid
    @test text(arc_coordinate(c, 3 // 4).interval) == "(1/2, 1)" && text(arc_coordinate(c, -3 // 4).interval) == "(-1, -1/2)"
    @test status(arc_coordinate(c, 0)) === :outside_domain
end

@testset "end points" begin
    c = curve([t, t], :t => closed_interval(0, 1))
    @test equivalent(arc_length(c), sqrt(num(2))) && equivalent(arc_length(c, 1, 0), sqrt(num(2)))
    for ends in ((0, 2), (-1, 1), (2, 3))
        l = arc_length(c, ends...)
        @test status(l) === :outside_domain && value(l) === nothing
    end
    @test status(arc_length(c, 0, num(1) / 0)) === :invalid_point
    @test status(arc_length(curve([t, t], :t => open_interval(0, 1)), 0, 1 // 2)) === :outside_domain
    @test_throws ProblemError arc_length(curve([t, t], :t => line))
    @test_throws ProblemError arc_length(curve([t, t], :t => open_interval(0, 1)))
    @test_throws ProblemError arc_length(c, 0, u)                            # not a declared constant
    @test_throws ProblemError evaluate_at(arc_coordinate(c, 0), :u => 1)
end

@testset "where the derivative rule stops" begin
    @test status(arc_length(curve([t, abs(t)], :t => line), -1, 1)) === :not_established
    @test equivalent(arc_length(curve([t, abs(t)], :t => line), -2, -1), sqrt(num(2)))
    @test status(arc_length(curve([t, sqrt(t)], :t => closed_interval(0, 1)), 0, 1)) === :not_established
    @test text(arc_coordinate(curve([t, sqrt(t)], :t => closed_interval(0, 1)), 1).interval) == "(0, 1]"
end

@testset "symbolic end points" begin
    abc(xs; kw...) = curve(xs, :t => line; constants=[:a, :b], kw...)
    @test equivalent(arc_length(abc([t + t^3, 0]), a, b), abs(a + a^3 - b - b^3))
    l = arc_length(abc([t + t^3, 0]; assumptions=[Relation(a, :<, b)]), b, a)
    @test equivalent(l, b + b^3 - a - a^3)
    @test evaluate_at(arc_length(abc([t^2, 0]), a, b), :a => -1, :b => 2).value == num(5)
    l = arc_length(abc([t^2, 0]), a, b)                                      # the turning point may lie between them
    @test value(l) === nothing && occursin("|integral of", string(l))
    l = arc_length(abc([1 / (t - a), 0]), 0, 1)
    @test status(l) === :conditional
    @test status(evaluate_at(l, :a => 1 // 2)) === :undefined && status(evaluate_at(l, :a => 2)) === :valid
    pole = arc_length(abc([1 / t, 0]), a, b)
    @test status(pole) === :conditional && status(evaluate_at(pole, :a => -1, :b => 1)) === :undefined
    @test status(evaluate_at(pole, :a => 1, :b => 2)) === :valid
    cycloid = curve([t - sin(t), 1 - cos(t)], :t => line; constants=[:a], assumptions=[Relation(a, :>, 0)])
    @test status(arc_length(cycloid, 0, a)) === :valid
    @test evaluate_at(arc_length(cycloid, 0, a), :a => 2PI).value == num(8)
end

@testset "nothing is claimed when a sign is not decided" begin
    tiny = sqrt(num(2)) * sqrt(num(3)) - sqrt(num(6))                        # zero, but not recognized by the rules
    l = arc_length(curve([t, 1 / (t^2 + tiny)], :t => line), -1, 1)
    @test status(l) === :undecided && value(l) === nothing && occursin("cannot decide", l.reason)
    @test_throws ProblemError length_bounds(l)
end
