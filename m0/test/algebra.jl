include("setup.jl")
using M0Trial: Ctx, normal, sign_set, enclose, Enclosure, POS, NEG, ZERO, ANY, evaluate_float, derivative_ex, substitute
const EMPTY = Dict{Symbol,Enclosure}()

@testset "normal form identities" begin
    c = Ctx()
    same(p, q) = equivalent(c, p, q)
    @test same(sin(t)^2 + cos(t)^2, 1) && same(cos(-t), cos(t)) && same(sin(a - b), -sin(b - a))
    @test same(sin(PI / 6), 1 // 2) && same(cos(PI / 4)^2, 1 // 2) && same(cos(PI), -1) && same(sin(7PI / 6), -1 // 2)
    @test same(sqrt(num(8)), 2 * sqrt(num(2))) && same(sqrt(t^2), abs(t)) && !same(sqrt(t^2), t)
    @test same(abs(-t), abs(t)) && same(abs(t)^2, t^2) && same(sqrt(t^4), t^2) && same(sqrt(1 - sin(t)^2), abs(cos(t)))
    @test same(1 / sqrt(t), sqrt(t) / t) && same((t^2 - 1) / (t - 1), t + 1)
    @test same(num(-3) * t / 6, -t / 2)
    # Known gaps: true identities that the rules do not prove.
    @test_broken same(sin(2t), 2 * sin(t) * cos(t))
    @test_broken same(exp(2t), exp(t)^2)
    @test_broken same(sqrt(a) * sqrt(b), sqrt(a * b))      # true where both roots are real
    @test_throws UndefinedExpression normal(c, 1 / (t - t))
end
@testset "single negative term keeps its sign" begin
    # Regression. gcd of one negative integer is negative, which once cancelled the
    # sign and gave K = +4 for the saddle and equal torsions in both conventions.
    c = Ctx()
    @test M0Trial.text(M0Trial.simplify_ex(c, -4t)) == "-4*t"
    @test M0Trial.text(M0Trial.simplify_ex(c, -(t^2) / (a + b))) == "-t^2/(a + b)"
end
@testset "signs" begin
    c = circle().ctx
    @test sign_set(c, R)[1] == POS && sign_set(c, -R)[1] == NEG && sign_set(c, u)[1] == ANY
    @test sign_set(c, u^2)[1] == ZERO | POS && sign_set(c, 1 + u^2)[1] == POS && sign_set(c, 2 + cos(u))[1] == POS
    @test sign_set(c, u^2 - 1)[1] == ANY && sign_set(c, PI - 3)[1] == POS && sign_set(c, PI - 22 // 7)[1] == NEG
    @test sign_set(c, sin(num(3)))[1] == POS && sign_set(c, sin(num(4)))[1] == NEG
    s = sphere().ctx
    @test sign_set(s, sin(u))[1] == POS && sign_set(s, cos(u))[1] == ANY && sign_set(s, u)[1] == POS
    @test sign_set(graph().ctx, x^2 + y^2 - R^2)[1] == NEG
end
@testset "enclosures contain the value at higher precision" begin
    es = [sin(t) / (1 + t^2), exp(-t) * cos(3t), sqrt(1 + t^4) - t^2, log(2 + t) * PI, (t - 1 // 3)^3 / 7, tan(t / 4)]
    for e in es, z in (-1 // 2, 1 // 7, 5 // 3)
        i = setprecision(() -> enclose(substitute(e, Dict(:t => num(z))), EMPTY), BigFloat, 53)
        w = setprecision(() -> evaluate_float(e, Dict(:t => num(z).value), BigFloat), BigFloat, 400)
        @test i.lo <= w <= i.hi
        @test i.hi - i.lo < 1e-13
    end
    big_ratio = num((big(2)^200 + 1) // (big(3)^130 + 2))         # long integers at low precision
    i = setprecision(() -> enclose(big_ratio, EMPTY), BigFloat, 24)
    @test i.lo <= big_ratio.value <= i.hi
end
@testset "backend derivatives against central differences" begin
    h = big"1e-25"
    for e in (sin(t + t^3), sqrt(1 + t^2), t^3 / (1 + t), exp(-t^2), log(3 + t), tan(t), abs(t - 5), PI * t^2 / 3, sqrt(num(2)) * t, (1 + t)^-2)
        d = derivative_ex(e, :t); z = big"0.3"
        f(w) = evaluate_float(e, Dict(:t => w), BigFloat)
        @test isapprox(evaluate_float(d, Dict(:t => z), BigFloat), (f(z + h) - f(z - h)) / 2h; rtol=1e-40)
    end
    @test derivative_ex(sqrt(a^2 + b^2) * t, :t) == sqrt(a^2 + b^2)      # constants stay exact
    # Large integers are not reduced modulo 2^64.
    @test derivative_ex(num(big(10)^30) * t^2, :t) == 2 * num(big(10)^30) * t || equivalent(Ctx(), derivative_ex(num(big(10)^30) * t^2, :t), num(2 * big(10)^30) * t)
end
@testset "floating point against a 256-bit reference" begin
    K = gaussian_curvature(surface([u, v, v^2 - u^2], :u => line(), :v => line()))
    s = sample(K, [(0, 0), (1 // 3, 2), (10, -7)])
    @test all(z -> z.status === :valid && z.relative_error < 1e-14, s) && s[1].value == -4.0
    # Cancellation: 1 - cos(t) at t = 1e-9 has no correct digits in Float64.
    e = 1 - cos(t); pt = Dict(:t => num(1 // 10^9))
    @test float_reference_error(e, pt, Float64).relative_error > 0.5
    @test float_reference_error(e, pt, BigFloat).relative_error < 1e-50
end
@testset "numerically unresolved samples are withheld" begin
    # Speed of (t - sin t, 0, 0) is |1 - cos t|. The exact value is kept.
    q = speed(curve([t - sin(t), Z, Z], :t => line()))
    s = only(sample(q, [1 // 10^9]))
    @test s.status === :numerically_unresolved && ismissing(s.value) && s.exact !== nothing
    @test only(sample(q, [1 // 10^9]; T=BigFloat)).status === :valid
end
@testset "random trees: normal form and signs against 300-bit values" begin
    # Fixed linear congruential generator, so failures repeat on every version of Julia.
    state = Ref(UInt64(20261231))
    pick(n) = (state[] = state[] * 6364136223846793005 + 1442695040888963407; Int(state[] >> 33) % n + 1)
    choose(xs) = xs[pick(length(xs))]
    leaf() = choose([t, t, a, b, num(pick(5) - 3), num(pick(3) // 2), PI])
    function tree(n)
        n == 0 && return leaf()
        k = pick(11)
        k <= 2 ? tree(n - 1) + tree(n - 1) : k == 3 ? tree(n - 1) - tree(n - 1) :
        k <= 5 ? tree(n - 1) * tree(n - 1) : k == 6 ? tree(n - 1) / tree(n - 1) :
        k == 7 ? tree(n - 1)^(pick(4) - 1) : k == 8 ? sin(tree(n - 1)) :
        k == 9 ? cos(tree(n - 1)) : k == 10 ? sqrt(tree(n - 1)^2) : abs(tree(n - 1))
    end
    p = curve([t, Z, Z], :t => open_interval(0, 3); constants=[:a, :b],
        assumptions=[Relation(a, :>, 0), Relation(b, :<, 1)])
    c = p.ctx
    points = [Dict(:t => z, :a => w, :b => s) for (z, w, s) in ((1 // 7, 5 // 3, -2), (5 // 2, 1 // 9, 6 // 7), (13 // 11, 4, -1 // 5))]
    checked = 0; bad = Any[]
    setprecision(BigFloat, 300) do
        for _ in 1:400
            e = tree(3)
            r = try M0Trial.simplify_ex(c, e) catch err
                err isa Union{UndefinedExpression,LimitError} ? nothing : rethrow()
            end
            r === nothing && continue
            s = sign_set(c, e)[1]
            for z in points
                w = evaluate_float(e, z, BigFloat); n = evaluate_float(r, z, BigFloat)
                (isfinite(w) && isfinite(n)) || continue
                checked += 1
                isapprox(w, n; rtol=1e-60, atol=1e-60) || push!(bad, (e, r, z))
                abs(w) > 1e-60 && s & (w > 0 ? POS : NEG) == 0 && push!(bad, (e, s, z))
            end
        end
    end
    @test isempty(bad)
    @test checked > 900
    # Factors must multiply back exactly, including the sign of the content.
    lost = 0; seen = 0
    for _ in 1:200
        q = try normal(c, (tree(2) + tree(1)) * tree(1)^2 * tree(1)).num catch err
            err isa Union{UndefinedExpression,LimitError} ? continue : rethrow()
        end
        iszero(q) && continue
        k, fs = M0Trial.factorize(c, q)
        seen += 1
        back = M0Trial.reduce_squares(c, M0Trial.scale(k, foldl(M0Trial.mul, [M0Trial.ppow(f, e) for (f, e) in fs]; init=M0Trial.cpoly(1))))
        back == q || (lost += 1)
    end
    @test lost == 0 && seen > 150
end
