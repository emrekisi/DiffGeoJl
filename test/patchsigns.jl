include("surface_setup.jl")

# Conditions on a patch: one parameter at a time, R5, R6 and R7.
status_of(p, r) = DG.decide_all(p.problem, [M0.operation(r..., "test")])[1]
patch(; u_=line, v_=line, kw...) = surface([u, v, 0], :u => u_, :v => v_; kw...)

@testset "conditions with one parameter" begin
    p = patch(u_=closed_interval(0, 1))
    k = status_of(p, (:positive, 1 - u + u^3))                                # Sturm: no root on [0, 1]
    @test k.status === :proved && startswith(k.rules[1], "R1")
    k = status_of(p, (:nonzero, 3u - 1))
    @test k.status === :contradicted && k.witness == (:u => num(1 // 3),)
    @test status_of(p, (:nonzero, 3v - 1)).witness == (:v => num(1 // 3),)
    k = status_of(p, (:positive, exp(u) - u))                                 # bisection with enclosures
    @test k.status === :proved && startswith(k.rules[1], "R2")
    k = status_of(p, (:nonzero, u^5 + u - 1))                                 # an irrational root
    @test k.status === :contradicted && isempty(k.witness)
end

@testset "a counterexample must belong to the patch" begin
    # u = 1/3 occurs on the strip but not where u > 1/2 + v^2.
    outside = patch(u_=closed_interval(0, 1), joint=[Relation(u, :>, 1 // 2 + v^2)])
    @test status_of(outside, (:nonzero, 3u - 1)).status === :unresolved
    inside = patch(u_=closed_interval(0, 1), joint=[Relation(u, :>, v^2)])
    @test status_of(inside, (:nonzero, 3u - 1)).status === :contradicted
    @test status_of(inside, (:nonzero, u^5 + u - 1)).status === :unresolved   # no exact point to test
    # A joint relation in u alone is used by R1.
    @test status_of(patch(joint=[Relation(u^2, :<, 2)]), (:positive, 3 - u^2 / 2)).status === :proved
end

@testset "R5 a sine or cosine lies between -1 and 1" begin
    kw = (; constants=[:a, :r], assumptions=[Relation(r, :>, 0), Relation(a, :>, r)])
    for w in (cos(u), sin(u), cos(u + v), -sin(3v), cos(u) * sin(v))
        @test status_of(patch(; kw...), (:positive, a + r * w)).status === :proved
    end
    @test status_of(patch(; kw...), (:positive, r + a * cos(u))).status !== :proved
    @test status_of(patch(; kw...), (:nonnegative, r + r * cos(u + v))).status === :proved
    @test status_of(patch(; kw...), (:positive, r + r * cos(u + v))).status !== :proved       # zero at u + v = pi
end

@testset "R5 with squares" begin
    # a^2 cos(v)^2 + c^2 sin(v)^2 lies between a^2 and c^2.
    p = patch(constants=[:a, :b, :c], assumptions=[Relation(a, :>, 0), Relation(b, :>, 0), Relation(c, :>, 0)])
    k = status_of(p, (:positive, a^2 * cos(v)^2 + c^2 * sin(v)^2))
    @test k.status === :proved && startswith(k.rules[1], "R5 0 <=")
    three = b^2 * c^2 * cos(u)^2 * sin(v)^2 + a^2 * c^2 * sin(u)^2 * sin(v)^2 + a^2 * b^2 * cos(v)^2
    @test status_of(p, (:positive, three)).status === :proved
    @test status_of(p, (:positive, a^2 * cos(v)^2 - c^2 * sin(v)^2)).status !== :proved
    @test status_of(p, (:positive, a^2 * cos(v)^2 + c^2 * sin(u)^2)).status !== :proved       # zero at v = pi/2, u = 0
end

@testset "R7 completing a square" begin
    k = status_of(patch(), (:positive, u^2 + u * v + v^2 + 1))
    @test k.status === :proved && startswith(k.rules[1], "R7")
    f = u + v + v^2
    @test status_of(patch(), (:nonnegative, f^2 + v^2)).status === :proved && status_of(patch(), (:positive, f^2 + v^2)).status === :contradicted
    @test status_of(patch(), (:positive, -(u^2 + u * v + v^2) - 1)).status === :contradicted
    @test status_of(patch(), (:nonzero, -(u^2 + u * v + v^2) - 1)).status === :proved
    @test status_of(patch(), (:nonnegative, u^2 + 3u * v + v^2)).status === :contradicted
    @test status_of(patch(constants=[:a]), (:positive, a * u^2 + a * v^2 + a * u * v + 1)).status !== :proved       # the sign of a is open
end

@testset "R6 a hypothesis and a remainder" begin
    p = patch(u_=open_interval(0, PI), v_=open_interval(0, PI))
    @test status_of(p, (:positive, 2PI - u - v)).status === :proved
    @test status_of(p, (:positive, PI - u - v)).status !== :proved
    q = patch(constants=[:a, :b, :c], assumptions=[Relation(c, :>, 0), Relation(b, :>, c), Relation(a, :>, b)])
    @test status_of(q, (:positive, a)).status === :proved && status_of(q, (:positive, a - c)).status === :proved
    @test status_of(q, (:nonzero, a - 2c)).status !== :proved
end

@testset "learned signs hold on the domain" begin
    # The claims of R5 to R7 against values at many points. Deterministic trial points.
    p = patch(u_=open_interval(0, 2), v_=closed_interval(-1, 3), constants=[:a, :r], assumptions=[Relation(r, :>, 0), Relation(a, :>, r)])
    ctx = p.problem.ctx; atoms = Ex[u, v, a, r, sin(u), cos(v), num(1)]; used = Set{String}(); seed = 7
    next(n) = (seed = (1103515245 * seed + 12345) % 2^31; (seed >> 8) % n + 1)
    for _ in 1:700
        e = reduce(+, (num(next(7) - 4) * atoms[next(7)] * atoms[next(7)] for _ in 1:next(3)+1)) + num(next(5) - 1)
        f = DG.normal(ctx, e).num
        for (z, _) in (iszero(f) ? () : DG.factors(ctx, f)[2])
            s, why = DG.combined_sign(ctx, z)
            s == DG.sign_set(ctx, z)[1] && continue
            push!(used, first(why[1], 2)); g = DG.poly_ex(ctx, z)
            @test all(1:25) do _
                w = next(1000) / 1000
                y = M0.evaluate_float(g, Dict(:u => next(1999) / 1000, :v => next(4001) / 1000 - 1.001, :r => w, :a => w + next(1000) / 1000), Float64)
                abs(y) < 1e-9 || (y > 0 ? DG.POS : DG.NEG) & s != 0x00
            end
        end
    end
    @test used == Set(["R5", "R6", "R7"])
end

@testset "factors hidden by sin^2 + cos^2 = 1" begin
    p = patch(); c = p.problem.ctx
    e = (1 + 2cos(v) - sin(v)^2) / (2 + cos(v))
    @test text(DG.cancel_waves(c, e)) == "cos(v)"
    kept = cos(v) / (2 + cos(v))
    @test DG.cancel_waves(c, kept) == kept
end
