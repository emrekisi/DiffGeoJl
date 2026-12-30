# Portable requests and replay archives in TOML. Files are data: nothing in them
# is executed. All mathematics is stored as text in the grammar of parser.jl.

const REQUEST_KEYS = Set(["schema", "title", "kind", "parameters", "constants", "components",
    "domain", "joint", "assumptions", "torsion", "quantities", "sampling"])

struct Request
    title::String
    problem::Problem
    quantities::Vector{String}
    constants::Dict{Symbol,Ex}         # sampling substitution
    points::Vector{Vector{Ex}}
    # Names and counts are checked here. An undefined value such as 1/0 is kept
    # and masked as `invalid_point`, so the other points can still be computed.
    function Request(title, p, quantities, constants, points)
        c = Pair{Symbol,Ex}[Symbol(k) => Ex(v) for (k, v) in constants]
        allunique(first.(c)) || throw(ProblemError("a sampling constant is given twice"))
        if !isempty(points)
            foreach(y -> sample_point(p, named_constants(p, c), y), points)
        elseif !isempty(c)
            throw(ProblemError("sampling constants are given without sample points"))
        end
        new(title, p, quantities, Dict(c), points)
    end
end
"Build the same request natively. `points` holds exact coordinates."
Request(title, p::Problem, quantities; constants=(), points=()) = Request(title, p,
    collect(String, quantities), constants, [Ex[Ex(x) for x in y] for y in points])

function field(d, k, ::Type{T}, default...) where {T}
    haskey(d, k) || (isempty(default) ? throw(ProblemError("missing field '$k'")) : return default[1])
    d[k] isa T || throw(ProblemError("field '$k' has the wrong type"))
    d[k]
end
function strings(d, k, default...)
    v = field(d, k, AbstractVector, default...)
    all(x -> x isa String, v) || throw(ProblemError("field '$k' must be a list of strings"))
    String[v...]
end
only_keys(d, allowed, where) = (x = setdiff(keys(d), allowed); isempty(x) ||
    throw(ProblemError("unknown field(s) in $where: $(join(sort!(collect(x)), ", "))")))
name_symbol(s, lim) = length(s) <= lim.max_name && occursin(r"^[A-Za-z][A-Za-z0-9_]*$", s) ? Symbol(s) :
    throw(ProblemError("invalid name '$(first(s, 40))'"))

function read_interval(d, lim)
    only_keys(d, Set(["parameter", "lower", "upper", "lower_open", "upper_open"]), "domain")
    bound(k, inf) = (s = field(d, k, String); s == inf ? nothing : parse_expression(s; limits=lim))
    Interval(bound("lower", "-inf"), bound("upper", "inf"), field(d, "lower_open", Bool), field(d, "upper_open", Bool))
end
function read_request(d::AbstractDict; limits::Limits=LIMITS)
    only_keys(d, REQUEST_KEYS, "request")
    field(d, "schema", String) == SCHEMA || throw(ProblemError("unsupported schema"))
    exprs(k) = [parse_expression(s; limits) for s in strings(d, k)]
    rels(k) = (v = strings(d, k, String[]); length(v) > limits.max_relations ?
        throw(LimitError("more than $(limits.max_relations) relations")) : [parse_relation(s; limits) for s in v])
    names(k, default...) = (v = strings(d, k, default...); length(v) > limits.max_constants ?
        throw(LimitError("too many names in '$k'")) : [name_symbol(s, limits) for s in v])
    params = names("parameters")
    length(strings(d, "components")) == 3 || throw(ProblemError("three coordinates are required"))
    dom = field(d, "domain", AbstractVector)
    all(x -> x isa AbstractDict, dom) || throw(ProblemError("domain must be a list of tables"))
    [field(x, "parameter", String) for x in dom] == string.(params) ||
        throw(ProblemError("domain entries must follow the parameter order"))
    kind = field(d, "kind", String); tors = field(d, "torsion", String, "DoCarmo2016")
    kind in ("curve", "surface") || throw(ProblemError("kind must be curve or surface"))
    tors in ("DoCarmo2016", "C3") || throw(ProblemError("torsion convention must be DoCarmo2016 or C3"))
    p = Problem(Symbol(kind), params, exprs("components"), [read_interval(x, limits) for x in dom];
        constants=names("constants", String[]), assumptions=rels("assumptions"), joint=rels("joint"),
        torsion=Symbol(tors), limits)
    q = strings(d, "quantities")
    1 <= length(q) <= length(OPERATIONS) && allunique(q) || throw(ProblemError("invalid list of quantities"))
    foreach(n -> haskey(OPERATIONS, n) || throw(ProblemError("unknown quantity '$(first(n, 40))'")), q)
    s = field(d, "sampling", AbstractDict, Dict{String,Any}())
    only_keys(s, Set(["constants", "points"]), "sampling")
    c = field(s, "constants", AbstractDict, Dict{String,Any}())
    all(x -> x isa String, values(c)) || throw(ProblemError("sampling constants must be strings"))
    pts = field(s, "points", AbstractVector, [])
    length(pts) > limits.max_points && throw(LimitError("more than $(limits.max_points) sample points"))
    all(x -> x isa AbstractVector && all(y -> y isa String, x), pts) || throw(ProblemError("sample points must be lists of strings"))
    Request(field(d, "title", String, ""), p, q,
        Dict(name_symbol(k, limits) => parse_expression(v; limits) for (k, v) in c),
        [Ex[parse_expression(y; limits) for y in x] for x in pts])
end
function read_toml(path; max_bytes)
    filesize(path) > max_bytes && throw(LimitError("file larger than $max_bytes bytes"))
    s = read(path, String)
    isvalid(s) || throw(ParseError("file is not valid UTF-8"))
    d = TOML.tryparse(s)
    d isa TOML.ParserError && throw(ParseError("invalid TOML in $(basename(path))"))
    d
end
"Read a portable request file."
load_request(path; limits::Limits=LIMITS) = read_request(read_toml(path; max_bytes=limits.max_file_bytes); limits)

bound_text(x, inf) = x === nothing ? inf : text(x)
"Request as plain data, in the original order and before simplification."
function request_data(r::Request)
    p = r.problem
    d = Dict{String,Any}("schema" => SCHEMA, "title" => r.title, "kind" => string(p.kind),
        "parameters" => [string(s) for s in p.parameters], "constants" => [string(s) for s in p.constants],
        "components" => [text(x) for x in p.components], "joint" => [text(x) for x in p.joint],
        "assumptions" => [text(x) for x in p.assumptions], "torsion" => string(p.torsion),
        "quantities" => copy(r.quantities),
        "domain" => [Dict{String,Any}("parameter" => string(v), "lower" => bound_text(i.lo, "-inf"),
            "upper" => bound_text(i.hi, "inf"), "lower_open" => i.lo_open, "upper_open" => i.hi_open)
            for (v, i) in zip(p.parameters, p.domain)])
    isempty(r.points) || (d["sampling"] = Dict{String,Any}(
        "constants" => Dict{String,Any}(string(k) => text(v) for (k, v) in r.constants),
        "points" => [text.(x) for x in r.points]))
    d
end

condition_data(k::Condition) = Dict{String,Any}("relation" => string(k.requirement.relation),
    "expression" => text(k.reduced), "origin" => string(k.requirement.origin),
    "necessary" => k.requirement.necessary, "status" => string(k.status), "everywhere" => k.everywhere,
    "witness" => ["$v = $(text(x))" for (v, x) in k.witness], "rules" => sort!(collect(String, k.rules)))

"Compute everything a request asks for and return it as plain data."
respond(r::Request) = respond(r, compute(r.problem, r.quantities...))
function respond(r::Request, qs)
    p = r.problem
    out = Dict{String,Any}("rules_version" => RULES_VERSION,
        "interpretation" => Dict{String,Any}("statement" => delete!(request_data(r), "title"),
            "input_conditions" => [relation_text(x.relation, x.expr) for x in
                unique(y -> (y.relation, y.expr), reduce(vcat, input_conditions.(p.components)))]),
        "quantities" => [Dict{String,Any}("name" => q.name, "status" => string(q.status),
            "value" => q.value === nothing ? "" : text(q.value), "convention" => q.convention,
            "reason" => q.reason, "rules" => sort!(collect(String, q.rules)),
            "conditions" => [condition_data(k) for k in q.conditions]) for q in qs])
    if !isempty(r.points)
        out["samples"] = map(qs) do q
            s = sample(q, r.points; constants=r.constants)
            d = Dict{String,Any}("name" => q.name, "mask" => [string(x.status) for x in s],
                "exact" => [x.exact === nothing ? "" : text(x.exact) for x in s],
                "float64" => [ismissing(x.value) ? "" : repr(x.value) for x in s])
            p.kind === :curve && length(s) > 1 && (d["connected"] = connected_edges(q, s))
            d
        end
    end
    out
end
environment() = Dict{String,Any}("julia" => string(VERSION), "platform" => Sys.MACHINE,
    "Symbolics" => string(pkgversion(Symbolics)), "SymbolicUtils" => string(pkgversion(SymbolicUtils)),
    "prototype" => string(pkgversion(@__MODULE__)))
run_request(r::Request) = Dict{String,Any}("request" => request_data(r), "response" => respond(r),
    "environment" => environment())
run_request(path::AbstractString) = run_request(load_request(path))
"Write request, response and environment to one TOML file."
function save_archive(path, a::AbstractDict)
    open(io -> TOML.print(io, a; sorted=true), path, "w")
    path
end
save_archive(path, r::Request) = save_archive(path, run_request(r))

struct Discrepancy
    path::String
    saved::String
    recomputed::String
    note::String
end
Discrepancy(path, saved, recomputed) = Discrepancy(path, saved, recomputed, "")
Base.show(io::IO, d::Discrepancy) = print(io, d.path, ": saved ", repr(d.saved), ", recomputed ", repr(d.recomputed),
    isempty(d.note) ? "" : " (" * d.note * ")")

function compare!(out, path, a, b)
    if a isa AbstractDict && b isa AbstractDict
        for k in sort!(collect(union(keys(a), keys(b))))
            compare!(out, isempty(path) ? k : "$path.$k", get(a, k, nothing), get(b, k, nothing))
        end
    elseif a isa AbstractVector && b isa AbstractVector
        length(a) == length(b) || push!(out, Discrepancy(path * ".length", string(length(a)), string(length(b))))
        for i in 1:min(length(a), length(b)); compare!(out, "$path[$i]", a[i], b[i]); end
    elseif endswith(path, r"float64\[\d+\]") && a isa String && b isa String
        x, y = tryparse(Float64, a), tryparse(Float64, b)
        same = x === nothing || y === nothing ? a == b : isapprox(x, y; rtol=1e-12)
        same || push!(out, Discrepancy(path, a, b))
    elseif a != b || typeof(a) != typeof(b)
        show_side(x) = x === nothing ? "(missing)" : string(x)
        push!(out, Discrepancy(path, show_side(a), show_side(b)))
    end
    out
end
"Strict comparison of two responses: domains, conditions, statuses, formulas, masks."
compare_responses(a, b) = compare!(Discrepancy[], "", a, b)

"""
    replay(path)

Recompute an archive from its request and list every difference from the saved
response. A formula that is written differently goes to `rewritten` only if it is
proved equal and proved to be defined wherever the original conditions hold.
Anything less certain stays in `discrepancies`, with a note.
"""
function replay(path)
    d = read_toml(path; max_bytes=2_000_000)
    only_keys(d, Set(["request", "response", "environment"]), "archive")
    r = read_request(field(d, "request", AbstractDict))
    qs = compute(r.problem, r.quantities...)
    new = respond(r, qs)
    all_differences = compare_responses(field(d, "response", AbstractDict, Dict{String,Any}()), new)
    discrepancies, rewritten = Discrepancy[], Discrepancy[]
    for x in all_differences
        m = match(r"^quantities\[(\d+)\]\.value$", x.path)
        i = m === nothing ? 0 : parse(Int, m[1])
        note = i in eachindex(qs) && x.saved ∉ ("", "(missing)") && qs[i].value !== nothing ?
            rewrite_problem(qs[i], x.saved) : "not a formula"
        note === nothing ? push!(rewritten, x) :
            push!(discrepancies, Discrepancy(x.path, x.saved, x.recomputed, note == "not a formula" ? "" : note))
    end
    env = compare!(Discrepancy[], "", field(d, "environment", AbstractDict, Dict{String,Any}()), environment())
    (; discrepancies, rewritten, environment_changes=env, response=new)
end
"Rules that may also use the conditions attached to a quantity."
function conditional_ctx(q::Quantity)
    c = q.problem.ctx
    d = Ctx(c.atoms, c.info, Dict(), copy(c.facts), c.bounds, Dict(), Dict())
    for k in q.conditions
        r = k.requirement
        label = "condition " * brief(text(k))
        if r.relation === :nonzero           # each factor is nonzero
            for (b, _) in factorize(d, normal(d, r.expr).num)[2]
                push!(d.facts, SignFact(b, NEG | POS, label, false))
            end
            forget!(d)
        else
            add_fact!(d, Relation(r.expr, r.relation === :positive ? :> : :>=, num(0)), label, false)
        end
    end
    d
end
"""
Return `nothing` if the saved formula may replace the recomputed one, otherwise
the reason it may not. Equality on a common domain is not enough: `0/(t - 1/4)`
equals `0` but adds an exclusion. Every requirement of the saved text must be
proved from the hypotheses and the conditions already attached to the quantity.
"""
function rewrite_problem(q::Quantity, saved)
    p = q.problem
    try
        x = parse_expression(saved; limits=RESULT_LIMITS)
        issubset(variables(x), (p.parameters..., p.constants...)) || return "the saved formula uses an undeclared name"
        c = conditional_ctx(q)
        for r in input_conditions(x)
            outcome(c, r) === :holds || return "the saved formula is not known to be defined on the original domain, it requires " *
                brief(relation_text(r.relation, r.expr))
        end
        equivalent(c, x, q.value) ? nothing : "equality is not proved"
    catch e
        e isa Union{ParseError,LimitError,UndefinedExpression,ProblemError} || rethrow()
        "the saved formula could not be compared: " * brief(e.msg)
    end
end
