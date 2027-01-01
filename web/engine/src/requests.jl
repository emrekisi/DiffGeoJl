# Requests. A request is data: every formula is a text in the grammar of the package, read by its
# own parser. Nothing in a request is evaluated as Julia code.
#
# The reader checks a request completely and collects what is wrong together with the place of each
# problem, so that a form can mark all of its fields at once. The normalized request keeps every
# text as it was typed. Defaults are filled in, so the digest identifies one calculation.

"One problem of a request. `field` is its place such as `components.1`, counted from 0."
struct Issue
    field::String
    message::String
end
"A request that cannot be calculated, with all problems that were found."
struct InvalidRequest <: Exception
    issues::Vector{Issue}
end
Base.showerror(io::IO, e::InvalidRequest) = print(io, "invalid request", (("\n    ", x.field, ": ", x.message) for x in e.issues) |> Iterators.flatten |> join)

const CURVE_QUANTITIES = ["velocity", "acceleration", "third_derivative", "speed", "curvature", "torsion", "tangent", "principal_normal", "binormal", "identities"]
const SURFACE_QUANTITIES = ["partial_derivatives", "metric", "metric_determinant", "area_density", "unit_normal", "second_form", "shape_operator", "gaussian_curvature",
    "metric_curvature", "mean_curvature", "mean_curvature_vector", "principal_curvatures", "christoffel", "identities"]
const QUANTITIES = Dict("curve" => CURVE_QUANTITIES, "surface" => SURFACE_QUANTITIES, "equations" => ["exact_solution"])
const METHODS = Dict("Tsit5" => Tsit5, "Vern9" => Vern9)
const FIELDS = Dict(
    "curve" => ["schema", "kind", "title", "parameters", "domain", "components", "constants", "values", "assumptions", "joint", "torsion", "quantities", "arc", "points", "figure", "based_on"],
    "surface" => ["schema", "kind", "title", "parameters", "domain", "components", "constants", "values", "assumptions", "joint", "normal", "quantities", "points", "figure", "geodesic", "based_on"],
    "equations" => ["schema", "kind", "title", "parameters", "domain", "rates", "initial", "constants", "values", "assumptions", "joint", "quantities", "proposed", "proposed_on", "follow", "run", "based_on"])

"""
A request that was read. `data` is the normalized request without the field `based_on` and `digest`
its identifier. `object` is the curve, the patch or the initial value problem. `parts` holds the
expressions of the optional parts and `previous` the request that this one was derived from.
"""
struct Request
    data::Data
    digest::String
    kind::Symbol
    object::Union{Curve,Surface,InitialValueProblem}
    values::Vector{Pair{Symbol,Ex}}
    parts::Dict{Symbol,Any}
    previous::Union{Nothing,Request}
end

# ---- reading fields ----
const PACKAGE_ERRORS = Union{ProblemError,LimitError,ParseError,BackendError,UndefinedExpression}
sentence(s) = (s = uppercasefirst(strip(s)); endswith(s, r"[.!?]") ? s : s * ".")
"The message of an error of the package for the reader, with a remedy where one is known."
function explained(e::PACKAGE_ERRORS)
    s = sentence(e.msg); says(x) = startswith(e.msg, x)
    e isa ParseError || return s
    says(r"unexpected character '[A-Za-z(]'") && return "$s Write every product with *, for example 2*cos(t)."
    says("unknown function") && return "$s The functions are $(join(M0.FUNCTIONS, ", ")). A product needs a *, for example u*(v + 1)."
    says("only ASCII") && return "$s Write pi for π, ^2 for ² and the sign - of the keyboard for a minus."
    m = match(r"^(?:expected '\)'|unexpected character '\.') at position (\d+) in \"(.*)\"$"s, e.msg)
    fraction = m !== nothing && occursin(r"\^ *\(? *-?\d+ *$", first(m[2], parse(Int, m[1]) - 1))           # such as x^(1/2) and x^0.5
    says("expected an integer exponent") || fraction ? "$s Use sqrt(x) for a root and exp(x) for a power of e." : s
end

"The object `data` at the place `at` while it is read. `out` collects the normalized fields."
struct Form
    data::AbstractDict
    out::Data
    at::String
    issues::Vector{Issue}
end
place(f::Form, key...) = join(filter(!isempty, [f.at; string.(key)...]), ".")
note!(f::Form, message, key...) = (push!(f.issues, Issue(place(f, key...), message)); nothing)
"An empty object at the place `key` of the normalized request."
fresh!(at, key) = (at[key] = Data())
"The form for an object inside of another one. A value that is no object is a problem."
function inner(f::Form, key, allowed)
    x = f.data[key]
    x isa AbstractDict || return note!(f, "This must be an object.", key)
    g = Form(x, fresh!(f.out, key), place(f, key), f.issues)
    for k in sort!(collect(setdiff(keys(x), allowed))); note!(f, "This field is not known.", key, first(k, 40)); end
    g
end
"The value of a field if it has the type `T`, or the default. A missing required field is a problem."
function field(f::Form, key, ::Type{T}, words, default=nothing) where {T}
    x = get(f.data, key, nothing)
    if x === nothing
        default === nothing ? note!(f, "This field is required.", key) : (f.out[key] = default)
        return default
    end
    x isa T && !(T !== Bool && x isa Bool) || return note!(f, "This must be $words.", key)
    f.out[key] = x
end
function text_field(f::Form, key, default=nothing)
    x = field(f, key, AbstractString, "a text", default)
    x === nothing ? nothing : (f.out[key] = String(strip(x)))
end
function choice(f::Form, key, options, default=nothing)
    x = text_field(f, key, default)
    x === nothing || x in options ? x : note!(f, "This must be one of $(join(options, ", ")).", key)
end
function whole(f::Form, key, range, default)
    x = field(f, key, Integer, "a whole number", default)
    x === nothing || x in range ? x : note!(f, "This must be a whole number from $(first(range)) to $(last(range)).", key)
end
"A list of texts with an allowed number of entries."
function texts(f::Form, key, lengths, default=nothing)
    x = field(f, key, AbstractVector, "a list of texts", default)
    x === nothing && return nothing
    all(y -> y isa AbstractString, x) || return note!(f, "This must be a list of texts.", key)
    length(x) in lengths || return note!(f, length(lengths) == 1 ? "$(only(lengths)) entries are required." : length(x) < first(lengths) ?
        "At least $(first(lengths)) $(first(lengths) == 1 ? "entry is" : "entries are") required." : "At most $(last(lengths)) entries are allowed.", key)
    f.out[key] = Any[String(strip(y)) for y in x]
end
"Read a text with `parse_`, or note at the given place what is wrong."
function parsed(f::Form, parse_, s::AbstractString, allowed, key...)
    isempty(s) && return note!(f, "Enter an expression.", key...)
    x = try parse_(s) catch e
        e isa PACKAGE_ERRORS || rethrow()
        return note!(f, explained(e), key...)
    end
    extra = sort!(collect(setdiff(x isa Relation ? union(variables(x.lhs), variables(x.rhs)) : variables(x), allowed)))
    isempty(extra) && return x
    note!(f, "$(length(extra) == 1 ? "The name $(extra[1]) is" : "The names $(join(extra, ", ")) are") not available here. " *
        (isempty(allowed) ? "Only numbers and pi are allowed." : "Available: $(join(allowed, ", ")). Declare other names as constants."), key...)
end
expression(f::Form, s, allowed, key...) = parsed(f, parse_expression, s, allowed, key...)
"All expressions of a list, or nothing if one of them has a problem."
function expressions(f::Form, xs, allowed, key)
    xs === nothing && return nothing
    found = [expression(f, x, allowed, key, k - 1) for (k, x) in enumerate(xs)]
    any(isnothing, found) ? nothing : Vector{Ex}(found)
end
function relations(f::Form, key, allowed)
    xs = texts(f, key, 0:M0.LIMITS.max_relations, Any[])
    xs === nothing && return nothing
    found = [parsed(f, parse_relation, x, allowed, key, k - 1) for (k, x) in enumerate(xs)]
    any(isnothing, found) ? nothing : Vector{Relation}(found)
end
"Names of parameters or constants that differ from each other and from the names in `taken`."
function declared_names(f::Form, key, lengths, taken=Symbol[], default=nothing)
    xs = texts(f, key, lengths, default)
    xs === nothing && return nothing
    out = Symbol[]
    for (k, x) in enumerate(xs)
        why = isempty(x) ? "Enter a name." : length(x) > M0.LIMITS.max_name ? "A name has at most $(M0.LIMITS.max_name) characters." :
            !occursin(r"^[A-Za-z][A-Za-z0-9_]*$", x) ? "A name consists of letters, digits and _ and begins with a letter. Write alpha for a Greek letter." :
            Symbol(x) in M0.RESERVED ? "$x has a fixed meaning. Choose another name." : Symbol(x) in taken || Symbol(x) in out ? "The name $x is used twice." : ""
        isempty(why) ? push!(out, Symbol(x)) : note!(f, why, key, k - 1)
    end
    length(out) == length(xs) ? out : nothing
end
"An interval with exact ends. `inf` and `-inf` stand for no bound."
function interval(f::Form, allowed)
    ends = map((("lower", "-inf"), ("upper", "inf"))) do (key, unbounded)
        s = text_field(f, key)
        s === nothing || s == unbounded ? (s, nothing) : (s, expression(f, s, allowed, key))
    end
    open = map((("lower_open", 1), ("upper_open", 2))) do (key, k)
        x = field(f, key, Bool, "true or false", true)
        ends[k][2] === nothing && ends[k][1] !== nothing && (f.out[key] = true)
        x
    end
    any(isnothing, (first.(ends)..., open...)) || any(e -> e[2] === nothing && !(e[1] in ("inf", "-inf")), ends) ? nothing : Interval(last.(ends)..., f.out["lower_open"], f.out["upper_open"])
end

# ---- the parts of a request ----
const ENDS = ["lower", "upper", "lower_open", "upper_open"]
"The declared interval of each parameter, in order."
function declared_domain(f::Form, params, constants)
    xs = field(f, "domain", AbstractVector, "a list with an interval for each parameter")
    (xs === nothing || params === nothing) && return nothing
    length(xs) == length(params) || return note!(f, "One interval is required for each of $(join(params, ", ")).", "domain")
    list = f.out["domain"] = Any[Data() for _ in xs]
    found = map(enumerate(xs)) do (k, x)
        x isa AbstractDict || return note!(f, "This must be an object.", "domain", k - 1)
        g = Form(x, list[k], place(f, "domain", k - 1), f.issues)
        for key in sort!(collect(setdiff(keys(x), ["parameter"; ENDS]))); note!(g, "This field is not known.", first(key, 40)); end
        s = text_field(g, "parameter", string(params[k]))
        s === nothing || s == string(params[k]) || note!(g, "The intervals must follow the order of the parameters, $(join(params, ", ")).", "parameter")
        interval(g, constants)
    end
    any(isnothing, found) ? nothing : Vector{Interval}(found)
end
"The values of the constants for figures and tables. The formulas keep the symbols."
function constant_values(f::Form, constants, needed::Bool)
    x = field(f, "values", AbstractDict, "an object with a value for each constant", Data())
    (x === nothing || constants === nothing) && return nothing
    out = f.out["values"] = Data(); found = Pair{Symbol,Ex}[]; fine = true
    for (k, v) in sort!(collect(x); by=first)
        if !(Symbol(k) in constants)
            note!(f, "$(first(k, 40)) is not a declared constant.", "values", first(k, 40)); fine = false
        elseif !(v isa AbstractString)
            note!(f, "This must be a text.", "values", k); fine = false
        elseif !isempty(strip(v))
            out[k] = String(strip(v)); e = expression(f, out[k], (), "values", k)
            e === nothing ? (fine = false) : push!(found, Symbol(k) => e)
        end
    end
    missing_ = setdiff(constants, first.(found))
    needed && fine && for c in missing_; note!(f, "Enter a value for $c. Figures, tables and numerical solutions need one.", "values", c); fine = false; end
    fine ? found : nothing
end
function chosen_quantities(f::Form, kind)
    xs = texts(f, "quantities", 0:length(QUANTITIES[kind]), copy(Vector{Any}(QUANTITIES[kind])))
    xs === nothing && return nothing
    for (k, x) in enumerate(xs)
        x in QUANTITIES[kind] || note!(f, "This quantity is not known. The names are $(join(QUANTITIES[kind], ", ")).", "quantities", k - 1)
        x in xs[1:k-1] && note!(f, "$x is requested twice.", "quantities", k - 1)
    end
    f.out["quantities"] = Any[x for x in QUANTITIES[kind] if x in xs]
end
"Exact points, each as a list with one value for each parameter."
function points(f::Form, params, constants)
    xs = field(f, "points", AbstractVector, "a list of points", Any[])
    (xs === nothing || params === nothing || constants === nothing) && return nothing
    length(xs) <= LIMITS.points || return note!(f, "At most $(LIMITS.points) points are allowed.", "points")
    out = f.out["points"] = Any[]
    found = map(enumerate(xs)) do (k, x)
        x isa AbstractVector && length(x) == length(params) && all(y -> y isa AbstractString, x) ||
            return note!(f, "A point needs $(length(params) == 1 ? "a value for $(params[1])" : "$(length(params)) values, for $(join(params, " and "))").", "points", k - 1)
        push!(out, Any[String(strip(y)) for y in x]); es = [expression(f, y, constants, "points", k - 1, j - 1) for (j, y) in enumerate(out[end])]
        any(isnothing, es) ? nothing : Vector{Ex}(es)
    end
    any(isnothing, found) ? nothing : Vector{Vector{Ex}}(found)
end
"The nodes of a figure: for each parameter a range with a number of nodes, or a list of exact values."
function figure_nodes(f::Form, params, domain)
    x = get(f.data, "figure", nothing)
    f.out["figure"] = nothing
    x === nothing && return nothing
    g = inner(f, "figure", ["range", "nodes"])
    (g === nothing || params === nothing) && return nothing
    n = length(params); most = n == 1 ? LIMITS.curve_nodes : LIMITS.surface_nodes; usual = n == 1 ? 201 : 41
    ranges = field(g, "range", AbstractVector, "a list with an entry for each parameter", Any[nothing for _ in 1:n])
    counts = field(g, "nodes", AbstractVector, "a list with an entry for each parameter", Any[usual for _ in 1:n])
    (ranges === nothing || counts === nothing) && return nothing
    for (key, xs) in (("range", ranges), ("nodes", counts)); length(xs) == n || return note!(g, "One entry is required for each of $(join(params, ", ")).", key); end
    g.out["range"], g.out["nodes"] = Any[nothing for _ in 1:n], Any[nothing for _ in 1:n]
    found = map(1:n) do k
        c, r = counts[k], ranges[k]
        if c isa AbstractVector
            all(y -> y isa AbstractString, c) && 2 <= length(c) <= most || return note!(g, "A list of nodes holds 2 to $most texts.", "nodes", k - 1)
            r === nothing || return note!(g, "Give either a range or a list of nodes.", "range", k - 1)
            list = g.out["nodes"][k] = Any[String(strip(y)) for y in c]
            es = [expression(g, y, (), "nodes", k - 1, j - 1) for (j, y) in enumerate(list)]
            return any(isnothing, es) ? nothing : (nothing, Vector{Ex}(es))
        end
        c isa Integer && !(c isa Bool) && 2 <= c <= most || return note!(g, "The number of nodes lies between 2 and $most.", "nodes", k - 1)
        g.out["nodes"][k] = Int(c)
        if r === nothing
            i = domain === nothing ? nothing : domain[k]
            i === nothing || i.lo !== nothing && i.hi !== nothing || return note!(g, "The interval of $(params[k]) is unbounded. Enter a finite range for the figure.", "range", k - 1)
            return nothing, Int(c)
        end
        r isa AbstractDict || return note!(g, "This must be an object.", "range", k - 1)
        h = Form(merge(Data("lower_open" => false, "upper_open" => false), r), fresh!(g.out["range"], k), place(g, "range", k - 1), f.issues)
        for key in sort!(collect(setdiff(keys(r), ENDS))); note!(h, "This field is not known.", first(key, 40)); end
        i = interval(h, ())
        i === nothing ? nothing : i.lo === nothing || i.hi === nothing ? note!(h, "A figure needs a finite range.") : (i, Int(c))
    end
    any(isnothing, found) ? nothing : found
end
"A tolerance as a text such as 1e-10."
function tolerance(f::Form, key)
    s = text_field(f, key, "1e-10")
    s === nothing && return nothing
    x = occursin(r"^\d{1,4}(\.\d{1,12})?([eE]-?\d{1,2})?$", s) ? parse(Float64, s) : NaN
    LIMITS.tolerance[1] <= x <= LIMITS.tolerance[2] ? x : note!(f, "Enter a tolerance between $(LIMITS.tolerance[1]) and $(LIMITS.tolerance[2]), for example 1e-10.", key)
end
"The settings of a numerical integration."
function run_settings(f::Form, constants)
    get(f.data, "run", nothing) === nothing && (f.out["run"] = nothing; return nothing)
    g = inner(f, "run", ["to", "steps", "method", "abstol", "reltol", "max_steps"])
    g === nothing && return nothing
    s = text_field(g, "to"); to = s === nothing ? nothing : expression(g, s, constants, "to")
    steps = whole(g, "steps", 1:LIMITS.steps, 32); method = choice(g, "method", sort!(collect(keys(METHODS))), "Tsit5")
    abstol, reltol = tolerance(g, "abstol"), tolerance(g, "reltol"); max_steps = whole(g, "max_steps", 1:LIMITS.trial_steps, 10_000)
    any(isnothing, (to, steps, method, abstol, reltol, max_steps)) ? nothing : (; to, steps=Int(steps), method, abstol, reltol, max_steps=Int(max_steps))
end
"Optional exact functions of the independent variable, one for each of the names `wanted`."
function proposed_functions(f::Form, wanted, allowed)
    xs = texts(f, "proposed", 0:length(wanted), Any[])
    xs === nothing && return nothing
    all(isempty, xs) && (f.out["proposed"] = Any[]; return nothing)
    length(xs) == length(wanted) || return note!(f, "Enter a function for each of $(join(wanted, ", ")), or none.", "proposed")
    expressions(f, xs, allowed, "proposed")
end
"The interval on which proposed functions are checked, or nothing for the usual one. Its ends belong to it unless it says otherwise."
function check_interval(f::Form, constants)
    f.out["proposed_on"] = nothing; x = get(f.data, "proposed_on", nothing)
    x === nothing && return nothing
    g = inner(f, "proposed_on", ENDS)
    g === nothing ? nothing : interval(Form(merge(Data("lower_open" => false, "upper_open" => false), g.data), g.out, g.at, g.issues), constants)
end
function geodesic_part(f::Form, params, constants)
    f.out["geodesic"] = nothing
    get(f.data, "geodesic", nothing) === nothing && return nothing
    g = inner(f, "geodesic", ["parameter", "start", "at", "velocity", "proposed", "proposed_on", "follow", "development", "run"])
    (g === nothing || params === nothing || constants === nothing) && return nothing
    s = text_field(g, "parameter", "t"); rates = Symbol.(:d, params)
    t = s === nothing ? nothing : only(something(declared_names(Form(Data("parameter" => [s]), Data(), g.at, f.issues), "parameter", 1:1, [params; constants; rates]), [nothing]))
    for (k, v) in enumerate(rates)
        for (names, one, key) in ((constants, "constant", "constants"), (params, "parameter", "parameters")); v in names && note!(f, "The name $v is needed for the velocity of the geodesic. Rename this $one.", key, findfirst(==(v), names) - 1); end
        length(string(v)) > M0.LIMITS.max_name && note!(f, "The velocity of the geodesic is named $v. This is longer than $(M0.LIMITS.max_name) characters. Shorten the name of this parameter.", "parameters", k - 1)
    end
    start = (x = text_field(g, "start", "0"); x === nothing ? nothing : expression(g, x, constants, "start"))
    at = expressions(g, texts(g, "at", 2:2), constants, "at"); velocity = expressions(g, texts(g, "velocity", 2:2), constants, "velocity")
    all_ = t === nothing ? Symbol[] : [t; params; rates; constants]
    proposed = t === nothing ? nothing : proposed_functions(g, params, [t; constants])
    proposed_on = check_interval(g, constants); follow = expressions(g, texts(g, "follow", 0:LIMITS.follow, Any[]), all_, "follow")
    xs = texts(g, "development", 0:3, Any[]); xs === nothing || (all(isempty, xs) ? (xs = g.out["development"] = Any[]) : length(xs) == 3 || note!(g, "A second patch needs three components, or none.", "development"))
    development = xs === nothing || length(xs) != 3 ? nothing : expressions(g, xs, [params; constants], "development")
    run = run_settings(g, constants)
    any(isnothing, (t, start, at, velocity)) ? nothing : (; t, rates, start, at, velocity, proposed, proposed_on, follow=something(follow, Ex[]), development, run)
end

# ---- the whole request ----
"The place of a problem that the package reports for a complete statement."
function guess_place(e, params)
    m = match(r"interval for (\w+)", e.msg); k = m === nothing ? nothing : findfirst(==(Symbol(m[1])), something(params, Symbol[]))
    k !== nothing ? "domain.$(k - 1)" : occursin("initial data", e.msg) ? "initial" : occursin(r"assumption|hypothes", e.msg) ? "assumptions" : ""
end
"Build an object of the package. A refusal becomes a problem of the request at the place `at(error)`."
function built(make, f::Form, at)
    try make() catch e
        e isa PACKAGE_ERRORS || rethrow()
        note!(f, explained(e), at(e))
    end
end

"""
Read a request. Raises [`InvalidRequest`](@ref) with all problems. The calculation itself can still
find that a quantity does not exist or that a condition is open. That is a result and no problem of
the request.
"""
function read_request(d; nested::Bool=false)::Request
    issues = Issue[]; stop() = isempty(issues) || throw(InvalidRequest(issues))
    d isa AbstractDict || (push!(issues, Issue("", "A request is a JSON object.")); stop())
    f = Form(d, Data(), "", issues)
    schema = choice(f, "schema", [REQUEST_SCHEMA]); kind = choice(f, "kind", ["curve", "surface", "equations"]); stop()
    for k in sort!(collect(setdiff(keys(d), FIELDS[kind]))); note!(f, "This field does not belong to the kind $kind.", first(k, 40)); end
    title = text_field(f, "title", ""); title === nothing || length(title) <= LIMITS.title && !any(iscntrl, title) ||
        note!(f, "The title is a line of at most $(LIMITS.title) characters.", "title")
    system = kind == "equations"
    params = declared_names(f, "parameters", kind == "curve" ? (1:1) : kind == "surface" ? (2:2) : 2:LIMITS.unknowns+1)
    constants = declared_names(f, "constants", 0:M0.LIMITS.max_constants, something(params, Symbol[]), Any[]); known = something(constants, Symbol[])
    domain = declared_domain(f, params, known); all_ = [something(params, Symbol[]); known]
    assumptions, joint = relations(f, "assumptions", known), relations(f, "joint", all_)
    quantities = chosen_quantities(f, kind); parts = Dict{Symbol,Any}(:quantities => quantities)
    make = if system
        rates = expressions(f, texts(f, "rates", params === nothing ? (1:LIMITS.unknowns) : (length(params)-1:length(params)-1)), all_, "rates")
        initial = expressions(f, texts(f, "initial", params === nothing ? (1:LIMITS.unknowns+1) : (length(params):length(params))), known, "initial")
        parts[:proposed] = params === nothing ? nothing : proposed_functions(f, params[2:end], [params[1]; known])
        parts[:proposed_on] = check_interval(f, known)
        parts[:follow] = something(expressions(f, texts(f, "follow", 0:LIMITS.follow, Any[]), all_, "follow"), Ex[])
        parts[:run] = run_settings(f, known); parts[:figure] = nothing
        () -> initial_value_problem(first_order_system(rates, (params .=> domain)...; constants, assumptions, joint), (params .=> initial)...)
    else
        components = expressions(f, texts(f, "components", kind == "curve" ? (2:3) : (3:3)), all_, "components")
        parts[:points] = something(points(f, params, constants), Vector{Ex}[]); parts[:figure] = figure_nodes(f, params, domain)
        if kind == "curve"
            torsion_ = choice(f, "torsion", ["DoCarmo2016", "C3"], "DoCarmo2016"); parts[:arc] = arc_part(f, known)
            () -> curve(components, params[1] => domain[1]; constants, assumptions, joint, torsion=Symbol(torsion_))
        else
            normal_ = choice(f, "normal", ["ordered", "reversed"], "ordered"); parts[:geodesic] = geodesic_part(f, params, constants)
            () -> surface(components, params[1] => domain[1], params[2] => domain[2]; constants, assumptions, joint, normal=Symbol(normal_))
        end
    end
    g = get(parts, :geodesic, nothing)
    values_ = constant_values(f, constants, parts[:figure] !== nothing || get(parts, :run, nothing) !== nothing || g !== nothing && g.run !== nothing)
    previous = nested ? nothing : previous_request(f)
    stop()
    object = built(make, f, e -> guess_place(e, params)); stop()
    length(values_) < length(constants) || built(() -> DiffGeoJl.plotting_constants(statement_of(object), values_), f, _ -> "values"); stop()
    Request(f.out, digest(f.out), Symbol(kind), object, values_, parts, previous)
end
statement_of(x::Union{Curve,Surface}) = x.problem
statement_of(q::InitialValueProblem) = q.system.problem
function arc_part(f::Form, constants)
    f.out["arc"] = nothing
    get(f.data, "arc", nothing) === nothing && return nothing
    g = inner(f, "arc", ["from", "to"])
    g === nothing && return nothing
    a, b = text_field(g, "from", "0"), text_field(g, "to", "")
    from = a === nothing ? nothing : expression(g, a, constants, "from"); to = b === nothing || isempty(b) ? nothing : expression(g, b, constants, "to")
    from === nothing ? nothing : (; from, to)
end
"The request that this one was derived from. It is checked like any other one."
function previous_request(f::Form)
    x = get(f.data, "based_on", nothing)
    x === nothing && return nothing
    x isa AbstractDict || return note!(f, "This must be the previous request.", "based_on")
    try read_request(filter(p -> p.first != "based_on", x); nested=true) catch e
        e isa InvalidRequest || rethrow()
        note!(f, "The previous request is not valid: $(first(e.issues).message)", "based_on")
    end
end

"The places where two normalized requests differ, with both values as text."
function changes(old, new, at="")
    old isa AbstractDict && new isa AbstractDict && return reduce(vcat, [changes(get(old, k, nothing), get(new, k, nothing), isempty(at) ? k : "$at.$k")
        for k in sort!(collect(union(keys(old), keys(new))))]; init=Data[])
    old isa AbstractVector && new isa AbstractVector && length(old) == length(new) && return reduce(vcat, [changes(a, b, "$at.$(k - 1)") for (k, (a, b)) in enumerate(zip(old, new))]; init=Data[])
    old == new && typeof(old) == typeof(new) ? Data[] : [Data("field" => at, "from" => brief_value(old), "to" => brief_value(new))]
end
brief_value(x) = x === nothing ? "" : x isa AbstractString ? String(x) : write_json(x)
