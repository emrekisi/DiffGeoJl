# Immutable problem statement, its hypotheses, and conditions.

# The statement is held in tuples of immutable values. `ctx` and `cache` are
# internal and are derived from it, so a cached derivative always belongs to it.
struct Problem
    kind::Symbol                                  # :curve or :surface
    parameters::Tuple{Vararg{Symbol}}             # ordered
    constants::Tuple{Vararg{Symbol}}
    components::NTuple{3,Ex}                      # three coordinates, as written
    domain::Tuple{Vararg{Interval}}
    joint::Tuple{Vararg{Relation}}                # joint inequalities on parameters
    assumptions::Tuple{Vararg{Relation}}          # on constants only
    torsion::Symbol                               # :DoCarmo2016 or :C3
    ctx::Ctx
    cache::Dict{Symbol,Any}
end
const STATEMENT = (:kind, :parameters, :constants, :components, :domain, :joint, :assumptions, :torsion)
Base.:(==)(a::Interval, b::Interval) = text(a) == text(b)
"Same mathematical statement, compared tree by tree in the original order."
Base.:(==)(a::Problem, b::Problem) = all(getfield(a, f) == getfield(b, f) for f in STATEMENT)

relation_set(op::Symbol) = op === :> ? POS : op === :< ? NEG : op === :>= ? ZERO | POS :
    op === :<= ? ZERO | NEG : op === :!= ? NEG | POS : throw(ProblemError("unknown relation $op"))

function add_fact!(c::Ctx, r::Relation, label, assumed)
    n = normal(c, r.lhs - r.rhs)
    p = isconst(n.den) ? n.num : mul(n.num, n.den)     # same sign as the quotient
    want = relation_set(r.op)
    if isconst(p)
        sign_of(constval(p)) & want == 0 && throw(ProblemError("hypothesis $(text(r)) is false"))
        return
    end
    # Drop factors of known strict sign, so x^2/a^2 < 1 also reads x^2 < a^2.
    k, fs = factorize(c, p)
    b = cpoly(1)
    for (f, e) in fs
        s = sign_set(c, f)[1]
        known = s == POS || s == NEG
        known ? (s == NEG && isodd(e) && (k = -k)) : (b = mul(b, ppow(f, e)))
    end
    isconst(b) && ((k, b) = primitive(c, p))
    k1, b = primitive(c, b); k *= k1
    push!(c.facts, SignFact(b, k < 0 ? flipset(want) : want, label, assumed))
    forget!(c)
    nothing
end

function constant_bound!(c::Ctx, r::Relation)      # R > 1 also bounds R for enclosures
    flip = Dict(:< => :>, :> => :<, :<= => :>=, :>= => :<=, :!= => :!=)
    v, op, b = r.lhs.head === :var && isempty(variables(r.rhs)) ? (r.lhs.name, r.op, r.rhs) :
        r.rhs.head === :var && isempty(variables(r.lhs)) ? (r.rhs.name, flip[r.op], r.lhs) : return
    op === :!= && return
    i = get(c.bounds, v, real_line())
    lower = op in (:>, :>=)
    old = lower ? i.lo : i.hi
    if old !== nothing                              # keep the tighter bound when decidable
        s = sign_set(c, lower ? b - old : old - b)[1]
        s & NEG != 0 && return
    end
    c.bounds[v] = lower ? Interval(b, i.hi, op === :>, i.hi_open) : Interval(i.lo, b, i.lo_open, op === :<)
    nothing
end
function check_interval(c::Ctx, v, i::Interval)
    (i.lo === nothing || i.hi === nothing) && return
    s = sign_set(c, i.hi - i.lo)[1]
    s == POS && return
    throw(ProblemError(s & POS == 0 ? "interval for $v is empty or a single point" :
        "cannot decide that the interval for $v has its lower end below its upper end"))
end
forget!(c::Ctx) = (empty!(c.memo); empty!(c.factors); empty!(c.signmemo))

function Problem(kind::Symbol, parameters, components, domain; constants=Symbol[],
                 assumptions=Relation[], joint=Relation[], torsion::Symbol=:DoCarmo2016,
                 limits::Limits=LIMITS)
    params = collect(Symbol, parameters); consts = collect(Symbol, constants)
    comps = Ex[Ex(x) for x in components]
    dom = collect(Interval, domain); jnt = collect(Relation, joint); asm = collect(Relation, assumptions)
    kind in (:curve, :surface) || throw(ProblemError("kind must be curve or surface"))
    length(params) == (kind === :curve ? 1 : 2) || throw(ProblemError("a $kind has $(kind === :curve ? "one parameter" : "two parameters")"))
    length(comps) == 3 || throw(ProblemError("three coordinates are required"))
    length(dom) == length(params) || throw(ProblemError("one interval per parameter is required"))
    torsion in (:DoCarmo2016, :C3) || throw(ProblemError("torsion convention must be DoCarmo2016 or C3"))
    length(consts) <= limits.max_constants || throw(LimitError("more than $(limits.max_constants) constants"))
    length(jnt) + length(asm) <= limits.max_relations || throw(LimitError("more than $(limits.max_relations) relations"))
    names = vcat(params, consts)
    allunique(names) || throw(ProblemError("repeated parameter or constant name"))
    for n in names
        occursin(r"^[A-Za-z][A-Za-z0-9_]*$", string(n)) && !(n in RESERVED) && length(string(n)) <= limits.max_name ||
            throw(ProblemError("invalid name '$n'"))
    end
    ends = Ex[e for i in dom for e in (i.lo, i.hi) if e !== nothing]
    sides(rs) = Ex[e for r in rs for e in (r.lhs, r.rhs)]
    foreach(e -> check_size(e, limits), vcat(comps, ends, sides(jnt), sides(asm)))
    function known(es, allowed, what)
        extra = setdiff(union(Set{Symbol}(), variables.(es)...), allowed)
        isempty(extra) || throw(ProblemError("$what uses undeclared or disallowed name(s): $(join(sort!(collect(extra)), ", "))"))
    end
    known(comps, names, "a component"); known(sides(jnt), names, "a joint inequality")
    known(ends, consts, "an interval end point"); known(sides(asm), consts, "an assumption")

    c = Ctx()
    try
        for r in asm; add_fact!(c, r, "assumption " * text(r), true); constant_bound!(c, r); end
        forget!(c)
        for v in consts; haskey(c.bounds, v) && check_interval(c, v, c.bounds[v]); end
        for (v, i) in zip(params, dom)
            check_interval(c, v, i)
        end
        for (v, i) in zip(params, dom)
            c.bounds[v] = i
            label = "domain $v in $(text(i))"
            i.lo === nothing || add_fact!(c, Relation(var(v), i.lo_open ? :> : :>=, i.lo), label, false)
            i.hi === nothing || add_fact!(c, Relation(var(v), i.hi_open ? :< : :<=, i.hi), label, false)
        end
        for r in jnt; add_fact!(c, r, "domain " * text(r), false); end
        forget!(c)
        for f in c.facts
            sign_set(c, f.poly)[1] == 0x00 && throw(ProblemError("contradictory hypotheses near $(f.label)"))
        end
        # End points and hypotheses must themselves be defined.
        for e in vcat(ends, sides(jnt), sides(asm)), k in input_conditions(e)
            s = sign_set(c, k.expr)[1]
            s != 0x00 && s & ~REQUIRED[k.relation] == 0x00 ||
                throw(ProblemError("a bound or hypothesis is not known to be defined: $(text(k.expr)) must be $(k.relation)"))
        end
    catch e
        e isa UndefinedExpression && throw(ProblemError("a bound or hypothesis is undefined: $(e.msg)"))
        rethrow()
    end
    Problem(kind, Tuple(params), Tuple(consts), Tuple(comps), Tuple(dom), Tuple(jnt), Tuple(asm),
        torsion, c, Dict{Symbol,Any}())
end

"""
    curve(components, t => interval; constants, assumptions, torsion)

Curve in Euclidean three-space. Components are trees built from `var` and `num`.
"""
curve(components, d::Pair{Symbol,Interval}; kw...) = Problem(:curve, [d.first], components, [d.second]; kw...)
"""
    surface(components, u => interval, v => interval; joint, constants, assumptions)

Ordered surface patch. The order of the two pairs fixes the coordinate order.
"""
surface(components, a::Pair{Symbol,Interval}, b::Pair{Symbol,Interval}; kw...) =
    Problem(:surface, [a.first, b.first], components, [a.second, b.second]; kw...)

# ---- conditions ----
struct Requirement
    relation::Symbol      # :nonzero, :positive, :nonnegative
    expr::Ex              # as written, before any cancellation
    origin::Symbol        # :input, :derivative, :operation
    necessary::Bool       # false: sufficient for the method, not for the mathematics
    detail::String
end

"Natural-domain requirements of a tree, innermost first."
input_conditions(a::Ex) = input_conditions!(Requirement[], a)
function input_conditions!(out, a::Ex)
    foreach(b -> input_conditions!(out, b), a.args)
    req(rel, e, why) = push!(out, Requirement(rel, e, :input, true, why))
    h = a.head
    h === :/ && req(:nonzero, a.args[2], "denominator of $(brief(text(a)))")
    h === :^ && a.value < 0 && req(:nonzero, a.args[1], "base of negative power $(text(a))")
    h === :tan && req(:nonzero, cos(a.args[1]), "$(text(a)) is defined")
    h === :log && req(:positive, a.args[1], "$(text(a)) is defined")
    h === :sqrt && req(:nonnegative, a.args[1], "$(text(a)) is real")
    out
end
"Sufficient conditions for differentiating roots and absolute values by the chain rule."
function derivative_conditions(a::Ex, params)
    out = Requirement[]
    function visit(b)
        foreach(visit, b.args)
        any(in(params), variables(b)) || return
        b.head === :sqrt && push!(out, Requirement(:positive, b.args[1], :derivative, false, "differentiate $(text(b))"))
        b.head === :abs && push!(out, Requirement(:nonzero, b.args[1], :derivative, false, "differentiate $(text(b))"))
    end
    visit(a)
    out
end

struct Condition
    requirement::Requirement
    reduced::Ex           # canonical equivalent, or the original if undefined
    status::Symbol        # :proved, :assumed, :unresolved, :contradicted
    everywhere::Bool      # contradicted at every point
    witness::Tuple{Vararg{Pair{Symbol,Ex}}}   # exact point where it fails
    rules::Tuple{Vararg{String}}
end
Condition(r::Requirement, red, status, everywhere, witness::Vector, rules::Vector) =
    Condition(r, red, status, everywhere, Tuple(witness), Tuple(rules))
relation_text(rel, e) = string(text(e), rel === :nonzero ? " != 0" : rel === :positive ? " > 0" : " >= 0")
text(k::Condition) = relation_text(k.requirement.relation, k.reduced)
Base.show(io::IO, k::Condition) = print(io, text(k), " [", k.status, ", ", k.requirement.origin, "]")
holds(k::Condition) = k.status in (:proved, :assumed)

function reduced_requirement(c::Ctx, r::Requirement)
    n = normal(c, r.expr)
    iszero(n.num) && return num(0)
    r.relation === :nonzero || return rat_ex(c, n)
    open = [b for (b, _) in factorize(c, n.num)[2] if sign_set(c, b)[1] & ZERO != 0]
    isempty(open) && return factored_ex(c, n.num)
    factored_ex(c, reduce(mul, open))
end

"Decide a requirement. After an algebra limit only the rules on the written tree are tried."
decide(p::Problem, r::Requirement) = try decide_exactly(p, r) catch e
    e isa LimitError || rethrow()
    set, why = tree_sign(p.ctx, r.expr)
    proved = set & ~REQUIRED[r.relation] == 0x00
    Condition(r, r.expr, proved ? :proved : :unresolved, false, Pair{Symbol,Ex}[],
        vcat(proved ? why : String[], "algebra limit reached: " * e.msg))
end
function decide_exactly(p::Problem, r::Requirement)
    c = p.ctx
    red = try reduced_requirement(c, r) catch e
        e isa UndefinedExpression || rethrow()
        return Condition(r, r.expr, :contradicted, true, Pair{Symbol,Ex}[], [e.msg])
    end
    decide(p, r, red)
end
function decide(p::Problem, r::Requirement, red::Ex)
    c = p.ctx
    s, why = sign_set(c, r.expr)
    want = REQUIRED[r.relation]
    if s & ~want == 0x00
        # A user assumption restated is "assumed". Anything derived is "proved".
        n = normal(c, r.expr).num
        k, b = iszero(n) ? (Q(0), n) : primitive(c, n)
        direct = k > 0 && isconst(normal(c, r.expr).den) &&
            any(f -> f.assumed && f.poly == b && f.set & ~want == 0x00, c.facts)
        return Condition(r, red, direct ? :assumed : :proved, false, Pair{Symbol,Ex}[], why)
    end
    s & want == 0x00 && return Condition(r, red, :contradicted, true, Pair{Symbol,Ex}[], why)
    w = find_witness(p, r, red)
    Condition(r, red, w === nothing ? :unresolved : :contradicted, false,
        w === nothing ? Pair{Symbol,Ex}[] : w,
        w === nothing ? String[] : ["exact substitution"])
end

# ---- exact points ----
const Point = Dict{Symbol,Ex}

"""
Read a point. Throws `ProblemError` for a repeated, unknown or missing name and
for a value that is not a constant. A constant fixed in the same point is also
replaced inside the parameter values.
"""
function read_point(p::Problem, xs)::Point
    pt = Point()
    for (k, v) in xs
        s = Symbol(k)
        haskey(pt, s) && throw(ProblemError("'$s' is given twice"))
        s in p.parameters || s in p.constants || throw(ProblemError("'$s' is not a parameter or constant of this problem"))
        pt[s] = check_size(Ex(v), LIMITS)
    end
    absent = [s for s in p.parameters if !haskey(pt, s)]
    isempty(absent) || throw(ProblemError("no value for parameter(s) $(join(absent, ", "))"))
    fixed = Point(s => v for (s, v) in pt if s in p.constants)
    for (s, v) in pt
        names = variables(v)
        issubset(names, p.constants) ||
            throw(ProblemError("the value of '$s' uses a name that is not a declared constant: $(brief(text(v)))"))
        s in p.constants && !isdisjoint(names, keys(fixed)) &&
            throw(ProblemError("the value of '$s' refers to a constant fixed in the same point"))
    end
    for s in p.parameters; pt[s] = substitute(pt[s], fixed); end
    pt
end
"""
Check that every value in a point is itself defined, before it is substituted.
Returns `(:defined, "")`, `(:invalid_point, reason)` or `(:undecided, reason)`.
"""
function check_values(p::Problem, pt::Point)
    unclear = ""
    for s in sort!(collect(keys(pt))), r in input_conditions(pt[s])
        o = outcome(p.ctx, r)
        why = "$s = $(brief(text(pt[s]))) requires $(brief(relation_text(r.relation, r.expr)))"
        o === :fails && return :invalid_point, why
        o === :undecided && isempty(unclear) && (unclear = why)
    end
    isempty(unclear) ? (:defined, "") : (:undecided, unclear)
end

"Is an exact point in the declared domain? Constants may stay symbolic."
function membership(p::Problem, pt::Point)
    undecided = false
    function test(r::Relation)
        s = try sign_set(p.ctx, substitute(r.lhs - r.rhs, pt))[1] catch e
            e isa LimitError ? ANY : e isa UndefinedExpression ? (return false) : rethrow()
        end
        want = relation_set(r.op)
        s & want == 0x00 && return false
        s & ~want == 0x00 || (undecided = true)
        true
    end
    for r in domain_relations(p)
        test(r) || return :outside
    end
    undecided ? :undecided : :inside
end
function domain_relations(p::Problem)
    out = collect(Relation, p.assumptions)
    for (v, i) in zip(p.parameters, p.domain)
        i.lo === nothing || push!(out, Relation(var(v), i.lo_open ? :> : :>=, i.lo))
        i.hi === nothing || push!(out, Relation(var(v), i.hi_open ? :< : :<=, i.hi))
    end
    append!(out, p.joint)
end

at_point(p::Problem, r::Requirement, pt::Point) =
    outcome(p.ctx, Requirement(r.relation, substitute(r.expr, pt), r.origin, r.necessary, r.detail))
"Outcome of a requirement under the hypotheses: :holds, :fails or :undecided."
function outcome(c::Ctx, r::Requirement)
    s = try sign_set(c, r.expr)[1] catch e
        e isa LimitError && return :undecided
        e isa UndefinedExpression || rethrow(); return :fails
    end
    want = REQUIRED[r.relation]
    s & ~want == 0x00 ? :holds : s & want == 0x00 ? :fails : :undecided
end

"Bounded search for an exact admissible point that violates the requirement."
function find_witness(p::Problem, r::Requirement, reduced::Ex; budget=150)
    vs = sort!(collect(variables(reduced)))
    lists = Vector{Ex}[]
    for v in vs
        l = Ex[num(0)]
        i = get(p.ctx.bounds, v, nothing)
        if i !== nothing
            i.lo === nothing || push!(l, i.lo)
            i.hi === nothing || push!(l, i.hi)
            i.lo === nothing || i.hi === nothing || push!(l, (i.lo + i.hi) / 2)
        end
        append!(l, [num(1), num(-1)])
        v in p.parameters && append!(l, [PI / 2, PI, -PI / 2])
        push!(lists, unique(l))
    end
    tried = 0
    for xs in Iterators.product(lists...)
        (tried += 1) > budget && break
        pt = Point(zip(vs, xs))
        membership_partial(p, pt) && at_point(p, r, pt) === :fails && return [v => pt[v] for v in vs]
    end
    nothing
end
function membership_partial(p::Problem, pt::Point)
    for r in domain_relations(p)
        vs = union(variables(r.lhs), variables(r.rhs))
        isdisjoint(vs, keys(pt)) && continue
        issubset(vs, keys(pt)) || return false
        s = try sign_set(p.ctx, substitute(r.lhs - r.rhs, pt))[1] catch e
            e isa Union{UndefinedExpression,LimitError} || rethrow(); return false
        end
        s & ~relation_set(r.op) == 0x00 || return false
    end
    true
end
