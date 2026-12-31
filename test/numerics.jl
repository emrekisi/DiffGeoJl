include("surface_setup.jl")

positive(xs...) = [Relation(x, :>, 0) for x in xs]
# Surfaces that are far from orthogonal coordinates, with several constants or nested functions,
# each with a point and values for its constants. The expected values come from differences of
# the written coordinates in 512-bit arithmetic.
const CASES = [
    "sphere" => (sphere(), 1, 2, (:R => 3,)),
    "sphere, reversed" => (sphere(normal=:reversed), 1, 2, (:R => 3,)),
    "sphere as a graph" => (cap(), 1 // 3, -1 // 2, (:R => 2,)),
    "oblique cylinder" => (oblique_cylinder(), 1, -2, (:R => 3 // 2,)),
    "saddle" => (saddle(), 1, 2, ()),
    "torus" => (torus(), 1, 2, ()),
    "logarithm" => (surface([u * cos(v), u * sin(v), log(u)], :u => open_interval(0, Inf), :v => line), 2, 1, ()),
    "exponential" => (graph(exp(u) * sin(v)), 1 // 2, 1, ()),
    "monkey saddle" => (graph(u^3 - 3u * v^2), 1 // 2, -2 // 3, ()),
    "waves" => (graph(sin(u) * cos(v)), 1, 1 // 3, ()),
    "cubic map" => (surface([u + v^2, v - u * v, u^2 + v^3], :u => line, :v => line), 1 // 3, 2, ()),
    "quadratic forms" => (graph(a * u^2 + b * u * v + c * v^2; constants=[:a, :b, :c]), 1, 1 // 3, (:a => 2, :b => -1, :c => 1 // 2)),
    "ellipsoid" => (surface([a * cos(u) * sin(v), b * sin(u) * sin(v), c * cos(v)], :u => open_interval(0, 2PI), :v => open_interval(0, PI);
        constants=[:a, :b, :c], assumptions=positive(a, b, c)), 1, 2, (:a => 1, :b => 2, :c => 3)),
    "Moebius band" => (surface([(1 + v * cos(u / 2)) * cos(u), (1 + v * cos(u / 2)) * sin(u), v * sin(u / 2)],
        :u => line, :v => open_interval(-1 // 2, 1 // 2)), 1, 1 // 3, ()),
    # Radius r around the helix (cos u, sin u, u), whose normal and binormal are written out.
    "tube around a helix" => (surface([cos(u) - r * cos(v) * cos(u) + r * sin(v) * sin(u) / sqrt(num(2)),
        sin(u) - r * cos(v) * sin(u) - r * sin(v) * cos(u) / sqrt(num(2)), u + r * sin(v) / sqrt(num(2))],
        :u => line, :v => line; constants=[:r], assumptions=[Relation(r, :>, 0), Relation(r, :<, 1)]), 1, 2, (:r => 1 // 2,)),
    "mixed terms" => (surface([u * cos(v) + v, u * sin(v) - u^2, u * v], :u => line, :v => line), 1, 1 // 3, ()),
    "two roots" => (surface([sqrt(1 + u^2) * cos(v), sqrt(1 + v^2) * sin(u), u * v], :u => line, :v => line), 1, 1, ()),
]

@testset "finite differences: $name" for (name, (p, a, b, constants)) in CASES
    @test agrees(p, a, b; constants)
    startswith(name, "sphere") || @test principal_agrees(p, a, b; constants)
end

@testset "the tube has the circles of radius r as lines of curvature" begin
    p, _ = last(CASES[findfirst(z -> z.first == "tube around a helix", CASES)]); k = principal_curvatures(p)
    # The curvature of the helix is 1/2, so the regular tube has a factor 1 - r cos(v)/2.
    @test equivalent(area_density(p), r * sqrt(num(2)) * (1 - r * cos(v) / 2)) && k.status === :valid_on_domain
    @test equivalent(gaussian_curvature(p), -cos(v) / (r * (2 - r * cos(v))))
    @test any(q -> equivalent(q, 1 / r) || equivalent(q, -1 / r), (k.k1, k.k2))
end

@testset "the formulas of the M0 prototype" begin
    # M0 has its own calculation of the metric, the area density, K and the Christoffel symbols.
    for (_, (p, _, _, _)) in CASES[[1, 3, 4, 5, 6, 8, 11]]
        q = p.problem; same_values(x, y) = all(DG.same(q.ctx, a, b) for (a, b) in zip(x, y))
        @test same_values(metric(p).value, [z.value for z in M0.metric(q)][[1 2; 2 3]])
        @test same_values((value(area_density(p)), value(gaussian_curvature(p))), (M0.area_density(q).value, M0.gaussian_curvature(q).value))
        Γ = christoffel(p).value
        @test same_values([Γ[k, i, j] for k in 1:2 for (i, j) in ((1, 1), (1, 2), (2, 2))], [z.value for z in M0.christoffel(q)])
    end
end
