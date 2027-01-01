include("setup.jl")
using DiffGeoJl: PI

# The exact results of the calculator for the three worked examples of the guides and for changed versions of
# them. The expected values are closed forms written by hand here. They are compared as numbers with 256 bits,
# so the way in which the calculator writes a formula does not matter.
const UV = [(u=0.37, v=1.1), (u=1.9, v=-0.83), (u=2.71, v=4.4)]
const RUV = [(; R, x...) for R in (1, 2.5) for x in UV]
"Do all entries of a result agree with the functions `fs`?"
fits(r, id, places, fs...) = (xs = entries(quantity(r, id)); length(xs) == length(fs) && all(agrees(x, f, places) for (x, f) in zip(xs, fs)))
status(r, id) = quantity(r, id)["status"]
exact_at(r, label, id) = at_point(r, label, id)["text"]
numbers_at(r, label, id) = Float64.(at_point(r, label, id)["numbers"])

@testset "sphere of radius R" begin
    ordered, reversed = calculated("sphere"), calculated("sphere", "normal" => "reversed", "values.R" => "3")
    for (r, s, R0) in ((ordered, 1, 2), (reversed, -1, 3))
        @test all(q -> q["status"] in ("valid_on_domain", "proved"), r["results"]["quantities"]) && !haskey(r, "problems") && r["outcome"]["status"] == "finished"
        @test fits(r, "metric", RUV, (; R, u, v) -> R^2, (; R, u, v) -> 0, (; R, u, v) -> 0, (; R, u, v) -> R^2 * sin(u)^2) && fits(r, "metric_determinant", RUV, (; R, u, v) -> R^4 * sin(u)^2)
        @test fits(r, "second_form", RUV, (; R, u, v) -> -s * R, (; R, u, v) -> 0, (; R, u, v) -> 0, (; R, u, v) -> -s * R * sin(u)^2) && fits(r, "shape_operator", RUV, (; R, u, v) -> -s / R, (; R, u, v) -> 0, (; R, u, v) -> 0, (; R, u, v) -> -s / R)
        @test fits(r, "gaussian_curvature", RUV, (; R, u, v) -> 1 / R^2) && fits(r, "metric_curvature", RUV, (; R, u, v) -> 1 / R^2) && fits(r, "mean_curvature", RUV, (; R, u, v) -> -s / R)
        @test fits(r, "unit_normal", RUV, (; R, u, v) -> s * sin(u) * cos(v), (; R, u, v) -> s * sin(u) * sin(v), (; R, u, v) -> s * cos(u))
        @test fits(r, "mean_curvature_vector", RUV, (; R, u, v) -> -sin(u) * cos(v) / R, (; R, u, v) -> -sin(u) * sin(v) / R, (; R, u, v) -> -cos(u) / R)                         # does not depend on the normal
        o = (; R, u, v) -> 0; @test fits(r, "christoffel", RUV, o, o, o, (; R, u, v) -> -sin(u) * cos(u), o, (; R, u, v) -> cot(u), (; R, u, v) -> cot(u), o)
        k = quantity(r, "principal_curvatures"); @test k["multiplicity"] == "repeated" && k["eigenspaces"] == [2] && any(l -> occursin("Every tangent direction is principal", l["text"]), k["lines"]) && !any(l -> startswith(l["text"], "w1"), k["lines"])
        # The point (pi/2, pi), once with the symbol R and once with its number.
        @test exact_at(r, "P1", "position") == "(-R, 0, 0)" && exact_at(r, "P1", "unit_normal") == "($(-s), 0, 0)" && exact_at(r, "P1", "mean_curvature_vector") == "(1/R, 0, 0)" && exact_at(r, "P1", "gaussian_curvature") == "1/R^2"
        @test numbers_at(r, "P1", "position") == [-R0, 0, 0] && numbers_at(r, "P1", "unit_normal") == [-s, 0, 0] && numbers_at(r, "P1", "mean_curvature_vector") == [1 / R0, 0, 0] && numbers_at(r, "P1", "gaussian_curvature") == [1 / R0^2] && numbers_at(r, "P1", "mean_curvature") == [-s / R0]
        @test only(at_point(r, "P1", "principal_curvatures")["eigenspaces"])["dimension"] == 2
        # The pole does not belong to the open domain. The formulas say nothing there, and the rank is smaller.
        p = only(p for p in r["results"]["points"] if p["label"] == "P3"); @test p["status"] == "outside_domain" && p["rank"]["exact"] == "rank_deficient" && all(v -> !haskey(v, "text"), p["values"])
        i = r["interpretation"]; @test i["conventions"][1] == "Unit N along $(s == 1 ? "X_u x X_v" : "X_v x X_u (reversed)"). It says nothing about an inner or outer side."
        @test only(h["text"] for h in i["hypotheses"]) == "R > 0" && only(i["constants"])["value"] == "$R0"
    end
    # Without the interval of the colatitude the sign of sin(u) is open, and the poles belong to the domain.
    r = calculated("sphere", "domain.0.lower" => "-inf", "domain.0.upper" => "inf", "figure" => nothing, "points" => Any[], "quantities" => Any["area_density", "gaussian_curvature"])
    @test fits(r, "area_density", [(R=2, u=-0.4, v=1), (R=2, u=4.1, v=1), (R=1.5, u=1, v=0)], (; R, u, v) -> R^2 * abs(sin(u)))
    for id in ("area_density", "gaussian_curvature"); q = quantity(r, id); @test q["status"] == "conditional" && any(c -> c["text"] == "sin(u) != 0" && c["status"] == "contradicted" && c["witness"] == ["u = 0"], q["conditions"]); end
end

@testset "sphere as a graph" begin
    r = calculated("sphere-graph"); at_(l) = only(p for p in r["results"]["points"] if p["label"] == l)
    places = [(R=2, x=0.3, y=-0.9), (R=3, x=1.7, y=2)]; @test fits(r, "gaussian_curvature", places, (; R, x, y) -> 1 / R^2) && fits(r, "mean_curvature", places, (; R, x, y) -> -1 / R)
    @test status(r, "gaussian_curvature") == "valid_on_domain" && [at_("P$k")["status"] for k in 1:3] == ["valid", "outside_domain", "outside_domain"]
    # The square of the figure is larger than the disk. Samples outside of it have a status and no value.
    t = the_table(r, "samples"); inside = [x^2 + y^2 < 4 for (x, y) in zip(column(t, "x_float64"), column(t, "y_float64"))]
    @test length(inside) == 49^2 && column(t, "position_status") == [b ? "valid" : "outside_domain" for b in inside] && [z !== nothing for z in column(t, "position_z")] == inside && [k !== nothing for k in column(t, "K")] == inside
    # Without the assumption the condition is open and can be assumed.
    r = calculated("sphere-graph", "joint" => Any[], "figure" => nothing, "points" => Any[]); open_ = [c for c in r["interpretation"]["inferred"] if haskey(c, "assume")]
    @test status(r, "gaussian_curvature") == "conditional" && !isempty(open_) && all(c -> c["assume"]["field"] == "joint", open_)
end

@testset "saddle" begin
    places = UV; w(u, v) = 1 + 4u^2 + 4v^2
    for (r, s) in ((calculated("saddle", "figure" => nothing), 1), (calculated("saddle", "figure" => nothing, "normal" => "reversed"), -1))
        @test fits(r, "gaussian_curvature", places, (; u, v) -> -4 / w(u, v)^2) && fits(r, "metric_curvature", places, (; u, v) -> -4 / w(u, v)^2) && fits(r, "mean_curvature", places, (; u, v) -> s * (4u^2 - 4v^2) / w(u, v)^(3 // 2)) && fits(r, "area_density", places, (; u, v) -> sqrt(w(u, v)))
        @test fits(r, "unit_normal", places, (; u, v) -> 2s * u / sqrt(w(u, v)), (; u, v) -> -2s * v / sqrt(w(u, v)), (; u, v) -> s / sqrt(w(u, v)))
        for (label, sign_) in (("P2", 1), ("P3", -1))
            @test exact_at(r, label, "gaussian_curvature") == "-4/25" && agrees(exact_at(r, label, "mean_curvature"), () -> s * sign_ * 4 / BigFloat(5)^(3 // 2), [(;)])
        end
        @test exact_at(r, "P1", "gaussian_curvature") == "-4" && at_point(r, "P1", "principal_curvatures")["text"] == "k1 = 2, k2 = -2"
        k = [at("$(e["value"])"; u=0.3, v=0.8) for e in quantity(r, "principal_curvatures")["entries"][1:2]]; @test abs(k[1] * k[2] + 4 / big(w(0.3, 0.8))^2) < 1e-15 && k[1] > k[2]
    end
end

@testset "names of parameters" begin
    named(a, b, xs, more...) = calculated("saddle", "parameters" => Any[a, b], "domain.0.parameter" => a, "domain.1.parameter" => b, "components" => xs, more...); ids(r) = [q["id"] for q in r["results"]["quantities"]]
    # With the parameters u and uu, X_uu would stand for the first derivative in uu and for the second one in u.
    r = named("u", "uu", Any["u^2*uu", "u*uu^2", "u + uu"], "quantities" => Any["partial_derivatives"], "figure" => nothing, "points" => Any[Any["1", "-1"]]); places = [(u=0.3, uu=-1.7), (u=2, uu=0.4)]; zero_, one_ = (; u, uu) -> 0, (; u, uu) -> 1
    derivatives = ["X_u" => ((; u, uu) -> 2u * uu, (; u, uu) -> uu^2, one_), "X_uu" => ((; u, uu) -> u^2, (; u, uu) -> 2u * uu, one_), "X_u_u" => ((; u, uu) -> 2uu, zero_, zero_), "X_u_uu" => ((; u, uu) -> 2u, (; u, uu) -> 2uu, zero_), "X_uu_uu" => (zero_, (; u, uu) -> 2u, zero_)]
    @test ids(r) == first.(derivatives) && all(((id, fs),) -> fits(r, id, places, fs...) && numbers_at(r, "P1", id) == [f(; u=1, uu=-1) for f in fs], derivatives) && allunique(only(quantity(r, id)["lines"])["latex"] for id in ids(r))
    @test ids(calculated("saddle", "quantities" => Any["partial_derivatives"], "figure" => nothing)) == ["X_u", "X_v", "X_uu", "X_uv", "X_vv"]
    # Parameters named like the two curvatures. Their columns come first, and the columns of the curvatures get a number.
    r = named("K", "H", Any["K", "H", "K^2 - H^2"], "figure.nodes" => Any[5, 4]); t = the_table(r, "samples"); w(u, v) = 1 + 4u^2 + 4v^2; nodes = zip(column(t, "K_float64"), column(t, "H_float64"))
    @test [c["id"] for c in t["columns"]][1:4] == ["K", "H", "K_float64", "H_float64"] && length(nodes) == 20 && column(t, "K_2") ≈ [-4 / w(u, v)^2 for (u, v) in nodes] && column(t, "H_2") ≈ [4(v^2 - u^2) / w(u, v)^1.5 for (u, v) in nodes]
end

@testset "helix" begin
    T = [(t=0.3,), (t=2.2,), (t=5.9,)]
    for (torsion_, sign_) in (("C3", 1), ("DoCarmo2016", -1)), (a, h, changes) in ((2, 1, []), (3, -2, ["components" => Any["3*cos(t)", "3*sin(t)", "-2*t"]]))
        r = calculated("helix", "torsion" => torsion_, "figure" => nothing, changes...); c2 = a^2 + h^2
        @test all(q -> q["status"] in ("valid_on_domain", "proved", "valid"), r["results"]["quantities"]) && fits(r, "speed", T, (; t) -> sqrt(big(c2))) && entries(quantity(r, "curvature")) == ["$a/$c2"] && entries(quantity(r, "torsion")) == [E.text(M0.num(sign_ * h // c2))]
        @test fits(r, "tangent", T, (; t) -> -a * sin(t) / sqrt(big(c2)), (; t) -> a * cos(t) / sqrt(big(c2)), (; t) -> h / sqrt(big(c2))) && fits(r, "principal_normal", T, (; t) -> -cos(t), (; t) -> -sin(t), (; t) -> 0)
        @test fits(r, "arc_coordinate", T, (; t) -> sqrt(big(c2)) * t) && fits(r, "arc_length", [(;)], () -> 2BigFloat(pi) * sqrt(big(c2))) && exact_at(r, "P2", "position") == "(-$a, 0, $(h == 1 ? "pi" : "-2*pi"))"
        @test r["interpretation"]["conventions"] == [torsion_ == "C3" ? "Torsion with dB/ds = -tau N (convention C3)." : "Torsion with dB/ds = tau N (do Carmo 2016, section 1-5)."]
    end
end

@testset "exact solutions" begin
    y(; a, b, y0, t) = a == 0 ? y0 + b * t : -b / a + (y0 + b / a) * exp(a * t)
    r = calculated("linear", "run" => nothing); s = r["results"]["exact_solution"]; @test s["status"] == "verified" && length(s["branches"]) == 2
    cases = Dict(b["case"] => b["value"] for b in s["branches"]); T = [(a=-2, b=1, y0=2, t=0.7), (a=0.5, b=-3, y0=1, t=-1.1)]
    @test agrees(cases["a != 0"], y, T) && agrees(cases["a = 0"], y, [(; x..., a=0) for x in T]) && all(b -> b["check"]["status"] == "verified", s["branches"])
    for (a, b, y0) in (("-2", "1", "2"), ("0", "1", "2"), ("3", "-2", "-1"), ("1/10^18", "1", "2"), ("-1/10^18", "1", "2"))
        r = calculated("linear", "run" => nothing, "rates.0" => "($a)*y + ($b)", "initial" => Any["0", y0], "constants" => Any[], "values" => Data()); branch = only(r["results"]["exact_solution"]["branches"])
        @test branch["check"]["status"] == "verified" && agrees(branch["value"], (; t) -> setprecision(() -> y(; a=at(a), b=at(b), y0=at(y0), t), BigFloat, 512), [(t=0.4,), (t=2,)]; tolerance=1e-50)
    end
    # Proposed functions: right, wrong, and right only on a part of the line.
    check(name, changes...) = only(calculated(name, "run" => nothing, changes...)["results"]["checks"])
    @test check("oscillator")["status"] == "verified" && check("oscillator", "proposed" => Any["cos(t)", "sin(t)"])["status"] == "refuted" && check("oscillator", "proposed" => Any["sin(t)", "cos(t)"])["status"] == "refuted"
    @test check("blow-up")["status"] == "verified" && check("blow-up", "proposed_on" => Data("lower" => "0", "upper" => "2"))["status"] != "verified"
end

@testset "small and removed things" begin
    # t^3/t is t^2 except at 0, where it has no value. The hole does not depend on the nodes.
    for n in (4, 5), f in ("t/t", "((t - 1/8)^2)/((t - 1/8)^2)")
        hole = f == "t/t" ? 0.0 : 0.125; r = calculated("removed-point", "components" => Any["t", f], "figure.nodes" => Any[n], "arc" => nothing, "points" => Any[Any["0"], Any["1/8"]])
        t = the_table(r, "samples"); xs = column(t, "t_float64"); @test xs == range(-0.75, 0.75; length=n) && column(t, "position_status") == [x == hole ? "undefined" : "valid" for x in xs] && column(t, "position_y") == [x == hole ? nothing : 1.0 for x in xs]
        @test [p["status"] for p in r["results"]["points"]] == (f == "t/t" ? ["undefined", "valid"] : ["valid", "undefined"]) && any(c -> c["status"] == "contradicted", r["interpretation"]["inferred"])
        X = first(first(first(r["figures"])["record"]["grids"])["quantities"])
        @test X["status"] == [join(x == hole ? "u" : "v" for x in xs)] && X["links"] == [n == 4 ? "+x+" : f == "t/t" ? "+xx+" : "++x+"]          # the edge over the hole is not drawn, also where no node shows it
    end
    # The chart (u + v, eps v, 0). Its exact rank is two for every eps > 0, however small.
    for (eps, exact, warned) in (("1/10^18", "rank_two", true), ("1/10^9", "rank_two", false), ("1/10^4", "rank_two", false), ("0", "rank_deficient", false))
        r = eps == "0" ? calculated("thin-chart", "components.1" => "0", "constants" => Any[], "values" => Data(), "assumptions" => Any[]) : calculated("thin-chart", "values.eps" => eps)
        p = only(r["results"]["points"]); @test p["rank"]["exact"] == exact && haskey(p["rank"], "warning") == warned
        eps == "0" || @test status(r, "gaussian_curvature") == "valid_on_domain" && exact_at(r, "P1", "metric_determinant") == "eps^2" && at_point(r, "P1", "metric_determinant")["numbers"] == [Float64(at(eps)^2)]
        eps == "0" && @test status(r, "metric") == "valid_on_domain" && all(id -> status(r, id) == "undefined", ("area_density", "unit_normal", "gaussian_curvature"))
    end
end
