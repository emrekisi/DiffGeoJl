include("setup.jl")
P(s) = parse_expression(s)

@testset "trees are captured as written" begin
    @test t / t != num(1) && M0Trial.text(t / t) == "t/t"
    @test (t / t).head === :/
    @test t^-1 == P("t^(-1)") && M0Trial.input_conditions(t^-1)[1].expr == t
    @test P("-t^2") == -(t^2) && P("-a*t") == -a * t && P("a - b - t") == a - b - t
    @test P("a/b*t") == a / b * t && P("1/2*t") == 1 // 2 * t && P("-2*t") == -2t
    @test P("0.1") == num(1 // 10) && P("7*pi/4") == 7PI / 4
    @test P("7*pi/4") != P("5.497787143782138")
end
@testset "printing round trip" begin
    for e in (a - (b - t), -(a + b), (-a)^2, -(-a), a * (-b), a / (b / t), (a / b) / t, (num(1 // 2))^3,
              num(-1 // 2) * a, a - num(-3), sqrt(a^2 + b^2) / abs(a), (a * b)^(-2), a + (-b) * t, 2 * (1 // 3 * t), -(a * b), -(a^2))
        @test P(M0Trial.text(e)) == e
    end
end
@testset "rejected text" begin
    for s in ("", "t +", "(t", "t)", "2t", "t t", "t^t", "t^2^3", "t^-1", "foo(t)", "sin", "sin t", "1.", "1e5", "t;t", "t=1",
              "run(`x`)", "\$(t)", "@show", "Base.exit()", "t[1]", "\"t\"", "t\n+1", "é", "eval(t)", "include(t)")
        @test_throws ParseError P(s)
    end
    @test_throws ParseError parse_relation("a = b")
    @test_throws ParseError parse_relation("a < b < t")
    @test parse_relation("x^2 + y^2 < R^2") == Relation(x^2 + y^2, :<, R^2)
end
@testset "limits" begin
    nest(n) = foldl((s, _) -> "sin($s)", 1:n; init="t")
    @test M0Trial.depth(P(nest(23))) == 24                       # deepest accepted expression
    @test_throws LimitError P(nest(24))
    @test_throws LimitError P("("^3000 * "t" * ")"^3000)
    @test_throws LimitError P("("^500 * "t" * ")"^500)
    @test_throws LimitError P("-"^500 * "t")
    @test_throws LimitError P(join(fill("t", 40), "+"))           # left-nested tree is too deep
    @test_throws LimitError P("t^33")
    @test_throws LimitError P("t^99999999999999999999999")
    @test_throws LimitError P("9"^81)
    @test_throws LimitError P("a"^25)
    @test_throws LimitError curve([foldl((s, _) -> sin(s), 1:24; init=t), Z, Z], :t => line())   # same limit natively
    mktempdir() do dir
        f = joinpath(dir, "big.toml"); write(f, "# " * "x"^70_000)
        @test_throws LimitError load_request(f)
    end
end
@testset "deepest accepted expression is computed" begin
    e = foldl((s, _) -> sin(s), 1:23; init=t)
    k = speed(curve([t, e, Z], :t => line()))
    @test k.status === :valid_on_domain
    @test evaluate_at(k, :t => 0).value |> M0Trial.text == "sqrt(2)"      # every factor cos(0) = 1
    # The normal form is too large here. The exact formula is kept and says so.
    @test startswith(k.reason, "formula left unsimplified")
    k = curvature(curve([t, e, Z], :t => line()))
    @test evaluate_at(k, :t => 0).value == Z                              # inflection at 0 by symmetry
    @test only(k.conditions).status === :proved                           # 1 + (...)^2 > 0 needs no expansion
end
@testset "invalid problems" begin
    c = [t, t^2, Z]; I = open_interval(0, 1)
    @test_throws ProblemError curve([t, a, Z], :t => I)                       # undeclared name
    @test_throws ProblemError curve([t, t], :t => I)
    @test_throws ProblemError curve(c, :t => open_interval(1, 0))
    @test_throws ProblemError curve(c, :t => open_interval(1, 1))
    @test_throws ProblemError curve(c, :t => open_interval(0, a); constants=[:a])     # order undecided
    @test curve(c, :t => open_interval(0, a); constants=[:a], assumptions=[Relation(a, :>, 0)]) isa Problem
    @test_throws ProblemError curve(c, :t => open_interval(0, t))
    @test_throws ProblemError curve(c, :t => I; constants=[:t])
    @test_throws ProblemError curve(c, :t => I; constants=[:pi])
    @test_throws ProblemError curve(c, :t => I; constants=[:a], assumptions=[Relation(a, :>, 0), Relation(a, :<, 0)])
    @test_throws ProblemError curve(c, :t => I; constants=[:a], assumptions=[Relation(a, :>, 2), Relation(a, :<, 1)])
    @test_throws ProblemError curve(c, :t => I; assumptions=[Relation(num(1), :<, 0)])
    @test_throws ProblemError curve(c, :t => open_interval(num(1) / 0, 2))
    @test_throws ProblemError curve(c, :t => I; torsion=:other)
    @test_throws ProblemError 0.5 * t                                         # inexact constant
    @test_throws ProblemError Ex(M0Trial.Symbolics.variable(:t))              # provenance already lost
    @test_throws ProblemError gaussian_curvature(curve(c, :t => I))
    k = curvature(curve([t, num(1) / 0, Z], :t => I))
    @test k.status === :undefined
    @test curvature(curve([t, t / (t - t), Z], :t => I)).status === :undefined
end
@testset "invalid request files" begin
    good = read(joinpath(@__DIR__, "..", "requests", "hole.toml"), String)
    mktempdir() do dir
        f = joinpath(dir, "r.toml")
        reads(s) = (write(f, s); load_request(f))
        @test reads(good).problem == hole()
        swap(x, y) = (@assert occursin(x, good); replace(good, x => y))
        @test_throws ParseError reads("components = [")
        @test_throws ParseError reads(good * "\ntitle = \"twice\"\n[sampling]\n")
        @test_throws ProblemError reads(swap("diffgeojl-m0/1", "diffgeojl-m0/9"))
        @test_throws ProblemError reads(swap("title =", "code ="))
        @test_throws ProblemError reads(swap("\"torsion\"]", "\"exit\"]"))
        @test_throws ProblemError reads(swap("lower_open = true", "lower_open = \"yes\""))
        @test_throws ProblemError reads(swap("lower_open = true\n", ""))      # end-point type is never guessed
        @test_throws ProblemError reads(swap("lower = \"-1\"", "lower = -1.0"))
        @test_throws ProblemError reads(swap("\"t/t\"", "\"s/s\""))
    end
end
@testset "no dynamic evaluation in the reader" begin
    for f in ("parser.jl", "archive.jl")
        src = read(joinpath(@__DIR__, "..", "src", f), String)
        @test !occursin(r"Meta\.|include_string|\beval\(|@eval|Core\.eval|\brun\(", src)
    end
end
