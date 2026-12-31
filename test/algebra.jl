include("setup.jl")
const MP = DG.MP

"A statement whose only role is to carry a domain and assumptions."
on(i; kw...) = curve([t, t], :t => i; kw...).problem
condition(p, relation, e) = DG.improve(p, DG.decide(p, DG.Requirement(relation, Ex(e), :input, true, "")))
"Values of a tree at a few points, by floating-point evaluation of the written formula."
samples(e, names...) = [number(e, Dict(n => big(x) + k * big"0.171" for (k, n) in enumerate(names))) for x in (-1.37, 0.41, 2.2)]
proved(x, y) = DG.same(DG.Ctx(), Ex(x), Ex(y))
poly(roots...) = foldl((p, r) -> [(k > 1 ? p[k-1] : 0 // 1) - r * (k <= length(p) ? p[k] : 0 // 1) for k in 1:length(p)+1], roots; init=DG.Q[1])
times(p, q) = [sum(p[i] * q[k-i+1] for i in max(1, k - length(q) + 1):min(k, length(p))) for k in 1:length(p)+length(q)-1]

@testset "R1, Sturm's theorem against known roots" begin
    x2p1 = DG.Q[1, 0, 1]; x2m2 = DG.Q[-2, 0, 1]
    whole = DG.RealRange(nothing, nothing, true, true)
    for roots in ((0,), (1, 2), (-1, 0, 1), (1, 1), (1 // 3, 1 // 3, 5), (-2, -2, -2, 7 // 5)), extra in (nothing, x2p1, x2m2)
        p = extra === nothing ? poly(roots...) : times(poly(roots...), extra)
        irrational = extra === x2m2 ? [-sqrt(big(2)), sqrt(big(2))] : BigFloat[]
        zeros_ = sort(unique(Real[DG.Q.(collect(roots)); irrational]))
        r = DG.polynomial_signs(p, whole)
        @test length(r.roots) == length(zeros_) && all(a <= z <= b for ((a, b), z) in zip(r.roots, zeros_))
        found, rest = DG.rational_roots(DG.squarefree(p))
        @test sort(found) == sort(unique(DG.Q.(collect(roots)))) && all(!iszero(DG.value_at(rest, x)) for x in found)
        for (lo, hi) in ((-3, 0), (0, 1), (1, 2), (1 // 3, 1 // 2), (2, 9)), (a, b) in ((true, true), (false, true), (true, false))
            inside(z) = (a ? z > lo : z >= lo) && (b ? z < hi : z <= hi)
            grid = [DG.Q(lo + (hi - lo) * (k + 1 // 2) // 240) for k in 0:239]           # brute force
            s = reduce(|, (M0.sign_of(DG.value_at(p, x)) for x in grid)); any(inside, zeros_) && (s |= DG.ZERO)
            @test DG.polynomial_signs(p, DG.RealRange(DG.Q(lo), DG.Q(hi), a, b)).set == s
        end
    end
    # The same with a second polynomial that restricts the points. The signs come from the known roots.
    w = sqrt(big(2)); known(rs) = foldl(times, (r === :w ? x2m2 : poly(r) for r in rs))
    values_(rs) = reduce(vcat, (r === :w ? Real[-w, w] : Real[DG.Q(r)] for r in rs))
    side(rs, x) = M0.sign_of(DG.Q(prod(r -> sign(x - r), values_(rs))))
    for ps in ((0,), (-1, 0, 2, 2), (:w,), (1, :w)), qs in ((0,), (1,), (:w,), (-2, 1 // 2), (2, 2)), signs in 0x01:0x07
        xs = sort(unique(vcat(values_(ps), values_(qs))))
        xs = vcat(xs, xs[1] - 1, xs[end] + 1, [(xs[k] + xs[k+1]) / 2 for k in 1:length(xs)-1])
        set = reduce(|, (side(ps, x) for x in xs if side(qs, x) & signs != 0x00); init=0x00)
        @test DG.polynomial_signs(known(ps), whole, ((known(qs), signs),)).set == set
    end
    # The simplest fraction, compared with all denominators up to the answer.
    for (l, h) in ((1 // 3, 1 // 2), (3 // 10, 1 // 3), (-7 // 5, -4 // 3), (355 // 113, 22 // 7), (-1 // 9, 1 // 7), (5 // 7, 5 // 7))
        r = DG.simplest(DG.Q(l), DG.Q(h))
        @test l <= r <= h && !any(l <= n // d <= h for d in 1:denominator(r)-1 for n in floor(Int, l * d):ceil(Int, h * d))
    end
end

@testset "signs on the declared interval" begin
    state(i, relation, e; kw...) = condition(on(i; kw...), relation, e).status
    unit = closed_interval(0, 1)
    # R1
    @test state(line, :positive, t^2 - t + 1) === :proved && state(line, :positive, t^2 - t) === :contradicted
    @test state(open_interval(0, 1), :positive, t - t^2) === :proved && state(unit, :positive, t - t^2) === :contradicted
    @test state(unit, :nonnegative, t - t^2) === :proved && state(line, :nonzero, t^3 - 2) === :contradicted
    # R2
    @test state(unit, :positive, exp(t) - t) === :proved && state(unit, :nonzero, cos(t) - t) === :contradicted
    @test state(unit, :positive, cos(t) - t) === :contradicted && state(closed_interval(0, 1 // 2), :positive, cos(t) - t) === :proved
    # R3
    r = sqrt(1 + t^2)
    @test state(line, :positive, t + r) === :proved && state(line, :positive, r - t) === :proved
    @test state(line, :positive, 2t + r) !== :proved && state(open_interval(0, Inf), :positive, 2t - r) !== :proved
    @test state(open_interval(1, Inf), :positive, 2t - r) === :proved
    # R4
    full = 2PI
    @test state(open_interval(0, full), :nonzero, 1 - cos(t)) === :proved
    @test state(Interval(num(0), full, false, true), :nonzero, 1 - cos(t)) === :contradicted
    k = condition(on(open_interval(0, 2full)), :nonzero, 1 - cos(t))
    @test k.status === :contradicted && only(k.witness).first === :t && proved(only(k.witness).second, full)
    @test state(line, :nonzero, 2 + cos(t)) === :proved && state(line, :nonzero, 1 + exp(t)) === :proved
    # Joint inequalities count, both for a proof and for a counterexample.
    gap = [Relation(t^2, :>, 1 // 4)]
    @test state(line, :nonzero, t; joint=[Relation(t, :>, 1)]) === :proved && state(line, :nonzero, t; joint=gap) === :proved
    @test state(line, :nonzero, 2t - 1; joint=gap) === :proved && state(line, :nonzero, 2t - 1; joint=[Relation(t^2, :>=, 1 // 4)]) === :contradicted
    @test state(line, :positive, t; joint=gap) === :contradicted && state(line, :positive, t; joint=[gap; Relation(t, :>=, 0)]) === :proved
    @test state(line, :positive, t - 2; joint=[Relation(t, :!=, 1)]) === :contradicted
    @test state(line, :nonzero, t^3 - 2; joint=[Relation(t, :>, 1)]) === :contradicted
    @test state(line, :nonzero, t^3 - 2; joint=[Relation(t^3, :!=, 2)]) in (:proved, :assumed)
    @test state(line, :nonzero, t; joint=[Relation(exp(t), :>, 2)]) === :unresolved      # not a polynomial, so not used
end

@testset "rewriting rules" begin
    r2, r3 = sqrt(num(2)), sqrt(num(3))
    e = exp(num(1))
    truths = [
        (exp(2t), exp(t)^2), (exp(-3t) * exp(t), exp(t)^-2), (exp(t + 1), e * exp(t)), (exp(a * t + b), exp(a * t) * exp(b)),     # A1
        (exp(num(2)), e^2), (exp(num(1 // 2))^2, e), (2 - 2 / e, 2 * (1 - exp(num(-1)))),
        (sin(2t), 2sin(t) * cos(t)), (cos(3t), 4cos(t)^3 - 3cos(t)), (sin(4t) * cos(t), sin(5t) - sin(t) * cos(4t)),              # A2
        (cos(t), 1 - 2sin(t / 2)^2), (tan(2t), 2tan(t) / (1 - tan(t)^2)), (sin(num(2)), 2sin(num(1)) * cos(num(1))),
        (log(exp(t)), t), (exp(log(t)), t), (exp(2log(t)), t^2), (cos(log(exp(2t))), 1 - 2sin(t)^2),                              # A3
        (1 / (sqrt(1 + t^2) - t), sqrt(1 + t^2) + t), ((1 - t^2) / (1 - abs(t)), 1 + abs(t)),                                     # A4
        (sqrt(1 + t^2) * sqrt(2 + t^2), sqrt((1 + t^2) * (2 + t^2))), (r2 * r3, sqrt(num(6))),                                    # A5
        (sqrt((1 + 3t^2)^2 * (1 + t^4)), (1 + 3t^2) * sqrt(1 + t^4)), (sqrt((t - 1)^2 * (t^2 + 1)), abs(1 - t) * sqrt(1 + t^2)),  # A6
        (sqrt((t - 1)^4 * (t^2 + 1)), (t - 1)^2 * sqrt(1 + t^2)),
        (sqrt(3 + 2r2), 1 + r2), (sqrt(5 + 2sqrt(num(6))), r2 + r3)]                                                              # A7
    for (x, y) in truths
        @test proved(x, y)
        @test !proved(x, y + 1) && !proved(x, 2y)
    end
    @test !proved(sqrt(3 + 2r2), -1 - r2)                       # equal squares, opposite signs
    @test !proved(sqrt(t^2), t) && !proved(sqrt((t - 1)^2 * (t^2 + 1)), (t - 1) * sqrt(1 + t^2))
    @test !proved(cos(t)^2, cos(2t)) && !proved(exp(t)^2, exp(t^2)) && !proved(log(t^2), 2log(t))    # the last differs for t < 0
    @test !proved(sqrt(t) * sqrt(t - 1), sqrt(t) * sqrt(1 - t))
    # sqrt(t^2 (t - 1)) is 0 at t = 0, where |t| sqrt(t - 1) has no real value.
    @test DG.root(DG.Ctx(), t^2 * (t - 1)) == sqrt(t^2 * (t - 1))
    @test DG.root(DG.Ctx(), (t + 1)^2 * (t - 1)).head === :sqrt
    # Every rewriting keeps the value.
    c = DG.Ctx(); near(x, y) = all(close_to.(x, y; tolerance=1e-60))
    for e in (exp(2t) + exp(-t), sin(3t) * cos(t / 2) + tan(t), exp(t + 2) / (1 + exp(-2t)), (1 + sin(2t)) / (3 + cos(t)), sqrt((t^2 + 2)^2 * (t^4 + 3t^2 + 7)))
        setprecision(BigFloat, 256) do
            for form in (DG.common_arguments(c, e, :t), DG.common_arguments(c, e, :t; halve=true), DG.roots_out(c, e), DG.shortest(c, e), DG.readable(e))
                @test near(samples(form, :t), samples(e, :t))
            end
        end
    end
end

@testset "constants of a displayed formula" begin
    # Regression: a constant left in the denominator was dropped once.
    k = curvature(curve([t - sin(t), 1 - cos(t)], :t => open_interval(0, 2PI)))
    @test close_to(number(k.value, Dict(:t => big(1.0))), 1 / (4 * sin(big(1.0) / 2)); tolerance=1e-60)
    for q in (t / (2sqrt(2 - t)), 3t^2 / (4 * (1 + t^2) * sqrt(1 + t^2)), (6 + 6t) / (4 * sqrt(3 + 3t)), -(1 + t) / (2 * abs(1 + t)))
        @test close_to(number(DG.readable(q), Dict(:t => big(0.75))), number(q, Dict(:t => big(0.75))); tolerance=1e-60)
    end
end

@testset "primitives by class" begin
    half = open_interval(0, Inf); q2 = 4t^2 + 4t + 5
    known = [(t^3 - 2t, line), (1 / t, half), (1 / t, open_interval(-Inf, 0)), (3 / t^4 + t, half),                     # P1
        (t^2 * exp(3t), line), (t * exp(-t) + 2, line), (exp(2t + 1), line), ((1 + exp(t)^2) / exp(t), line),           # P2
        (sin(t)^4, line), (t * cos(t), line), (t^2 * sin(2t + 1), line), (sin(t)^3 * cos(t)^2, line), (t * sin(t)^2, line),   # P3
        (sqrt(t^2 + 1), line), (1 / sqrt(t^2 + 1), line), (t^3 / sqrt(q2), line), (sqrt(2t + 3), open_interval(-1, Inf)),     # P4
        (t^2 * sqrt(2t + 3), open_interval(-1, Inf)), (t * sqrt(9t^2 + 1) + t, line)]
    for (f, i) in known
        p = on(i); F = DG.propose(p, DG.simplify_ex(p.ctx, f))
        @test F !== nothing && DG.is_primitive(p, F, f)
        lo, hi = i.lo === nothing && i.hi !== nothing ? (-2, -1) : (1, 2)
        env(x) = Dict(:t => big(x) / 1)
        n = 200; h = (big(hi) - lo) / 2n                       # Simpson, without the symbolic derivative
        total = h / 3 * sum((k in (0, 2n) ? 1 : isodd(k) ? 4 : 2) * number(f, env(lo + k * h)) for k in 0:2n)
        @test close_to(number(F, env(hi)) - number(F, env(lo)), total; tolerance=1e-7)
    end
    for f in (exp(t^2), 1 / sqrt(1 + t^4), sqrt(2 + sin(t)), exp(t) / (1 + t^2), sin(t) / (2 + t^2))
        p = on(line); F = try DG.propose(p, f) catch; nothing end
        @test F === nothing || !DG.is_primitive(p, F, f)
    end
    p = on(line)
    @test !DG.is_primitive(p, t^2, t) && !DG.is_primitive(p, log(t), 1 / t) && !DG.is_primitive(p, abs(t), num(1))
end

@testset "enclosed Taylor coefficients against exact derivatives" begin
    overlap(x, y) = x.lo <= y.hi && y.lo <= x.hi
    about(x, r) = DG.Enclosure(BigFloat(x) - r, BigFloat(x) + r)
    for f in (t^3 - 2t + 1, 1 / (1 + t^2), sqrt(1 + 4t^2), exp(t) * sin(t), cos(t^2), tan(t / 4), log(1 + t^2), abs(t - 5), abs(t - 1 // 3) * t,
            t^-3 + t^0, (t * t - 2)^4, sqrt(t + 2) / (3 - t), exp(-t^2 / 2), sin(cos(t)), PI * t^5 - 7, (1 + t)^12)
        ds = accumulate((d, _) -> DG.derivative_ex(d, :t), 1:4; init=Ex(f))
        exact_(k, x) = DG.enclose(DG.at_value(k == 0 ? Ex(f) : ds[k], :t, num(x)) / factorial(k), DG.NOWHERE)
        @test setprecision(BigFloat, 160) do
            all((1 // 2, 7 // 5, -3 // 4)) do x
                at, near = DG.taylor(Ex(f), :t, M0.enclose_number(DG.Q(x))), DG.taylor(Ex(f), :t, about(x, 1 // 128))
                all(0:4) do k
                    overlap(at[k+1], exact_(k, x)) && at[k+1].hi - at[k+1].lo < 1e-30 &&
                        all(y -> overlap(near[k+1], exact_(k, y)), (x - 1 // 128, x + 1 // 300, x + 1 // 128))
                end
            end
        end
    end
    # A coefficient is the whole line where the function may fail to be smooth.
    smooth(f, x, r) = [isfinite(e.lo) && isfinite(e.hi) for e in DG.taylor(Ex(f), :t, about(x, r))]
    for f in (abs(t), abs(t) * t^2, abs(t - 1 // 100) + t)
        @test smooth(f, 0, 1 // 10) == [true, false, false, false, false]
    end
    for f in (1 / t, t / t, log(t), t^-2, tan(PI / 2 + t)); @test !any(smooth(f, 0, 1 // 10)[2:5]); end
    @test smooth(sqrt(t), 1, 1) == [true, false, false, false, false]     # the box [0, 2]
    @test all(smooth(abs(t), 1, 1)) && all(smooth(0 * abs(t), 0, 1))      # smooth on [0, 2], and zero
end

@testset "rigorous bounds of an integral" begin
    e = exp(num(1))
    for (f, lo, hi, exact_) in ((4 / (1 + t^2), 0, 1, PI), (exp(t), 0, 1, e - 1), (sin(t), 0, PI, num(2)),
            (abs(t - 1 // 3), 0, 1, num(5 // 18)), (sqrt(t), 0, 1, num(2 // 3)), (sqrt(1 + 4t^2), 0, 1, sqrt(num(5)) / 2 + log(2 + sqrt(num(5))) / 4),
            (num(3), 0, PI, 3PI), (t^2, 1, 1, num(0)))
        for tolerance in (1 // 100, 1 // 10^6)
            b = DG.integral_enclosure(Ex(f), :t)(num(lo), Ex(hi); tolerance)
            @test b.lo <= number(exact_) <= b.hi && b.hi - b.lo <= 3 * tolerance * max(1, b.hi)
        end
    end
    # The derivatives of this integrand have thousands of terms when they are written out,
    # and one expanded polynomial under the root would have 29 terms.
    c = curve([u, 1 / (3u^7 - 4u^2 + 2u)], :u => line); l = arc_length(c, 1, 2)
    @test l.status === :valid && l.value === nothing && M0.node_count(l.integral.integrand) < 50
    b = length_bounds(l; tolerance=1 // 100); x = numeric_length(c, 1, 2; n=1000)
    @test b.lower <= x <= b.upper && b.upper - b.lower <= 1 // 20
end

@testset "polynomials on which the library fails" begin
    # w^3 + 3w - k with w = u + u^3 is the arc coordinate of a cubic curve after that change of
    # parameter. The default gcd of MultivariatePolynomials 0.5.13 throws for it and its derivative.
    w = u + u^3
    for k in (num(14), num(1), a)
        c = DG.Ctx(); p = w^3 + 3w - k; f = DG.normal(c, p).num
        content, fs = DG.factors(c, f)
        @test M0.scale(content, reduce(M0.mul, (M0.ppow(b, e) for (b, e) in fs))) == f
        rate = DG.derivative_ex(p, :u)
        r = DG.normal(c, rate / p)                              # needs the gcd of p and p'
        @test iszero(DG.normal(c, r.num |> (n -> DG.poly_ex(c, n)) |> (n -> n * p) |> (n -> n - rate * DG.poly_ex(c, r.den))).num)
        @test DG.simplify_ex(c, p) isa Ex && DG.sign_set(c, p) isa Tuple
        @test DG.same(c, sqrt(p^2 * (1 + u^2)), abs(p) * sqrt(1 + u^2))
    end
    p = curve([u, u], :u => line).problem
    @test condition(p, :nonzero, w^3 + 3w - 14).status === :contradicted
    @test condition(p, :positive, (w^3 + 3w - 14)^2 + 1).status === :proved
    @test DG.improve(p, DG.decide(p, DG.Requirement(:nonzero, w^3 + 3w, :input, true, ""))).witness == (:u => num(0),)
    # The common factor is found, although the library may return 1 for the first pair.
    c = DG.Ctx(); of(e) = M0.primitive(c, DG.normal(c, e).num)[2]
    for (x, y, g) in ((3 - 2u^2 - u^5, 2 - u - u^4, 1 - u), ((u^3 + 2s^2 + 1) * (u^2 + s + 1), (u^2 * s + s^3 + 2) * (u^2 + s + 1), u^2 + s + 1),
            (w^3 + 3w - 14, 1 + 4u^2, num(1)))
        @test of(DG.poly_ex(c, DG.common_divisor(of(x), of(y)))) == of(g)
    end
    @test DG.coprime_factors(c, of((u - 1)^2 * (9u^2 - 18u + 13)))[2] |> fs -> sort(last.(fs)) == [1, 2]
end

"Stands for a library function that fails."
module Broken
gcd() = error("no result")
end

@testset "public functions after a failure of the library" begin
    # Only failures of the library are repaired. A second one is a limit, any other error stays as it is.
    @test_throws LimitError DG.sound(Broken.gcd)
    @test_throws ErrorException DG.sound(() -> error("a mistake in this package"))
    @test_throws ProblemError DG.sound(() -> throw(ProblemError("kept")))
    w = u + u^3
    failing(k) = (g = w^3 + 3w - k; c = DG.Ctx(); try M0.simplify_ex(c, DG.derivative_ex(g, :u) / g); false catch e; DG.from_library(e) end)
    @test all(failing, (4, 1, 14, 5))                               # the premise of this test set
    for k in (4, 1, 14, 5)
        g = w^3 + 3w - k; c = curve([u, 1 / g], :u => line)
        q = speed(c)
        @test q.status === :conditional && any(x -> x.requirement.relation === :nonzero && x.status === :contradicted, q.conditions)
        for x in (PI, num(3)), r in (evaluate_at(q, :u => x), evaluate_at(frenet_frame(c), :u => x).speed)
            n = setprecision(() -> numeric_frame(c, x, ()).speed, BigFloat, 512)
            @test r.status === :valid && close_to(number(r.value), n)
        end
        @test arc_length(c, 2, 3).status === :valid && arc_length(c, 0, 3).status === :undefined
        s = arc_coordinate(c, 3)
        @test s.status === :conditional && evaluate_at(s, :u => 4).status === :valid
        @test evaluate_at(s, :u => 0).status === :undefined        # across the pole
        # The same polynomial in a joint inequality of the domain.
        d = curve([u, u^2], :u => line; joint=[Relation(g, :>, 0)])
        @test evaluate_at(speed(d), :u => 3).status === :valid && evaluate_at(speed(d), :u => 0).status === :outside_domain
        @test arc_length(d, 0, 3).status === :outside_domain && arc_length(d, 2, 3).status === :valid
    end
    # Here the library fails for the product of all factors that stay under the root.
    c = curve([u, 1 / (6u + 3u^2 - 3u^7)], :u => line); q = speed(c)
    @test q.status === :conditional && isempty(q.reason)
    @test all(x -> close_to(number(evaluate_at(q, :u => x).value), setprecision(() -> numeric_frame(c, x).speed, BigFloat, 512)), (1, -2, PI))
    # The hole of 1/(t^3 + 3t - 4) at t = 1 travels with t = u + u^3.
    c = curve([t, 1 / (t^3 + 3t - 4)], :t => line)
    r = reparametrize(c, w, :u => line)
    @test r.status === :valid_on_domain && speed(r.curve).status === :conditional
    @test [x.status for x in sample(speed(r.curve), [(0,), (1 // 2,), (PI,), (2,)])] == fill(:valid, 4)
    # Undeclared and undefined relations are refused as usual. An impossible relation is
    # recognized in simple cases only, but no point or path satisfies it.
    g = w^3 + 3w - 4
    d = curve([u, u], :u => closed_interval(2, 3); joint=[Relation(g, :<, 0)])
    @test evaluate_at(d, :u => 2).status === arc_length(d, 2, 3).status === :outside_domain
    @test_throws ProblemError curve([u, u], :u => line; joint=[Relation(g, :<, a)])
    @test_throws ProblemError curve([u, u], :u => line; joint=[Relation(g, :<, 1 / u)])
end

@testset "limits are respected" begin
    huge = curve([(1 + t + u + s + a + b)^30, t], :t => line; constants=[:u, :s, :a, :b])
    q = speed(huge)
    @test q.value isa Ex && occursin("unsimplified", q.reason)  # an exact formula, not simplified
    v = evaluate_at(q, :t => 1, :u => 0, :s => 0, :a => 0, :b => -1)
    @test (v.status, v.value) == (:valid, sqrt(num(901)))       # x' = (30, 1) there
    k = curvature(huge)
    @test proved(evaluate_at(k, :t => 1, :u => 0, :s => 0, :a => 0, :b => -1).value, 870 / (901 * sqrt(num(901))))
end
