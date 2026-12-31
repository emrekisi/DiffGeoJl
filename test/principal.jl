include("surface_setup.jl")

"Is `w` an exact eigenvector of the shape operator at a point for the value `k`?"
function solves(p::Surface, xs, k, w)
    g, h = at(metric(p), xs...), at(second_form(p), xs...); same_(a) = DG.same(p.problem.ctx, a, num(0))
    any(z -> !same_(z), w) && all(j -> same_((h[j, 1] - k * g[j, 1]) * w[1] + (h[j, 2] - k * g[j, 2]) * w[2]), 1:2)
end
"Do the spaces at a point solve the eigenvalue problem, with orthogonal directions for distinct values?"
function consistent(p::Surface, xs...)
    q = evaluate_at(principal_curvatures(p), xs...); g = at(metric(p), xs...)
    q.status === :valid || return false
    all(solves(p, xs, k, w) for (k, basis) in q.spaces for w in basis) || return false
    q.multiplicity === :repeated && return length(q.spaces) == 1 && length(q.spaces[1].second) == 2 && q.k1 == q.k2
    w, z = q.spaces[1].second[1], q.spaces[2].second[1]
    number(q.k1) > number(q.k2) && DG.same(p.problem.ctx, DG.bilinear(g[1, 1], g[1, 2], g[2, 2], w, z), num(0))
end
basis_values(k) = [[value(w) for w in s.basis] for s in k.spaces]

@testset "S2 the whole tangent plane is principal" begin
    for p in (sphere(), cap())
        k = principal_curvatures(p)
        @test k.multiplicity === :repeated && k.status === :valid_on_domain
        @test equivalent(k.k1, -1 / R) && equivalent(k.k2, -1 / R) && equivalent(k.discriminant, 0)
        @test length(k.spaces) == 1 && basis_values(k) == [[nums((1, 0)), nums((0, 1))]]      # no preferred pair
        @test occursin("every tangent direction", string(k)) && !occursin("direction (", string(k))
    end
    q = evaluate_at(principal_curvatures(sphere()), :u => PI / 3, :v => 1, :R => 2)
    @test (q.k1, q.k2, q.multiplicity) == (num(-1 // 2), num(-1 // 2), :repeated) && length(q.spaces[1].second) == 2
    @test value(principal_curvatures(sphere(normal=:reversed)).k1) == 1 / R
end

@testset "S1 plane and S3 cylinder" begin
    k = principal_curvatures(surface([1 + u + v, 2 + 2v, 3 - u], :u => line, :v => line))
    @test k.multiplicity === :repeated && value(k.k1) == num(0)
    k = principal_curvatures(cylinder())
    @test k.multiplicity === :distinct && value(k.k1) == num(0) && equivalent(k.k2, -1 / R)
    @test basis_values(k) == [[nums((0, 1))], [nums((1, 0))]]                 # the axis belongs to 0
end

@testset "S8 oblique columns" begin
    k = principal_curvatures(oblique_cylinder())
    @test value(k.k1) == num(0) && equivalent(k.k2, -1 / R) && k.multiplicity === :distinct
    @test basis_values(k) == [[nums((1, -1))], [nums((1, 0))]]                # multiples of (-1,1) and (1/R,0)
    @test consistent(oblique_cylinder(), :s => 1, :t => 2, :R => 3)
end

@testset "S9 saddle" begin
    p = saddle(); k = principal_curvatures(p)
    @test k.multiplicity === :distinct && k.separation.status === :proved
    q = evaluate_at(k, :u => 0, :v => 0)
    @test (q.k1, q.k2) == (num(2), num(-2)) && q.spaces == [num(2) => [nums([0, 1])], num(-2) => [nums([1, 0])]]
    for (a, b) in ((0, 0), (1, 2), (1, 0), (0, 3), (-2, 2)); @test consistent(p, :u => a, :v => b); end
    # The formulas agree with the values that are calculated at a point.
    for (a, b) in ((1, 2), (0, 3), (-2, 2)), (f, g) in ((k.k1, :k1), (k.k2, :k2))
        @test DG.same(p.problem.ctx, at(f, :u => a, :v => b), getfield(evaluate_at(k, :u => a, :v => b), g))
    end
    w = at(k.spaces[1].basis[1], :u => 1, :v => 2)
    @test solves(p, (:u => 1, :v => 2), at(k.k1, :u => 1, :v => 2), w)
end

@testset "an isolated umbilic" begin
    # z = (u^2 + v^2)/2: the curvatures are 1/w and 1/w^3 with w^2 = 1 + u^2 + v^2.
    p = graph((u^2 + v^2) / 2); k = principal_curvatures(p); w = sqrt(1 + u^2 + v^2)
    @test equivalent(k.k1, 1 / w) && equivalent(k.k2, 1 / w^3)
    @test k.multiplicity === :undecided && k.separation.status === :contradicted      # they meet at the origin
    @test Dict(k.separation.witness) == Dict(:u => num(0), :v => num(0))
    @test all(s -> s.basis[1].status === :conditional, k.spaces) && occursin("where k1 != k2", string(k))
    @test evaluate_at(k.spaces[1].basis[1], :u => 0, :v => 0).status === :undefined
    q = evaluate_at(k, :u => 0, :v => 0)
    @test q.multiplicity === :repeated && q.k1 == num(1) && length(q.spaces) == 1
    @test consistent(p, :u => 0, :v => 0) && consistent(p, :u => 1, :v => 2)
    away = principal_curvatures(restrict(p; joint=[Relation(u^2 + v^2, :>, 0)]))
    @test away.multiplicity === :distinct && all(s -> s.basis[1].status === :valid_on_domain, away.spaces)
    # Rotation and meridian directions.
    @test equivalent(away.spaces[1].basis[1], (v, -u)) && equivalent(away.spaces[2].basis[1], (u, v))
end

@testset "an undecided multiplicity stays undecided" begin
    # f = 2 cos(pi/5) - 2 cos(2 pi/5) equals 1, which the rules cannot prove. The origin of
    # z = (u^2 + f v^2)/2 is an umbilic, but no claim is made in either direction.
    f = 2cos(PI / 5) - 2cos(2PI / 5)
    p = graph((u^2 + f * v^2) / 2); q = evaluate_at(principal_curvatures(p), :u => 0, :v => 0)
    @test q.status === :valid && q.multiplicity === :undecided && isempty(q.spaces) && occursin("not decided", q.reason)
    @test close_to(number(q.k1), big(1.0); tolerance=1e-15) && close_to(number(q.k2), big(1.0); tolerance=1e-15)
    @test !occursin("direction", string(q))
    # A symbolic coefficient: equal for a = 1 only.
    p = graph((u^2 + a * v^2) / 2; constants=[:a]); k = principal_curvatures(p)
    @test k.multiplicity === :undecided
    here(z...) = evaluate_at(k, :u => 0, :v => 0, z...)
    @test here().multiplicity === :undecided && here(:a => 1).multiplicity === :repeated && here(:a => 3).multiplicity === :distinct
    @test (here(:a => 3).k1, here(:a => 3).k2) == (num(3), num(1)) && here(:a => -1).k2 == num(-1)
end

@testset "changing the order of the values" begin
    for (p, xs) in ((cylinder(), (:u => 1, :v => 2, :R => 2)), (saddle(), (:u => 1, :v => 2)), (torus(), (:u => 1, :v => 2)))
        k, z = evaluate_at.(principal_curvatures.((p, reverse_normal(p))), Ref.(xs)...)
        c = p.problem.ctx; opposite(a, b) = DG.same(c, a, -b)
        @test opposite(z.k1, k.k2) && opposite(z.k2, k.k1)
        # The eigenspace of k1 becomes that of the smaller value.
        parallel(a, b) = DG.same(c, a[1] * b[2], a[2] * b[1])
        @test parallel(z.spaces[1].second[1], k.spaces[2].second[1]) && parallel(z.spaces[2].second[1], k.spaces[1].second[1])
    end
end

@testset "a torus and a minimal surface" begin
    k = principal_curvatures(torus())
    @test equivalent(k.k1, -cos(v) / (2 + cos(v))) && equivalent(k.k2, -1) && k.multiplicity === :distinct
    @test basis_values(k) == [[nums((1, 0))], [nums((0, 1))]]
    for z in (0, PI / 2, PI); @test consistent(torus(), :u => 0, :v => z); end
    k = principal_curvatures(surface([v * cos(u), v * sin(u), a * u], :u => line, :v => line; constants=[:a], assumptions=[Relation(a, :>, 0)]))
    @test equivalent(k.k1, a / (a^2 + v^2)) && equivalent(k.k2, -a / (a^2 + v^2)) && k.multiplicity === :distinct
end

@testset "a paraboloid in sheared coordinates" begin
    # q = (u + v + v^2, v), J = Dq, X = (q, |q|^2/2), w^2 = 1 + |q|^2. The curvatures are 1/w
    # along J^-1(-q2, q1) and 1/w^3 along J^-1 q.
    f = u + v + v^2; p = surface([f, v, (f^2 + v^2) / 2], :u => line, :v => line); k = principal_curvatures(p)
    for (q1, q2, w) in ((3 // 4, 0, 5 // 4), (-3 // 4, 0, 5 // 4), (0, 4 // 3, 5 // 3), (1 // 2, 1, 3 // 2), (1, -1 // 2, 3 // 2), (2, 2, 3))
        xs = (:u => q1 - q2 - q2^2, :v => q2); z = evaluate_at(k, xs...)
        @test (z.k1, z.k2, z.multiplicity) == (num(1 // w), num(1 // w^3), :distinct)
        back(a, b) = (a - (1 + 2q2) * b, b)                                   # J^-1
        for (n, e) in ((1, back(-q2, q1)), (2, back(q1, q2)))
            d = DG.rational_value.(z.spaces[n].second[1])
            @test d[1] * e[2] == d[2] * e[1] && any(!iszero, d)
        end
        @test at(gaussian_curvature(p), xs...) == num(1 // w^4) && at(mean_curvature(p), xs...) == num((1 // w + 1 // w^3) // 2)
    end
    @test evaluate_at(k, :u => 0, :v => 0).multiplicity === :repeated
    # The same as formulas. The factor f^2 + v^2 of the discriminant is recognized by R7.
    n = f^2 + v^2; W = sqrt(1 + n)
    @test equivalent(k.k1, 1 / W) && equivalent(k.k2, 1 / W^3)
    @test equivalent(k.spaces[1].basis[1], (v + (1 + 2v) * f, -f)) && equivalent(k.spaces[2].basis[1], (f - (1 + 2v) * v, v))
end

@testset "the discriminant is a sum of squares" begin
    # E^2 (m^2 - 4 D d) = T11^2 + 4 D (E A12 - F A11)^2 with T11 = 2 D A11 - m E, for all numbers.
    E, F, G, A, B, C = var.((:E, :F, :G, :A, :B, :C)); D = E * G - F^2
    m, d_ = E * C - 2F * B + G * A, A * C - B^2; ctx = DG.Ctx()
    @test DG.same(ctx, E^2 * (m^2 - 4D * d_), (2D * A - m * E)^2 + 4D * (E * B - F * A)^2)
    @test DG.same(ctx, 2D * A - m * E, (D - F^2) * A + 2E * F * B - E^2 * C)
end

@testset "roots are compared where the patch is regular" begin
    # The cone (u cos v, u sin v, u) has rank one at u = 0, and the curvatures 0 and 1/(|u| sqrt 2).
    k = principal_curvatures(surface([u * cos(v), u * sin(v), u], :u => line, :v => line))
    @test k.status === :conditional && k.multiplicity === :distinct && k.separation.status === :proved
    @test equivalent(k.k1, 1 / (sqrt(num(2)) * abs(u))) && value(k.k2) == num(0)
    @test basis_values(k) == [[nums((0, 1))], [nums((1, 0))]] && !occursin("the directions need", string(k))
    @test evaluate_at(k, :u => 0, :v => 0).status === :undefined && DG.same(DG.Ctx(), evaluate_at(k, :u => -2, :v => 0).k1, sqrt(num(2)) / 4)
    # A direction that fails on one side keeps its condition: for r < 0 the values change places.
    k = principal_curvatures(surface([r * cos(t), r * sin(t), r^2 / 2], :r => line, :t => line))
    @test k.multiplicity === :distinct && occursin("the directions need", string(k)) && all(s -> s.basis[1].status === :conditional, k.spaces)
    # An ellipsoid of revolution. It is a sphere if a = c.
    p = surface([a * cos(u) * sin(v), a * sin(u) * sin(v), c * cos(v)], :u => line, :v => open_interval(0, PI);
        constants=[:a, :c], assumptions=[Relation(a, :>, 0), Relation(c, :>, 0)])
    k = principal_curvatures(p); w = a^2 * cos(v)^2 + c^2 * sin(v)^2
    @test k.status === :valid_on_domain && k.multiplicity === :undecided && equivalent(gaussian_curvature(p), c^2 / w^2)
    here(z...) = evaluate_at(k, :u => 0, :v => PI / 2, z...)
    @test here(:a => 2, :c => 2).multiplicity === :repeated && here(:a => 2, :c => 1).multiplicity === :distinct
    # At the equator the curvatures are 1/a along the equator and a/c^2 along the meridian, outward normal reversed.
    @test Set((here(:a => 2, :c => 1).k1, here(:a => 2, :c => 1).k2)) == Set((num(2), num(1 // 2)))
end

@testset "orders that depend on the place" begin
    # A saddle turned by 45 degrees and a graph whose larger curvature changes its direction.
    @test consistent(graph(u * v), :u => 0, :v => 0) && consistent(graph(u * v), :u => 1, :v => 1)
    p = graph(u^3 + v^3)
    for (a, b) in ((1, 2), (2, 1), (-1, 1), (1, -1), (0, 1), (1, 0)); @test consistent(p, :u => a, :v => b); end
    @test evaluate_at(principal_curvatures(p), :u => 0, :v => 0).multiplicity === :repeated
    # On r != 0 the ordered normal of polar coordinates turns over at r = 0.
    q = surface([r * cos(t), r * sin(t), r^2], :r => line, :t => line)
    for z in (1, -1); @test consistent(q, :r => z, :t => 0); end
end

@testset "long formulas" begin
    # An open rank condition with 50 terms becomes a hypothesis. The library that M0 uses for
    # that would run for minutes. H^2 - K is beyond the limits, but its root stays exact.
    p = surface([2 * cos(v) - 2u^3 + 2 * u * v, exp(u) - 2 * u^2 * v + 2 * sin(u), v^2 - sin(u)], :u => line, :v => line)
    k = principal_curvatures(p)
    @test k.status === :conditional && k.multiplicity === :undecided && startswith(k.k1.reason, "formula left unsimplified")
    @test isempty(k.spaces) && occursin("Evaluate at a point", k.reason) && k.separation.status === :unresolved && isempty(k.separation.witness)
    @test principal_agrees(p, 1, 1 // 2) && agrees(p, 1, 1 // 2) && principal_agrees(reverse_normal(p), 1, 1 // 2)
    @test !startswith(string(k.k1.value), "(1*") && !startswith(string(k.k2.value), "(1*")
    p = reparametrize(p, (x + y^2, y - x), :x => line, :y => line).surface               # one more condition, 1 + 2y != 0
    @test principal_curvatures(p).status === :conditional && principal_agrees(p, 1 // 2, 1) && agrees(p, 1 // 2, 1)
    # The formulas for the values are short enough, those for the directions are not.
    p = surface([u^2 - u^3, 2u^3 - sqrt(1 + u^2), sin(u) * cos(v) + u^2 * v], :u => line, :v => line); k = principal_curvatures(p)
    @test isempty(k.spaces) && startswith(k.reason, "a direction would have more than 100 terms") && isempty(k.k1.reason)
    # A plane whose rank depends on six constants.
    e, f = var(:e), var(:f)
    p = surface([(a + b) * u + (c - d) * v, (a - b * c) * u + e * v, (c + d * e) * u + (a + f) * v], :u => line, :v => line; constants=[:a, :b, :c, :d, :e, :f])
    k = principal_curvatures(p)
    @test k.multiplicity === :repeated && value(k.k1) == num(0) && k.status === :conditional
end

@testset "negative curvature separates the values" begin
    # z = u^4/12 + u^3/6 + u^2/2 - v^2/2 has z_uu z_vv - z_uv^2 = -(1 + u + u^2) < 0.
    p = graph(u^4 / 12 + u^3 / 6 + u^2 / 2 - v^2 / 2); k = principal_curvatures(p)
    @test equivalent(gaussian_curvature(p), -(1 + u + u^2) / (1 + (u^3 / 3 + u^2 / 2 + u)^2 + v^2)^2)
    @test k.multiplicity === :distinct && k.separation.status === :proved && k.separation.rules == ("K < 0",)
    @test evaluate_at(k, :u => 0, :v => 0).k1 == num(1) && evaluate_at(k, :u => 0, :v => 0).k2 == num(-1)
    # The directions of a short formula list the condition as proved.
    k = principal_curvatures(saddle())
    @test all(s -> any(z -> z.status === :proved && z.requirement == k.separation.requirement, s.basis[1].conditions), k.spaces)
end
