include("setup.jl")

# What a request may contain and how its problems are reported. Nothing here is calculated.
fields(d) = first.(problems(d))
message(d, field) = join((m for (f, m) in problems(d) if f == field), " ")
"The curve (x, t, 0) with an expression in its first component."
with(x) = changed(preset("helix"), "components" => Any[x, "t", "0"], "points" => Any[], "arc" => nothing, "figure" => nothing)
refusal(x) = message(with(x), "components.0")

@testset "the examples and the empty forms" begin
    for name in PRESETS
        d = preset(name); r = E.read_request(d)
        @test r.digest == E.digest(r.data) && E.read_request(E.read_json(E.write_json(r.data); most=100_000)).digest == r.digest       # the normalized request is a fixed point
        @test all(k -> !haskey(d, k) || k in ("domain", "figure", "geodesic", "run", "arc", "proposed_on", "values") || r.data[k] == d[k], E.FIELDS[d["kind"]])
    end
    # An empty form names all fields that have to be filled in, and nothing else.
    empty = Data("schema" => E.REQUEST_SCHEMA, "kind" => "surface", "parameters" => Any["u", "v"], "domain" => Any[Data("parameter" => p, "lower" => "", "upper" => "") for p in ("u", "v")], "components" => Any["", "", ""])
    @test fields(empty) == ["domain.0.lower", "domain.0.upper", "domain.1.lower", "domain.1.upper", "components.0", "components.1", "components.2"]
    @test fields(Data()) == ["schema", "kind"] && !isempty(problems([1])) && !isempty(problems("x"))
end

@testset "expressions" begin
    @test isempty(problems(with("2*sin(3*t)^2 - sqrt(1 + t^2)/7 + exp(-t)*0.1")))
    # Texts of a programming language are no expressions. Each of them is refused by the reader of the grammar.
    for s in ("run(`calc`)", "Base.exit()", "t; exit()", "t = 1", "[t, t]", "\$(t)", "eval(t)", "Meta.parse(\"1\")", "include(\"x.jl\")", "@show t", "t -> t", "begin t end", "t ? 1 : 2", "t.x", "\"t\"", "'t'", "t\nt", "t # comment", "ccall(:x, Int, ())", "import Base", "x->x", ":t", "t||t", "../t",
        "__import__('os')", "sin.(t)", "t'", "t²", "π", "∞", "NaN", "Inf", "im", "1e3", "0x10", "t!", "<b>t</b>", "\\sin t", "{t}", "t[1]", "f(t)", "t^t", "2t", "(t", "t)", "", "+", "sin t", "sin()", "sin(t, t)", "t^0.5", "t^(1/2)")
        @test !isempty(refusal(s))
    end
    # The messages tell what to do.
    @test occursin("Write every product with *", refusal("2t")) && occursin("Write every product with *", refusal("2(t + 1)")) && occursin("The functions are sin, cos", refusal("sinh(t)")) && occursin("A product needs a *", refusal("t(t + 1)")) &&
        occursin("Use sqrt(x) for a root", refusal("t^(1/2)")) && occursin("Use sqrt(x) for a root", refusal("t^0.5")) && occursin("Use sqrt(x) for a root", refusal("2^t")) && occursin("Write pi for π", refusal("2*π")) && refusal("(t") == "Expected ')' at position 3 in \"(t\"."
    @test refusal("w*t") == "The name w is not available here. Available: t. Declare other names as constants." && occursin("The names p, q are not available", refusal("p*q")) && refusal("") == "Enter an expression."
    # The limits of the grammar: the largest accepted expression and the first one beyond it.
    L = M0.LIMITS; nested(n) = "sin("^n * "t" * ")"^n; deepest = L.max_depth - 1
    @test isempty(problems(with(nested(deepest)))) && !isempty(refusal(nested(deepest + 1)))
    @test isempty(refusal("t^$(L.max_exponent)")) && !isempty(refusal("t^$(L.max_exponent + 1)")) && isempty(refusal("t*" * "7"^L.max_digits)) && !isempty(refusal("t*" * "7"^(L.max_digits + 1)))
    @test isempty(refusal("t" * " "^(L.max_chars - 3) * "+1")) && !isempty(refusal("t" * " "^(L.max_chars - 2) * "+1")) && !isempty(refusal(join(fill("t", L.max_nodes), "*")))
end

@testset "exact numbers stay as they were entered" begin
    d = changed(preset("cylinder"), "domain.0.upper" => "5.497787143782138"); a, b = E.read_request(preset("cylinder")), E.read_request(d)
    @test a.data["domain"][1]["upper"] == "7*pi/4" && b.data["domain"][1]["upper"] == "5.497787143782138" && a.digest != b.digest
    exact, decimal = a.object.problem.domain[1].hi, b.object.problem.domain[1].hi; @test exact != decimal && E.nearest(exact) === E.nearest(decimal) && decimal == M0.num(5497787143782138 // 10^15)
    i = E.interpretation(b); @test any(==("The decimal 5.497787143782138 is the exact fraction 2748893571891069/500000000000000."), i["notes"]) && !any(contains("decimal"), E.interpretation(a)["notes"])
    @test E.read_request(changed(preset("linear"), "values.a" => "-0.1")).values[1] == (:a => M0.num(-1 // 10))
    # A decimal has its note under every name. The title and the tolerances are no exact values, but constants may be called so.
    for n in ("a", "title", "abstol", "reltol")
        d = changed(preset("helix"), "title" => "A 0.5 b", "constants" => Any[n], "components" => Any["$n*cos(t)", "$n*sin(t)", "t"], "assumptions" => Any["$n > 0"], "values" => Data(n => "0.1")); @test filter(startswith("The decimal"), E.interpretation(E.read_request(d))["notes"]) == ["The decimal 0.1 is the exact fraction 1/10."]
    end
end

@testset "names, domains and constants" begin
    curve_ = preset("helix"); sphere_ = preset("sphere"); at_name(x) = message(changed(sphere_, "parameters.0" => x), "parameters.0")
    @test occursin("letters, digits", at_name("α")) && occursin("letters, digits", at_name("1u")) && occursin("fixed meaning", at_name("sin")) && occursin("fixed meaning", at_name("pi")) && occursin("used twice", message(changed(sphere_, "parameters.1" => "u"), "parameters.1")) && occursin("Enter a name", at_name("")) && occursin("at most", at_name("u"^30))
    @test occursin("used twice", message(changed(sphere_, "constants.0" => "u"), "constants.0")) && !isempty(problems(changed(sphere_, "constants" => Any["c$k" for k in 1:M0.LIMITS.max_constants+1])))
    @test occursin("needed for the velocity", message(changed(preset("oblique-plane"), "constants.2" => "du", "values" => Data("a" => "1", "b" => "1", "du" => "1"), "geodesic.velocity" => Any["b", "du"], "geodesic.proposed" => Any[]), "constants.2"))
    # A geodesic needs the names of the velocities for itself. Without one, a parameter may have such a name.
    flat(a, b, more...) = changed(preset("oblique-plane"), "parameters" => Any[a, b], "domain.0.parameter" => a, "domain.1.parameter" => b, "components" => Any[a, b, "0"], more...)
    @test all(((a, b, k),) -> message(flat(a, b), "parameters.$k") == "The name du is needed for the velocity of the geodesic. Rename this parameter.", (("u", "du", 1), ("du", "u", 0))) && isempty(problems(flat("u", "du", "geodesic" => nothing)))
    @test message(flat("x"^24, "v"), "parameters.0") == "The velocity of the geodesic is named d$("x"^24). This is longer than 24 characters. Shorten the name of this parameter." && isempty(problems(flat("x"^23, "v"))) && isempty(problems(flat("x"^24, "v", "geodesic" => nothing)))
    @test fields(changed(curve_, "domain.0.lower" => "7")) == ["domain.0"] && fields(changed(curve_, "domain.0.lower" => "2*pi")) == ["domain.0"]        # an empty interval and one point
    @test occursin("Only numbers and pi", message(changed(curve_, "domain.0.upper" => "t"), "domain.0.upper")) && occursin("order of the parameters", message(changed(curve_, "domain.0.parameter" => "s"), "domain.0.parameter"))
    r = E.read_request(changed(curve_, "domain.0.lower" => "-inf", "figure.range" => Any[Data("lower" => "0", "upper" => "1")])); @test r.data["domain"][1]["lower_open"] === true && r.object.problem.domain[1].lo === nothing
    @test fields(changed(curve_, "domain.0.lower" => "-inf")) == ["figure.range.0"]                              # a figure needs a finite range
    @test occursin("Enter a value for R", message(changed(sphere_, "values" => Data()), "values.R")) && isempty(problems(changed(sphere_, "values" => Data(), "figure" => nothing)))
    @test occursin("not a declared constant", message(changed(sphere_, "values" => Data("R" => "2", "q" => "1")), "values.q")) && !isempty(message(changed(sphere_, "values.R" => "-2"), "values"))        # against R > 0
    @test occursin("Only numbers", message(changed(sphere_, "values.R" => "R"), "values.R")) && occursin("must be a text", message(changed(sphere_, "values.R" => 2), "values.R"))
    @test !isempty(message(changed(sphere_, "assumptions.0" => "u > 0"), "assumptions.0")) && !isempty(message(changed(sphere_, "assumptions.0" => "R"), "assumptions.0")) && !isempty(problems(changed(sphere_, "assumptions" => Any["R > 0", "R < 0"])))
end

@testset "all other fields" begin
    s, c, q = preset("cylinder"), preset("helix"), preset("oscillator"); L = E.LIMITS
    # A field of the wrong type is a problem of this field, whatever stands there. No type raises another error.
    odd = (nothing, true, 0, -1, 1.5, "", "x", "1", Any[], Any[1], Any[Any[]], Any["x"], Any[nothing, nothing], Data(), Data("x" => 1))
    for d in (s, c, q), key in E.FIELDS[d["kind"]], x in odd
        found = try problems(changed(d, key => x)) catch e; e end; found isa Vector || println(d["kind"], " ", key, " ", x, " ", found); @test found isa Vector && all(p -> startswith(first(p), key) || !(key in ("title", "torsion", "normal")), found)
    end
    for (d, key) in ((s, "geodesic"), (s, "geodesic.run"), (s, "figure"), (q, "run")), k in keys(foldl(getindex, split(key, '.'); init=d)), x in odd
        found = try problems(changed(d, "$key.$k" => x)) catch e; e end; found isa Vector || println(key, " ", k, " ", x, " ", found); @test found isa Vector
    end
    @test fields(changed(s, "code" => "x")) == ["code"] && fields(changed(s, "geodesic.solver" => "x")) == ["geodesic.solver"] && fields(changed(c, "normal" => "ordered")) == ["normal"]
    @test fields(changed(s, "schema" => "DiffGeoJl.request.2")) == ["schema"] && fields(changed(s, "kind" => "volume")) == ["kind"]
    @test fields(changed(s, "normal" => "outward")) == ["normal"] && fields(changed(c, "torsion" => "Kuehnel")) == ["torsion"] && fields(changed(s, "quantities" => Any["metric", "volume", "metric"])) == ["quantities.1", "quantities.2"]
    # The limits of the calculator.
    @test isempty(problems(changed(s, "title" => "x"^L.title))) && fields(changed(s, "title" => "x"^(L.title + 1))) == ["title"] && fields(changed(s, "title" => "a\nb")) == ["title"]
    @test isempty(problems(changed(s, "points" => Any[Any["0", "0"] for _ in 1:L.points]))) && fields(changed(s, "points" => Any[Any["0", "0"] for _ in 1:L.points+1])) == ["points"] && fields(changed(s, "points.0" => Any["0"])) == ["points.0"]
    @test isempty(problems(changed(s, "figure.nodes" => Any[81, 81]))) && fields(changed(s, "figure.nodes" => Any[82, 1])) == ["figure.nodes.0", "figure.nodes.1"] && isempty(problems(changed(c, "figure.nodes" => Any[1001]))) && fields(changed(c, "figure.nodes" => Any[1002])) == ["figure.nodes.0"]
    @test isempty(problems(changed(q, "run.steps" => L.steps))) && fields(changed(q, "run.steps" => L.steps + 1, "run.max_steps" => L.trial_steps + 1)) == ["run.steps", "run.max_steps"] && fields(changed(q, "run.method" => "Euler")) == ["run.method"]
    @test isempty(problems(changed(q, "run.abstol" => "1e-13", "run.reltol" => "0.01"))) && fields(changed(q, "run.abstol" => "1e-14", "run.reltol" => "0.02")) == ["run.abstol", "run.reltol"] && fields(changed(q, "run.abstol" => "Inf")) == ["run.abstol"]
    @test fields(changed(q, "follow" => Any["p", "q", "p*q", "t", "t"])) == ["follow"] && fields(changed(q, "proposed" => Any["cos(t)"])) == ["proposed"] && fields(changed(q, "proposed" => Any["cos(t)", "p"])) == ["proposed.1"]
    @test fields(changed(q, "rates" => Any["q"])) == ["rates"] && fields(changed(q, "initial" => Any["0", "1"])) == ["initial"] && fields(changed(s, "geodesic.at" => Any["0"])) == ["geodesic.at"] && fields(changed(s, "geodesic.development" => Any["u", "v"])) == ["geodesic.development"]
    # Several problems are found at once, each at its own field.
    @test Set(fields(changed(s, "components.0" => "2u", "domain.1.lower" => "x", "points.1" => Any["0", "?"], "geodesic.velocity" => Any["1", ""], "geodesic.run.to" => "t"))) == Set(["components.0", "domain.1.lower", "points.1.1", "geodesic.velocity.1", "geodesic.run.to"])
end

@testset "a request that was derived from another one" begin
    old = E.read_request(preset("cone")).data; d = merge(old, Data("joint" => Any["u^2 + v^2 > 0"], "based_on" => old)); r = E.read_request(d)
    @test r.previous.digest == E.digest(old) && !haskey(r.data, "based_on") && r.digest == E.digest(d)
    @test E.revision(r) == Data("digest" => E.digest(old), "changes" => Any[Data("field" => "joint", "from" => "[]", "to" => "[\"u^2 + v^2 > 0\"]")])
    @test fields(merge(old, Data("based_on" => changed(old, "components.0" => "2u")))) == ["based_on"] && fields(merge(old, Data("based_on" => 1))) == ["based_on"]
    chain = foldl((x, _) -> merge(old, Data("based_on" => x)), 1:3; init=old); @test isempty(problems(chain)) && E.read_request(chain).previous.previous === nothing        # only the last step is kept
end
