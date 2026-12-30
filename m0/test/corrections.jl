include("setup.jl")
# Regressions from the first independent review.
using M0Trial: Ctx, evaluate_float, sign_set, NEG
const HOLE_FILE = joinpath(@__DIR__, "..", "requests", "hole.toml")
const SPHERE_FILE = joinpath(@__DIR__, "..", "requests", "b2_sphere.toml")
text_of(x) = M0Trial.text(x)

@testset "replay: an equal formula must not add an exclusion" begin
    mktempdir() do dir
        file = joinpath(dir, "a.toml")
        function edited(archive, i, s)
            d = deepcopy(archive); d["response"]["quantities"][i]["value"] = s
            r = replay(save_archive(file, d))
            isempty(r.discrepancies) && length(r.rewritten) == 1 ? :accepted :
                isempty(r.rewritten) && only(r.discrepancies).path == "quantities[$i].value" ? only(r.discrepancies).note : error("unexpected")
        end
        h = run_request(HOLE_FILE)                    # curvature is 0 on (-1, 1) without 0
        @test contains(edited(h, 2, "0/(t - 1/4)"), "not known to be defined")
        for s in ("0*log(t)", "0*log(t^2 - 1/4)", "0*sqrt(t)", "0*sqrt(t^2 - 1/2)", "0*tan(2*t)", "0*(1/(t - 1/4))",
                  "0*(t - 1/4)^(-1)", "sqrt(t)^2 - t", "0*(1/0)", "0/(t - 1)*log(0)")
            @test contains(edited(h, 2, s), "not known to be defined")
        end
        @test contains(edited(h, 2, "0*z"), "undeclared name")
        @test contains(edited(h, 2, "0*("), "could not be compared")
        @test edited(h, 2, "t^2") == "equality is not proved"
        # Defined on the whole original domain: t != 0 is a condition, |t| < 1 is declared.
        for s in ("0/t", "0/t^2", "0*log(t + 2)", "0*log(t^2)", "0*log(1 - t^2)", "0*sqrt(t^2)", "0*sqrt(1 - t)", "0/(t - 1)", "t - t")
            @test edited(h, 2, s) === :accepted
        end
        b = run_request(SPHERE_FILE)                  # K = 1/R^2, R > 0, 0 < u < pi
        k = length(b["response"]["quantities"])
        for s in ("(1/R)^2", "1/sqrt(R^4)", "sin(u)/(R^2*sin(u))", "exp(0)/R^2")
            @test edited(b, k, s) === :accepted
        end
        for s in ("cos(u)/(R^2*cos(u))", "1/R^2 + 0*log(R - 1)", "1/R^2 + 0*sqrt(u - 1)")
            @test contains(edited(b, k, s), "not known to be defined")
        end
    end
end

@testset "point values are checked before substitution" begin
    k = curvature(curve([t, Z, Z], :t => line()))       # constant result 0
    bad = [num(1) / 0, sqrt(num(-1)), log(Z), log(num(-2)), Z^-1, 0 * (num(1) / 0), tan(PI / 2), 0 * sqrt(num(-1)), 1 / sin(PI)]
    for z in bad
        r = evaluate_at(k, :t => z)
        @test r.status === :invalid_point && r.value === nothing && contains(r.reason, "requires")
        s = only(sample(k, [z]))
        @test s.status === :invalid_point && ismissing(s.value) && s.exact === nothing
    end
    @test evaluate_at(k, :t => sqrt(num(2))).status === :valid
    @test_throws ProblemError evaluate_at(k, :t => var(:z))
    @test_throws ProblemError evaluate_at(k, :t => t)
    @test_throws ProblemError evaluate_at(k)
    @test_throws ProblemError evaluate_at(k, :t => 1, :t => 2)
    @test_throws ProblemError evaluate_at(k, :t => 1, :q => 2)
    @test_throws ProblemError evaluate_at(k, :t => 0.5)
    @test_throws ProblemError evaluate_at(k, Dict(:t => var(:z)))
    @test_throws ProblemError sample(k, [var(:z)])
    @test_throws ProblemError sample(k, [(1, 2)])
    @test_throws ProblemError sample(k, [1]; constants=(:t => 3,))
    # Undefined constants are found too, and an unknown sign does not certify a value.
    q = curvature(curve([t, a, Z], :t => line(); constants=[:a, :b]))
    @test evaluate_at(q, :t => 1, :a => num(1) / 0).status === :invalid_point
    @test evaluate_at(q, :t => 1 / a).status === :undecided
    @test evaluate_at(q, :t => sqrt(a)).status === :undecided
    @test evaluate_at(q, :t => 1 / a, :a => 0).status === :invalid_point
    @test evaluate_at(q, :t => 1 / a, :a => 2).status === :valid
    @test_throws ProblemError evaluate_at(q, :t => 1, :a => b, :b => 1)
    @test_throws ProblemError sample(q, [1]; constants=(:a => 1, :a => 2, :b => 1))
    @test_throws ProblemError sample(q, [1]; constants=(:a => 1,))
    # A constant fixed in the point is also fixed inside the coordinate: x = t at t = a = 2.
    @test evaluate_at(speed(curve([t^2, Z, Z], :t => line(); constants=[:a])), :t => a, :a => 2).value == num(4)
end
@testset "portable sampling" begin
    good = read(HOLE_FILE, String)
    mktempdir() do dir
        f = joinpath(dir, "r.toml")
        with(x) = (write(f, replace(good, "[\"1/4\"]" => x)); load_request(f))
        for s in ("1/0", "0*(1/0)", "sqrt(-1)", "log(0)")
            r = respond(with("[\"$s\"]"))["samples"][2]
            @test r["mask"] == ["valid", "valid", "undefined", "invalid_point", "valid", "outside_domain"]
            @test r["float64"][4] == "" && r["exact"][4] == "" && r["connected"] == [true, false, false, false, false]
        end
        for s in ("[\"z\"]", "[\"t\"]", "[\"1/4\", \"1/4\"]", "[]")
            @test_throws ProblemError with(s)
        end
        write(f, replace(good, "points = [" => "constants = { t = \"1\" }\npoints = ["))
        @test_throws ProblemError load_request(f)
    end
end
@testset "rank_at needs a complete, defined point" begin
    p = surface([u, v, u + v], :u => line(), :v => line(); constants=[:a])
    @test rank_at(p, :u => 0, :v => 0).exact === :rank_two
    @test_throws ProblemError rank_at(p, :u => 0)
    @test_throws ProblemError rank_at(p, :u => 0, :v => 0, :v => 1)
    @test_throws ProblemError rank_at(p, :u => 0, :v => 0, :q => 1)
    @test_throws ProblemError rank_at(p, :u => 0, :v => var(:z))
    @test_throws ProblemError rank_at(curve([t, Z, Z], :t => line()), :t => 0)
    for z in (num(1) / 0, 0 * (num(1) / 0), sqrt(num(-1)), log(Z))
        r = rank_at(p, :u => 0, :v => z, :a => 1; T=Float64)
        @test (r.membership, r.exact, r.numeric) == (:invalid_point, :undefined, :not_requested) && !isempty(r.reason)
    end
    @test rank_at(p, :u => 0, :v => 1 / a).exact === :undecided
    # Requirements of the chart that are open or fail do not certify a rank.
    q = surface([u, v, sqrt(a) * u], :u => line(), :v => line(); constants=[:a])
    @test rank_at(q, :u => 0, :v => 0).exact === :undecided
    @test rank_at(q, :u => 0, :v => 0, :a => -1).exact === :undefined
    @test rank_at(q, :u => 0, :v => 0, :a => 4).exact === :rank_two
    @test rank_at(surface([u, v, abs(u)], :u => line(), :v => line()), :u => 0, :v => 0).exact === :not_established
    @test rank_at(surface([u, v, num(1) / 0], :u => line(), :v => line()), :u => 0, :v => 0).exact === :undefined
end

@testset "roots at zeros of the radicand" begin
    k = curvature(curve([t, sqrt(Z), Z], :t => line()))
    @test k.value == Z && k.status === :valid_on_domain
    @test only(filter(c -> c.requirement.origin === :input, k.conditions)).status === :proved
    @test curvature(curve([t, 1 / sqrt(Z), Z], :t => line())).status === :undefined
    @test curvature(curve([t, log(Z), Z], :t => line())).status === :undefined

    q = speed(curve([t * sqrt(-a^2), t, Z], :t => line(); constants=[:a]))
    @test q.status === :conditional                       # real only at a = 0, where speed is 1
    @test evaluate_at(q, :t => 1, :a => 0).value == num(1)
    @test evaluate_at(q, :t => 1, :a => 1).status === :undefined
    # sqrt(a^2 (a - 1)) is 0 at a = 0, although sqrt(a - 1) is not real there.
    e = sqrt(a^2 * (a - 1))
    q = speed(curve([t, e * t, Z], :t => line(); constants=[:a]))
    @test evaluate_at(q, :t => 1, :a => 0).value == num(1)
    @test evaluate_at(q, :t => 1, :a => 1 // 2).status === :undefined
    @test evaluate_at(q, :t => 1, :a => 2).value |> text_of == "sqrt(5)"
    c = Ctx()
    @test !equivalent(c, e, abs(a) * sqrt(a - 1))         # different domains, so not merged
    @test equivalent(c, sqrt(-a^2)^2, -a^2)
    @test_throws UndefinedExpression M0Trial.normal(c, sqrt(num(-4)))
    # Extraction still happens where it is justified.
    @test equivalent(c, sqrt(a^2 * (1 + t^2)), abs(a) * sqrt(1 + t^2))
    @test equivalent(c, sqrt(a^3), abs(a) * sqrt(a)) && equivalent(c, sqrt(t / a^2), sqrt(t) / abs(a))
    s = curve([t, Z, Z], :t => line(); constants=[:a], assumptions=[Relation(a, :!=, 0)]).ctx
    @test equivalent(s, e, abs(a) * sqrt(a - 1))
end
@testset "simplified formulas stay defined where the original is" begin
    state = Ref(UInt64(9001))
    pick(n) = (state[] = state[] * 6364136223846793005 + 1442695040888963407; Int(state[] >> 33) % n + 1)
    function tree(n)
        n == 0 && return (t, a, b, num(pick(5) - 3))[pick(4)]
        k = pick(8)
        k <= 2 ? tree(n - 1) * tree(n - 1) : k == 3 ? tree(n - 1) + tree(n - 1) : k == 4 ? tree(n - 1) - tree(n - 1) :
        k == 5 ? tree(n - 1)^2 : k == 6 ? tree(n - 1) / tree(n - 1) : sqrt(tree(n - 1))
    end
    c = Ctx(); seen = 0; roots_at_zero = 0; bad = Any[]
    points = [Dict(:t => x, :a => y, :b => z) for x in (0, 1, -1), y in (0, 2), z in (0, -1)]
    # Every subterm must be finite. Plain floating point would return 0 for x/(1/0).
    function value(e, z)
        all(x -> value(x, z) !== nothing, e.args) || return nothing
        w = try evaluate_float(e, z, BigFloat) catch err
            err isa DomainError ? nothing : rethrow()
        end
        w !== nothing && isfinite(w) ? w : nothing
    end
    setprecision(BigFloat, 300) do
        for _ in 1:600
            e = tree(4)
            r = try M0Trial.simplify_ex(c, e) catch err
                err isa Union{UndefinedExpression,LimitError} ? nothing : rethrow()
            end
            for z in points
                w = value(e, z)
                w === nothing && continue
                seen += 1
                iszero(w) && contains(text_of(e), "sqrt") && (roots_at_zero += 1)
                n = r === nothing ? nothing : value(r, z)
                n !== nothing && isapprox(w, n; rtol=1e-60, atol=1e-60) || push!(bad, (e, r, z))
            end
        end
    end
    foreach(x -> println("not preserved: ", x), first(bad, 5))
    @test isempty(bad)
    @test seen > 1500 && roots_at_zero > 100
end

@testset "integral rational exponents from the backend" begin
    k = curvature(curve([t, sqrt(t), Z], :t => line()))
    @test evaluate_at(k, :t => 0).status === :not_established    # method limit, the point is in the domain
    @test evaluate_at(k, :t => -1).status === :undefined
    r = evaluate_at(k, :t => 1)                                  # y' = 1/2, y'' = -1/4: (1/4)/(5/4)^(3/2)
    @test r.status === :valid && equivalent(k.problem.ctx, r.value, 2 / (5 * sqrt(num(5))))
    # y = t^(3/2) at 1: y' = 3/2, y'' = 3/4, so (3/4)/(13/4)^(3/2) = 6/(13 sqrt 13). Third derivatives also pass.
    k = curvature(curve([t, sqrt(t)^3, Z], :t => open_interval(0, 9)))
    @test k.status === :valid_on_domain && equivalent(k.problem.ctx, evaluate_at(k, :t => 1).value, 6 / (13 * sqrt(num(13))))
    τ = torsion(curve([t, sqrt(t), t^2], :t => open_interval(0, 9)))
    # x'' = (0,-1/4,2), x''' = (0,3/8,0) at 1: x' x x'' = (3/2,-2,-1/4), triple -3/4, squared norm 101/16.
    @test evaluate_at(τ, :t => 1).value == num(12 // 101)
end

@testset "a problem cannot change after construction" begin
    parts = [t, Z, Z]; names = [:a]; facts = [Relation(a, :>, 0)]
    p = curve(parts, :t => line(); constants=names, assumptions=facts)
    k = curvature(p); before = text_of.(p.components)
    @test_throws MethodError p.components[2] = t^2
    @test_throws MethodError p.domain[1] = closed_interval(0, 1)
    @test_throws MethodError p.parameters[1] = :u
    @test_throws MethodError p.constants[1] = :u
    @test_throws MethodError p.assumptions[1] = Relation(a, :<, 0)
    @test_throws MethodError push!(p.joint, Relation(t, :<, 0))
    @test_throws ErrorException p.torsion = :C3
    @test_throws MethodError (t^2 + 1).args[1] = a
    @test_throws ErrorException (t^2).value = 3
    @test_throws MethodError k.conditions[1] = k.conditions[1]
    @test_throws MethodError empty!(k.conditions)
    # Changing the caller's own arrays afterwards has no effect.
    parts[2] = t^2; names[1] = :b; empty!(facts)
    @test text_of.(p.components) == before && p.constants == (:a,) && length(p.assumptions) == 1
    @test evaluate_at(curvature(p), :t => 0).value == Z
    @test evaluate_at(curvature(curve([t, t^2, Z], :t => line())), :t => 0).value == num(2)
    s = only(sample(k, [1]; constants=(:a => 1,)))
    @test_throws Exception s.point[:t] = num(5)
end
