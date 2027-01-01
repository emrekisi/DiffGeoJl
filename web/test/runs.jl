include("setup.jl")

# Numerical solutions for the worked examples: every output time, its status, the exit from a chart and the
# reported differences. Each row is compared with a closed form written by hand, evaluated at the exact time.
const ROWS = Ref(0)
"""
Compare the table of a run with `f`, which gives the state at a time as numbers with 256 bits. The first
`inside` rows are valid, and `after` lists the statuses of the others. Only rows that are valid or lie
at the exit have a state.
"""
function follows(r, unknowns, f, start, to, n; inside=n + 1, after=String[], tolerance=1e-8)
    t = the_table(r, "trajectory"); exact, seen, states = column(t, "t"), column(t, "status"), [column(t, y) for y in unknowns]; ROWS[] += length(exact)
    known = findall(in(("valid", "at_exit")), seen); @test length(exact) == n + 1 && seen == [fill("valid", inside); after] && all(k -> all(s -> (s[k] === nothing) == !(k in known), states), 1:n+1)
    setprecision(BigFloat, 256) do
        times = [at(x) for x in exact]; a, b = at(start), at(to); @test all(k -> abs(times[k+1] - (a + (b - a) * k / n)) < 1e-70, 0:n) && column(t, "t_float64") == Float64.(times)
        errors = [maximum(abs(s[k] - y) for (s, y) in zip(states, f(times[k]))) for k in known]; @test maximum(errors) < tolerance
    end
    @test r["results"]["run"]["counts"] == Data(s => count(==(s), seen) for s in unique(seen))
end
the_run(r) = r["results"]["run"]
only_run(name, changes...) = calculated(name, "quantities" => Any[], (haskey(preset(name), "components") ? ["figure" => nothing, "points" => Any[]] : [])..., changes...)

@testset "geodesic on a cylinder" begin
    line_(t) = (t, t, 1, 1); names_ = ("u", "v", "du", "dv")
    r = only_run("cylinder", "geodesic.run.to" => "pi", "geodesic.run.steps" => 16); follows(r, names_, line_, "0", "pi", 16)
    t = the_table(r, "trajectory"); @test the_run(r)["status"] == "completed" && maximum(abs.([column(t, "position_$k")[end] for k in ("x", "y", "z")] - [-2, 0, pi])) < 1e-9
    @test all(k -> abs(column(t, "squared_speed")[k] - 5) < 1e-9 && abs(column(t, "follow_1")[k]) < 1e-9, 1:17) && [column(t, "development_$k")[end] for k in ("x", "y", "z")] ≈ [2pi, pi, 0]
    # To 2 pi the solution leaves the chart at 7 pi/4, the time with the index 28. No later value is reported.
    r = only_run("cylinder"); follows(r, names_, line_, "0", "2*pi", 32; inside=28, after=["at_exit"; fill("not_reached", 4)])
    e = the_run(r)["event"]; @test the_run(r)["status"] == "chart_exit" && e["restriction"] == "u < 7*pi/4" && e["inside"]["t"] <= 7pi / 4 <= e["outside"]["t"] && e["outside"]["t"] - e["inside"]["t"] < 1e-6
    g = r["results"]["geodesic"]; @test g["squared_speed"]["initial"]["text"] == "5" && g["squared_speed"]["conserved"] == "proved" && agrees(replace(g["squared_speed"]["line"]["text"], "|gamma'|^2 = " => ""), (; du, dv) -> 4du^2 + dv^2, [(du=0.3, dv=2)])
    @test r["results"]["development"]["status"] == "proved" && only(r["results"]["checks"])["status"] == "verified" && isempty(get(r, "problems", []))
end

@testset "great circle and circle of latitude" begin
    r = only_run("great-circle", "geodesic.run.to" => "pi/(4*sqrt(2))", "geodesic.run.steps" => 16)
    # X(t) = cos(c t) X(0) + sin(c t)/c X'(0) with c = sqrt(2), X(0) = (-1, 0, 0) and X'(0) = (0, -1, -1)
    circle(t) = (c = sqrt(big(2)); (-cos(c * t), -sin(c * t) / c, -sin(c * t) / c)); follows(r, ("position_x", "position_y", "position_z"), circle, "0", "pi/(4*sqrt(2))", 16; tolerance=1e-10)
    @test maximum(abs.(column(the_table(r, "trajectory"), "follow_1") .- 1)) < 1e-10 && maximum(abs.(column(the_table(r, "trajectory"), "change_squared_speed"))) < 1e-10
    # A circle of latitude is no geodesic. The residual of the second equation is exact.
    k = only(only_run("latitude")["results"]["checks"]); bad = [e for e in [k["equations"]; k["initial"]] if e["status"] != "zero"]
    @test k["status"] == "refuted" && length(bad) == 1 && agrees(only(bad)["text"], (; t) -> -sqrt(big(3)) / 4, [(t=1,)])
end

@testset "straight line in curved coordinates" begin
    for (changes, a, b, d) in (([], 1, 1, 1 // 2), (["values" => Data("a" => "3", "b" => "2", "d" => "-1")], 3, 2, -1))
        r = calculated("oblique-plane", "figure" => nothing, changes...); follows(r, ("u", "v", "du", "dv"), t -> (b * t, d * t - a * b^2 * t^2, b, d - 2a * b^2 * t), "0", "1", 16)
        @test only(r["results"]["checks"])["status"] == "verified" && all(x -> abs(x - (b^2 + d^2)) < 1e-8, column(the_table(r, "trajectory"), "squared_speed")) && r["results"]["geodesic"]["squared_speed"]["initial"]["text"] == "b^2 + d^2"
        G = quantity(r, "christoffel"); @test agrees(entries(G)[5], (; a) -> 2a, [(a=3,)]) && count(!=("0"), entries(G)) == 1
        @test only(c for c in r["results"]["comparisons"] if c["kind"] == "difference")["names"] == ["$x − proposed function" for x in ("u", "v", "du", "dv")]
    end
end

@testset "linear equations and the oscillator" begin
    y(a, b, y0) = t -> (a == 0 ? y0 + b * t : -b / a + (y0 + b / a) * exp(a * t),)
    steps_ = Int[]
    for (a, b, y0, to, n, more) in (("-2", "1", "2", "3", 24, []), ("0", "1", "2", "3", 24, []), ("3", "-2", "-1", "1", 16, []), ("1/10^18", "1", "2", "1", 8, []), ("-1/10^18", "1", "2", "1", 8, []))
        r = only_run("linear", "values" => Data("a" => a, "b" => b, "y0" => y0), "run.to" => to, "run.steps" => n, "quantities" => Any["exact_solution"], more...)
        follows(r, ("y",), t -> setprecision(() -> y(at(a), at(b), at(y0))(t), BigFloat, 512), "0", to, n); c = only(r["results"]["comparisons"]); @test c["kind"] == "difference" && c["largest"][1] < 1e-8 && the_run(r)["status"] == "completed"
    end
    # Smaller tolerances need more steps, and each record keeps the settings and the course of its run.
    for tol in ("1e-6", "1e-8", "1e-10")
        r = only_run("linear", "run.abstol" => tol, "run.reltol" => tol); d = the_run(r)["diagnostics"]; push!(steps_, d["accepted"]); @test the_run(r)["settings"]["abstol"] == parse(Float64, tol) == d["abstol"] && length(the_table(r, "steps")["rows"]) == d["accepted"] + 1
    end
    @test issorted(steps_) && steps_[1] < steps_[3]
    r = only_run("oscillator"); follows(r, ("p", "q"), t -> (cos(t), -sin(t)), "0", "2*pi", 32)
    change = column(the_table(r, "trajectory"), "change_follow_1"); @test change[1] == 0 && 0 < maximum(abs, change) < 1e-8 && any(c -> c["kind"] == "change" && c["largest"] == [maximum(abs, change)], r["results"]["comparisons"])
end

@testset "all output times were compared" begin
    @test ROWS[] == 219                              # 202 of the worked examples and 17 of the second line in curved coordinates
end

@testset "runs that end early" begin
    # y' = y^2 has no solution at t = 1. The run does not claim one.
    r = only_run("blow-up"); u, t = the_run(r), the_table(r, "trajectory"); @test u["status"] == "failed" && occursin("The solution may end there", u["reason"]) && u["last"]["t"] < 1 && all(((x, s),) -> s != "valid" || x < 1, zip(column(t, "t_float64"), column(t, "status")))
    r = only_run("oscillator", "run.max_steps" => 5); u = the_run(r); @test u["status"] == "step_budget" && u["counts"]["valid"] < 33 && u["counts"]["not_reached"] > 0 && r["outcome"]["status"] == "finished"
    # The start may lie on a closed end, and a run may go backwards in time.
    r = only_run("oscillator", "run.to" => "-pi"); follows(r, ("p", "q"), t -> (cos(t), -sin(t)), "0", "-pi", 32)
end
