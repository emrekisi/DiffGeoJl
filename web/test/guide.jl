include("setup.jl")
import DiffGeoJlWeb as W

# The guide M5.md against the program: its commands and options, limits and fields, the results that it
# quotes, the words of the page, and its links.
const ROOT = normpath(joinpath(WEB, ".."))
page(name) = replace(read(joinpath(ROOT, name), String), "\r\n" => "\n")
const GUIDE = page("M5.md")
"The text of the guide below a heading, up to the next one."
section(title) = (from = findfirst("# $title\n", GUIDE)[end]; to = findnext(r"\n#+ ", GUIDE, from); GUIDE[from:(to === nothing ? lastindex(GUIDE) : to[1])])
"The rows of the tables in a text as lists of cells, without the heads."
rows(s) = [strip.(split(l, r"(?<!\\)\|"; keepempty=true)[2:end-1]) for l in split(s, '\n') if startswith(l, "| ") && !occursin("|---", l)]
code(s) = [m[1] for m in eachmatch(r"`([^`\n]+)`", replace(s, r"```.*?```"s => ""))]
blocks(kind) = [m[1] for m in eachmatch(Regex("```$kind\\n(.*?)```", "s"), GUIDE)]

@testset "commands and options" begin
    commands = [l for b in blocks("sh") for l in split(b, '\n') if !isempty(l)]; @test length(commands) >= 7 && all(startswith("julia --startup-file=no --project=web "), commands)
    @test all(c -> all(f -> isfile(joinpath(ROOT, f)), (m.match for m in eachmatch(r"web/[a-z/]+\.jl", c))), commands)
    found = Dict(m[1] => m for m in eachmatch(r"^\| `(--[a-z-]+)=N` \| (\d+) \| (.+) \|$"m, GUIDE)); @test keys(found) == keys(W.OPTIONS) && occursin("| `--open` |", GUIDE)
    head = read(joinpath(WEB, "serve.jl"), String)
    for (name, (key, range)) in W.OPTIONS
        default = Int(getfield(W.Settings(), key)); @test parse(Int, found[name][2]) == default && occursin("$(first(range)) to $(last(range))", found[name][3]) && occursin("$name=$default ", head)
    end
    names_ = [m[1] for m in eachmatch(r"\"([a-z]+)\"", match(r"const FILES = \[(.*?)\]", read(joinpath(@__DIR__, "runtests.jl"), String))[1])]
    @test sort(names_) == sort(reduce(vcat, code(r[1]) for r in rows(section("Tests"))[2:end])) && all(n -> isfile(joinpath(@__DIR__, "$n.jl")), names_)
end

@testset "limits" begin
    L, B, G = E.LIMITS, W.BOUNDS, M0.LIMITS; grouped(n) = replace(string(n), r"(?<=\d)(?=(?:\d{3})+$)" => ","); small(x) = replace(string(x), ".0e" => "e", r"^0\.01$" => "1e-2"); MB = 1_000_000
    for line in ("Length of a request and of a saved file | $(grouped(L.request_bytes)) bytes and $(L.record_bytes ÷ MB) MB", "Constants and relations | $(G.max_constants) constants and $(G.max_relations) relations in each list",
        "Formula | $(G.max_chars) characters, $(G.max_nodes) nodes and $(G.max_depth) levels of its tree, exponents from −$(G.max_exponent) to $(G.max_exponent), numbers with $(G.max_digits) digits, names with $(G.max_name) characters",
        "Points, unknowns and expressions to follow | $(L.points), $(L.unknowns) and $(L.follow)", "Nodes | $(L.curve_nodes) on a curve and $(L.surface_nodes) in each direction of a patch",
        "Numerical solution | $(L.steps) output steps, $(grouped(L.trial_steps)) trial steps and tolerances from $(small(L.tolerance[1])) to $(small(L.tolerance[2]))", "Results of one calculation | $(L.output_bytes ÷ MB) MB",
        "Calculations that are not finished | $(B.waiting_each) of each page, and $(B.waiting) that wait", "Results in memory | $(B.results_each) of each page and $(B.stored_bytes ÷ MB) MB in total, for an hour after their last use")
        ok = occursin("| $line |", GUIDE); ok || println(line); @test ok
    end
    @test W.Settings().expiry == 3600 && occursin("relative $(replace(string(E.ROUNDING), ".0e" => "e"))", GUIDE)
end

@testset "fields and quantities" begin
    text_ = section("Requests"); known = Set(code(text_))
    @test all(f -> f in known, Iterators.flatten(values(E.FIELDS))) && all(q -> q in known, Iterators.flatten(values(E.QUANTITIES))) && all(m -> m in known, keys(E.METHODS))
    inner = ("start", "at", "velocity", "development", "to", "steps", "method", "abstol", "reltol", "max_steps", "from", "nodes", "range", "DoCarmo2016", "C3", "ordered", "reversed", "inf", "-inf"); @test all(f -> f in known, inner)
end

"All texts of the exact results of a record, with the conditions that are open."
function said(r)
    x = r["results"]; s = String[l["text"] for q in get(x, "quantities", []) for l in q["lines"]]
    for q in get(x, "quantities", []), k in q["conditions"]; k["status"] in ("proved", "assumed") || push!(s, k["text"]); end
    for b in get(get(x, "exact_solution", Data()), "branches", []); push!(s, b["case"], b["value"]); end
    haskey(x, "geodesic") && append!(s, (l["text"] for l in x["geodesic"]["equations"]))
    for k in get(x, "checks", []), e in k["equations"]; e["status"] == "zero" || push!(s, e["text"]); end
    s
end
@testset "worked examples" begin
    index = Dict(x["name"] => x["title"] for x in E.read_json(read(joinpath(WEB, "presets", "index.json")); most=E.LIMITS.request_bytes)); @test occursin("The $(length(index)) examples", GUIDE)
    table_ = rows(section("What changes when I reverse the normal?")), rows(section("Can a bent curve be a geodesic?")), rows(section("How can I use a solution in a paper?")); plain = "figure" => nothing
    # Each row of the guide with the request that it describes. What the row quotes as code is a result of the calculator.
    cases = ((("sphere",), ("sphere", "normal" => "reversed"), ("sphere", "domain.0.lower" => "-inf", "domain.0.upper" => "inf"), ("sphere-graph",), ("saddle",)),
        (("helix",), ("helix", "torsion" => "DoCarmo2016"), ("helix", "components" => Any["3*cos(t)", "3*sin(t)", "-2*t"]), ("cylinder",), ("cylinder", "geodesic.run.to" => "pi"), ("oblique-plane",), ("latitude",)),
        (("linear",), ("linear", "assumptions" => Any["a != 0"]), ("linear", "values.a" => "0"), ("oscillator",), ("blow-up",)))
    records = Dict{Any,Data}()
    for (list, requests) in zip(table_, cases)
        @test length(list) == length(requests) + 1
        for (row, (name, changes...)) in zip(list[2:end], requests)
            r = records[(name, changes...)] = calculated(name, (haskey(preset(name), "figure") ? [plain] : [])..., changes...); isempty(changes) && @test row[1] == "*$(index[name])*"
            for s in code(row[2]); ok = s in said(r); ok || println(name, " does not say ", s); @test ok; end
        end
    end
    run(key...) = records[key]["results"]["run"]; exit = run("cylinder"); @test exit["counts"] == Data("valid" => 28, "at_exit" => 1, "not_reached" => 4) && column(the_table(records[("cylinder",)], "trajectory"), "t")[29] == "7/4*pi" && run("cylinder", "geodesic.run.to" => "pi")["counts"] == Data("valid" => 33)
    @test length(records[("linear", "assumptions" => Any["a != 0"])]["results"]["exact_solution"]["branches"]) == 1 && length(records[("linear", "values.a" => "0")]["results"]["exact_solution"]["branches"]) == 2 && records[("linear", "values.a" => "0")]["results"]["comparisons"][1]["largest"] == [0]
    @test 0.99 < run("blow-up")["last"]["t"] < 1 && run("blow-up")["counts"] == Data("valid" => 16, "not_reached" => 17) && all(k -> k["status"] == "refuted", records[("latitude",)]["results"]["checks"]) && records[("oblique-plane",)]["results"]["checks"][1]["status"] == "verified"
    p = records[("sphere",)]["results"]["points"][3]; @test (p["status"], p["rank"]["exact"]) == ("outside_domain", "rank_deficient") && at_point(records[("saddle",)], "P2", "mean_curvature")["numbers"][1] > 0 > at_point(records[("saddle",)], "P3", "mean_curvature")["numbers"][1]
    c = calculated("cone", plain); @test occursin("u^2 + v^2 > 0", join(said(c))) && c["interpretation"]["inferred"][end]["assume"]["relation"] == "u^2 + v^2 > 0"
end

@testset "a request without the page" begin
    mktempdir() do folder
        cd(folder) do
            write("parabola.json", only(blocks("json"))); command = only(m[1] for m in eachmatch(r"^julia .*web/replay\.jl (parabola.*)$"m, GUIDE)); shown = blocks("text")
            answer(args) = (o = IOBuffer(); code_ = E.replay_command(String.(split(args)); output=o); (code_, replace(String(take!(o)), r"sha256:[0-9a-f]{64}" => "sha256:DIGEST", r"\d+ (compared|identical)" => s"NUMBERS \1")))
            @test answer(command) == (3, shown[1]) && answer("parabola.record.json") == (0, shown[2])
            r = E.read_json(read("parabola.record.json"); most=E.LIMITS.record_bytes, depth=64); @test entries(quantity(r, "curvature")) == ["2*a/((1 + 4*a^2*t^2)*sqrt(1 + 4*a^2*t^2))"] && length(the_table(r, "samples")["rows"]) == 41
        end
    end
    codes = Dict(parse(Int, r[1]) => r[2] for r in rows(section("Calculate a saved file again"))[2:end]); @test keys(codes) == Set(0:3)
    files = first.(E.archive_files(calculated("cone", "based_on" => preset("cone"), "figure.nodes" => Any[4, 4]); more=["figures/view.png" => "", "environment/Project.toml" => ""])); listed = Set(code(join(first.(rows(section("Saved results"))), " ")))
    @test all(f -> f in listed || dirname(f) * "/" in listed, files)
end

@testset "words of the page" begin
    app = join((read(joinpath(WEB, "app", f), String) for f in readdir(joinpath(WEB, "app"))), "\n")
    for s in ("Assume it", "Return to its request", "Archive with everything", "Results with restrictions", "Open a file", "Notation", "Read as", "Only rows without a full set of values", "Files and reproduction", "Numerical solution", "Details", "Cancel", "Calculate", "Start from", "Development", "Colour", "Constants", "Unit normal", "Reversed", "Calculation")
        @test occursin("*$s*", GUIDE) && occursin(s, app)
    end
    for r in rows(section("The results"))[2:end], s in split(r[1], ", "); @test occursin("'$s'", app); end
end

anchor(h) = replace(filter(c -> isletter(c) || isdigit(c) || c in " -_", lowercase(h)), ' ' => '-')
@testset "links" begin
    links = [(l[1], l[2]) for l in eachmatch(r"\]\(([^)#:]*)(?:#([^)]+))?\)", GUIDE)]; @test length(links) > 20
    for (file, place) in links
        @test ispath(joinpath(ROOT, file)) && (place === nothing || place in [anchor(h[1]) for h in eachmatch(r"^#+ (.+)$"m, isempty(file) ? GUIDE : page(file))])
    end
end
