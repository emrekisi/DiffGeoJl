include("surface_setup.jl")
const u0, v0, p, q, k = var.((:u0, :v0, :p, :q, :k))
shown(x) = repr(MIME"text/plain"(), x)
unit_sphere(; longitude=open_interval(0, 2PI)) = specialize(sphere(; longitude), :R => 1)
"The cylinder of radius R with the whole plane as its parameter domain, so without a seam."
unrolled() = surface([R * cos(u), R * sin(u), v], :u => line, :v => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
"The seam test: radius two, one chart of length 2 pi."
seam() = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI / 4, 7PI / 4), :v => line)
sheared() = surface([u, v + a * u^2, 0], :u => line, :v => line; constants=[:a], assumptions=[Relation(a, :!=, 0)])
states(r) = [w.status for w in r.equations]
same(e, x, y) = DG.same(e.system.problem.ctx, x, y)

@testset "the equations of the sphere" begin
    e = geodesic_equations(sphere())
    @test e.status === :valid_on_domain && unknowns(e) == (:u, :v, :du, :dv) && parameter(e) == :t
    du, dv = var(:du), var(:dv); f = rates(e)
    # u'' = sin(u) cos(u) v'^2 and v'' = -2 cot(u) u' v'. The factor two counts both mixed symbols.
    @test f[1:2] == (du, dv) && same(e, f[3], sin(u) * cos(u) * dv^2) && same(e, f[4], -2 * cos(u) / sin(u) * du * dv)
    @test DG.second_order_text(e) == ["u'' - cos(u)*sin(u)*v'^2 = 0", "v'' + 2*cos(u)/sin(u)*u'*v' = 0"]
    @test domain(e) == (line, open_interval(0, PI), open_interval(0, 2PI), line, line)
    # Conditions: the pole stays outside of the domain, and nothing here needs a solver.
    @test all(holds_ -> holds_.status === :proved, e.conditions)
    s2 = squared_speed(e)
    @test same(e, s2, R^2 * (du^2 + sin(u)^2 * dv^2)) && value(derivative_along(e.system, s2)) == num(0)
    # Clairaut's relation, a second first integral of a surface of revolution.
    @test value(derivative_along(e.system, sin(u)^2 * dv)) == num(0)
    @test value(derivative_along(e.system, dv)) != num(0)
end

@testset "a conserved squared speed for other metrics" begin
    for s in (cylinder(), oblique_cylinder(), saddle(), torus(), sheared(), surface([u * cos(v), u * sin(v), v], :u => line, :v => line))
        e = s.problem.parameters == (:s, :t) ? geodesic_equations(s; parameter=:x) : geodesic_equations(s)
        z = derivative_along(e.system, squared_speed(e))
        @test value(z) == num(0) || equivalent(z, 0)
    end
end

@testset "the right sides against a numerical connection" begin
    # The Christoffel symbols of `numeric_patch` come from central differences of the coordinates.
    for (s, at_) in ((specialize(sphere(), :R => 2), (1, 2)), (torus(), (1 // 3, 5 // 2)), (saddle(), (-1 // 2, 3 // 4)),
                     (graph(u^3 / 3 + u * v^2), (2 // 3, 1 // 5)), (surface([u + v, u - v + u * v, exp(u)], :u => line, :v => line), (1 // 4, -1 // 2)))
        setprecision(BigFloat, 512) do
            e = geodesic_equations(s); G = numeric_patch(s, at_...).christoffel; w = big.([3 // 5, -7 // 4])
            env = Dict{Symbol,BigFloat}(zip(unknowns(e), number.((at_..., 3 // 5, -7 // 4))))
            for k_ in 1:2
                @test close_to(number(rates(e)[k_+2], env), -sum(G[k_, i, j] * w[i] * w[j] for i in 1:2, j in 1:2))
            end
        end
    end
end

@testset "the equator, a meridian and a circle of latitude" begin
    # The equator is a geodesic, a circle of latitude with constant speed is not (the negative control).
    e = geodesic_equations(unit_sphere()); on = closed_interval(0, PI / (4 * sqrt(num(2))))
    equator = check_solution(geodesic_problem(e, (0, 1), :u => PI / 2, :v => PI), :u => PI / 2, :v => PI + t; on)
    @test equator.status === :verified
    latitude = check_solution(e.system, :u => PI / 3, :v => PI + t; on)
    @test latitude.status === :refuted && states(latitude) == [:zero, :zero, :nonzero, :zero]
    @test same(e, latitude.equations[3].value, -sqrt(num(3)) / 4) && isempty(latitude.equations[3].witness)
    # Its squared speed is constant all the same, and so is sin(u)^2 v'.
    @test DG.substitute(squared_speed(e), Dict(:u => PI / 3, :du => num(0), :dv => num(1))) |> z -> same(e, z, num(3) / 4)
    # A meridian u = 1 + t.
    m = check_solution(geodesic_problem(e, (1, 0), :u => 1, :v => 1), :u => 1 + t, :v => 1; on=closed_interval(0, 2))
    @test m.status === :verified
    # On the whole line the equator leaves the chart. The check says where the formula stays inside.
    @test check_solution(geodesic_problem(e, (0, 1), :u => PI / 2, :v => PI), :u => PI / 2, :v => PI + t).status === :conditional
end

@testset "the tilted great circle in space" begin
    # c(t) = p cos(w t) + (V/w) sin(w t) with p = X(pi/2, pi), V = X_u + X_v and w = |V| = sqrt(2).
    # Its acceleration is -2 c, so it is normal to the sphere, and it has the required initial data.
    s = unit_sphere(); w = sqrt(num(2)); start = (:u => PI / 2, :v => PI)
    V = evaluate_at(differential(s, (1, 1)), start...).value; P = evaluate_at(s, start...).value
    @test V == (num(0), num(-1), num(-1)) && P == (num(-1), num(0), num(0))
    C = [P[i] * cos(w * t) + V[i] / w * sin(w * t) for i in 1:3]; γ = curve(C, :t => line)
    @test equivalent(speed(γ), w) && all(i -> DG.same(γ.problem.ctx, acceleration(γ).value[i], -2 * C[i]), 1:3)
    @test DG.same(γ.problem.ctx, sum(x^2 for x in C), num(1))
    @test all(i -> close_to(number(C[i], Dict(:t => big(0.0))), number(P[i])), 1:3)
    # The same curve in coordinates: u = acos(c_3), v = pi + atan(c_2/c_1). Compared numerically
    # with the equations, because acos and atan are no functions of the package.
    setprecision(BigFloat, 512) do
        r2 = sqrt(big(2)); f(z) = [acos(-sin(r2 * z) / r2), big(pi) + atan(sin(r2 * z) / r2, cos(r2 * z))]
        e = geodesic_equations(s); h = big(2.0)^-60
        for z in big.([0.1, 0.3, 0.55])
            x = f(z); d = (f(z + h) - f(z - h)) / 2h; dd = (f(z + h) - 2x + f(z - h)) / h^2
            env = Dict{Symbol,BigFloat}(zip(unknowns(e), [x; d]))
            @test all(i -> close_to(dd[i], number(rates(e)[i+2], env)), 1:2)
            # Without the factor two the mixed term is wrong.
            @test !close_to(dd[2], number(rates(e)[4], env) / 2; tolerance=1e-3)
        end
    end
end

@testset "G1 straight lines on the unrolled cylinder" begin
    s = unrolled(); given = (; constants=[:c, :d, :u0, :v0])
    z = geodesic_problem(s, (c / R, d), :u => u0, :v => v0; given...)
    r = check_solution(z, :u => u0 + c / R * t, :v => v0 + d * t)
    @test r.status === :verified && length(r.equations) == length(r.initial) == 4
    # Squared speed c^2 + d^2, X on the cylinder.
    path = Dict(:u => u0 + c / R * t, :v => v0 + d * t, :du => c / R, :dv => d); e = geodesic_equations(s)
    ctx = z.system.problem.ctx; put(x) = DG.substitute(x, path)
    @test DG.same(ctx, put(squared_speed(e)), c^2 + d^2)
    @test DG.same(ctx, put(coordinates(s)[1])^2 + put(coordinates(s)[2])^2, R^2)
    # A circle (d = 0), a line of the ruling (c = 0), and the constant point, which is no geodesic.
    @test check_solution(specialize(z, :d => 0), :u => u0 + c / R * t, :v => v0).status === :verified
    @test check_solution(specialize(z, :c => 0), :u => u0, :v => v0 + d * t).status === :verified
    rest = specialize(z, :c => 0, :d => 0)
    @test check_solution(rest, :u => u0, :v => v0).status === :verified
    @test occursin("no geodesic in the sense of do Carmo", shown(rest)) && occursin("only if the initial velocity (c/R, d) is not zero", shown(z))
    @test !occursin("note", shown(specialize(z, :c => 1)))
    # Another parameter: t^2 instead of t has the same trace and is refuted.
    @test check_solution(z, :u => u0 + c / R * t^2, :v => v0 + d * t^2).status === :refuted
end

@testset "G2 a line in oblique coordinates of the plane" begin
    z = geodesic_problem(sheared(), (b, d), :u => 0, :v => 0; constants=[:b, :d], assumptions=[Relation(b, :!=, 0)])
    @test [text(f) for f in rates(z)[3:4]] == ["0", "-2*a*du^2"]
    r = check_solution(z, :u => b * t, :v => d * t - a * b^2 * t^2)
    @test r.status === :verified
    # The embedded path is the line (b t, d t, 0) with squared speed b^2 + d^2.
    e = geodesic_equations(sheared()); path = Dict{Symbol,Ex}(r.functions); ctx = z.system.problem.ctx
    @test all(DG.same(ctx, DG.substitute(x, path), y) for (x, y) in zip(coordinates(sheared()), (b * t, d * t, num(0))))
    @test DG.same(ctx, DG.substitute(squared_speed(e), path), b^2 + d^2)
    # With Gamma = 0 one would get v = d t. The residual shows the missing term.
    wrong = check_solution(z, :u => b * t, :v => d * t)
    @test wrong.status === :refuted && DG.same(ctx, wrong.equations[4].value, 2 * a * b^2)
end

@testset "the seam of a cylinder" begin
    z = geodesic_problem(seam(), (1, 1), :u => 0, :v => 0)
    @test check_solution(z, :u => t, :v => t; on=closed_interval(0, PI)).status === :verified
    @test check_solution(z, :u => t, :v => t; on=open_interval(-PI / 4, 7PI / 4)).status === :verified
    r = check_solution(z, :u => t, :v => t; on=closed_interval(0, 2PI))
    @test r.status === :conditional && all(==(:zero), states(r))
    k_ = only(filter(w -> !(w.status in (:proved, :assumed)), r.conditions))
    @test k_.status === :contradicted && k_.witness == (:t => 2PI,)
    # The bound is the exact number 7 pi/4 and not a decimal.
    @test domain(seam())[1].hi == 7PI / 4 && domain(z)[2].hi == 7PI / 4
end

@testset "conditions of the connection become part of the domain" begin
    polar = surface([u * cos(v), u * sin(v), 0], :u => line, :v => line); e = geodesic_equations(polar)
    @test e.status === :conditional && text.(e.system.problem.joint) == ("u != 0",)
    # The line x = 1 in polar coordinates passes no point with u = 0. One through the origin starts nowhere.
    @test geodesic_problem(e, (0, 1), :u => 1, :v => 0).status === :valid_on_domain
    @test_throws ProblemError geodesic_problem(e, (1, 0), :u => 0, :v => 0)
    # A radial line reaches u = 0 at t = 1. The formula solves the equations on both sides of it.
    r = check_solution(geodesic_problem(e, (-1, 0), :u => 1, :v => 0), :u => 1 - t, :v => 0)
    @test r.status === :conditional && any(w -> w.status === :contradicted && w.witness == (:t => num(1),), r.conditions)
    @test check_solution(geodesic_problem(e, (-1, 0), :u => 1, :v => 0), :u => 1 - t, :v => 0; on=open_interval(-Inf, 1)).status === :verified
    # A condition on the constants alone becomes an assumption.
    s = surface([k * u, v, 0], :u => line, :v => line; constants=[:k]); e = geodesic_equations(s)
    @test e.status === :conditional && text.(e.system.problem.assumptions) == ("k != 0",) && isempty(e.system.problem.joint)
    # A map of rank one has no connection.
    err = try geodesic_equations(surface([u + v, u + v, 0], :u => line, :v => line)) catch w; w end
    @test err isa ProblemError && occursin("no Christoffel symbols", err.msg)
end

@testset "names and initial data" begin
    s = surface([t, v, t * v], :t => line, :v => line)
    err = try geodesic_equations(s) catch w; w end
    @test err isa ProblemError && occursin("parameter=:s", err.msg)
    e = geodesic_equations(s; parameter=:s, velocity=(:p, :q))
    @test unknowns(e) == (:t, :v, :p, :q) && parameter(e) == :s
    @test_throws ProblemError geodesic_equations(s; parameter=:s, velocity=(:t, :q))
    @test_throws ProblemError geodesic_equations(surface([u, v, k * u], :u => line, :v => line; constants=[:k]); velocity=(:k, :q))
    s = unit_sphere()
    @test_throws ProblemError geodesic_problem(s, (1, 1), :u => 0, :v => 1)              # the pole
    @test_throws ProblemError geodesic_problem(s, (1, 1), :u => 1, :v => 2PI)            # the seam
    @test_throws ProblemError geodesic_problem(s, (1, 1), :u => 4, :v => 1)
    @test_throws ProblemError geodesic_problem(s, (1, 1), :u => 1)
    @test_throws ProblemError geodesic_problem(s, (1, 1), :u => 1, :x => 1)
    @test_throws ProblemError geodesic_problem(s, (1, 1, 0), :u => 1, :v => 1)
    @test_throws ProblemError geodesic_problem(s, (1.5, 1), :u => 1, :v => 1)
    @test_throws ProblemError geodesic_problem(s, (x, 1), :u => 1, :v => 1)
    @test_throws ProblemError geodesic_problem(s, (1, 1), :u => 1.0, :v => 1)
    # The velocity can use the coordinates of the point, and the start of the parameter is free.
    z = geodesic_problem(s, (0, 1 / sin(u)), :u => PI / 2, :v => 1; start=3)
    @test (z.start, z.state[4]) == (num(3), 1 / sin(PI / 2)) && z.kind === :geodesic
    # The velocity keeps what it needs as it was written, also after another constant has its value.
    z = geodesic_problem(s, (1 / k - 1 / k, x), :u => PI / 2, :v => PI; constants=[:k, :x]); part = specialize(z, :x => 1)
    @test z.status === part.status === :conditional && text.(part.conditions) == ("k != 0",) && part.state[3:4] == (num(0), num(1))
    @test check_solution(part, :u => PI / 2, :v => PI + t; on=closed_interval(0, 1)).status === :conditional
    @test check_solution(specialize(part, :k => 3), :u => PI / 2, :v => PI + t; on=closed_interval(0, 1)).status === :verified
    @test_throws ProblemError specialize(part, :k => 0)
    # The start can depend on constants. The conditions then say what they must satisfy.
    z = geodesic_problem(s, (1, 0), :u => u0, :v => 1; constants=[:u0])
    @test z.status === :conditional && Set(text.(z.conditions)) == Set(("u0 > 0", "pi - u0 > 0", "sin(u0) != 0"))
    @test geodesic_problem(s, (1, 0), :u => u0, :v => 1; constants=[:u0], assumptions=[Relation(u0, :>, 0), Relation(u0, :<, PI)]).status === :valid_on_domain
end
