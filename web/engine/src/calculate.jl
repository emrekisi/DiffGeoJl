# The calculation of a request. Every part of it is one stage. The results of a stage are sent as
# soon as they exist, so a calculation that is stopped leaves what was finished. A stage that fails
# leaves a message, and the others go on.

"A running calculation. `emit(name, value)` receives the parts of the record, and `memo` keeps results that several stages need."
struct Work
    request::Request
    emit::Function
    memo::Dict{Symbol,Any}
end
"Run one stage. A refusal of the package is reported in its words, any other error by its type only."
function stage(f, w::Work, title)
    w.emit("progress", title)
    try f() catch e
        e isa InterruptException && rethrow()
        w.emit("problems+", Data("part" => title, "message" => e isa PACKAGE_ERRORS ? explained(e) : "This part ended with an unexpected error of the type $(nameof(typeof(e)))."))
    end
    nothing
end
memo!(f, w::Work, key) = get!(f, w.memo, key)

# ---- what the request was understood as ----
applied(name, vars) = row(Any["mi", name], mo(APPLY), listed(math.(collect(vars))))
"The equation `name(variables) = value` as a line."
defined_as(name, letter_, vars, x) = line(applied(letter_, vars), "$name($(join(vars, ", ")))", x)
rate_line(y::Symbol, f::Ex) = line(raised(math(y), "′"), "$y'", f)

function statement_lines(x::Union{Curve,Surface})
    p = x.problem; flat_ = x isa Curve && x.dimension == 2
    Any[defined_as(x isa Curve ? "alpha" : "X", x isa Curve ? "α" : "X", p.parameters, flat_ ? p.components[1:2] : p.components)]
end
function statement_lines(q::InitialValueProblem)
    s = q.system; t = DiffGeoJl.parameter(s); at = math(q.start)
    Any[(rate_line(y, f) for (y, f) in zip(DiffGeoJl.unknowns(s), s.rates))..., (line(row(math(y), mo(APPLY), fenced(at)), "$y($(text(q.start)))", x) for (y, x) in zip(DiffGeoJl.unknowns(s), q.state))...]
end
"The conditions that the entered formulas need by themselves, for the values and for the first derivatives."
function inferred(x::Union{Curve,Surface})
    p = x.problem; DiffGeoJl.decide_all(p, [r for f in (M0.input_conditions, e -> M0.derivative_conditions(e, p.parameters)) for e in p.components for r in f(e)])
end
function inferred(q::InitialValueProblem)
    s = q.system; unique(DiffGeoJl.condition_key, [DiffGeoJl.decide_all(s.problem, [r for e in s.rates for r in M0.input_conditions(e)]); q.conditions...])
end
conventions(c::Curve) = c.dimension == 2 ? ["The plane curve is treated as a curve in space with z = 0.", torsion_words(c)] : [torsion_words(c)]
torsion_words(c::Curve) = c.problem.torsion === :C3 ? "Torsion with dB/ds = -tau N (convention C3)." : "Torsion with dB/ds = tau N (do Carmo 2016, section 1-5)."
conventions(s::Surface) = ["Unit $(DiffGeoJl.normal_text(s)). It says nothing about an inner or outer side.", "Shape operator S = -dN, second fundamental form h(v, w) = <S v, w>, mean curvature H = trace(S)/2."]
conventions(q::InitialValueProblem) = ["The first parameter is the independent variable. A numerical solution is computed only on request."]
"A list of the decimals that were entered, with the fractions they stand for."
function decimal_notes(x)
    found = String[]; visit(y, names=false) = y isa AbstractDict ? foreach(((k, v),) -> !names && k in ("title", "abstol", "reltol") || visit(v, k == "values"), sort!(collect(y); by=first)) : y isa AbstractVector ? foreach(visit, y) :
        y isa AbstractString ? append!(found, (m.match for m in eachmatch(r"(?<![\w.])\d*\.\d+", y))) : nothing
    visit(x)
    ["The decimal $d is the exact fraction $(text(parse_expression(d)))." for d in unique(found)[1:min(end, 6)]]
end

"""
The interpretation of a request: the statement as it was read, intervals, constants, hypotheses,
conventions, and what the formulas need by themselves with the decision about each condition. `figure`
lists the ranges that were given for the figure.
"""
function interpretation(r::Request)
    p = statement_of(r.object); d = r.data; system = r.object isa InitialValueProblem
    entered, exprs = system ? (d["rates"], r.object.system.rates) : (d["components"], p.components)
    names_ = system ? ["$y'" for y in p.parameters[2:end]] : ["x", "y", "z"]
    conditions = conditions_data(inferred(r.object), p.parameters); values_ = Dict(r.values)
    relations(xs, kind) = Any[merge(shown(x), Data("kind" => kind)) for x in xs]
    Data("statement" => statement_lines(r.object), "parameters" => Any[string(v) for v in p.parameters], "constants" => Any[merge(shown(var(c)), Data("name" => string(c), "value" => haskey(values_, c) ? text(values_[c]) : nothing)) for c in p.constants],
        "components" => Any[merge(shown(x), Data("name" => n, "entered" => s)) for (n, s, x) in zip(names_, entered, exprs)],
        "domain" => Any[merge(shown(v, i), Data("name" => string(v))) for (v, i) in zip(p.parameters, p.domain)],
        "figure" => Any[merge(shown(v, i), Data("name" => string(v))) for (v, (i, _)) in zip(p.parameters, something(get(r.parts, :figure, nothing), ())) if i !== nothing],
        "hypotheses" => Any[relations(p.assumptions, "constants"); relations(p.joint, "parameters")], "inferred" => conditions,
        "conventions" => Any[conventions(r.object)...], "notes" => Any[decimal_notes(d); isempty(r.values) || length(r.values) < length(p.constants) ? String[] :
            ["Formulas keep the constants as symbols. The values $(join(("$k = $(text(v))" for (k, v) in r.values), ", ")) are used in figures, tables and numerical solutions only."]; "Lengths and curvatures have no units."])
end
"What changed against the request that this one was derived from."
revision(r::Request) = r.previous === nothing ? nothing : Data("digest" => r.previous.digest, "changes" => changes(r.previous.data, r.data))

# ---- exact quantities ----
item(id, title, symbol, name, compute) = (; id, title, symbol, name, compute)
curve_prime(n) = raised(letter("α"), "′"^n)
const CURVE_ITEMS = Dict(
    "velocity" => item("velocity", "Velocity", curve_prime(1), "alpha'", DiffGeoJl.velocity), "acceleration" => item("acceleration", "Acceleration", curve_prime(2), "alpha''", DiffGeoJl.acceleration),
    "third_derivative" => item("third_derivative", "Third derivative", curve_prime(3), "alpha'''", DiffGeoJl.third_derivative),
    "speed" => item("speed", "Speed", fenced(curve_prime(1), "|", "|"), "|alpha'|", speed), "curvature" => item("curvature", "Curvature", letter("κ"), "kappa", curvature),
    "torsion" => item("torsion", "Torsion", letter("τ"), "tau", torsion), "tangent" => item("tangent", "Unit tangent", letter("T"), "T", DiffGeoJl.tangent),
    "principal_normal" => item("principal_normal", "Principal normal", letter("N"), "N", DiffGeoJl.principal_normal), "binormal" => item("binormal", "Binormal", letter("B"), "B", DiffGeoJl.binormal))
const DET_G = row(Any["mi", "det"], mo(APPLY), THIN, letter("g"))
"The determinant of the first fundamental form."
metric_determinant(s::Surface) = DiffGeoJl.scalar_quantity(s.problem, "det g") do p
    i = DiffGeoJl.first_order(p); i.reqs, () -> i.E * i.G - i.F^2
end
const SURFACE_ITEMS = Dict(
    "metric" => item("metric", "First fundamental form", letter("g"), "g", metric), "metric_determinant" => item("metric_determinant", "Determinant of the first fundamental form", DET_G, "det g", metric_determinant),
    "area_density" => item("area_density", "Area density", Any["msqrt", DET_G], "sqrt(det g)", DiffGeoJl.area_density), "unit_normal" => item("unit_normal", "Unit normal", letter("N"), "N", DiffGeoJl.unit_normal),
    "second_form" => item("second_form", "Second fundamental form", letter("h"), "h", DiffGeoJl.second_form), "shape_operator" => item("shape_operator", "Shape operator", letter("S"), "S", DiffGeoJl.shape_operator),
    "gaussian_curvature" => item("gaussian_curvature", "Gaussian curvature", letter("K"), "K", DiffGeoJl.gaussian_curvature),
    "metric_curvature" => item("metric_curvature", "Gaussian curvature from the metric alone", letter("K"), "K", s -> DiffGeoJl.gaussian_curvature(s; method=:metric)),
    "mean_curvature" => item("mean_curvature", "Mean curvature", letter("H"), "H", DiffGeoJl.mean_curvature),
    "mean_curvature_vector" => item("mean_curvature_vector", "Mean curvature vector", row(letter("H"), mo(TIMES), letter("N")), "H N", DiffGeoJl.mean_curvature_vector),
    "principal_curvatures" => item("principal_curvatures", "Principal curvatures", letter("k"), "k", DiffGeoJl.principal_curvatures),
    "christoffel" => item("christoffel", "Christoffel symbols", letter("Γ"), "Gamma", DiffGeoJl.christoffel))
"The results that stand behind a name in the list `quantities` of a request."
items(::Curve, name) = [CURVE_ITEMS[name]]
function items(s::Surface, name)
    name == "partial_derivatives" || return [SURFACE_ITEMS[name]]
    p = s.problem; places = [(1,), (2,), (1, 1), (1, 2), (2, 2)]; called(by) = ["X_" * join(p.parameters[collect(idx)], by) for idx in places]
    by = allunique(called("")) ? "" : "_"                                         # with the parameters u and uu, X_uu would stand for two derivatives
    map(places, called(by)) do idx, name
        item(name, "Derivative `$name`", partial(p, idx; apart=!isempty(by)), name, x -> DiffGeoJl.partial_derivative(x, p.parameters[collect(idx)]...))
    end
end
result(w::Work, x) = memo!(() -> x.compute(w.request.object), w, Symbol(x.id))
result(w::Work, object, name::String) = result(w, only(items(object, name)))
quantity_data(x::NamedTuple, q::PrincipalCurvatures) = principal_data(q)
quantity_data(x::NamedTuple, q) = quantity_data(x.id, x.title, x.symbol, x.name, q)
"The identities that the package checks by exact algebra after a calculation."
function identities_data(object)
    found = object isa Curve ? DiffGeoJl.frame_identities(DiffGeoJl.frenet_frame(object)) : DiffGeoJl.surface_identities(object)
    n = count(==(:proved) ∘ last, found)
    Data("id" => "identities", "title" => "Identities checked by exact algebra", "status" => n == length(found) ? "proved" : "unresolved", "entries" => Any[], "conditions" => Any[], "convention" => "", "rules" => Any[],
        "lines" => Any[Data("text" => name, "parts" => styled("`$name`"), "status" => string(s)) for (name, s) in found],
        "reason" => n == length(found) ? "" : "An identity that is unresolved was not disproved. The algebra did not decide it.")
end
function quantities_stage(w::Work)
    object = w.request.object
    for name in w.request.parts[:quantities]
        if name == "identities"
            stage(() -> w.emit("results.quantities+", identities_data(object)), w, "Identities")
        else
            for x in items(object, name); stage(() -> w.emit("results.quantities+", quantity_data(x, result(w, x))), w, DiffGeoJl.plain(x.title)); end
        end
    end
end

"An arc length or an arc coordinate at a value, with the integral if no closed form was found."
function integral_line(symbol, name, i::FormalIntegral)
    x = math(i.variable); body = row(Any["msubsup", mo("∫"), math(i.lower), math(i.upper)], bracketed(i.integrand, 2), GAP, Any["mi", "d"], x)
    out = Data("text" => "$name = $i"); t = equals(symbol, body); out["math"] = t; out["latex"] = String(strip(latex(t))); out
end
function arc_stage(w::Work, c::Curve, (; from, to))
    t = only(c.problem.parameters); vars = [t]; s = DiffGeoJl.arc_coordinate(c, from); lines = Any[]
    for x in s.pieces; push!(lines, defined_as("s", "s", vars, x.primitive), merge(shown(t, x.interval), Data("role" => "interval"))); end
    isempty(s.pieces) && s.integral !== nothing && push!(lines, integral_line(applied("s", vars), "s($t)", s.integral), merge(shown(t, s.interval), Data("role" => "interval")))
    w.emit("results.quantities+", Data("id" => "arc_coordinate", "title" => "Arc length from $t = $(text(from))", "status" => string(s.status), "lines" => lines, "entries" => Any[entry("s", s.value)],
        "conditions" => conditions_data(s.conditions, c.problem.parameters), "convention" => "s is negative before $t = $(text(from))", "rules" => Any[], "reason" => s.reason))
    to === nothing && return
    v = DiffGeoJl.arc_length(c, from, to); value = v.value !== nothing ? line(letter("L"), "L", v.value) : v.integral !== nothing && v.status in (:valid, :conditional) ? integral_line(letter("L"), "L", v.integral) : nothing
    w.emit("results.quantities+", Data("id" => "arc_length", "title" => "Length between $t = $(text(from)) and $t = $(text(to))", "status" => string(v.status), "lines" => value === nothing ? Any[] : Any[value], "entries" => Any[entry("L", v.value)],
        "conditions" => conditions_data(v.conditions, c.problem.parameters), "convention" => "", "rules" => Any[v.rules...], "reason" => v.reason))
end

# ---- exact points ----
"Quantities that are evaluated at every requested point, besides the position."
evaluated(r::Request) = filter(!=("identities"), r.parts[:quantities])
function value_data(id, title, q::PrincipalCurvatures, at, values)
    r = evaluate_at(q, at...); out = merge(titled(id, title), Data("status" => string(r.status), "reason" => r.reason))
    r.k1 === nothing && return out
    ks = r.multiplicity === :repeated ? [r.k1] : [r.k1, r.k2]; label(n) = r.multiplicity === :repeated ? ("k1 = k2", equals(Any["msub", letter("k"), mn(1)], Any["msub", letter("k"), mn(2)])) : ("k$n", Any["msub", letter("k"), mn(n)])
    lines = [line(label(n)[2], label(n)[1], k) for (n, k) in enumerate(ks)]
    out["text"] = join((x["text"] for x in lines), ", "); all(x -> haskey(x, "math"), lines) && (out["math"] = row(Iterators.flatten((n == 1 ? (x["math"],) : (mo(","), GAP, x["math"])) for (n, x) in enumerate(lines))...); out["latex"] = String(strip(latex(out["math"]))))
    out["multiplicity"] = string(r.multiplicity); out["eigenspaces"] = Any[Data("dimension" => length(basis), "basis" => Any[DiffGeoJl.show_value(Tuple(v)) for v in basis]) for (_, basis) in r.spaces]
    s = isempty(values) ? r : evaluate_at(q, at..., values...)
    s.k1 === nothing || (out["numbers"] = Any[nearest(s.k1), nearest(s.k2)]; isempty(values) || s.k1 == r.k1 && s.k2 == r.k2 || (out["special"] = "k1 = $(text(s.k1)), k2 = $(text(s.k2))"))
    out
end
function value_data(id, title, q::ArrayQuantity{3}, at, values)
    r = evaluate_at(q, at...); out = merge(titled(id, title), Data("status" => string(r.status), "reason" => r.reason))
    r.value === nothing && return out
    at_point = ArrayQuantity{3}(q.name, q.problem, q.dimensions, r.status, r.value, (), "", (), ""); out["text"] = join(DiffGeoJl.entry_lines(at_point), ", ")
    s = isempty(values) ? r : evaluate_at(q, at..., values...)
    s.value === nothing || (out["numbers"] = Any[nearest(s.value[k, i, j]) for k in 1:2 for i in 1:2 for j in 1:2])
    out
end
"The exact rank of a patch at a point and what numbers of type Float64 show of it."
function rank_data(s::Surface, at, values)
    r = DiffGeoJl.rank_at(s, at...); out = Data("membership" => string(r.membership), "exact" => string(r.exact), "determinant" => r.exact_determinant === nothing ? nothing : text(r.exact_determinant), "reason" => r.reason)
    r.exact_determinant === nothing || (out["line"] = line(DET_G, "det g", r.exact_determinant))
    if length(values) == length(s.problem.constants)
        n = DiffGeoJl.rank_at(s, at..., values...; T=Float64)
        merge!(out, Data("special" => string(n.exact), "numeric" => string(n.numeric), "sine" => plain(n.sine), "tolerance" => plain(n.tolerance)))
        n.exact === :rank_two && n.numeric === :unresolved && (out["warning"] = "The exact rank is two, but rounding to Float64 does not separate the two tangent vectors.")
    end
    out
end
function points_stage(w::Work)
    r = w.request; object = r.object; p = object.problem; given = length(r.values) == length(p.constants) ? r.values : Pair{Symbol,Ex}[]
    for (k, xs) in enumerate(r.parts[:points])
        stage(w, "Point $k") do
            at = [v => x for (v, x) in zip(p.parameters, xs)]; position = memo!(() -> DiffGeoJl.position_of(p), w, :position)
            values_ = Any[value_data("position", "Position", position, at, given)]
            out = Data("label" => "P$k", "at" => point_data(p.parameters, xs), "status" => values_[1]["status"], "values" => values_)
            object isa Surface && (out["rank"] = rank_data(object, at, given))
            for name in evaluated(r), x in items(object, name)
                q = try result(w, x) catch e; e isa PACKAGE_ERRORS || rethrow(); continue end          # the stage of this quantity has reported it
                push!(values_, value_data(x.id, x.title, q, at, given))
            end
            w.emit("results.points+", out)
        end
    end
end

# ---- equations and solutions ----
function check_data(id, title, k::SolutionCheck)
    t = DiffGeoJl.parameter(k.system); residual(r) = merge(shown(r.value), Data("equation" => r.equation, "status" => string(r.status), "witness" => Any["$v = $(text(x))" for (v, x) in r.witness]))
    Data("id" => id, "title" => title, "status" => string(k.status), "interval" => shown(t, k.interval), "functions" => Any[defined_as(string(y), string(y), [t], f) for (y, f) in k.functions],
        "equations" => Any[residual(r) for r in k.equations], "initial" => Any[residual(r) for r in k.initial], "conditions" => conditions_data(k.conditions, k.system.problem.parameters), "reason" => k.reason)
end
function exact_stage(w::Work, q::InitialValueProblem)
    r = memo!(() -> DiffGeoJl.exact_solution(q), w, :exact); y = first(DiffGeoJl.unknowns(q)); t = DiffGeoJl.parameter(q)
    branches = Any[Data("case" => b.case, "parts" => styled("`$(b.case)`"), "line" => defined_as(string(y), string(y), [t], b.value), "value" => text(b.value), "check" => check_data("exact", "Substitution into the problem", b.check)) for b in r.branches]
    w.emit("results.exact_solution", Data("status" => string(r.status), "interval" => shown(t, r.interval), "coefficient" => r.coefficient === nothing ? nothing : text(r.coefficient),
        "forcing" => r.forcing === nothing ? nothing : text(r.forcing), "branches" => branches, "reason" => r.reason))
end
"Check proposed functions on an interval. Their derivatives are filled in where the equations name them."
function proposed_stage(w::Work, q::InitialValueProblem, names_, functions, on)
    k = memo!(() -> DiffGeoJl.check_solution(q, (names_ .=> functions)...; on), w, :check)
    w.emit("results.checks+", check_data("proposed", "Proposed functions", k))
end

"The requested times from `start` to `to`, both included, as exact values."
requested_times(start::Ex, to::Ex, n::Int) = Ex[k == 0 ? start : k == n ? to : M0.simplify_ex(M0.Ctx(), start + num(k // n) * (to - start)) for k in 0:n]
"The settings of a run, the exit, the boundaries and the report of the solver."
function run_data(r::NumericalSolution, run)
    point(x) = x === nothing ? nothing : Data("t" => plain(x.t), "state" => Any[plain(y) for y in x.state]); d = r.diagnostics
    Data("status" => string(r.status), "reason" => r.reason, "target" => text(r.target), "constants" => Data(string(k) => text(x) for (k, x) in r.constants), "requested" => length(r.samples),
        "counts" => Data(string(s) => count(x -> x.status === s, r.samples) for s in unique(x.status for x in r.samples)), "event" => r.event === nothing ? nothing :
            Data("restriction" => r.event.restriction, "inside" => point(r.event.inside), "outside" => point(r.event.outside)), "last" => point(r.last), "unresolved" => point(r.unresolved),
        "boundaries" => Any[Data("restriction" => b.restriction, "kind" => string(b.kind)) for b in r.boundaries], "settings" => Data("method" => run.method, "abstol" => run.abstol, "reltol" => run.reltol, "max_steps" => run.max_steps),
        "diagnostics" => Data(string(k) => plain(getfield(d, k)) for k in fieldnames(typeof(d))))
end
"Exact function of the independent variable that a run can be compared with, by unknown, and where it comes from."
function reference(w::Work, q::InitialValueProblem)
    k = get(w.memo, :check, nothing)
    k !== nothing && k.status in (:verified, :conditional) && return "proposed", collect(k.functions)
    q.kind === :general && length(DiffGeoJl.unknowns(q)) == 1 && "exact_solution" in w.request.parts[:quantities] || return "", Pair{Symbol,Ex}[]
    e = DiffGeoJl.exact_solution(isempty(w.request.values) ? q : DiffGeoJl.specialize(q, w.request.values...))
    length(e.branches) == 1 && e.status in (:verified, :conditional) ? ("exact", [only(DiffGeoJl.unknowns(q)) => only(e.branches).value]) : ("", Pair{Symbol,Ex}[])
end
"""
Integrate `q` and report every requested time. `more` lists further columns as `(id, title,
expressions)`. Each column of `kept` is an expression whose change since the start is reported too.
"""
function run_stage(w::Work, q::InitialValueProblem, run, more, kept)
    times = requested_times(q.start, run.to, run.steps)
    r = DiffGeoJl.numerical_solution(q, run.to; method=METHODS[run.method](), at=times, constants=Tuple(w.request.values), abstol=run.abstol, reltol=run.reltol, max_steps=run.max_steps)
    w.memo[:run] = r; w.emit("results.run", run_data(r, run)); t = string(DiffGeoJl.parameter(q)); ys = DiffGeoJl.unknowns(q)
    columns = Any[column(t, "exact"), column("$(t)_float64", "number", t), column("status", "status"), (column(string(y), "number") for y in ys)...]; n = length(times)
    cells = Any[Any[text(x) for x in times], Any[x.t for x in r.samples], Any[string(x.status) for x in r.samples]]
    given(x) = x.status in (:valid, :at_exit) && !ismissing(x.state)
    for k in eachindex(ys); push!(cells, Any[given(x) ? plain(x.state[k]) : nothing for x in r.samples]); end
    function add(ids, titles, es)
        found = DiffGeoJl.evaluate_along(r, es)
        for (k, (id, title)) in enumerate(zip(ids, titles)); push!(columns, column(id, "number", title)); push!(cells, Any[ismissing(x) ? nothing : plain(x[k]) for x in found]); end
    end
    for (ids, titles, es) in more; add(ids, titles, es); end
    for (id, title, e) in kept; add([id], [title], [e]); end
    valid = findall(x -> x.status === :valid, r.samples); start_values = Dict{Symbol,Ex}([DiffGeoJl.parameter(q) => q.start; collect(zip(ys, q.state))])
    "The differences to exact references. They are computed at the requested times with 256 bits."
    function compare(ids, titles, pairs)
        (isempty(valid) || isempty(pairs)) && return
        c = DiffGeoJl.compare_along(r, pairs...)
        for (id, title, xs) in zip(ids, titles, c.errors); col = Any[nothing for _ in 1:n]; col[valid] = Any[plain(x) for x in xs]; push!(columns, column(id, "difference", title)); push!(cells, col); end
        w.emit("results.comparisons+", Data("kind" => startswith(first(ids), "change") ? "change" : "difference", "names" => Any[titles...], "largest" => Any[plain(x) for x in c.largest], "last" => Any[plain(x) for x in c.final], "times" => length(valid)))
    end
    compare(["change_$id" for (id, _, _) in kept], ["$title − its value at the start" for (_, title, _) in kept], [e => substitute(e, start_values) for (_, _, e) in kept])
    kind, functions = reference(w, q); against = kind == "exact" ? "exact solution" : "proposed function"
    compare(["$(y)_difference" for (y, _) in functions], ["$y − $against" for (y, _) in functions], functions)
    push!(columns, column("reason", "text")); push!(cells, Any[x.status === :valid ? "" : r.reason for x in r.samples])
    w.emit("tables+", table("trajectory", "Solution at the requested times", distinct(columns), [Any[c[k] for c in cells] for k in 1:n]))
    w.emit("tables+", table("steps", "Accepted steps of the solver", distinct([column("step", "number"); column(t, "number"); [column(string(y), "number") for y in ys]]), [Any[k - 1, plain(x.t), (plain(y) for y in x.state)...] for (k, x) in enumerate(r.steps)]))
    r
end

# ---- figures ----
"Everything of a figure that JSON can hold."
jsonable(x::AbstractDict) = Data(string(k) => jsonable(v) for (k, v) in x)
jsonable(x::Union{AbstractVector,Tuple}) = Any[jsonable(y) for y in x]
jsonable(x) = plain(x)
"The record of a figure without the versions, which the record of the calculation holds once."
figure_data(f::FigureDescription) = delete!(jsonable(DiffGeoJl.figure_record(f)), "environment")
function emit_plane(w::Work, id, title, f::FigureDescription)
    w.emit("figures+", Data("id" => id, "title" => title, "kind" => "plane", "svg" => plane_svg(f, id), "caption" => Any[DiffGeoJl.plain(x) for x in DiffGeoJl.caption(f)], "record" => figure_data(f)))
end
function emit_space(w::Work, id, title, f::FigureDescription, scene)
    w.emit("figures+", Data("id" => id, "title" => title, "kind" => "space", "scene" => scene, "caption" => Any[DiffGeoJl.plain(x) for x in DiffGeoJl.caption(f)], "record" => figure_data(f)))
end
"The ranges and nodes of a figure in the form that `sample_grid` takes."
function sampling(r::Request)
    p = statement_of(r.object); parts = r.parts[:figure]
    [v => i for (v, (i, _)) in zip(p.parameters, parts) if i !== nothing], Tuple(n for (_, n) in parts), Tuple(r.values)
end
"The evaluated points as dots in the figure, where the position exists. They come from the exact values and not from the samples."
function points_scene(w::Work, f::FigureDescription)
    p = only(f.panels); found = Tuple{String,NTuple{3,Float64}}[]
    for (k, xs) in enumerate(w.request.parts[:points])
        r = evaluate_at(memo!(() -> DiffGeoJl.position_of(w.request.object.problem), w, :position), (statement_of(w.request.object).parameters .=> xs)..., w.request.values...)
        r.value === nothing && continue
        x = nearest.(collect(r.value)); any(isnothing, x) || push!(found, ("P$k", Tuple(x)))
    end
    isempty(found) ? nothing : Data("id" => "evaluated", "type" => "points", "points" => flat(p, last.(found)), "names" => styled_lines(first.(found)), "offsets" => Any[Any[9, 6] for _ in found],
        "color" => DiffGeoJl.INK, "visible" => true, "legend" => Any[Data("kind" => "point", "color" => DiffGeoJl.INK, "text" => styled("evaluated point"))])
end
"A layer in the colours of a scalar, or nothing if no sample of it is valid."
colored(f) = try f() catch e; e isa ProblemError || rethrow(); nothing end
present(xs) = filter(!isnothing, xs)
named(title, default) = isempty(title) ? default : title

function curve_figure(w::Work, c::Curve)
    ranges, nodes, constants = sampling(w.request); frame = memo!(() -> DiffGeoJl.frenet_frame(c), w, :frame); g = sample_grid(c, frame, ranges...; nodes=only(nodes), constants)
    w.emit("tables+", grid_table("samples", "Samples of the curve", g)); title = named(w.request.data["title"], "Curve")
    base = DiffGeoJl.path_layer(g; color=DiffGeoJl.SERIES[1], width=3); usable(name) = any(DiffGeoJl.drawable, g[name].status)
    frames = DiffGeoJl.frame_layers(g, Tuple(n for n in (:T, :N, :B) if usable(n) && (c.dimension == 3 || n !== :B)); every=max(1, cld(length(g.nodes[1]), 6)))
    if c.dimension == 3
        f = DiffGeoJl.space_figure(base, frames...; title); ids = ["curve"; [string(l.quantity) for l in frames]]
        colors = present([colored(() -> DiffGeoJl.path_layer(g; color=n, width=3)) for n in (:curvature, :torsion)])
        scene = space_scene(f, ids; colored=Dict("curve" => colors), table="samples", moving=Any["T", "N", "B"], arrow=isempty(frames) ? 0.0 : first(frames).factor)
        extra = points_scene(w, f); extra === nothing || push!(scene["layers"], extra)
        emit_space(w, "curve", "Curve in space", f, scene)
    else
        emit_plane(w, "curve", "Curve in the plane", DiffGeoJl.plane_figure(base, frames...; title, size=PLANE))
    end
    for (name, words) in ((:curvature, "Curvature"), (:torsion, "Torsion"))
        (name === :torsion && c.dimension == 2 || !usable(name)) && continue
        stage(() -> emit_plane(w, string(name), words, DiffGeoJl.plane_figure(DiffGeoJl.path_layer(g, name); title=words, size=GRAPH)), w, "Graph of the $(lowercase(words))")
    end
end
"The samples of a patch, with both curvatures and the unit normal where the patch has them."
function patch_grid(w::Work, s::Surface)
    ranges, nodes, constants = sampling(w.request); quantities = Pair{Symbol,Any}[]
    for (name, id) in ((:K, "gaussian_curvature"), (:H, "mean_curvature"), (:N, "unit_normal"))
        q = try result(w, s, id) catch e; e isa PACKAGE_ERRORS || rethrow(); continue end
        q.value === nothing || push!(quantities, name => q)
    end
    sample_grid(s, ranges..., quantities...; nodes, constants)
end
function surface_figure(w::Work, s::Surface)
    g = patch_grid(w, s); w.emit("tables+", grid_table("samples", "Samples of the patch", g)); has(name) = any(q -> q.name === name && any(DiffGeoJl.drawable, q.status), g.quantities)
    colors = present([has(n) ? colored(() -> DiffGeoJl.patch_layer(g; color=n)) : nothing for n in (:K, :H)]); base = isempty(colors) ? DiffGeoJl.patch_layer(g) : first(colors)
    layers, ids = DiffGeoJl.Layer[base], ["patch"]; m, n = length.(g.nodes)
    has(:N) && (push!(layers, DiffGeoJl.arrow_layer(g, :N; every=(cld(m, 4), cld(n, 6)))); push!(ids, "normal"))
    r = get(w.memo, :run, nothing)
    if r !== nothing
        path = sample_grid(r, s); v = path[:V]; start = path.nodes[1][1]
        push!(layers, DiffGeoJl.path_layer(path; color=DiffGeoJl.SERIES[1], width=3.4, label="computed geodesic"), DiffGeoJl.point_layer(path; at=[start], names=["start"], label="start of the geodesic")); append!(ids, ["geodesic", "start"])
        any(!iszero, coalesce(v.values[1], (0.0, 0.0, 0.0))) && (push!(layers, DiffGeoJl.arrow_layer(path, :V; at=[start], color=DiffGeoJl.SERIES[2], label="initial velocity")); push!(ids, "velocity"))
    end
    f = DiffGeoJl.space_figure(layers...; title=named(w.request.data["title"], "Surface patch")); whole = Set([base.cells; base.bare])
    scene = space_scene(f, ids; colored=Dict("patch" => colors), table="samples"); plain_ = layer_scene(only(f.panels), DiffGeoJl.patch_layer(g))
    scene["layers"][1]["cells"] = plain_["cells"]                                 # all cells of the patch. Each colouring names those without a value.
    for (c, l) in zip(get(scene["layers"][1], "colorings", Any[]), colors); lost = Set(l.bare); c["bare"] = Int[k - 1 for (k, x) in enumerate(DiffGeoJl.patch_layer(g).cells) if x in lost]; end
    extra = points_scene(w, f); extra === nothing || push!(scene["layers"], extra)
    emit_space(w, "surface", "Surface in space", f, scene)
    for (name, l) in zip((c.scale.quantity for c in colors), colors)
        words = name === :K ? "Gaussian curvature" : "Mean curvature"
        stage(() -> emit_plane(w, "domain_$name", "$words over the parameter domain", DiffGeoJl.plane_figure(DiffGeoJl.patch_layer(g; color=name, over=:parameters); title="$words over the parameter domain", size=PLANE)), w, "$words over the parameter domain")
    end
end
"The development of a patch in the plane with the image of the geodesic, if the two metrics are proved to agree."
function development_figure(w::Work, s::Surface, d::Surface)
    ranges, nodes, constants = sampling(w.request); g = sample_grid(d, ranges...; nodes, constants); path = sample_grid(w.memo[:run], d)
    emit_plane(w, "development", "Development in the plane", DiffGeoJl.plane_figure(DiffGeoJl.patch_layer(g; label="development"), DiffGeoJl.path_layer(path; width=3, label="image of the geodesic"),
        DiffGeoJl.point_layer(path; at=[path.nodes[1][1]], names=["start"]); title="Development in the plane", size=PLANE))
end
"""
An unknown of a solution as a quantity of a grid, labelled with its name. Some names have a meaning of their own
there, such as X for the position and N for a unit normal. They are replaced by one that no unknown can have.
"""
sampled_unknown(r::NumericalSolution, y::Symbol) = y in (:X, :V, :N, :curvature, :torsion) ?
    Symbol("unknown ", y) => DiffGeoJl.written_quantity(r.problem.system.problem, length(string(y)) == 1 ? "`$y`" : string(y), [var(y)]) : y => var(y)
function solution_figures(w::Work, q::InitialValueProblem, r::NumericalSolution)
    t = DiffGeoJl.parameter(q); ys = DiffGeoJl.unknowns(q)[1:min(end, 3)]; quantities = [sampled_unknown(r, y) for y in ys]
    g = sample_grid(r, (var(t), var(ys[1])), quantities...); title = named(w.request.data["title"], "Solution")
    emit_plane(w, "solution", length(ys) == 1 ? "Solution" : "Solution, all unknowns", DiffGeoJl.plane_figure((DiffGeoJl.path_layer(g, name; color) for ((name, _), color) in zip(quantities, DiffGeoJl.SERIES))...; title, size=GRAPH,
        labels=("`$t`", length(ys) == 1 ? "`$(ys[1])`" : "unknowns")))
    length(DiffGeoJl.unknowns(q)) == 2 || return
    stage(w, "Phase plane") do
        plane = sample_grid(r, (var(ys[1]), var(ys[2]))); emit_plane(w, "phase", "Phase plane", DiffGeoJl.plane_figure(DiffGeoJl.path_layer(plane; label="computed solution"), DiffGeoJl.point_layer(plane; at=[plane.nodes[1][1]], names=["start"]); title="Phase plane", size=PLANE, labels=("`$(ys[1])`", "`$(ys[2])`")))
    end
end

# ---- the three kinds of problems ----
function geodesic_stages(w::Work, s::Surface, z)
    p = s.problem; e = DiffGeoJl.geodesic_equations(s; parameter=z.t, velocity=Tuple(z.rates)); q = DiffGeoJl.geodesic_problem(e, Tuple(z.velocity), (p.parameters .=> z.at)...; start=z.start)
    G = e.connection.value; primes = var.(Symbol.(p.parameters, "'")); acceleration_(k) = DiffGeoJl.quadratic(p.ctx, [G[k, 1, 1], 2 * G[k, 1, 2], G[k, 2, 2]], primes..., var(Symbol(p.parameters[k], "''")))
    v2 = DiffGeoJl.squared_speed(e); start_values = Dict{Symbol,Ex}([z.t => q.start; collect(zip(DiffGeoJl.unknowns(q), q.state))])
    initial = M0.simplify_ex(q.system.problem.ctx, substitute(v2, start_values)); drift = DiffGeoJl.derivative_along(e.system, v2)
    lines = Any[line(math(x), text(x), num(0)) for x in acceleration_.(1:2)]; speed_ = Any["msup", fenced(raised(letter("γ"), "′"), "|", "|"), mn(2)]
    w.emit("results.geodesic", Data("status" => string(e.status), "equations" => lines, "system" => statement_lines(q), "conditions" => conditions_data(unique(DiffGeoJl.condition_key, [e.conditions..., q.conditions...]), p.parameters),
        "squared_speed" => Data("line" => line(speed_, "|gamma'|^2", v2), "initial" => shown(initial), "conserved" => drift.value == num(0) ? "proved" : "unresolved"), "note" => sentence_or_empty(DiffGeoJl.velocity_note(q))))
    names_ = collect(p.parameters)
    z.proposed === nothing || stage(() -> proposed_stage(w, q, names_, z.proposed, z.proposed_on !== nothing ? z.proposed_on : z.run === nothing ? DiffGeoJl.domain(q)[1] : segment(q.start, z.run.to)), w, "Check of the proposed geodesic")
    developed = nothing
    z.development === nothing || stage(w, "Development") do
        d = surface(z.development, (v => i for (v, i) in zip(p.parameters, p.domain))...; constants=collect(p.constants), assumptions=collect(p.assumptions), joint=collect(p.joint)); same_ = DiffGeoJl.isometric(s, d)
        w.emit("results.development", Data("status" => same_ ? "proved" : "unresolved", "line" => defined_as("Y", "Y", p.parameters, d.problem.components),
            "reason" => same_ ? "Both patches have the same first fundamental form, so the map between them is a local isometry." : "The first fundamental forms were not proved to be equal. The second patch is not drawn as a development."))
        same_ && (developed = d)
    end
    z.run === nothing && return
    place_ = collect(p.components); more = Any[(["position_x", "position_y", "position_z"], ["x", "y", "z"], place_)]
    developed === nothing || push!(more, (["development_$k" for k in ("x", "y", "z")], ["development $k" for k in ("x", "y", "z")], collect(developed.problem.components)))
    kept = Any[("squared_speed", "squared speed", v2); [("follow_$k", text(x), x) for (k, x) in enumerate(z.follow)]]
    stage(() -> run_stage(w, q, z.run, more, kept), w, "Numerical geodesic")
    developed !== nothing && haskey(w.memo, :run) && w.request.parts[:figure] !== nothing && all(x -> x.problem.components[3] == num(0), (developed,)) && (w.memo[:development] = developed)
end
sentence_or_empty(s) = isempty(s) ? "" : sentence(s)
"The closed interval between two constants, in the order of their size."
segment(a::Ex, b::Ex) = DiffGeoJl.order_of(a, b) == M0.NEG ? closed_interval(b, a) : closed_interval(a, b)

function stages(w::Work, c::Curve)
    quantities_stage(w); parts = w.request.parts
    parts[:arc] === nothing || stage(() -> arc_stage(w, c, parts[:arc]), w, "Arc length")
    points_stage(w)
    parts[:figure] === nothing || stage(() -> curve_figure(w, c), w, "Samples and figures")
end
function stages(w::Work, s::Surface)
    quantities_stage(w); parts = w.request.parts; points_stage(w)
    parts[:geodesic] === nothing || stage(() -> geodesic_stages(w, s, parts[:geodesic]), w, "Geodesic equations")
    parts[:figure] === nothing || stage(() -> surface_figure(w, s), w, "Samples and figures")
    haskey(w.memo, :development) && stage(() -> development_figure(w, s, w.memo[:development]), w, "Figure of the development")
end
function stages(w::Work, q::InitialValueProblem)
    parts = w.request.parts; "exact_solution" in parts[:quantities] && stage(() -> exact_stage(w, q), w, "Exact solution")
    parts[:proposed] === nothing || stage(() -> proposed_stage(w, q, collect(DiffGeoJl.unknowns(q)), parts[:proposed], something(parts[:proposed_on], DiffGeoJl.domain(q)[1])), w, "Check of the proposed solution")
    run = parts[:run]; run === nothing && return
    kept = Any[("follow_$k", text(x), x) for (k, x) in enumerate(parts[:follow])]; stage(() -> run_stage(w, q, run, Any[], kept), w, "Numerical solution")
    haskey(w.memo, :run) && stage(() -> solution_figures(w, q, w.memo[:run]), w, "Figures")
end

"""
    calculate(r::Request, emit)

Calculate everything that the request asks for. `emit(name, value)` receives the parts of the record
in the form of `assemble!`, and with the name `progress` the title of each stage. The last
part, `outcome`, is missing in a record of a calculation that was stopped. `memo` keeps the
results of the package behind the record.
"""
function calculate(r::Request, emit; memo=Dict{Symbol,Any}())
    w = Work(r, emit, memo)
    emit("schema", RECORD_SCHEMA); emit("request", r.data); emit("digest", r.digest); emit("environment", environment())
    r.previous === nothing || (emit("previous_request", r.previous.data); emit("revision", revision(r)))
    stage(() -> emit("interpretation", interpretation(r)), w, "Interpretation")
    stages(w, r.object); emit("outcome", Data("status" => "finished"))
    nothing
end
"The record of a request as one piece of data."
function calculate(r::Request)
    record = Data(); calculate(r, (name, value) -> name == "progress" || assemble!(record, name, value))
    record
end
calculate(d::AbstractDict) = calculate(read_request(d))
