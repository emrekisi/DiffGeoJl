include("setup.jl")
const MP = DG.MP

# The algebra of the package against that of M0 and against numbers. The random inputs
# come from a fixed generator, so every Julia version sees the same ones.
mutable struct Dice
    state::UInt64
end
function roll(d::Dice, xs)
    d.state = d.state * 0x5851f42d4c957f2d + 0x14057b7ef767814f
    xs[1+Int((d.state >> 33) % length(xs))]
end

@testset "common divisors" begin
    names = var.((:x, :y, :z, :w)); d = Dice(1)
    tables(p, q) = (vs = union(MP.variables(p), MP.variables(q)); (DG.table(p, vs), DG.table(q, vs)))
    divides(x, p) = M0.pdiv(p, x) !== nothing
    for n in 1:4, _ in 1:25
        c = DG.Ctx()
        random(terms) = DG.normal(c, sum(num(roll(d, (-5, -3, -2, -1, 1, 2, 4, 7))) * reduce(*, (x^roll(d, 0:3) for x in names[1:n])) for _ in 1:terms)).num
        x, y, g = random(4), random(3), random(3)
        any(iszero, (x, y, g)) && continue
        p, q = M0.mul(x, g), M0.mul(y, g)
        h = DG.common_divisor(p, q)
        @test divides(h, p) && divides(h, q) && divides(g, h)
        @test DG.isconst(p) || DG.isconst(q) || all(iszero, DG.degree_bounds(tables(M0.pdiv(p, h), M0.pdiv(q, h))...))     # a proof that nothing is left
        # The bounds hold for the known factor, and a division is refused only if it fails.
        vs = union(MP.variables(p), MP.variables(q))
        @test all(DG.degree_bounds(DG.table(p, vs), DG.table(q, vs)) .>= [MP.maxdegree(g, v) for v in vs])
        @test DG.quotient(p, g) == M0.pdiv(p, g) && DG.quotient(q, M0.add(g, M0.cpoly(1))) == M0.pdiv(q, M0.add(g, M0.cpoly(1)))
    end
end

"The result of a calculation, `:undefined` for a division by zero, or `:failed` if the library fails."
attempt(f) = try f() catch e
    e isa DG.UndefinedExpression ? :undefined : DG.from_library(e) || e isa LimitError ? :failed : rethrow()
end

@testset "normal forms, factors and signs" begin
    d = Dice(7); leaves = Any[t, t, sin(t), cos(t), exp(t), sqrt(t^2 + 1), a, num(2), num(-3), num(1 // 2)]
    tree(n) = n == 0 ? Ex(roll(d, leaves)) : roll(d, (+, -, *, /, +, *))(tree(n - 1), tree(n - 1))
    points = [Dict(:t => big(x), :a => big(y)) for (x, y) in ((-1.37, 0.6), (0.41, -2.3), (2.2, 1.9))]
    same_value = signs = 0
    for _ in 1:120
        e = tree(3); c = DG.Ctx()
        mine = attempt(() -> DG.simplify_ex(c, e)); other = attempt(() -> M0.simplify_ex(M0.Ctx(), e))
        @test mine !== :failed && (other === :failed || (mine === :undefined) == (other === :undefined))
        mine isa Ex || continue
        agreed = attempt(() -> M0.equivalent(M0.Ctx(), mine, e))        # M0 checks the result
        @test agreed in (true, :failed)
        same_value += agreed === true
        f = DG.normal(c, e).num
        if !DG.isconst(f)
            @test DG.primitive(c, f) == M0.primitive(c, f) && DG.sine_squares_out(c, f) == M0.sine_squares_out(c, f)
            k, fs = DG.factors(c, f)
            @test M0.reduce_squares(c, M0.scale(k, reduce(M0.mul, (M0.ppow(b, n) for (b, n) in fs)))) == f
        end
        # A sign set contains every sign that occurs, also for a tree with new names for its parts.
        for set in (DG.sign_set(c, e)[1], DG.written_sign(c, e)[1], DG.written_sign(c, DG.abbreviated(e, 3))[1]), x in points
            y = number(e, x)
            isfinite(y) && abs(y) > 1e-30 || continue
            @test (y > 0 ? DG.POS : DG.NEG) & set != 0x00
            signs += 1
        end
    end
    @test same_value > 90 && signs > 500                               # the comparisons did take place
end

@testset "long trees" begin
    c = DG.Ctx(); long(k) = sum(sin(t)^n * exp(t) * num(n + k) + t^n for n in 1:12)
    x, y = long(1), long(2)
    @test M0.node_count(x) > 60
    set(e) = DG.written_sign(c, DG.abbreviated(e, 8))[1]
    @test set(x * x + 1) == DG.POS && set(x * x + y^2) == DG.POS | DG.ZERO
    @test set(x * y) == DG.ANY && set(x - x) & DG.ZERO != 0x00
    short = DG.abbreviated(x * x + y * x, 60)
    @test M0.node_count(short) == 7 && length(DG.variables(short)) == 2           # equal parts get equal names
    # A sum is added in pairs, with the same result as from left to right.
    @test text(DG.simplify_ex(DG.Ctx(), x / (1 + t^2) - y / t)) == text(M0.simplify_ex(M0.Ctx(), x / (1 + t^2) - y / t))
end

@testset "multiple angles and Sturm chains" begin
    for n in -12:12
        co, si = DG.multiple_angle(t / 7, n); at = Dict(:t => big"1.3")
        @test close_to(number(co, at), cos(n * at[:t] / 7)) && close_to(number(si, at), sin(n * at[:t] / 7))
    end
    # The chain is scaled by positive factors only. Its last member keeps its sign.
    @test only(last(DG.sturm_chain(DG.Q[1, 0, 1]))) < 0 < only(last(DG.sturm_chain(DG.Q[-2, 0, 1])))
end
