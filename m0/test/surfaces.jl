include("setup.jl")

@testset "S2 sphere, declared colatitude" begin
    p = sphere(); K = gaussian_curvature(p)
    @test M0Trial.text(K.value) == "1/R^2" && K.status === :valid_on_domain   # N = X/R gives S = -I/R
    A = area_density(p)
    @test M0Trial.text(A.value) == "R^2*sin(u)" && A.status === :valid_on_domain
    @test any(startswith("S7"), A.rules)           # sin(u) > 0 is a recorded inference
    @test any(contains("R > 0"), A.rules) == false # R^2 needs no sign of R
    m = metric(p)
    @test equivalent(one_quantity(m, "metric.E"), R^2) && equivalent(one_quantity(m, "metric.F"), 0)
    @test equivalent(one_quantity(m, "metric.G"), R^2 * sin(u)^2)
    @test evaluate_at(K, :u => 0, :v => 1).status === :outside_domain
    @test evaluate_at(K, :u => PI / 2, :v => 2PI).status === :outside_domain   # seam, although rank is two
    @test rank_at(p, :u => PI / 2, :v => 2PI).exact === :rank_two
    @test evaluate_at(K, :u => PI / 2, :v => 1).value |> M0Trial.text == "1/R^2"
end
@testset "S2 sphere, colatitude not declared" begin
    p = sphere(line()); K = gaussian_curvature(p); A = area_density(p)
    @test M0Trial.text(K.value) == "1/R^2" && K.status === :conditional
    @test M0Trial.text(A.value) == "R^2*abs(sin(u))" && A.status === :conditional
    @test !equivalent(A, R^2 * sin(u))
    @test has_condition(K, "sin(u) != 0")
    @test evaluate_at(A, :u => -PI / 2, :v => 1).value |> M0Trial.text == "R^2"
    # An interval on which sin changes sign, and one on which it is negative.
    @test area_density(sphere(open_interval(-1, 1))).status === :conditional
    @test M0Trial.text(area_density(sphere(open_interval(π, 2PI))).value) == "-R^2*sin(u)"
    # A closed end at zero does not prove sin(u) != 0.
    @test area_density(sphere(M0Trial.Interval(num(0), PI, false, true))).status === :conditional
end
@testset "B2 pole and regular replacement" begin
    p = sphere(line())
    r = rank_at(p, :u => 0, :v => 1)
    @test r.membership === :inside && r.exact === :rank_deficient
    @test evaluate_at(gaussian_curvature(p), :u => 0, :v => 1).status === :undefined
    @test rank_at(sphere(), :u => 0, :v => 1).membership === :outside
    g = graph(); K = gaussian_curvature(g)
    @test M0Trial.text(K.value) == "1/R^2" && K.status === :valid_on_domain
    @test rank_at(g, :x => 0, :y => 0).exact === :rank_two
    @test evaluate_at(K, :x => 0, :y => 0).value |> M0Trial.text == "1/R^2"
    @test evaluate_at(K, :x => R, :y => 0).status === :outside_domain
    @test evaluate_at(K, :x => 3R / 4, :y => 3R / 4).status === :outside_domain
    @test evaluate_at(K, :x => 1, :y => 0).status === :undecided       # depends on R
    @test evaluate_at(K, :x => 1, :y => 0, :R => 2).value == num(1 // 4)
    @test equivalent(area_density(g), R / sqrt(R^2 - x^2 - y^2))
end
@testset "S9 saddle" begin
    p = surface([u, v, v^2 - u^2], :u => line(), :v => line()); K = gaussian_curvature(p)
    @test evaluate_at(K, :u => 0, :v => 0).value == num(-4)            # Hessian determinant, horizontal tangent
    @test equivalent(K, -4 / (1 + 4u^2 + 4v^2)^2) && K.status === :valid_on_domain
    @test evaluate_at(K, :u => 1 // 2, :v => 1 // 2).value == num(-4 // 9)
end
@testset "G2 connection" begin
    G2(s) = surface([u, v + s * a * u^2, Z], :u => line(), :v => line(); constants=[:a], assumptions=[Relation(a, :!=, 0)])
    for s in (1, -1)
        for q in christoffel(G2(s))                                     # X_uu = 2a X_v is the only second partial
            @test equivalent(q, q.name == "Gamma^2_11" ? 2s * a : 0)
            @test q.status === :valid_on_domain
        end
        @test equivalent(gaussian_curvature(G2(s)), 0)
    end
    @test equivalent(one_quantity(metric(G2(1)), "metric.det"), 1)
end
@testset "sphere connection and metric-only curvature control" begin
    p = sphere(); Γ = Dict(q.name => q.value for q in christoffel(p))
    @test equivalent(p.ctx, Γ["Gamma^1_22"], -sin(u) * cos(u))
    @test equivalent(p.ctx, Γ["Gamma^2_12"], cos(u) / sin(u))
    @test all(Γ[n] == Z for n in ("Gamma^1_11", "Gamma^1_12", "Gamma^2_11", "Gamma^2_22"))
    # Gauss formula, do Carmo 2016, §4-3, Eq. (5), pp. 237-238. Uses the metric alone.
    d = M0Trial.derivative_ex; g(k, i, j) = Γ["Gamma^$(k)_$i$j"]
    lhs = d(g(2, 1, 2), :u) - d(g(2, 1, 1), :v) + g(1, 1, 2) * g(2, 1, 1) + g(2, 1, 2)^2 -
          g(2, 1, 1) * g(2, 2, 2) - g(1, 1, 1) * g(2, 1, 2)
    @test equivalent(p.ctx, lhs, -R^2 * gaussian_curvature(p).value)
end
@testset "B3 exact rank against floating-point resolution" begin
    p = sheared()
    at(e, T) = rank_at(p, :u => 0, :v => 0, :e => e; T)
    zero_case = at(0, Float64)
    @test zero_case.exact === :rank_deficient && zero_case.numeric === :unresolved
    r = at(1 // 10^5, Float64)
    @test (r.exact, r.numeric, r.determinant) == (:rank_two, :resolved_rank_two, :resolved)
    r = at(1 // big(10)^10, Float64)      # columns resolve, EG - F^2 cancels completely
    @test (r.exact, r.numeric, r.determinant) == (:rank_two, :resolved_rank_two, :unresolved)
    @test r.determinant_value == 0.0 && r.exact_determinant == num(1 // big(10)^20)
    r = at(1 // big(10)^20, Float64)
    @test (r.exact, r.numeric) == (:rank_two, :unresolved)
    @test (at(1 // big(10)^20, BigFloat).numeric, at(1 // big(10)^20, BigFloat).determinant) == (:resolved_rank_two, :resolved)
    r = at(1 // big(10)^400, Float64)     # underflows to 0.0 and is still not called rank loss
    @test (r.exact, r.numeric) == (:rank_two, :unresolved)
    # A uniform change of scale is not ill conditioning.
    e = var(:e)
    small = surface([e * u, e * v, Z], :u => line(), :v => line(); constants=[:e])
    @test rank_at(small, :u => 0, :v => 0, :e => 1 // big(10)^200; T=Float64).numeric === :resolved_rank_two
    @test M0Trial.text(area_density(p).value) == "abs(e)"
    # Columns that are wrong before the cross product. X_v = (1, 10^6 d, 0) with
    # d = sin(1+v) - sin(1) - v cos(1), about -2e-17 at v = 7e-9. Float64 returns
    # -1.1e-16, so 10^6 d alone would look like a resolved angle.
    noisy = surface([u + v, 10^6 * (-cos(1 + v) - v * sin(num(1)) - v^2 / 2 * cos(num(1))), Z], :u => line(), :v => line())
    r = rank_at(noisy, :u => 0, :v => 7 // 10^9; T=Float64)
    @test r.sine > 16 * eps() && r.column_error > r.sine / 2
    @test r.exact === :rank_two && r.numeric === :unresolved
    @test rank_at(noisy, :u => 0, :v => 7 // 10^9; T=BigFloat).numeric === :resolved_rank_two
end
@testset "coordinate order and oblique plane" begin
    # Y(s,t) = (s+t, 2s, 0): E,F,G = 5,1,1, density 2.
    p = surface([u + v, 2u, Z], :u => line(), :v => line())
    @test [q.value for q in metric(p)] == num.([5, 1, 1, 4])
    q = surface([u + v, 2u, Z], :v => line(), :u => line())
    @test [z.value for z in metric(q)] == num.([1, 1, 5, 4])
    @test area_density(p).value == area_density(q).value == num(2)
end
@testset "further surfaces, not part of the M0 list" begin
    r = var(:r)
    # Torus: normal sections give principal curvatures 1/r and cos(u)/(a + r cos u).
    p = surface([(a + r * cos(u)) * cos(v), (a + r * cos(u)) * sin(v), r * sin(u)], :u => line(), :v => line();
        constants=[:a, :r], assumptions=[Relation(r, :>, 0), Relation(a, :>, r)])
    @test equivalent(gaussian_curvature(p), cos(u) / (r * (a + r * cos(u))))
    # a + r cos(u) > 0 follows from a > r > 0, but the sign rules do not combine
    # these facts. The absolute value stays and the status is conditional.
    @test M0Trial.text(area_density(p).value) == "abs(a + cos(u)*r)*r" && area_density(p).status === :conditional
    # Enneper: E = G = h = (1+u^2+v^2)^2, F = 0, so K = -(1/2h) Laplacian(log h).
    p = surface([u - u^3 / 3 + u * v^2, v - v^3 / 3 + v * u^2, u^2 - v^2], :u => line(), :v => line())
    @test equivalent(gaussian_curvature(p), -4 / (1 + u^2 + v^2)^4)
    # Ellipsoid as a graph at its top: K = (c/a^2)(c/b^2) from the Hessian.
    c = var(:c)
    p = surface([x, y, c * sqrt(1 - x^2 / a^2 - y^2 / b^2)], :x => line(), :y => line(); constants=[:a, :b, :c],
        assumptions=[Relation(z, :>, 0) for z in (a, b, c)], joint=[Relation(x^2 / a^2 + y^2 / b^2, :<, 1)])
    K = gaussian_curvature(p)
    @test evaluate_at(K, :x => 0, :y => 0).value |> M0Trial.text == "c^2/(a^2*b^2)"
    @test K.status === :valid_on_domain      # the joint inequality is recognized after clearing a^2 b^2
    @test evaluate_at(K, :x => a, :y => 0).status === :outside_domain
end
