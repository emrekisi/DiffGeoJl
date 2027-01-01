include("setup.jl")

# The files that a reader takes away: LaTeX with restrictions, CSV with statuses, SVG and the archive.
files_of(r) = Dict{String,Any}(E.archive_files(r)); parsed(d) = E.read_json(d; most=E.LIMITS.record_bytes, depth=64)
"A CSV text as a list of rows, read by the rules of RFC 4180."
function csv(s)
    rows, row, cell, quoted, k = Vector{String}[], String[], IOBuffer(), false, firstindex(s)
    while k <= lastindex(s)
        c = s[k]; next = k < lastindex(s) ? s[nextind(s, k)] : '\0'
        if quoted; c == '"' && next == '"' ? (write(cell, '"'); k = nextind(s, k)) : c == '"' ? (quoted = false) : write(cell, c)
        elseif c == '"'; quoted = true
        elseif c == ','; push!(row, String(take!(cell)))
        elseif c == '\n'; push!(row, String(take!(cell))); push!(rows, row); row = String[]
        else; write(cell, c); end
        k = nextind(s, k)
    end
    @assert isempty(row) && !quoted; rows
end
"The names of the elements of an XML text. Raises an error if they are not nested properly."
function elements(s)
    open_, seen = String[], String[]
    for m in eachmatch(r"<(/?)([A-Za-z][A-Za-z0-9:]*)((?:\s+[A-Za-z:-]+=\"[^\"<]*\")*)\s*(/?)>|<|>", s)
        m[2] === nothing && error("a loose bracket at $(m.offset)")
        m[1] == "/" ? (pop!(open_) == m[2] || error("$(m[2]) closes another element")) : (push!(seen, m[2]); m[4] == "/" || push!(open_, m[2]))
    end
    isempty(open_) ? seen : error("$(open_) stays open")
end

@testset "archive" begin
    r = calculated("cylinder"); files = files_of(r)
    @test Set(keys(files)) == Set(["README.md", "record.json", "request.json", "results.tex", "tables/samples.csv", "tables/trajectory.csv", "tables/steps.csv", "figures/domain_K.svg", "figures/domain_H.svg", "figures/development.svg"])
    saved = parsed(files["record.json"]); @test saved == parsed(E.write_json(E.without_display(r))) && E.digest(parsed(files["request.json"])) == saved["digest"] == r["digest"]
    e = saved["environment"]; @test e["versions"]["julia"] == string(VERSION) && all(k -> haskey(e["versions"], k), ("DiffGeoJl", "M0Trial", "Symbolics", "SymbolicUtils", "OrdinaryDiffEqTsit5", "OrdinaryDiffEqVerner")) && startswith(e["source"], "sha256:") && e["rules"] == M0.RULES_VERSION && occursin(r"^([0-9a-f]{40,64})?$", e["revision"])
    # Nothing in a file names a folder or a user of this computer.
    private = filter(!isempty, [homedir(), replace(homedir(), '\\' => '/'), replace(homedir(), '\\' => "\\\\"), pkgdir(DiffGeoJl), replace(pkgdir(DiffGeoJl), '\\' => '/'), get(ENV, "COMPUTERNAME", ""), gethostname()])
    @test all(((n, x),) -> !any(p -> occursin(lowercase(p), lowercase(String(copy(codeunits(x))))), private), files)
    @test occursin(r["digest"], files["README.md"]) && occursin("web/replay.jl", files["README.md"]) && all(n -> n == "README.md" || startswith(n, "tables") || startswith(n, "figures") || occursin(n, files["README.md"]), keys(files))
    a = files_of(calculated("cone", "joint" => Any["u^2 + v^2 > 0"], "based_on" => preset("cone"), "figure" => nothing)); @test haskey(a, "previous-request.json") && E.digest(parsed(a["previous-request.json"])) == E.read_request(preset("cone")).digest && any(c -> c["field"] == "joint", parsed(a["record.json"])["revision"]["changes"])
end

"The places of a record where a key has the name of display data."
display_keys(x, place="") = x isa AbstractDict ? [[place * k for k in keys(x) if k in E.DISPLAY]; (display_keys(v, "$place$k.") for (k, v) in x)...;] : x isa AbstractVector ? [String[]; (display_keys(v, "$place$(k - 1).") for (k, v) in enumerate(x))...;] : String[]
@testset "constants with the names of display data" begin
    d = unusual_names(); names, old = d["constants"], d["based_on"]; r = E.calculate(d); files = files_of(r); x = parsed(files["record.json"]); given = Data(n => E.text(M0.parse_expression(v)) for (n, v) in d["values"])
    @test !haskey(r, "problems") && length(names) == 8 && all(n -> occursin(n, join(d["components"]) * join(d["geodesic"]["velocity"])), names)
    # Both requests keep every value as it was entered, in files of their own and in the record.
    @test parsed(files["request.json"])["values"] == x["request"]["values"] == d["values"] && parsed(files["previous-request.json"])["values"] == x["previous_request"]["values"] == old["values"] && all(n -> d["values"][n] != old["values"][n], names)
    @test E.digest(parsed(files["request.json"])) == E.digest(x["request"]) == x["digest"] == E.read_request(d).digest && E.digest(parsed(files["previous-request.json"])) == E.digest(x["previous_request"]) == x["revision"]["digest"] == E.read_request(old).digest
    @test [c["field"] => (c["from"], c["to"]) for c in x["revision"]["changes"]] == ["values.$n" => (old["values"][n], d["values"][n]) for n in sort(names)]
    # The run and every grid of a figure keep the constants of the calculation.
    grids = [g["constants"] for f in x["figures"] for g in f["record"]["grids"]]; @test x["results"]["run"]["constants"] == given && length(grids) == 4 && all(==(given), grids) && given["text"] == "1/10"
    # These names stand as keys at no other place, so the display data is gone. Before, there is some of every kind.
    places_ = ["request.values", "previous_request.values", "results.run.constants", ("figures.$(k - 1).record.grids.$(j - 1).constants" for (k, f) in enumerate(x["figures"]) for j in eachindex(f["record"]["grids"]))...]
    @test sort(display_keys(x)) == sort(["$p.$n" for p in places_ for n in E.DISPLAY]) && Set(last(split(p, '.')) for p in setdiff(display_keys(r), display_keys(x))) == Set(E.DISPLAY)
    # With ordinary names the saved record is the same up to these names, so nothing else depends on them.
    word(t) = foldl((t, n) -> replace(t, Regex("(?<![A-Za-z0-9_\\\\])$n(?![A-Za-z0-9_])") => n * "x"), names; init=t)
    other(y) = y isa AbstractDict ? Data((haskey(y, "constructor") ? k * "x" : k) => k == "kind" ? v : other(v) for (k, v) in y) : y isa AbstractVector ? Any[other(v) for v in y] : y isa AbstractString ? word(y) : y
    ordinary, here = parsed(files_of(E.calculate(other(d)))["record.json"]), other(x); @test ordinary["digest"] != x["digest"] && ordinary["request"]["values"]["scenex"] == "1"
    for y in (ordinary, here); delete!(y, "digest"); delete!(y["revision"], "digest"); end; @test ordinary == here
end

@testset "tables as CSV" begin
    r = calculated("removed-point"); t = the_table(r, "samples"); rows = csv(files_of(r)["tables/samples.csv"])
    @test rows[1] == [c["id"] for c in t["columns"]] && length(rows) == 61 && all(row -> length(row) == length(rows[1]), rows) && allunique(rows[1])
    number = findall(c -> c["kind"] == "number", t["columns"]); @test all(((a, b),) -> all(j -> b[j] === nothing ? isempty(a[j]) : parse(Float64, a[j]) === Float64(b[j]), number), zip(rows[2:end], t["rows"]))       # every digit survives
    @test all(row -> parse(Float64, row[2]) == Float64(at(row[1])), rows[2:end])                 # the exact node and its number
    r = calculated("cylinder", "figure" => nothing); rows = csv(files_of(r)["tables/trajectory.csv"]); state = findfirst(==("status"), rows[1]); u = findfirst(==("u"), rows[1])
    @test [row[state] for row in rows[29:34]] == ["valid", "at_exit", "not_reached", "not_reached", "not_reached", "not_reached"] && [isempty(row[u]) for row in rows[29:34]] == [false, false, true, true, true, true] && all(row -> occursin("leaves the declared domain, which requires u < 7*pi/4", row[end]), rows[30:34])
    @test E.csv_cell("a,\"b\"\n") == "\"a,\"\"b\"\"\n\"" && csv("\"a,\"\"b\"\"\n\",2\n") == [["a,\"b\"\n", "2"]]
end

"The level texts of a picture that leave it at a side, if a letter is half as wide as its size."
function leaving(svg)
    width = parse(Float64, match(r"^<svg [^>]*? width=\"([\d.]+)\"", svg)[1]); found = String[]
    for m in eachmatch(r"<text ([^>]*)>(.*?)</text>", svg)
        given(k, otherwise) = (a = match(Regex("(?<![\\w-])$k=\"([^\"]*)\""), m[1]); a === nothing ? otherwise : a[1]); given("transform", "") == "" || continue
        s = replace(m[2], r"<[^>]*>" => "", r"&\w+;" => "x"); w = length(s) * parse(Float64, given("font-size", "13")) / 2; x = parse(Float64, given("x", "0")); left = x - w * get(Dict("end" => 1, "middle" => 1 / 2), given("text-anchor", "start"), 0)
        0 <= left && left + w <= width || push!(found, s)
    end
    found
end
@testset "figures as SVG" begin
    # A long title is broken into lines, and narrow domains, small numbers and a point at the edge stay readable.
    title = "A title of the greatest length that the calculator takes, which is far too long for a single line of a figure in a paper"; @test length(title) <= E.LIMITS.title
    for (name, changes...) in (("linear", "title" => title), ("linear", "title" => "x"^E.LIMITS.title), ("torus", "domain.0.upper" => "1/4"), ("torus", "domain.1.upper" => "1/4"), ("torus", "values.a" => "3000", "values.b" => "1000"), ("oscillator", "title" => title)), f in calculated(name, changes...)["figures"]
        haskey(f, "svg") && @test isempty(leaving(f["svg"]))
    end
    for name in ("sphere", "sphere-graph", "helix", "inflection", "oscillator", "cylinder"), f in get(calculated(name, "title" => "A <b> & \"c\" 'd'"), "figures", [])
        haskey(f, "svg") || continue; seen = elements(f["svg"]); ids = [m[1] for m in eachmatch(r" id=\"([^\"]+)\"", f["svg"])]
        @test seen[1] == "svg" && issubset(seen, ["svg", "title", "desc", "defs", "clipPath", "linearGradient", "stop", "g", "path", "rect", "circle", "line", "polyline", "polygon", "text", "tspan"]) && !occursin(r"\bon[a-z]+=|href|url\((?!#)|javascript"i, f["svg"]) && !occursin(r"NaN|\bInf\b", f["svg"]) && all(startswith(f["id"]), ids) && allunique(ids) && isempty(leaving(f["svg"]))
    end
end

@testset "names of unknowns in figures" begin
    # In the figures of curves and patches N is a unit normal, X a position, V a velocity, and so on. For unknowns they are only names. The axes carry the names, also long ones.
    for (a, b) in (("N", "P"), ("X", "V"), ("X", "X_"), ("curvature", "torsion"), ("population", "x"), ("K", "a_name_of_24_characters_"))
        r = calculated("oscillator", "parameters" => Any["t", a, b], "domain.1.parameter" => a, "domain.2.parameter" => b, "rates" => Any[b, "-$a"], "follow" => Any["$a^2 + $b^2"], "run.steps" => 8); solution, phase = r["figures"]; t = the_table(r, "trajectory")
        @test !haskey(r, "problems") && [l["text"] for l in solution["record"]["legend"]] == only(phase["record"]["panels"])["axes"] == [a, b] && column(t, a) ≈ cos.(column(t, "t_float64")) && column(t, b) ≈ -sin.(column(t, "t_float64"))
        @test all(f -> isempty(leaving(f["svg"])) && !occursin(r"unit normal|kappa|tau", join(f["caption"]) * f["svg"]), r["figures"])
    end
    # The same with one unknown, and with constants in the equation.
    for y in ("N", "X", "V", "curvature", "torsion"); r = calculated("linear", "parameters" => Any["t", y], "domain.1.parameter" => y, "rates" => Any["a*$y + b"]); f = only(r["figures"]); @test !haskey(r, "problems") && only(f["record"]["panels"])["axes"] == ["t", y] && !occursin(r"unit normal|kappa|tau", join(f["caption"]) * f["svg"]); end
end

@testset "LaTeX" begin
    texts = Dict(n => E.record_tex(calculated(n, (haskey(preset(n), "figure") ? ["figure" => nothing] : [])..., "title" => "Title_1 & 50% #\$^{x}\\y~ \"α ≤ π\"")) for n in ("sphere-graph", "cylinder", "helix", "linear", "cone"))
    # A formula never stands without its restrictions.
    s = texts["cone"]; K = s[findfirst("\\subsection*{Gaussian curvature}", s)[1]:end]; K = K[1:findnext("\\subsection*", K, 5)[1]-1]; @test occursin(raw"\condition{u^{2}+v^{2}>0}{fails at some points of the declared domain, for example at u = 0, v = 0}", K)
    @test occursin("Status: holds where the listed conditions hold.", K) && occursin(raw"\{x\}\textbackslash{}y\textasciitilde{}", s) && all(t -> endswith(t, "\\end{document}\n") && count("{", t) - count("\\{", t) == count("}", t) - count("\\}", t), values(texts))
    @test occursin("was stopped", E.record_tex(filter(p -> p.first != "outcome", calculated("inflection", "figure" => nothing))))
    tex = Sys.which("pdflatex")
    if tex === nothing
        @info "pdflatex was not found, so the documents were not typeset."; @test_skip tex !== nothing
    else
        mktempdir() do folder
            runs = map(collect(texts)) do (n, t)
                write(joinpath(folder, "$n.tex"), t); n => run(pipeline(Cmd(`$tex -interaction=nonstopmode -halt-on-error -no-shell-escape $n.tex`; dir=folder, ignorestatus=true); stdout=joinpath(folder, "$n.out")); wait=false)
            end
            for (n, p) in runs; wait(p); log_ = read(joinpath(folder, "$n.log"), String); p.exitcode == 0 || println(last(log_, 1500)); @test p.exitcode == 0 && isfile(joinpath(folder, "$n.pdf")) && !occursin("Missing character", log_); end
        end
    end
end
