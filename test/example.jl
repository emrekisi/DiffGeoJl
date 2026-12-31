include("setup.jl")

"Printed output of a script, run in a module of its own."
function printed(path)
    mktemp() do file, io
        redirect_stdout(() -> Base.include(Module(:Example), path), io)
        flush(io)
        read(file, String)
    end
end

@testset "the example prints these statements, in this order" begin
    out = printed(joinpath(@__DIR__, "..", "examples", "curves.jl"))
    place = 1
    for line in (
            "speed = R*(1 + 3*u^2)   [valid_on_domain]", "curvature = 1/R   [valid_on_domain]",
            "arc coordinate from u = 1 to -1: -8   [valid]", "arc length from u = 1 to -1: 4*R   [valid]",
            "arc length from u = -1 to 1: 4*R   [valid]", "[explicit]", "|beta'(s)| = 1 [proved]", "speed = 1   [valid_on_domain]",
            "third derivative = (a*sin(t), -a*cos(t), 0)", "curvature = a/(a^2 + b^2)", "torsion = -b/(a^2 + b^2)",
            "T x N = B                       proved", "torsion = b/(a^2 + b^2)",
            "reversed   T = (0, -3/5, -4/5)", "curvature 3/25, torsion -4/25", "reflected  T = (0, 3/5, -4/5)", "curvature 3/25, torsion 4/25",
            "curvature = 6/25/(1 + t^2)^2", "torsion = -8/25/(1 + t^2)^2", "arc length from t = 2 to -1: 30   [valid]",
            "tangent   valid, (1, 0, 0)", "normal    undefined", "curvature valid, 0",
            "arc length from t = -1 to 1: -2/27*(8 - 13*sqrt(13))   [valid]", "not_available", "on (0, inf): implicit",
            "arc length from t = 0 to 1: no value   [undefined]", "arc length from t = 0 to 1/4: 1/4   [valid]", "t in (-inf, 1/3)",
            "integral of sqrt(1 + 9*xi^4) for xi from 0 to 1   [valid]", "lower = 1.54786565468", "upper = 1.54786565468",
            "[implicit]", "t = 2   [exact]", "[enclosed]", "valid, (-2, 12, 56/3)")
        r = findnext(line, out, place)
        @test r !== nothing
        r === nothing ? println("missing: ", line) : (place = last(r) + 1)
    end
end
