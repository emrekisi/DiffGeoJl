include("setup.jl")

@testset "two and three coordinates" begin
    c = curve([t, t^2], :t => line)
    @test (c.dimension, length(coordinates(c)), parameter(c)) == (2, 2, :t)
    @test c.problem.components[3] == num(0)
    @test curve([t, t^2, 0], :t => line).dimension == 3
    @test curve((t, t^2), :t => line) == c
    @test curve([t, t^2, 0], :t => line) != c            # the statement records what was written
    @test hash(curve([t, t^2], :t => line)) == hash(c)
    @test occursin("Plane curve (t, t^2), t in (-inf, inf)", string(c))
    for wrong in ([t], [t, t, t, t])
        @test_throws ProblemError curve(wrong, :t => line)
    end
end

@testset "input is exact" begin
    @test_throws ProblemError curve([0.5 * t, t], :t => line)
    @test_throws ProblemError curve([t, 1.0], :t => line)
    @test_throws ProblemError curve([t, t], :t => closed_interval(0, 0.5))
    @test_throws ProblemError curve([t, a], :t => line)                       # undeclared name
    @test_throws ProblemError curve([t, t], :t => closed_interval(1, 0))      # empty interval
    @test_throws ProblemError curve([t, t], :t => line; constants=[:t])
    c = curve([t, t^2], :t => line)
    @test_throws ProblemError evaluate_at(c, :t => 0.5)
    @test_throws ProblemError evaluate_at(speed(c), :t => 0.5)
    @test_throws ProblemError arc_length(c, 0, 0.5)
    @test_throws ProblemError arc_coordinate(c, 0.5)
    @test_throws ProblemError evaluate_at(c)
    @test_throws ProblemError evaluate_at(c, :x => 1)
end

@testset "statements of the M0 prototype" begin
    p = M0.curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
    @test equivalent(curvature(Curve(p)), a / (a^2 + b^2))
    @test Curve(p).dimension == 3
    @test_throws ProblemError Curve(M0.surface([t, u, 0], :t => line, :u => line))
    @test_throws ProblemError Curve(p, 2)                                     # not in the plane z = 0
    r = M0.load_request(joinpath(pkgdir(DiffGeoJl), "m0", "requests", "hole.toml"))
    @test Curve(r.problem) isa Curve
end

@testset "position" begin
    c = curve([t / t, a * t^2], :t => line; constants=[:a])
    @test evaluate_at(c, :t => 2, :a => 3).value == (num(1), num(12))
    @test evaluate_at(c, :t => 2).value == (num(1), 4 * a)
    @test evaluate_at(c, :t => 0).status === :undefined                      # t/t is not replaced by 1
    @test evaluate_at(c, :t => num(1) / 0).status === :invalid_point
    @test evaluate_at(curve([t, t], :t => open_interval(0, 1)), :t => 1).status === :outside_domain
end

@testset "constants" begin
    c = curve([a * cos(t), b * sin(t)], :t => closed_interval(0, a); constants=[:a, :b],
        assumptions=[Relation(a, :>, 0), Relation(a, :>, b)])
    d = specialize(c, :a => 2)
    @test d.problem.constants == (:b,)
    @test domain(d).hi == num(2)
    @test text.(d.problem.assumptions) == ("2 > b",)                         # a true numerical relation is dropped
    @test specialize(d, :b => 1) == specialize(c, :a => 2, :b => 1)
    @test specialize(c) == c
    @test_throws ProblemError specialize(c, :a => -1)                        # violates a > 0
    @test_throws ProblemError specialize(c, :a => 1, :b => 1)                # violates a > b
    @test_throws ProblemError specialize(c, :c => 1)
    @test_throws ProblemError specialize(c, :a => 1, :a => 2)
    @test_throws ProblemError specialize(c, :a => num(1) / 0)
    @test_throws ProblemError specialize(c, :a => t)
    @test_throws ProblemError specialize(c, :a => 0.5)
end

@testset "restricted domains" begin
    c = curve([t, t^2], :t => open_interval(0, 4))
    @test domain(restrict(c, closed_interval(1, 2))) == closed_interval(1, 2)
    @test domain(restrict(c, open_interval(0, 4))) == open_interval(0, 4)
    @test_throws ProblemError restrict(c, closed_interval(0, 1))             # 0 is excluded
    @test_throws ProblemError restrict(c, open_interval(-1, 1))
    @test_throws ProblemError restrict(c, real_line())
    @test_throws ProblemError restrict(c, open_interval(1, 5))
    d = curve([t, t^2], :t => closed_interval(0, a); constants=[:a], assumptions=[Relation(a, :>, 1)])
    @test domain(restrict(d, closed_interval(0, 1))) == closed_interval(0, 1)
    @test_throws ProblemError restrict(d, closed_interval(0, 2))             # 2 <= a is not known
end

@testset "reflection of the ambient space" begin
    c = curve([t, t^2, t^3], :t => line)
    @test reflect(c, 3).problem.components == (t, t^2, -(t^3))
    @test_throws ProblemError reflect(c, 4)
    @test_throws ProblemError reflect(curve([t, t^2], :t => line), 3)
end
