include("setup.jl")

# A replay calculates again and flags every change. One thing at a time is changed in a saved file, and the
# report has to name its place. The command of the archive is run as a reader would, from another folder.
saved(r) = E.read_json(E.write_json(E.without_display(r)); most=E.LIMITS.record_bytes, depth=64)
replayed(x) = E.replay(codeunits(E.write_json(x)))
places(r) = [d.place for d in E.drift(r)]
const SPHERE = calculated("sphere", "figure.nodes" => Any[5, 6], "quantities" => Any["metric", "gaussian_curvature", "mean_curvature", "unit_normal"], "points" => Any[Any["pi/2", "pi"], Any["0", "pi"]])
const LINEAR = calculated("linear", "run.steps" => 6)
const sphere_, linear_ = saved(SPHERE), saved(LINEAR)

@testset "unchanged files" begin
    for x in (sphere_, linear_), bytes in (codeunits(E.write_json(x)), codeunits(E.pretty(x)), E.write_zip(["record.json" => E.pretty(x)]))
        r = E.replay(bytes); @test r.status === :reproduced && isempty(r.differences) && r.numbers == r.identical > 100 && r.environment === :same && E.without_display(r.record) == (x === sphere_ ? E.without_display(SPHERE) : E.without_display(LINEAR))
    end
    for (record, more) in ((SPHERE, []), (calculated("removed-point", "figure.nodes" => Any[9]), []), (calculated("cone", "joint" => Any["u^2 + v^2 > 0"], "based_on" => preset("cone"), "figure.nodes" => Any[5, 5]), ["figures/view.json" => "{}"]))
        r = E.replay(E.write_zip(E.archive_files(record; more))); @test r.status === :reproduced && isempty(r.differences) && haskey(r.record, "previous_request") == haskey(record, "previous_request")
    end
    # Only the request is used for the calculation. Results that were removed are not believed to be equal.
    r = replayed(filter(p -> p.first in ("schema", "request", "digest", "environment"), sphere_)); @test r.status === :drift && "outcome" in places(r) && E.without_display(r.record) == E.without_display(SPHERE)
    r = replayed(changed(preset("linear"), "run.steps" => 6)); @test r.status === :recomputed && r.environment === :unknown && isempty(r.differences) && E.without_display(r.record) == E.without_display(LINEAR)
end

# Records of the accepted program of milestone M5, revision 64bab84, in which the prototype was a package of its own.
# They have to stay readable, and the report has to name what has changed in the program since then.
@testset "the record $name of M5" for name in ("sphere", "linear")
    bytes = read(joinpath(@__DIR__, "m5", "$name.json")); old = E.read_json(bytes; most=E.LIMITS.record_bytes, depth=64)["environment"]; new = E.environment(); r = E.replay(bytes)
    @test r.status === :reproduced && isempty(r.differences) && r.numbers > 100
    @test old["versions"]["M0Trial"] == "0.0.2" && startswith(old["revision"], "64bab84") && startswith(old["source"], "sha256:70cd48587829")
    # Both programs name the same things, so that every version and digest can be compared.
    @test keys(old) == keys(new) && keys(old["versions"]) == keys(new["versions"]) && r.environment === :different
    source = only(d for d in r.environment_changes if d.place == "source"); @test source.saved == old["source"] && source.recomputed == new["source"] != old["source"]
    # A change of the old results is found as well.
    x = E.read_json(bytes; most=E.LIMITS.record_bytes, depth=64); x["outcome"]["status"] = "stopped"; @test places(replayed(x)) == ["outcome.status"]
end

"The place of a quantity and the number of its entry."
at_quantity(x, id) = "results.quantities.$(findfirst(q -> q["id"] == id, x["results"]["quantities"]) - 1)"
@testset "one change in a saved sphere" begin
    K, N = at_quantity(sphere_, "gaussian_curvature"), at_quantity(sphere_, "unit_normal"); samples = findfirst(c -> c["id"] == "K", the_table(sphere_, "samples")["columns"]) - 1
    drifts(place, expected, change...) = (r = replayed(changed(sphere_, change...)); ok = r.status === :drift && any(contains(expected), places(r)); ok || println(place, ": ", places(r)); ok)
    # The request: another domain, assumption, orientation, constant, formula and point.
    for (place, x, expected) in (("request.domain.0.lower", "-pi", "digest"), ("request.domain.0.upper", "3", "interpretation.domain"), ("request.assumptions.0", "R > 1", "interpretation.hypotheses"), ("request.normal", "reversed", "results.quantities.mean_curvature"),
        ("request.values.R", "3", "tables.samples.K"), ("request.components.2", "-R*cos(u)", "results.quantities.unit_normal"), ("request.points.0", Any["pi/4", "pi"], "results.points.P1"), ("request.title", "x", "digest"))
        @test drifts(place, expected, place => x)
    end
    # The results: formula, status, condition, convention, rule, number, status of a sample, rank.
    for (place, x, expected) in (("$K.entries.0.value", "1/R^3", "gaussian_curvature.K"), ("$K.status", "conditional", "gaussian_curvature.status"), ("$K.conditions.0.status", "assumed", "gaussian_curvature.conditions.0.status"), ("$K.conditions", Any[], "gaussian_curvature.conditions"),
        ("$N.convention", "N = X_v x X_u", "unit_normal.convention"), ("$K.lines.0.text", "K = 1/R^3", "gaussian_curvature.lines"), ("results.points.0.values.0.numbers.0", -2.000001, "P1.values.0.numbers.0"), ("results.points.1.status", "valid", "P2.status"), ("results.points.1.rank.exact", "rank_two", "P2.rank.exact"),
        ("tables.0.rows.7.$samples", 0.2500001, "tables.samples.K.7"), ("tables.0.rows.7.$(samples + 1)", "undefined", "tables.samples.K_status.7"), ("tables.0.rows", sphere_["tables"][1]["rows"][1:end-1], "tables.samples.rows"), ("tables.0.columns.0.title", "w", "tables.samples.columns"),
        ("figures.0.record.legend.0", "x", "figures.surface"), ("figures.0.record.caption", Any[], "figures.surface"), ("interpretation.conventions.0", "", "interpretation.conventions"), ("outcome.status", "stopped", "outcome.status"), ("digest", "sha256:0", "digest"))
        @test drifts(place, expected, place => x)
    end
    # What may differ: rounding in the last digits, and a formula that is written differently and proved equal.
    x = at(sphere_["tables"][1]["rows"][8][samples+1] |> string); r = replayed(changed(sphere_, "tables.0.rows.7.$samples" => Float64(x) * (1 + 1e-14))); @test r.status === :reproduced && r.identical == r.numbers - 1
    r = replayed(changed(sphere_, "$K.entries.0.value" => "R/R^3")); @test r.status === :reproduced && only(r.differences).kind === :rewritten && only(r.differences).place == "results.quantities.gaussian_curvature.K"
    # Equal, but only where another condition holds, or outside of the grammar: both are drift.
    @test all(s -> replayed(changed(sphere_, "$K.entries.0.value" => s)).status === :drift, ("(u - 1)/(R^2*(u - 1))", "1/(R*R", "", "exit()"))
end

@testset "one change in a saved solution" begin
    y = findfirst(c -> c["id"] == "y", the_table(linear_, "trajectory")["columns"]) - 1; number = linear_["tables"][1]["rows"][3][y+1]; case(k) = linear_["results"]["exact_solution"]["branches"][k]
    shifted(d) = replayed(changed(linear_, "tables.0.rows.2.$y" => number + d)); @test shifted(1e-9).status === :reproduced && places(shifted(1e-5)) == ["tables.trajectory.y.2"]              # 1000 times the tolerances of the run
    for (place, x, expected) in (("results.exact_solution.branches", Any[case(1)], "results.exact_solution.branches"), ("results.exact_solution.branches.1.value", "y0", "branches.1.value"), ("results.exact_solution.branches.0.case", "a > 0", "branches.0.case"),
        ("results.run.status", "chart_exit", "results.run.status"), ("tables.0.rows.2.2", "at_exit", "tables.trajectory.status"), ("request.run.reltol", "1e-6", "digest"), ("results.run.settings.method", "Vern9", "results.run.settings"))
        r = replayed(changed(linear_, place => x)); @test r.status === :drift && any(contains(expected), places(r))
    end
    # Another program: the versions are listed, and details of the solver no longer count as drift.
    steps_ = linear_["results"]["run"]["diagnostics"]["accepted"]; other = changed(linear_, "environment.versions.OrdinaryDiffEqTsit5" => "0.0.1", "results.run.diagnostics.accepted" => steps_ + 1); r = replayed(other)
    @test r.status === :reproduced && r.environment === :different && only(r.environment_changes).place == "versions.OrdinaryDiffEqTsit5" && only(r.differences).kind === :solver && occursin("different from the one that saved the record", sprint(show, r))
    @test replayed(changed(linear_, "results.run.diagnostics.accepted" => steps_ + 1)).status === :drift && replayed(filter(p -> p.first != "environment", linear_)).environment === :unknown
end

@testset "constants with the names of display data" begin
    d = unusual_names(); names = sort(d["constants"]); r = E.calculate(d); x = saved(r)
    for bytes in (codeunits(E.write_json(x)), codeunits(E.pretty(x)), codeunits(E.write_json(r)), E.write_zip(["record.json" => E.pretty(x)]), E.write_zip(E.archive_files(r)))
        z = E.replay(bytes); @test z.status === :reproduced && isempty(z.differences) && z.numbers == z.identical > 100 && saved(z.record) == x
    end
    for request_ in (d, x["request"], merge(x["request"], Data("based_on" => x["previous_request"]))); z = replayed(request_); @test z.status === :recomputed && z.record["request"]["values"] == d["values"] && z.record["digest"] == x["digest"]; end
    # A changed value is found at its place under each of the names, also where `latex` and `text` changed together.
    for place in ("results.run.constants", "figures.0.record.grids.0.constants", "figures.2.record.grids.0.constants"); z = replayed(changed(x, ("$place.$n" => "9" for n in names)...)); @test z.status === :drift && places(z) == [replace(place, "figures.0" => "figures.surface", "figures.2" => "figures.domain_H") * ".$n" for n in names]; end
    z = places(replayed(changed(x, ("request.values.$n" => "9" for n in names)...))); @test "digest" in z && all(n -> "results.run.constants.$n" in z, names)
    z = places(replayed(changed(x, ("previous_request.values.$n" => "11" for n in names)...))); @test z == [["revision.changes.$k.from" for k in 0:7]; "revision.digest"]
    z = replayed(changed(x, "results.run.constants" => Data())); @test z.status === :drift && length(places(z)) == 8
    # The same change of a formula in its text and its LaTeX is still listed once.
    K = at_quantity(sphere_, "gaussian_curvature"); z = replayed(changed(sphere_, "$K.lines.0.text" => "K = 1", "$K.lines.0.latex" => "K=1")); @test z.status === :drift && count(contains("gaussian_curvature.lines"), places(z)) == 1
end

@testset "changed and damaged archives" begin
    files = E.archive_files(SPHERE); with(name, x) = E.write_zip([n => n == name ? x : c for (n, c) in files]); without(name) = E.write_zip(filter(p -> p.first != name, files)); text_(name) = String(Dict(files)[name])
    @test places(E.replay(with("tables/samples.csv", replace(text_("tables/samples.csv"), "valid" => "undefined"; count=1)))) == ["tables/samples.csv"] && places(E.replay(with("results.tex", text_("results.tex") * "%"))) == ["results.tex"]
    @test places(E.replay(with("request.json", E.pretty(preset("linear"))))) == ["request.json"] && places(E.replay(without("tables/samples.csv"))) == ["tables/samples.csv"]
    why(x) = try E.replay(x); "" catch e; e isa Union{E.FormatError,E.InvalidRequest} || rethrow(); sprint(showerror, e) end
    @test occursin("neither record.json nor request.json", why(E.write_zip(["a.txt" => "x"]))) && occursin("not valid JSON", why(codeunits("{"))) && occursin("not known", why(codeunits("{\"schema\": \"x\"}"))) && occursin("no request", why(codeunits("{\"schema\": \"$(E.RECORD_SCHEMA)\"}")))
    @test occursin("components.0", why(codeunits(E.write_json(changed(sphere_, "request.components.0" => "run(`calc`)")))))
    @test replayed(changed(sphere_, "environment" => 5)).environment === :unknown
    # Saved results of a wrong form give this message or are differences. They never stop the program.
    for (place, x) in (("results", 1), ("results.quantities", Data()), ("results.quantities", Any[1]), ("results.quantities.0", Data()), ("results.points", "x"), ("tables", Any[Any[]]), ("tables.0.rows", 3), ("tables.0.rows.0", Any[]), ("figures", Data()), ("interpretation", nothing), ("results.quantities.0.entries", Any["x"]))
        r = try replayed(changed(sphere_, place => x)) catch e; e end; r isa E.FormatError || r isa E.ReplayReport && r.status === :drift || println(place, " ", x, " ", r); @test r isa E.FormatError || r isa E.ReplayReport && r.status === :drift
    end
end

@testset "the command" begin
    mktempdir() do folder
        file(name, x) = (write(joinpath(folder, name), x); name); command = `$(Base.julia_cmd()) --startup-file=no --project=$WEB $(joinpath(WEB, "replay.jl"))`; environment_ = merge(ENV, Dict("JULIA_LOAD_PATH" => "@$(Sys.iswindows() ? ";" : ":")@stdlib", "JULIA_PKG_OFFLINE" => "true"))
        function runs(args...)
            out, err = IOBuffer(), IOBuffer(); p = run(pipeline(Cmd(`$command $(collect(args))`; dir=folder, env=environment_, ignorestatus=true); stdout=out, stderr=err)); p.exitcode, replace(String(take!(out)), "\r\n" => "\n"), String(take!(err))
        end
        good = file("good.zip", E.write_zip(E.archive_files(LINEAR))); file("bad.json", E.write_json(changed(linear_, "results.exact_solution.branches.1.value" => "y0"))); file("request.json", E.pretty(preset("linear"))); file("text.txt", "x")
        a, b, c, d = fetch.([Threads.@spawn(runs(good, "--write=new.json")), Threads.@spawn(runs("bad.json")), Threads.@spawn(runs("request.json")), Threads.@spawn(runs("text.txt"))])
        @test a[1] == 0 && startswith(a[2], "Request $(LINEAR["digest"]) (Linear equation)\nREPRODUCED. Every status, condition, convention and formula agrees.\nNumbers: ") && occursin("Program: the same versions and source files", a[2]) && isempty(a[3])
        @test b[1] == 1 && occursin("DRIFT. 1 difference(s)", b[2]) && occursin("results.exact_solution.branches.1.value\n        saved      y0\n        recomputed y0 + b*t", b[2])
        @test c[1] == 3 && occursin("RECOMPUTED.", c[2]) && d[1] == 2 && isempty(d[2]) && occursin("not valid JSON", d[3])
        # The new record can be saved. It reproduces the old one, and an existing file is never replaced.
        @test E.read_json(read(joinpath(folder, "new.json")); most=E.LIMITS.record_bytes, depth=64) == linear_ && sort(readdir(folder)) == ["bad.json", "good.zip", "new.json", "request.json", "text.txt"]
        inside(args...) = (o = IOBuffer(); code = cd(() -> E.replay_command(collect(String, args); output=o, errors=o), folder); (code, String(take!(o))))
        @test inside(good, "--write=new.json")[1] == 2 && occursin("exists already", inside(good, "--write=new.json")[2]) && inside("missing.zip")[1] == 2 && inside()[1] == 2 && startswith(inside()[2], "Usage: ") && inside(good, "--write=../x.txt")[1] == 2 && inside(good, "--force")[1] == 2
    end
end
