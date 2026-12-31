include("surface_setup.jl")

product(A, B) = Ex[A[i, 1] * B[1, j] + A[i, 2] * B[2, j] for i in 1:2, j in 1:2]
transpose_(A) = [A[1, 1] A[2, 1]; A[1, 2] A[2, 2]]
equivalent_det(r, z) = DG.same(r.surface.problem.ctx, r.determinant, z)
"Substitute the map into results of the old patch."
pulled(r, e) = DG.substitute(e, Dict(zip(parameters(r.original), r.map)))

@testset "exchanging the parameters of a cylinder" begin
    # S3 with (v, u): the ordered normal turns inward, and the kept one stays outward.
    p = cylinder(); swap(n) = reparametrize(p, (u, v), :v => line, :u => open_interval(0, 2PI); normal=n)
    kept, ordered = swap(:kept), swap(:ordered)
    @test (kept.orientation, kept.normal, kept.surface.normal, kept.status) == (:reversed, :preserved, :reversed, :valid_on_domain)
    @test (ordered.orientation, ordered.normal, ordered.surface.normal) == (:reversed, :reversed, :ordered)
    @test swap(:reversed).surface == kept.surface
    outward = (cos(u), sin(u), 0)
    @test equivalent(unit_normal(kept.surface), outward) && equivalent(unit_normal(ordered.surface), (-cos(u), -sin(u), 0))
    k = principal_curvatures(kept.surface)
    @test value(k.k1) == num(0) && equivalent(k.k2, -1 / R) && equivalent(mean_curvature(kept.surface), -1 / (2R))
    @test equivalent(mean_curvature(ordered.surface), 1 / (2R)) && equivalent(area_density(ordered.surface), R)
    @test equivalent(shape_operator(kept.surface), [0 0; 0 -1/R])
    @test ordered.determinant == num(-1)
end

@testset "how the components change" begin
    # f and g with a constant determinant, a variable one and a negative one.
    for (p, map_, I, J) in ((saddle(), (s + 2t, t - s^2), open_interval(-1 // 4, Inf), line), (sphere(), (s + t^2 / 8, t), open_interval(1, 2), open_interval(1, 2)),
                            (torus(), (2t, s + t), line, line))
        r = reparametrize(p, map_, :s => I, :t => J; normal=:kept); q = r.surface; c = q.problem.ctx
        @test r.status === :valid_on_domain && r.normal === :preserved
        same_all(A, B) = all(DG.same(c, x, y) for (x, y) in zip(A, B))
        old(f) = [pulled(r, e) for e in f(p).value]
        # g' = J'gJ, h' = J'hJ and J S' = S J for the same normal.
        @test same_all(metric(q).value, product(transpose_(r.jacobian), product(old(metric), r.jacobian)))
        @test same_all(second_form(q).value, product(transpose_(r.jacobian), product(old(second_form), r.jacobian)))
        @test same_all(product(r.jacobian, shape_operator(q).value), product(old(shape_operator), r.jacobian))
        @test same_all(unit_normal(q).value, old(unit_normal)) && same_all(mean_curvature_vector(q).value, old(mean_curvature_vector))
        for f in (gaussian_curvature, mean_curvature); @test DG.same(c, value(f(q)), pulled(r, value(f(p)))); end
        @test DG.same(c, value(area_density(q)), abs(r.determinant) * pulled(r, value(area_density(p))))
        # The connection has a further term with the second derivatives of the map.
        Γ, G = christoffel(q).value, old(christoffel); G = reshape(G, 2, 2, 2); J_ = r.jacobian; names_ = (:s, :t)
        for i in 1:2, j in 1:2, k in 1:2
            left = sum(J_[k, l] * Γ[l, i, j] for l in 1:2)
            right = DG.derivative_ex(r.map[k], names_[i]) |> z -> DG.derivative_ex(z, names_[j])
            @test DG.same(c, left, right + sum(G[k, m, n] * J_[m, i] * J_[n, j] for m in 1:2, n in 1:2))
        end
    end
end

@testset "the second derivative of the map" begin
    # q = (u + v + v^2, v) for the paraboloid (x, y, (x^2 + y^2)/2). At the origin the old
    # symbols vanish, and q_vv = (2, 0) gives Gamma^1_22 = 2.
    p = surface([x, y, (x^2 + y^2) / 2], :x => line, :y => line)
    r = reparametrize(p, (u + v + v^2, v), :u => line, :v => line)
    @test r.determinant == num(1) && r.orientation === :preserved
    @test all(z -> z == num(0), at(christoffel(p), :x => 0, :y => 0))
    Γ = at(christoffel(r.surface), :u => 0, :v => 0)
    @test Γ == [(k, i, j) == (1, 2, 2) ? num(2) : num(0) for k in 1:2, i in 1:2, j in 1:2]
    # Gamma_ij = J^-1 (q_ij + q (J_i . J_j)/w^2) at q = (1/2, 1), w = 3/2, J = [1 3; 0 1].
    Γ = at(christoffel(r.surface), :u => -3 // 2, :v => 1)
    for (i, j, qij, dots) in ((1, 1, (0, 0), 1), (1, 2, (0, 0), 3), (2, 2, (2, 0), 10))
        a, b = qij[1] + 1 // 2 * dots * 4 // 9, qij[2] + dots * 4 // 9
        @test (Γ[1, i, j], Γ[2, i, j]) == nums((a - 3b, b))
    end
end

@testset "changes that are regular only in part" begin
    p = surface([x, y, x^2 + y^2], :x => line, :y => line)
    r = reparametrize(p, (s * cos(t), s * sin(t)), :s => line, :t => line)
    @test (r.status, r.orientation, r.normal) == (:conditional, :undecided, :undecided) && equivalent_det(r, s)
    @test evaluate_at(r.surface, :s => 0, :t => 0).status === :outside_domain         # the condition became part of the domain
    @test_throws ProblemError reparametrize(p, (s * cos(t), s * sin(t)), :s => line, :t => line; normal=:kept)
    r = reparametrize(p, (s * cos(t), s * sin(t)), :s => open_interval(0, Inf), :t => line; normal=:kept)
    @test (r.status, r.normal) == (:valid_on_domain, :preserved) && equivalent(gaussian_curvature(r.surface), 4 / (1 + 4s^2)^2)
    @test_throws ProblemError reparametrize(p, (s + t, 2s + 2t), :s => line, :t => line)               # determinant 0
    @test_throws ProblemError reparametrize(p, (s, num(1) / 0 * t), :s => line, :t => line)
    @test_throws ProblemError reparametrize(p, (s, u), :s => line, :t => line)
    @test_throws ProblemError reparametrize(p, (s,), :s => line, :t => line)
    @test_throws ProblemError reparametrize(p, (s, t), :s => line, :t => line; normal=:outward)
end

@testset "the old domain is carried along" begin
    # The polar chart is used on 0 < u < pi. The new interval is too long.
    r = reparametrize(sphere(), (2s, t), :s => line, :t => open_interval(0, 2PI))
    @test r.status === :conditional && evaluate_at(r.surface, :s => 2, :t => 1).status === :outside_domain
    @test evaluate_at(gaussian_curvature(r.surface), :s => 1, :t => 1, :R => 1).value == num(1)
    @test reparametrize(sphere(), (2s, t), :s => open_interval(0, PI / 2), :t => open_interval(0, 2PI)).status === :valid_on_domain
    # Joint relations and holes, too.
    r = reparametrize(cap(), (s + t, s - t), :s => line, :t => line)
    @test r.status === :conditional && evaluate_at(r.surface, :s => 1, :t => 0, :R => 1).status === :outside_domain
    @test equivalent(gaussian_curvature(r.surface), 1 / R^2) && status(gaussian_curvature(r.surface)) === :valid_on_domain
    r = reparametrize(graph(u / u * v), (s - 1, t), :s => line, :t => line)
    @test r.status === :valid_on_domain && evaluate_at(gaussian_curvature(r.surface), :s => 1, :t => 0).status === :undefined
end

@testset "identities and report" begin
    p = surface([u + v^2, v - u * v, u^2 + v^3], :u => open_interval(0, 1 // 4), :v => open_interval(0, 1 // 4))
    r = surface_identities(p)
    @test length(r) == 10 && all(z -> z.second in (:proved, :unresolved), r) && count(z -> z.second === :proved, r) >= 7
    out = string(surface_report(sphere()))
    for z in ("X_uu = ", "g = [R^2, 0; 0, R^2*sin(u)^2]", "area density = R^2*sin(u)", "N = (cos(v)*sin(u), sin(u)*sin(v), cos(u))",
              "h = [-R, 0; 0, -R*sin(u)^2]", "S = [-1/R, 0; 0, -1/R]", "Gaussian curvature = 1/R^2", "mean curvature = -1/R",
              "every tangent direction is principal", "Gamma^2_12 = Gamma^2_21 = cos(u)/sin(u)", "R*sin(u) != 0 [proved, operation]")
        @test occursin(z, out)
    end
end
