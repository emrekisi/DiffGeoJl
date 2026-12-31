include("setup.jl")

# Curves of many kinds, checked in three independent ways.

@testset "agreement with the unchanged M0 formulas" begin
    curves = Any[
        ([t - sin(t), 1 - cos(t), 0], open_interval(0, 2PI)), ([2cos(t), sin(t), t], line), ([t, t^2 / 3, t^3 / 7], line),
        ([exp(t), exp(-t), t], line), ([t, log(t), sqrt(t)], open_interval(0, Inf)), ([t * cos(t), t * sin(t), t], line),
        ([cos(t)^3, sin(t)^3, cos(2t)], open_interval(0, PI / 2)), ([1 + cos(t), sin(t), 2sin(t / 2)], line),
        ([1 / (1 + t^2), t / (1 + t^2), t], line), ([t, abs(t), t^2], open_interval(0, Inf))]
    for (xs, i) in curves, convention in (:DoCarmo2016, :C3)
        c = curve(xs, :t => i; torsion=convention)
        raw = M0.curve(xs, :t => i; torsion=convention)                      # its own derivatives, not simplified
        for (mine, other) in ((speed(c), M0.speed(raw)), (curvature(c), M0.curvature(raw)), (torsion(c), M0.torsion(raw)))
            @test mine.value === nothing ? other.value === nothing : equivalent(mine, other.value)
        end
    end
end

@testset "agreement with finite differences" begin
    for (c, points) in (
            (curve([t, t^2, t^3], :t => line), (-1, 1 // 3, 2)),
            (curve([2cos(t), sin(t), t], :t => line), (0, 1 // 2, 3)),
            (curve([exp(t) * cos(t), exp(t) * sin(t), exp(t)], :t => line), (-1, 1)),
            (curve([t - sin(t), 1 - cos(t)], :t => open_interval(0, 2PI)), (1, PI)),
            (curve([sqrt(num(3)) * t, cos(t), sin(2t)], :t => line), (1 // 5, 2)),
            (curve([log(t), sqrt(t), 1 / t], :t => open_interval(0, Inf)), (1 // 2, 3)),
            (curve([1 + cos(t), sin(t), 2sin(t / 2)], :t => line), (1, -2)),
            (curve([t, tan(t), t * exp(-t)], :t => open_interval(-1, 1)), (1 // 4, -1 // 2)))
        @test all(x -> agrees(c, x), points)
    end
    helix = curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b])
    @test agrees(helix, 1; constants=(:a => 3, :b => -4)) && agrees(helix, 2; constants=(:a => -1, :b => 2))
end

@testset "frame identities" begin
    curves = Any[[t, t^2, t^3], [2cos(t), sin(t)], [exp(t), exp(-t), t], [1 + cos(t), sin(t), 2sin(t / 2)],
                 [t * cos(t), t * sin(t), t], [t, t^3], [cos(t), sin(t), sin(2t)]]
    @test all(all_proved(frame_identities(frenet_frame(curve(xs, :t => line)))) for xs in curves)
end
