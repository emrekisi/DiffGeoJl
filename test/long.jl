include("setup.jl")

# A formula that is too long to be read is kept as it was built, and a calculation ends
# at the limits of M0. The curves below once took minutes or did not finish.

@testset "long formulas against finite differences" begin
    for (xs, x) in (
            ([2sqrt(t^2 + 1), 2 * (exp(t) * cos(t)) - 2sin(t), -3sin(t)], 1 // 2),
            ([3tan(t / 5), 3 * (exp(t) * cos(t)) - 3 * (t * sin(t)), -2 * (t * cos(t))], 1),
            ([(t^5 - 2t + 1) / (3t^7 - 4t^2 + 2t), t^5 - 2t^3 + 1, t], 2))
        c = curve(xs, :t => line); k = curvature(c); ctx = k.problem.ctx
        @test agrees(c, x)
        @test k.reason == "formula left unsimplified: its normal form is longer"
        @test M0.node_count(k.value) < 2DG.term_count(ctx, DG.normal(ctx, k.value))
    end
end

@testset "a long graph" begin
    c = curve([t, exp(t) * sin(t) + t^3 * cos(t) + sqrt(t^2 + 1) * sin(2t) + log(t^2 + 2)], :t => line)
    # |x'|^2 = 1 + y'^2 is proved positive from the sum of squares, not from its long normal form.
    @test all(==(:valid_on_domain), status.((speed(c), tangent(c), curvature(c))))
    v = arc_length(c, 0, 1); r = length_bounds(v; tolerance=1 // 10^5)
    @test v.status === :valid && v.value === nothing
    @test r.upper - r.lower < 1e-4 && r.lower - 1e-9 < numeric_length(c, 0, 1; n=60) < r.upper + 1e-9
    q = arc_length_parametrization(c, 0); x = parameter_at(q, 1)
    @test (q.status, x.status) == (:implicit, :enclosed)
    @test close_to(numeric_length(c, 0, (number(x.lower) + number(x.upper)) / 2; n=60), 1; tolerance=1e-5)
end

@testset "beyond the limits of the algebra" begin
    c = curve([t, (sin(t) + cos(t / 2) + exp(t) + sqrt(t^2 + 1) + t)^6, t^2], :t => line)
    parts = (speed(c), tangent(c), curvature(c), torsion(c), principal_normal(c), binormal(c))
    @test all(q -> q.status === :valid_on_domain && startswith(q.reason, "formula left unsimplified: polynomial"), parts)
    @test all(q -> any(k -> any(startswith("algebra limit reached"), k.rules), q.conditions), parts[2:end])
    @test agrees(c, 0)                                              # an exact value where the numbers are simple
    r = evaluate_at(speed(c), :t => 1)
    @test r.status === :undecided && occursin("more than", r.reason)
    @test status.(sample(speed(c), [(0,), (1,)])) == [:valid, :undecided]
    @test evaluate_at(speed(restrict(c, open_interval(0, 1))), :t => 2).status === :outside_domain
    v = arc_length(c, 0, 1 // 2); b = length_bounds(v; tolerance=1 // 10^3); y = numeric_length(c, 0, 1 // 2; n=60)
    @test v.status === :valid && b.lower * (1 - 1e-9) < y < b.upper * (1 + 1e-9)
    @test arc_length_parametrization(c, 0).status === :implicit
    @test curvature(reparametrize(c, u + u^3, :u => line).curve).status === :valid_on_domain
end
