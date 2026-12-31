include("surface_setup.jl")

const FORMS = (second_form, shape_operator, mean_curvature)

@testset "S1 plane" begin
    # e1 = (1,0,-1) and e2 = (1,2,0) are not orthogonal, e1 x e2 = (2,-1,2).
    p = surface([1 + u + v, 2 + 2v, 3 - u], :u => line, :v => line)
    @test metric(p).value == nums([2 1; 1 5]) && value(unit_normal(p)) == nums((2 // 3, -1 // 3, 2 // 3))
    # Arbitrary directions, independent where their product is not zero.
    e1, e2 = [var(Symbol(:p, k)) for k in 1:3], [var(Symbol(:q, k)) for k in 1:3]
    q = surface([k + u * f + v * h for (k, f, h) in zip(1:3, e1, e2)], :u => line, :v => line; constants=[Symbol(x, k) for x in (:p, :q) for k in 1:3])
    for (plane, expected) in ((p, :valid_on_domain), (q, :conditional))
        @test all(f -> equivalent(f(plane), [0 0; 0 0]) && f(plane).status === expected, (second_form, shape_operator))
        @test equivalent(gaussian_curvature(plane), 0) && equivalent(mean_curvature(plane), 0) && equivalent(mean_curvature_vector(plane), (0, 0, 0))
    end
end

@testset "S2 sphere" begin
    p = sphere(); g = metric(p).value
    @test equivalent(second_form(p), [-x / R for x in g])                    # h = -g/R
    @test equivalent(shape_operator(p), [-1/R 0; 0 -1/R])
    @test equivalent(mean_curvature(p), -1 / R) && equivalent(gaussian_curvature(p), 1 / R^2)
    @test equivalent(mean_curvature_vector(p), [-x / R^2 for x in coordinates(p)])            # -X/R^2 points to the centre
    @test equivalent(normal_curvature(p, (3, -2)), -1 / R)                   # the same in every direction
    @test all(q -> q.status === :valid_on_domain, (second_form(p), shape_operator(p), mean_curvature(p), gaussian_curvature(p)))
    @test all_proved(surface_identities(p))
    @test at(gaussian_curvature(p), :u => 1, :v => 2, :R => 2) == num(1 // 4)
    q = cap()                                                                # the ordered normal of this graph is outward, too
    @test equivalent(shape_operator(q), [-1/R 0; 0 -1/R]) && all_proved(surface_identities(q))
end

@testset "S2 K from the metric alone" begin
    p = sphere(); K = gaussian_curvature(p; method=:metric)
    @test equivalent(K, 1 / R^2) && K.status === :valid_on_domain && occursin("metric alone", K.convention)
    @test equivalent(gaussian_curvature(cap(); method=:metric), 1 / R^2)
    @test_throws ProblemError gaussian_curvature(p; method=:other)
    # The Gauss formula written out here, with G^u_vv = -sin u cos u and G^v_uv = cot u:
    # -R^2 K = (cot u)' + (cot u)^2.
    Γ = christoffel(p)
    expected = Dict((1, 2, 2) => -sin(u) * cos(u), (2, 1, 2) => cos(u) / sin(u), (2, 2, 1) => cos(u) / sin(u))
    @test equivalent(Γ, [get(expected, (k, i, j), num(0)) for k in 1:2, i in 1:2, j in 1:2])
    cot = Γ[2, 1, 2].value
    @test equivalent(K, -(DG.derivative_ex(cot, :u) + cot^2) / R^2)
    # No second derivative of the patch enters: the cache of derivatives stays at first order.
    fresh = sphere(); gaussian_curvature(fresh; method=:metric)
    @test all(k -> length(k) <= 1, keys(fresh.problem.cache[:jets])) && !haskey(fresh.problem.cache, :second_order)
end

"K by do Carmo, §4-3, Equation (5), pp. 237-238, from the Christoffel symbols."
function gauss_formula(p::Surface)
    Γ = christoffel(p).value; u, v = parameters(p); d(e, t) = DG.derivative_ex(e, t)
    -(d(Γ[2, 1, 2], u) - d(Γ[2, 1, 1], v) + Γ[1, 1, 2] * Γ[2, 1, 1] + Γ[2, 1, 2]^2 - Γ[2, 1, 1] * Γ[2, 2, 2] - Γ[1, 1, 1] * Γ[2, 1, 2]) / value(metric(p))[1, 1]
end
@testset "K from the metric agrees with Equation (5) and with det S" begin
    sheared = surface([u + v^2, v - u * v, u^2 + v^3], :u => line, :v => line)
    for p in (sphere(), cap(), torus(), saddle(), oblique_cylinder(), graph(exp(u) * sin(v)), sheared)
        K = gaussian_curvature(p; method=:metric)
        @test equivalent(K, gauss_formula(p)) && equivalent(K, value(gaussian_curvature(p)))
    end
end

@testset "S3 cylinder" begin
    p = cylinder()
    @test equivalent(unit_normal(p), (cos(u), sin(u), 0))
    @test equivalent(shape_operator(p), [-1/R 0; 0 0])                       # N_u = X_u/R, N_v = 0
    @test equivalent(mean_curvature(p), -1 / (2R)) && equivalent(gaussian_curvature(p), 0)
    @test equivalent(normal_curvature(p, (1, 0)), -1 / R) && equivalent(normal_curvature(p, (0, 1)), 0)
    # Euler: a unit vector at 45 degrees to the axis has half of the curvature.
    @test equivalent(normal_curvature(p, (1 / R, 1)), -1 / (2R))
    @test all_proved(surface_identities(p))
end

@testset "S8 action on oblique columns" begin
    p = oblique_cylinder(); S = shape_operator(p)
    @test equivalent(metric(p), [R^2 R^2; R^2 1+R^2]) && equivalent(second_form(p), [-R -R; -R -R])
    @test equivalent(S, [-1/R -1/R; 0 0])
    axis, circle = (-1, 1), (1 / R, 0)
    @test value(shape_operator(p, axis)) == nums((0, 0))
    @test equivalent(shape_operator(p, circle), (-1 / R^2, 0))               # -1/R times the vector
    @test equivalent(differential(p, axis), (0, 0, 1)) && equivalent(differential(p, circle), (-sin(s + t), cos(s + t), 0))
    @test equivalent(metric(p, axis), 1) && equivalent(metric(p, circle), 1) && equivalent(metric(p, axis, circle), 0)
    @test equivalent(normal_curvature(p, axis), 0) && equivalent(normal_curvature(p, circle), -1 / R)
    # The transposed matrix has the same eigenvalues, but it moves the axis.
    transposed = [S.value[1, j] * axis[1] + S.value[2, j] * axis[2] for j in 1:2]
    @test !all(z -> DG.same(p.problem.ctx, z, num(0)), transposed)
    @test all_proved(surface_identities(p))
end

@testset "S9 curvature that changes" begin
    p = saddle(); K, H = gaussian_curvature(p), mean_curvature(p); D = 1 + 4u^2 + 4v^2
    @test equivalent(K, -4 / D^2) && equivalent(H, 4 * (u^2 - v^2) / sqrt(D)^3) && K.status === H.status === :valid_on_domain
    @test at(metric(p), :u => 0, :v => 0) == nums([1 0; 0 1]) && at(second_form(p), :u => 0, :v => 0) == nums([-2 0; 0 2])
    @test at(K, :u => 0, :v => 0) == num(-4) && at(H, :u => 0, :v => 0) == num(0) && at(K, :u => 1, :v => 2) == num(-4 // 441)
    for w in ((1, 1), (1, -1), (2, 2)); @test at(normal_curvature(p, w), :u => 0, :v => 0) == num(0); end
    @test at(normal_curvature(p, (1, 0)), :u => 0, :v => 0) == num(-2)
    # One zero of H does not make the surface minimal.
    @test !equivalent(H, 0) && DG.same(DG.Ctx(), at(H, :u => 1, :v => 0), 4 / sqrt(num(5))^3)
    @test equivalent(gaussian_curvature(p; method=:metric), -4 / D^2) && all_proved(surface_identities(p))
end

@testset "K changes sign on a torus" begin
    # The normal turns with the generating circle, so k = -cos v/(2 + cos v) and k = -1.
    p = torus()
    @test equivalent(unit_normal(p), (cos(v) * cos(u), cos(v) * sin(u), sin(v)))
    @test equivalent(gaussian_curvature(p), cos(v) / (2 + cos(v)))
    for (z, K, H) in ((0, 1 // 3, -2 // 3), (PI / 2, 0, -1 // 2), (PI, -1, 0))
        @test at(gaussian_curvature(p), :u => 1, :v => z) == num(K) && at(mean_curvature(p), :u => 1, :v => z) == num(H)
    end
    # The same with radii a > r > 0.
    q = surface([(a + r * cos(v)) * cos(u), (a + r * cos(v)) * sin(u), r * sin(v)], :u => line, :v => line;
        constants=[:a, :r], assumptions=[Relation(r, :>, 0), Relation(a, :>, r)])
    K = gaussian_curvature(q)
    @test equivalent(K, cos(v) / (r * (a + r * cos(v)))) && K.status === :valid_on_domain
    @test equivalent(area_density(q), r * (a + r * cos(v))) && all_proved(surface_identities(q))
end

@testset "further surfaces with known curvature" begin
    enneper = surface([u - u^3 / 3 + u * v^2, v - v^3 / 3 + v * u^2, u^2 - v^2], :u => line, :v => line)
    @test equivalent(gaussian_curvature(enneper), -4 / (1 + u^2 + v^2)^4) && equivalent(mean_curvature(enneper), 0)
    catenoid = surface([(exp(v) + exp(-v)) / 2 * cos(u), (exp(v) + exp(-v)) / 2 * sin(u), v], :u => line, :v => line)
    @test equivalent(mean_curvature(catenoid), 0) && equivalent(gaussian_curvature(catenoid), -16 / (exp(v) + exp(-v))^4)
    helicoid = surface([v * cos(u), v * sin(u), a * u], :u => line, :v => line; constants=[:a], assumptions=[Relation(a, :>, 0)])
    @test equivalent(mean_curvature(helicoid), 0) && equivalent(gaussian_curvature(helicoid), -a^2 / (a^2 + v^2)^2)
    top = surface([x, y, c * sqrt(1 - x^2 / a^2 - y^2 / b^2)], :x => line, :y => line; constants=[:a, :b, :c],
        assumptions=[Relation(z, :>, 0) for z in (a, b, c)], joint=[Relation(x^2 / a^2 + y^2 / b^2, :<, 1)])
    @test at(gaussian_curvature(top), :x => 0, :y => 0) == c^2 / (a^2 * b^2) && status(gaussian_curvature(top)) === :valid_on_domain
end

@testset "reversing the normal" begin
    for p in (sphere(), cylinder(), oblique_cylinder(), saddle(), torus())
        q = reverse_normal(p); same_values(x, y) = all(DG.same(p.problem.ctx, a, b) for (a, b) in zip(x, y))
        for f in (unit_normal, FORMS...)
            x, y = value(f(p)), value(f(q))
            @test same_values(x isa Ex ? (x,) : x, [-z for z in (y isa Ex ? (y,) : y)])
        end
        @test same_values((value(normal_curvature(p, (1, 2))),), (-value(normal_curvature(q, (1, 2))),))
        for f in (metric, area_density, gaussian_curvature, mean_curvature_vector, christoffel)
            @test value(f(p)) == value(f(q))
        end
        @test occursin("(reversed)", mean_curvature(q).convention) && !occursin("(reversed)", mean_curvature(p).convention)
    end
end

@testset "a direction is needed" begin
    q = normal_curvature(sphere(), (0, 0))
    @test q.status === :undefined && occursin("a direction", q.reason)
    p = graph(u * v); k = normal_curvature(p, (u, v))                        # a field that vanishes at the origin
    @test k.status === :conditional && evaluate_at(k, :u => 0, :v => 0).status === :undefined
    @test at(k, :u => 1, :v => 0) == num(0)
    @test equivalent(normal_curvature(p, (1, 2)), normal_curvature(p, (-3, -6)).value)
    @test status(normal_curvature(p, (1 / u, 1))) === :conditional && status(normal_curvature(p, (1 + u^2, v))) === :valid_on_domain
    @test equivalent(second_form(p, (1, 0), (0, 1)), second_form(p).value[1, 2]) && equivalent(second_form(p, (1, 1)), 2 / sqrt(1 + u^2 + v^2))
end

@testset "G2 a plane with nonlinear coordinates" begin
    # X_uu = 2a X_v is the only second derivative that does not vanish.
    p = graph(0; constants=[:a], assumptions=[Relation(a, :!=, 0)])
    q = surface([u, v + a * u^2, 0], :u => line, :v => line; constants=[:a], assumptions=[Relation(a, :!=, 0)])
    @test equivalent(metric(q), [1+4a^2*u^2 2a*u; 2a*u 1]) && value(area_density(q)) == num(1)
    Γ = christoffel(q)
    @test size(Γ) == (2, 2, 2) && Γ.status === :valid_on_domain
    @test equivalent(Γ, [(k, i, j) == (2, 1, 1) ? 2a : num(0) for k in 1:2, i in 1:2, j in 1:2])
    @test Γ[2, 1, 1].name == "Gamma^2_11" && equivalent(gaussian_curvature(q), 0) && equivalent(gaussian_curvature(q; method=:metric), 0)
    @test all(iszero ∘ DG.rational_value, christoffel(p).value)
    @test string(Γ) == "Christoffel symbols   [valid_on_domain]\n    Gamma^2_11 = 2*a\n    the others are zero\n    1 != 0 [proved, operation]"
end

@testset "Christoffel symbols" begin
    for p in (sphere(), saddle(), torus(), oblique_cylinder(), cap())
        Γ = christoffel(p).value; i = DG.second_order(p.problem); c = p.problem.ctx
        # The tangential part of X_ij is G^1_ij X_1 + G^2_ij X_2, so its product with X_l is known.
        for (z, a, b) in ((i.xuu, 1, 1), (i.xuv, 1, 2), (i.xuv, 2, 1), (i.xvv, 2, 2)), w in (i.xu, i.xv)
            @test DG.same(c, DG.inner(z, w), Γ[1, a, b] * DG.inner(i.xu, w) + Γ[2, a, b] * DG.inner(i.xv, w))
        end
    end
end
