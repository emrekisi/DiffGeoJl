include("surface_setup.jl")

@testset "the statement" begin
    s1 = sphere()
    @test parameters(s1) == (:u, :v) && domain(s1) == (open_interval(0, PI), open_interval(0, 2PI))
    @test coordinates(s1) == s1.problem.components
    @test string(s1) == "Surface patch (R*sin(u)*cos(v), R*sin(u)*sin(v), R*cos(u)), u in (0, pi), v in (0, 2*pi), assuming R > 0, N along X_u x X_v"
    @test endswith(string(reverse_normal(s1)), "N along X_v x X_u (reversed)")
    @test reverse_normal(s1) != s1 && reverse_normal(reverse_normal(s1)) == s1 && sphere(normal=:reversed) == reverse_normal(s1)
    @test hash(sphere()) == hash(s1)
    @test evaluate_at(s1, :u => PI / 2, :v => PI).value == (-R, num(0), num(0))
    @test_throws ProblemError surface([u, v], :u => line, :v => line)
    @test_throws ProblemError surface([u, v, 0.5 * u], :u => line, :v => line)
    @test_throws ProblemError surface([u, v, a], :u => line, :v => line)
    @test_throws ProblemError surface([u, u, u], :u => line, :u => line)
    @test_throws ProblemError surface([u, v, u], :u => line, :v => line; normal=:outward)
    @test_throws ProblemError Surface(curve([t, t], :t => line).problem)
    @test Surface(M0.surface([u, v, u * v], :u => line, :v => line)) == graph(u * v)
    # The order of the parameters belongs to the statement.
    @test surface([u, v, u * v], :v => line, :u => line) != graph(u * v)
end

@testset "a changed hypothesis or domain gives a new patch" begin
    s2 = specialize(sphere(), :R => 2)
    @test s2.problem.constants == () && at(gaussian_curvature(s2), :u => 1, :v => 1) == num(1 // 4)
    @test specialize(sphere(normal=:reversed), :R => 2).normal === :reversed
    @test_throws ProblemError specialize(sphere(), :R => -1)
    small = restrict(sphere(), :u => open_interval(0, PI / 2))
    @test domain(small) == (open_interval(0, PI / 2), open_interval(0, 2PI))
    @test_throws ProblemError restrict(sphere(), :u => closed_interval(0, 1))        # u = 0 is excluded
    @test_throws ProblemError restrict(sphere(), :w => line)
    disc = restrict(graph(u^2 + v^2); joint=[Relation(u^2 + v^2, :<, 1)])
    @test evaluate_at(disc, :u => 1, :v => 0).status === :outside_domain
    @test evaluate_at(disc, :u => 3 // 4, :v => 3 // 4).status === :outside_domain    # each value alone is admissible
    @test evaluate_at(disc, :u => 1 // 2, :v => 1 // 2).value == nums((1 // 2, 1 // 2, 1 // 2))
end

@testset "hypotheses of a patch are those of M0" begin
    # The package adds relations with a parameter itself. The statement must be the same as if
    # M0 had read them, and so must the error for a wrong one.
    names = (; constants=[:a, :b, :d], assumptions=[Relation(a, :>, 0), Relation(b, :>, 0), Relation(d, :>, a)])
    here(joint) = ([u, v, u * v], :u => line, :v => open_interval(0, 5))
    facts(p) = Set((string(M0.poly_ex(p.ctx, f.poly)), f.set, f.label, f.assumed) for f in p.ctx.facts)
    for joint in ([Relation(u^2 + v^2, :<, a^2)], [Relation(u^2 / a^2 + v^2 / b^2, :<=, 1)], [Relation(u, :>, v), Relation(u * v, :!=, 1)],
                  [Relation(sqrt(v), :<, u + 9)], [Relation(1 / v, :>=, u), Relation(b, :<, 7)], [Relation(3 * (u - v)^2, :>, 0), Relation(-u, :<=, 0)],
                  [Relation(sqrt(u), :<, 2), Relation(u, :>, 0)])
        p = surface(here(joint)...; joint, names...).problem; q = M0.surface(here(joint)...; joint, names...)
        @test facts(p) == facts(q) && (p.joint, p.assumptions, p.domain, p.constants) == (q.joint, q.assumptions, q.domain, q.constants)
    end
    message(f) = try f(); "" catch e; e isa ProblemError ? sprint(showerror, e) : rethrow() end
    for joint in ([Relation(u, :<, c)], [Relation(v, :<, 0)], [Relation(u - u, :>, 0)], [Relation(sqrt(u), :<, 2)], [Relation(1 / (u - u), :>, v)],
                  [Relation(u, :<, 0), Relation(u, :>, 0)], [Relation(1 / u, :<, v)], [Relation(u^2 / d^2, :<, 1)],
                  [Relation(u, :>, 1), Relation(sqrt(u), :<, 2)])
        why = message(() -> surface(here(joint)...; joint, names...))
        @test !isempty(why) && why == message(() -> M0.surface(here(joint)...; joint, names...))
    end
    # It also adds long relations between constants, on a curve, too.
    x = var(:x); constants = [:a, :b, :d, :x]; signs = [Relation(e, :>, 0) for e in (a, b, d, x)]
    patch(rs, i=line) = surface([u, v, a], :u => i, :v => line; constants, assumptions=[signs; rs])
    path(rs, i=line) = curve([u, a, 0], :u => i; constants, assumptions=[signs; rs])
    for r in (Relation((a + b + d)^5 + a * b * d, :>, x), Relation(b / (a + d)^2 + a / (b + 1)^2, :<, 1), Relation(sqrt((a + b * d)^4 + 1) + (a - b)^9, :!=, d))
        @test DiffGeoJl.hypothesis_terms(r) > DiffGeoJl.MAX_GIVEN
        for (p, q) in ((patch(r), M0.surface([u, v, a], :u => line, :v => line; constants, assumptions=[signs; r])),
                       (path(r), M0.curve([u, a, 0], :u => line; constants, assumptions=[signs; r])))
            @test facts(p.problem) == facts(q) && p.problem.assumptions == q.assumptions
        end
    end
    # M0 alone would need minutes for the first relation, and its library fails on the second.
    w = a + a^3; at(p, xs...) = evaluate_at(p isa Surface ? metric(p)[1, 1] : speed(p), :u => 0, (p isa Surface ? (:v => 0,) : ())..., xs...).status
    for make in (patch, path)
        p = make(Relation(a / (b + x + d)^3 + b / (a + x)^3, :>, 1))
        @test at(p, :a => 100, :b => 1, :d => 1, :x => 1) === :valid && at(p, :a => 1, :b => 1, :d => 1, :x => 1) === :outside_domain
        p = make(Relation(w^3 + 3w, :>, 14))
        @test at(p, :a => 2, :b => 1, :d => 1, :x => 1) === :valid && at(p, :a => 1, :b => 1, :d => 1, :x => 1) === :outside_domain
        # A long hypothesis is of use. The sign of a quotient is that of its numerator.
        e = (a - 2b + 1) / (a * b + 2a + 3)^3
        @test DiffGeoJl.hypothesis_terms(Relation(e, :>, -1)) > DiffGeoJl.MAX_GIVEN
        @test DiffGeoJl.sign_set(make(Relation(e, :>, -1)).problem.ctx, e + 1)[1] === M0.POS
        # The interval depends on it, and a wrong interval stays wrong.
        e = (a + b + d)^5 - a * b; r = Relation(e, :>, 0); i = open_interval(0, sqrt(e))
        @test DiffGeoJl.hypothesis_terms(r) > DiffGeoJl.MAX_GIVEN && only(filter(!=(line), collect(make(r, i).problem.domain))) == i
        for (rs, j, words) in ((Relation[], i, "cannot decide"), (r, open_interval(e, 0), "empty"), (r, open_interval(0, sqrt(a - 5)), "cannot decide"))
            @test occursin(words, message(() -> make(rs, j)))
        end
    end
end

@testset "S4 an oblique plane with a reversed chart normal" begin
    # Y(s,t) = (s+t, 2s, 0) has Y_s = (1,2,0) and Y_t = (1,0,0).
    p = surface([s + t, 2s, 0], :s => line, :t => line)
    @test metric(p).value == nums([5 1; 1 1])
    @test value(area_density(p)) == num(2)
    @test value(unit_normal(p)) == nums((0, 0, -1)) && value(unit_normal(reverse_normal(p))) == nums((0, 0, 1))
    @test value(differential(p, (1, -1))) == nums((0, 2, 0))
    @test value(metric(p, (1, -1))) == num(4)                                 # 5 - 2 + 1, with both mixed terms
    @test value(metric(p, (1, 0), (0, 1))) == num(1)
    @test value(partial_derivative(p, :s)) == nums((1, 2, 0)) && value(partial_derivative(p, :t)) == nums((1, 0, 0))
    @test differential(p).value == nums([1 1; 2 0; 0 0])
end

@testset "S5 measurements on a cylinder" begin
    p = cylinder(); g = metric(p)
    @test equivalent(g, [R^2 0; 0 1]) && g.status === :valid_on_domain && size(g) == (2, 2)
    @test equivalent(area_density(p), R)
    @test equivalent(metric(p, (c / R, d)), c^2 + d^2)                        # squared speed c^2 + d^2
    @test g[1, 1].name == "g[1,1]" && equivalent(g[1, 1], R^2)
    @test_throws BoundsError g[3, 1]
    @test_throws ProblemError metric(p, (1, 2, 3))
    @test_throws ProblemError metric(p, (1, a))                               # an undeclared name
    @test_throws ProblemError metric(p, (1, 0.5))
end

@testset "S2 sphere, first order" begin
    p = sphere()
    @test equivalent(metric(p), [R^2 0; 0 R^2 * sin(u)^2])
    A = area_density(p)
    @test equivalent(A, R^2 * sin(u)) && A.status === :valid_on_domain
    N = unit_normal(p)
    @test equivalent(N, [x / R for x in coordinates(p)]) && N.status === :valid_on_domain       # N = X/R points outward
    @test equivalent(partial_derivative(p, :u, :v), (-R * cos(u) * sin(v), R * cos(u) * cos(v), 0))
    @test partial_derivative(p, :v, :u).value == partial_derivative(p, :u, :v).value
    @test_throws ProblemError partial_derivative(p, :w)
    @test_throws ProblemError partial_derivative(p)
    plane = tangent_plane(p)
    @test equivalent(plane.offset, R)                                         # N.y = R touches the sphere
    here = evaluate_at(plane, :u => PI / 2, :v => PI / 2, :R => 2)
    @test here.point.value == nums((0, 2, 0)) && here.normal.value == nums((0, 1, 0)) && here.offset.value == num(2)
    @test [b.value for b in here.basis] == [nums((0, 0, -2)), nums((-2, 0, 0))]
end

@testset "S2 sphere without bounds for the colatitude" begin
    p = sphere(colatitude=line, longitude=line); A = area_density(p)
    @test equivalent(A, R^2 * abs(sin(u))) && !equivalent(A, R^2 * sin(u)) && A.status === :conditional
    @test conditions_of(A) == ["sin(u) != 0" => :contradicted]
    @test at(A, :u => -PI / 2, :v => 1) == R^2
    K = gaussian_curvature(p)
    @test equivalent(K, 1 / R^2) && K.status === :conditional
    # Where sin(u) < 0 the ordered normal points inward.
    @test at(unit_normal(p), :u => PI / 2, :v => 0) == nums((1, 0, 0))
    @test at(unit_normal(p), :u => 3PI / 2, :v => 0) == nums((1, 0, 0))       # the point is (-R, 0, 0)
    @test at(p, :u => 3PI / 2, :v => 0) == (-R, num(0), num(0))
    # The old interval gives a new calculation with a justified sign.
    again = restrict(p, :u => open_interval(0, PI))
    @test status(area_density(again)) === :valid_on_domain && equivalent(area_density(again), R^2 * sin(u))
    @test equivalent(area_density(restrict(p, :u => open_interval(π, 2PI))), -R^2 * sin(u))
    @test status(area_density(restrict(p, :u => closed_interval(0, 1)))) === :conditional
end

@testset "B2 the pole needs a second chart" begin
    free = sphere(colatitude=line, longitude=line)
    k = rank_at(free, :u => 0, :v => 1)
    @test (k.membership, k.exact, k.exact_determinant) == (:inside, :rank_deficient, num(0))
    @test rank_at(sphere(), :u => 0, :v => 1).membership === :outside
    # At the seam the rank is two, but the point is not in the domain.
    seam = rank_at(sphere(), :u => PI / 2, :v => 2PI)
    @test (seam.membership, seam.exact) == (:outside, :rank_two)
    for f in (area_density, unit_normal, shape_operator, gaussian_curvature, mean_curvature, christoffel, principal_curvatures)
        @test evaluate_at(f(free), :u => 0, :v => 1).status === :undefined
        @test evaluate_at(f(sphere()), :u => 0, :v => 1).status === :outside_domain
        @test evaluate_at(f(sphere()), :u => PI / 2, :v => 2PI).status === :outside_domain
    end
    @test evaluate_at(tangent_plane(free), :u => 0, :v => 1).normal.status === :undefined
    # The differential and the metric still exist at the singular point.
    @test at(differential(free, (1, 1)), :u => 0, :v => 0) == (R, num(0), num(0))
    @test at(metric(free), :u => 0, :v => 0) == [R^2 num(0); num(0) num(0)]
    g = cap(); K = gaussian_curvature(g)
    @test rank_at(g, :x => 0, :y => 0).exact === :rank_two
    @test equivalent(K, 1 / R^2) && K.status === :valid_on_domain
    @test at(K, :x => 0, :y => 0) == 1 / R^2 && at(unit_normal(g), :x => 0, :y => 0) == nums((0, 0, 1))
    @test at(K, :x => 1, :y => 0, :R => 2) == num(1 // 4)
    @test evaluate_at(K, :x => R, :y => 0).status === :outside_domain
    @test evaluate_at(K, :x => 3R / 4, :y => 3R / 4).status === :outside_domain
    @test evaluate_at(K, :x => 1, :y => 0).status === :undecided               # depends on R
    @test equivalent(area_density(g), R / sqrt(R^2 - x^2 - y^2))
end

@testset "B3 lost precision is not lost rank" begin
    ε = var(:e)
    p = surface([u + v, ε * v, 0], :u => line, :v => line; constants=[:e])
    @test equivalent(differential(p, (0, 1)), (1, ε, 0)) && equivalent(area_density(p), abs(ε))
    here(z; T=Float64) = rank_at(p, :u => 0, :v => 0, :e => z; T)
    zero_ = here(0)
    @test (zero_.exact, zero_.numeric) == (:rank_deficient, :unresolved)
    nine = here(1 // 10^9)                                                    # EG - F^2 is lost, the angle is not
    @test (nine.exact, nine.numeric, nine.determinant) == (:rank_two, :resolved_rank_two, :unresolved)
    @test nine.determinant_value == 0.0 && nine.exact_determinant == num(1 // big(10)^18)
    tiny = here(1 // big(10)^18)
    @test (tiny.exact, tiny.numeric) == (:rank_two, :unresolved)
    @test here(1 // big(10)^18; T=BigFloat).numeric === :resolved_rank_two
    @test isapprox(nine.sine, 1e-9; rtol=1e-6) && isapprox(tiny.sine, 1e-18; rtol=1e-6)
    # The same unit of length for both columns is not ill conditioning.
    scaled = surface([ε * u, ε * v, 0], :u => line, :v => line; constants=[:e])
    for z in (1 // big(10)^18, 1, big(10)^18)
        k = rank_at(scaled, :u => 0, :v => 0, :e => z; T=Float64)
        @test (k.exact, k.numeric, k.sine) == (:rank_two, :resolved_rank_two, 1.0)
    end
    @test rank_at(p, :u => 0, :v => 0).exact === :undecided                   # e may be zero
    @test_throws ProblemError rank_at(p, :u => 0, :e => 1)
end

@testset "restrictions of the input stay" begin
    p = graph(u / u * v)                                                      # u/u is not replaced by 1
    for f in (metric, area_density, unit_normal, shape_operator, gaussian_curvature, mean_curvature_vector, christoffel)
        q = f(p)
        @test q.status === :conditional && ("u != 0" => :contradicted) in conditions_of(q)
        @test evaluate_at(q, :u => 0, :v => 1).status === :undefined
        @test evaluate_at(q, :u => 1, :v => 1).status === :valid
    end
    @test evaluate_at(p, :u => 0, :v => 1).status === :undefined
    @test status(gaussian_curvature(restrict(p, :u => open_interval(0, 1)))) === :valid_on_domain
    # The chain rule says nothing at the corner of an absolute value.
    q = metric(graph(abs(u)))
    @test evaluate_at(q, :u => 0, :v => 0).status === :not_established && at(q, :u => -1, :v => 0) == nums([2 0; 0 1])
    @test evaluate_at(metric(graph(u)), :u => num(1) / 0, :v => 0).status === :invalid_point
    @test status(metric(graph(num(1) / 0 * u))) === :undefined
    @test evaluate_at(metric(graph(log(u) + v)), :u => -1, :v => 0).status === :undefined
end

@testset "a map of rank one" begin
    p = surface([u + v, 2 * (u + v), 0], :u => line, :v => line)
    @test metric(p).value == nums([5 5; 5 5]) && value(differential(p, (1, -1))) == nums((0, 0, 0))
    for f in (area_density, unit_normal, second_form, shape_operator, gaussian_curvature, mean_curvature, mean_curvature_vector, christoffel)
        q = f(p)
        @test q.status === :undefined && q.value === nothing && occursin("rank two", q.reason)
    end
    k = principal_curvatures(p)
    @test k.status === :undefined && k.spaces === () && k.k1.value === nothing && k.multiplicity === :undecided
    @test_throws ProblemError surface_identities(p)
    @test occursin("undefined", string(surface_report(p))) && occursin("undefined", string(tangent_plane(p)))
end

@testset "floating-point samples" begin
    K = gaussian_curvature(saddle())
    out = sample(K, [(0, 0), (1, 2)])
    @test out[1].value == -4.0 && isapprox(out[2].value, -4 / 441; rtol=1e-14)
    out = sample(gaussian_curvature(sphere()), [(1, 1), (0, 1)]; constants=(:R => 2,))
    @test out[1].value == 0.25 && out[2].status === :outside_domain && ismissing(out[2].value)
end
