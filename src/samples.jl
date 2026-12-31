# Checked samples of curves, surface patches and trajectories. No graphics package is involved.
#
# A figure shows finitely many points. This file decides which of them exist and which
# neighbours may be joined.
#
#   node   An exact parameter value, or a state that a solver has computed. Its status is
#          decided at that value. The numbers that belong to it are rounded to Float64.
#   link   An edge between two neighbouring nodes of a curve, or a cell between four nodes of a
#          patch. It is `:connected` only if every condition is proved on the whole closed
#          edge or cell.
#
# A condition that is proved on the declared domain needs no test. The others are examined on
# the box that belongs to a link, with rigorous enclosures:
#
#   B1  The enclosure of the value over a box excludes a violation. A box that is not settled
#       is halved, until MAX_BOXES of them have been examined.
#   B2  The condition fails at an exact point of the box, or on one of its parts.
#   B3  A factor of the value is positive at one point of the box and negative at another. It
#       is continuous where it is defined. So the box contains a point where it vanishes or
#       is not defined.
#
# B2 and B3 prove that the domain has a gap between the nodes, and the link is `:excluded`.
# Without a proof in either direction it is `:unresolved`. Nothing may be drawn in both cases.

const MAX_GRID = 50_000         # nodes of one grid
const MAX_BOXES = 128           # boxes for one condition on one link
const SAMPLE_BITS = 128         # precision of the enclosures. A number that needs more gets more.
const Box = Dict{Symbol,Enclosure}

"""
A condition that is not proved on the declared domain, with the plotting constants put in.
`points` holds exact points where it fails. `failure` is the status of a node that violates it.
"""
struct Check
    requirement::Requirement
    names::Vector{Symbol}
    factors::Vector{Ex}                 # of the value, if it must be nonzero
    points::Vector{M0.Point}
    failure::Symbol
    words::String
end
function Check(c::Ctx, r::Requirement, failure::Symbol, words::String, points=M0.Point[])
    Check(r, sort!(collect(variables(r.expr))), open_factors(c, r), filter(w -> outcome(c, at_values(r, w)) === :fails, points), failure, words)
end
function Check(c::Ctx, k::Condition, env)
    r = at_values(k.requirement, env); at = M0.Point(v => x for (v, x) in k.witness if !haskey(env, v))
    Check(c, r, r.necessary ? :undefined : :not_established, brief(M0.relation_text(r.relation, with_values(k.reduced, env))), [at])
end
"The expression with the values `env`, for a text. Numbers are combined where that is possible."
with_values(e::Ex, env) = (x = substitute(e, env); within_limits(() -> defined(() -> simplify_ex(Ctx(), x), x), _ -> x))
with_values(::Nothing, _) = nothing
"The factors of a value that must be nonzero, without those that have no zero on the domain."
function open_factors(c::Ctx, r::Requirement)::Vector{Ex}
    r.relation === :nonzero || return Ex[]
    found = within_limits(() -> defined(() -> Ex[poly_ex(c, b) for (b, _) in factors(c, normal(c, r.expr).num)[2]
        if sign_set(c, b)[1] & ZERO != 0x00], Ex[]), _ -> Ex[])
    isempty(found) ? Ex[r.expr] : found
end

"What the enclosure over a box shows: the requirement `:holds` everywhere in it, `:fails` everywhere in it, or neither, `:open`."
function enclosed(r::Requirement, box::Box)::Symbol
    z = enclose(r.expr, box)
    r.relation === :nonzero && return !M0.has_zero(z) ? :holds : z.lo == z.hi ? :fails : :open
    r.relation === :positive ? (z.lo > 0 ? :holds : z.hi <= 0 ? :fails : :open) : z.lo >= 0 ? :holds : z.hi < 0 ? :fails : :open
end
"The same at the exact point `pt`, where the sign rules decide what the enclosure leaves open."
at_node(c::Ctx, r::Requirement, pt, box) = (s = enclosed(r, box); s === :open ? outcome(c, at_values(r, pt)) : s)

"""
What is known about a condition on a whole box: it `:holds`, it `:fails` somewhere in it, or it
is `:open`. `corners` are points of the box. Rules B1 to B3 apply.
"""
function on_box(k::Check, box::Box, corners)::Symbol
    r = k.requirement; signs = zeros(UInt8, length(k.factors))
    lies_inside(w) = all(((v, x),) -> (z = enclose(x, NOWHERE); box[v].lo <= z.lo && z.hi <= box[v].hi), w)
    any(lies_inside, k.points) && return :fails
    function violated(x::Box)                               # at a single point, or by the signs met so far
        r.relation === :nonzero || return enclosed(r, x) === :fails
        for (j, f) in enumerate(k.factors)
            z = enclose(f, x)
            iszero(z.lo) && iszero(z.hi) && return true
            signs[j] |= z.lo > 0 ? POS : z.hi < 0 ? NEG : 0x00
        end
        any(==(NEG | POS), signs)
    end
    any(violated, corners) && return :fails
    width(b, v) = b[v].hi - b[v].lo
    sides = filter(v -> width(box, v) > 0, k.names); work = [box]; used = 1
    while !isempty(work)
        b = popfirst!(work); s = enclosed(r, b)
        s === :fails && return :fails
        s === :holds && continue
        r.relation === :nonzero && all(f -> !M0.has_zero(enclose(f, b)), k.factors) && continue
        middle_ = Box(v => (m = (z.lo + z.hi) / 2; Enclosure(m, m)) for (v, z) in b)
        violated(middle_) && return :fails
        used += 2
        (isempty(sides) || used > MAX_BOXES) && return :open
        v = argmax(v -> width(b, v) / width(box, v), sides); m = middle_[v].lo
        push!(work, merge(b, Box(v => Enclosure(b[v].lo, m))), merge(b, Box(v => Enclosure(m, b[v].hi))))
    end
    :holds
end

# ---- one quantity on all nodes ----
"The nodes as exact points and as enclosures of them. A node without a state has an empty box."
struct Nodes{N}
    points::Array{M0.Point,N}
    boxes::Array{Box,N}
    path::Bool                          # does a link contain exactly the points between its nodes?
end
"The corners of the link `I`, an edge or a cell."
corners_of(I::CartesianIndex{N}) where {N} = CartesianIndices(ntuple(d -> I[d]:I[d]+1, N))
link_size(status) = max.(size(status) .- 1, 0)
"The least box that contains all of `boxes`."
hull(boxes) = Box(v => Enclosure(minimum(b -> b[v].lo, boxes), maximum(b -> b[v].hi, boxes)) for v in keys(first(boxes)))

"The status of a node whose values may be drawn."
drawable(s::Symbol) = s in (:valid, :at_exit)
"The statuses of a node at which a condition is known to fail. The others leave it open."
const OUTSIDE = (:outside_domain, :undefined, :not_established)

"Statuses of the nodes and states of the links, each with a reason, or an empty text."
struct Validity{N}
    status::Array{Symbol,N}
    reasons::Array{String,N}
    links::Array{Symbol,N}
    link_reasons::Array{String,N}
end
"""
Add the conditions in `checks` to what is known already. The first one that fails gives the
status of a node, as in `evaluate_at`.
"""
function examined(c::Ctx, checks, nodes::Nodes{N}, known::Validity{N}) where {N}
    status, reasons, links, link_reasons = copy(known.status), copy(known.reasons), copy(known.links), copy(known.link_reasons)
    isempty(checks) && return Validity{N}(status, reasons, links, link_reasons)
    for I in eachindex(status)
        drawable(status[I]) || continue
        found = [at_node(c, k.requirement, nodes.points[I], nodes.boxes[I]) for k in checks]
        j = something(findfirst(==(:fails), found), findfirst(!=(:holds), found), 0)
        j == 0 || ((status[I], reasons[I]) = (found[j] === :fails ? checks[j].failure : :undecided, "requires " * checks[j].words))
    end
    for I in CartesianIndices(links)
        links[I] === :connected || continue
        links[I], link_reasons[I] = joined(checks, nodes, status, reasons, corners_of(I))
    end
    Validity{N}(status, reasons, links, link_reasons)
end
"The state of the link between the nodes `around`, and the reason if it is not connected."
function joined(checks, nodes::Nodes, status, reasons, around)::Tuple{Symbol,String}
    for (kind, state) in ((in(OUTSIDE), :excluded), (!drawable, :unresolved))
        j = findfirst(J -> kind(status[J]), around)
        j === nothing || return state, reasons[around[j]]
    end
    boxes = vec([nodes.boxes[J] for J in around]); box = hull(boxes); open = ""
    for k in checks
        s = on_box(k, box, nodes.path ? boxes : Box[])
        s === :fails && nodes.path && return :excluded, "requires " * k.words
        s === :holds || !isempty(open) || (open = "not proved between the nodes: " * k.words)
    end
    isempty(open) ? (:connected, "") : (:unresolved, open)
end

"""
A quantity on the nodes of a [`SampleGrid`](@ref).

- `status` holds one entry for each node. It is `:valid`, `:outside_domain`, `:undefined`,
  `:not_established`, `:undecided` or `:numerically_unresolved`. A trajectory adds `:at_exit`,
  `:unresolved` and `:not_reached`, as in a [`TrajectorySample`](@ref).
- `values` holds a number or a tuple of numbers, and `missing` where the status gives none.
- `links` describes each edge between two neighbouring nodes, or each cell between four of
  them. It is `:connected` if the quantity is proved to exist on the whole closed edge or cell,
  `:excluded` if one of its conditions is proved to fail at a point there and `:unresolved`
  otherwise.
- `reasons` and `link_reasons` explain every other status than `:valid` and `:connected`.
- `formula`, `conditions` and `convention` describe the calculation behind the values, with the
  constants as symbols. `constant` is the exact value at all nodes if the formula contains no
  parameter, and nothing otherwise.
"""
struct SampledQuantity{N,V}
    name::Symbol
    title::String
    formula::String
    conditions::Vector{String}
    convention::String
    constant::Union{Nothing,String}
    status::Array{Symbol,N}
    values::Array{Union{Missing,V},N}
    links::Array{Symbol,N}
    reasons::Array{String,N}
    link_reasons::Array{String,N}
end
"The formulas of a quantity with the plotting constants put in. Without a value every node has the status `failure`."
struct Recipe
    name::Symbol
    title::String
    formula::String                     # with the constants as symbols
    value::Union{Nothing,Vector{Ex}}
    size::Int                           # 0 for a scalar
    checks::Vector{Check}
    conditions::Vector{String}
    convention::String
    failure::Symbol
    reason::String
end
function Recipe(p::Problem, name::Symbol, q::Union{Quantity,VectorQuantity}, env; size=q isa Quantity ? 0 : q.dimension)
    value = q.value === nothing ? nothing : Ex[substitute(x, env) for x in (q isa Quantity ? (q.value,) : q.value)]
    value === nothing || append!(value, fill(num(0), max(size - length(value), 0)))      # a plane vector as one in space
    formula = q.value === nothing ? "" : q isa Quantity ? text(q.value) : show_vector(q.value)
    Recipe(name, q.name, formula, value, size, Check[Check(p.ctx, k, env) for k in q.conditions if !holds(k)], String[string(k) for k in q.conditions], q.convention,
        q.status === :undefined ? :undefined : :not_established, q.reason)
end
"Expressions as a quantity. Their conditions are decided on the statement `p`. `more` holds further requirements."
function written_quantity(p::Problem, name, es, more=Requirement[])
    for e in es; M0.check_size(e, WIDE); only_names(e, (p.parameters..., p.constants...), "the quantity :$name"); end
    ks = decide_all(p, [reduce(vcat, input_conditions.(es)); more])
    k = findfirst(k -> k.everywhere, ks)
    k === nothing || throw(ProblemError("the quantity :$name is defined nowhere: $(text(ks[k]))"))
    status = all(holds, ks) ? :valid_on_domain : :conditional
    length(es) == 1 ? Quantity(string(name), p, status, only(es), Tuple(ks), "", (), "") :
        VectorQuantity(string(name), p, length(es), status, Tuple(es), Tuple(ks), "", (), "")
end

"""
The value of `e` at the exact point `pt` as a number of type Float64, or nothing. The precision is
raised until the enclosure is so narrow that the error is little more than half a unit in the last
place. The result is zero only if that is proved.
"""
function number_at(c::Ctx, e::Ex, pt, box::Box)::Union{Nothing,Float64}
    narrow(z) = isfinite(z.lo) && isfinite(z.hi) && z.hi - z.lo <= max(abs(z.lo), abs(z.hi)) * 2.0^-60
    z = enclose(e, box)
    for bits in (4SAMPLE_BITS, 16SAMPLE_BITS)
        iszero(z.lo) && iszero(z.hi) && return 0.0
        narrow(z) && break
        bits == 4SAMPLE_BITS && M0.has_zero(z) &&
            within_limits(() -> defined(() -> simplify_ex(c, substitute(e, pt)) == num(0), false), _ -> false) && return 0.0
        z = setprecision(() -> enclose(e, Box(v => enclose(x, NOWHERE) for (v, x) in pt)), BigFloat, bits)
    end
    x = narrow(z) ? Float64((z.lo + z.hi) / 2) : NaN
    isfinite(x) && !iszero(x) ? x : nothing
end

"The values, statuses and links of one quantity. `known` is what the domain alone decides."
function sampled(c::Ctx, r::Recipe, nodes::Nodes{N}, known::Validity{N}) where {N}
    V = r.size == 0 ? Float64 : NTuple{r.size,Float64}; values = Array{Union{Missing,V},N}(missing, size(known.status))
    done(k::Validity, constant=nothing) =
        SampledQuantity{N,V}(r.name, r.title, r.formula, r.conditions, r.convention, constant, k.status, values, k.links, k.reasons, k.link_reasons)
    if r.value === nothing
        reached = map(drawable, known.status); swap(xs, new) = [ok ? new : x for (ok, x) in zip(reached, xs)]
        return done(Validity{N}(swap(known.status, r.failure), swap(known.reasons, r.reason), fill(:excluded, size(known.links)), fill(r.reason, size(known.links))))
    end
    k = examined(c, r.checks, nodes, known); names = keys(nodes.points[1])
    fixed = all(e -> isdisjoint(variables(e), names), r.value); once = nothing
    for I in eachindex(k.status)
        drawable(k.status[I]) || continue
        xs = fixed && once !== nothing ? once : [number_at(c, e, nodes.points[I], nodes.boxes[I]) for e in r.value]
        fixed && (once = xs)
        any(isnothing, xs) ? ((k.status[I], k.reasons[I]) = (:numerically_unresolved, "no finite number is known to be the value")) :
            (values[I] = r.size == 0 ? xs[1] : Tuple(xs))
    end
    for I in CartesianIndices(k.links)                      # a node without a number ends a link as well
        k.links[I] === :connected || continue
        j = findfirst(J -> !drawable(k.status[J]), corners_of(I))
        j === nothing || ((k.links[I], k.link_reasons[I]) = (:unresolved, k.reasons[corners_of(I)[j]]))
    end
    exact = fixed ? within_limits(() -> defined(() -> [text(simplify_ex(c, e)) for e in r.value], nothing), _ -> nothing) : nothing
    done(k, exact === nothing ? nothing : r.size == 0 ? exact[1] : "(" * join(exact, ", ") * ")")
end

# ---- grids ----
"""
Checked samples of a curve, a surface patch or a trajectory. [`sample_grid`](@ref) builds them.

`g[:X]` is the position and `g[:K]` the quantity that was sampled under the name `:K`, each as
a [`SampledQuantity`](@ref) with its own statuses, links and values. `keys(g)` lists the names.

- `source` is the curve, the patch or the numerical solution with its symbolic statement, and
  `constants` holds the values that were put in for the samples.
- `nodes` holds the exact parameter values, one list for each parameter, and `numbers` the same
  in Float64. For a trajectory they are the times.
- `ends` says for each parameter how the samples end below and above. `:closed` is an end of the
  declared interval that belongs to it. `:open` is one that does not, and the last node keeps a
  distance from it. `:cut` means that the declared interval goes on.
- `place` is the patch or the list of coordinates in which a trajectory is shown.
"""
struct SampleGrid{N}
    source::Union{Curve,Surface,NumericalSolution}
    place::Union{Nothing,Surface,Tuple{Vararg{Ex}}}
    constants::Dict{Symbol,Ex}
    parameters::NTuple{N,Symbol}
    nodes::NTuple{N,Vector{Ex}}
    numbers::NTuple{N,Vector{Float64}}
    ends::NTuple{N,NTuple{2,Symbol}}
    quantities::Vector{SampledQuantity{N}}
end
Base.keys(g::SampleGrid) = [q.name for q in g.quantities]
Base.haskey(g::SampleGrid, name::Symbol) = name in keys(g)
function Base.getindex(g::SampleGrid{N}, name::Symbol)::SampledQuantity{N} where {N}
    k = findfirst(q -> q.name === name, g.quantities)
    k === nothing && throw(ProblemError("no quantity :$name was sampled. There are $(join(repr.(keys(g)), ", "))"))
    g.quantities[k]
end

"Values for all constants. They must satisfy the assumptions."
function plotting_constants(p::Problem, constants)
    env, rest = constant_values(p, constants)
    isempty(rest) || throw(ProblemError("samples need a value for $(join(rest, ", ")). Use constants=(:$(first(rest)) => ...,)"))
    left = remaining_assumptions(e -> substitute(e, env), p)
    isempty(left) || throw(ProblemError("the values are not known to satisfy the assumption $(text(first(left)))"))
    env
end
"""
Exact nodes for the parameter `name` and the kinds of the two ends. `n` is their number or a
list of values. An open end of the interval is left out by the fraction `inset` of its width.
"""
function axis_nodes(c::Ctx, name::Symbol, whole::Interval, range::Union{Nothing,Interval}, n, inset, env)
    put(e) = e === nothing ? nothing : substitute(e, env); whole = map_interval(put, whole)
    range === nothing || (range = map_interval(put, range); check_inside(c, range, whole))
    is_end(x, lower) = (e = lower ? whole.lo : whole.hi; e !== nothing && constant_sign(x - e) == ZERO && !(lower ? whole.lo_open : whole.hi_open))
    kind(x, lower) = is_end(x, lower) ? :closed : :cut
    if n isa Integer
        i = something(range, whole)
        i.lo === nothing || i.hi === nothing ? throw(ProblemError("$name in $(text(i)) is unbounded. Give a finite range, for example :$name => closed_interval(-2, 2)")) : nothing
        n >= 2 || throw(ProblemError("a parameter needs at least two nodes"))
        order_of(i.lo, i.hi) == POS || throw(ProblemError("the range $(text(i)) of $name is not known to have a positive length"))
        a, b = i.lo_open ? Q(inset) : Q(0), i.hi_open ? 1 - Q(inset) : Q(1)
        xs = Ex[simplify_ex(Ctx(), i.lo + num(a + (b - a) * k // (n - 1)) * (i.hi - i.lo)) for k in 0:n-1]
        return xs, (i.lo_open ? :open : kind(i.lo, true), i.hi_open ? :open : kind(i.hi, false))
    end
    range === nothing || throw(ProblemError("give either a range or a list of nodes for $name"))
    xs = Ex[M0.check_size(Ex(x), M0.LIMITS) for x in n]
    length(xs) >= 2 || throw(ProblemError("a parameter needs at least two nodes"))
    for x in xs
        only_names(x, keys(env), "a node for $name")
        all(r -> outcome(c, r) === :holds, input_conditions(x)) || throw(ProblemError("the node $name = $(text(x)) is not defined"))
    end
    xs = put.(xs)
    for (x, y) in zip(xs, xs[2:end])
        order_of(x, y) == POS || throw(ProblemError("the nodes for $name must increase. $(text(x)) and $(text(y)) do not"))
    end
    xs, (kind(xs[1], true), kind(xs[end], false))
end
"The joint relations of a statement and, for each parameter in `named`, its interval, as checks for the declared domain."
function domain_checks(p::Problem, env, named)
    reqs = Requirement[]
    for (v, i) in zip(p.parameters, p.domain); v in named && append!(reqs, interval_requirements(v, i, var(v))); end
    words = String[text(q) for (v, i) in zip(p.parameters, p.domain) if v in named for q in interval_relations(v, map_interval(e -> with_values(e, env), i))]
    append!(reqs, joint_requirements(p)); append!(words, [text(map_relation(e -> with_values(e, env), r)) for r in p.joint])
    Check[Check(p.ctx, at_values(r, env), :outside_domain, w) for (r, w) in zip(reqs, words)]
end

"Quantities for a grid with their names. A Frenet frame stands for all of its parts."
function wanted_quantities(what)
    out = Pair{Symbol,Any}[]
    for x in what
        x isa FrenetFrame ? append!(out, [:T => x.tangent, :N => x.normal, :B => x.binormal, :speed => x.speed, :curvature => x.curvature, :torsion => x.torsion]) :
            x isa Pair{Symbol} ? push!(out, x) : throw(ProblemError("a quantity is given with a name, for example :K => gaussian_curvature(s)"))
    end
    allunique(first.(out)) || throw(ProblemError("a name is used twice for a quantity"))
    any(x -> x.first in (:X, :V), out) && throw(ProblemError("the names :X and :V stand for the position and the velocity of a trajectory"))
    out
end
"Does the quantity belong to the statement `p`? The sign convention for the torsion can differ."
belongs(q, p::Problem) = q.problem === p || all(f -> getfield(q.problem, f) == getfield(p, f), filter(!=(:torsion), M0.STATEMENT))
"The recipe for something the caller wants to sample on `source`, whose statement is `p`."
function wanted_recipe(source, p::Problem, name::Symbol, q, env)
    if q isa Union{Quantity,VectorQuantity}
        belongs(q, p) || throw(ProblemError("the quantity :$name was computed for another curve or patch"))
        source isa Surface && occursin("N along", q.convention) && !occursin(normal_text(source), q.convention) &&
            throw(ProblemError("the quantity :$name refers to the opposite normal. The patch has $(normal_text(source))"))
        return Recipe(p, name, q, env; size=q isa Quantity ? 0 : source isa Curve ? 3 : q.dimension)
    end
    q isa M0.ExLike && return Recipe(p, name, written_quantity(p, name, [Ex(q)]), env)
    q isa Union{Tuple,AbstractVector} && length(q) in (2, 3) && return Recipe(p, name, written_quantity(p, name, Ex[Ex(x) for x in q]), env; size=3)
    throw(ProblemError("the quantity :$name must be a scalar or vector result, an expression or a list of two or three expressions"))
end

"""
    sample_grid(c::Curve, what...; nodes=201, inset=1//200, constants=())
    sample_grid(s::Surface, what...; nodes=(41, 41), inset=1//200, constants=())
    sample_grid(r::NumericalSolution, place, what...)

Checked samples for a figure, as a [`SampleGrid`](@ref). They need no graphics package.

`what` lists ranges and quantities as pairs. `:u => closed_interval(-1, 1)` samples the
parameter `u` on this range only, which is necessary if its interval is unbounded.
`:K => gaussian_curvature(s)` samples a result of the same curve or patch under the name `:K`.
An expression or a list of expressions in the parameters is accepted, too. A
[`FrenetFrame`](@ref) without a name adds `:T`, `:N`, `:B`, `:speed`, `:curvature` and
`:torsion`. The position is always there and has the name `:X`.

- `nodes` is the number of equally spaced nodes for each parameter, or a list of exact values.
- An end that does not belong to the interval is not sampled. The last node keeps the distance
  `inset` from it, as a fraction of the length of the range.
- `constants` gives every constant an exact value, for example `(:R => 2,)`. The symbolic
  statement stays as it is.

Every quantity has its own status at each node, and its own state on each edge or cell between
them. Neighbours are `:connected` only if the quantity is proved to exist on everything
between them, so a hole that no node meets still breaks the line or removes the cell.

For a numerical solution the nodes are the valid states after its steps. `place` is a patch
whose parameters are unknowns of the system, or a list of two or three expressions in the
variables. The velocity of the image is sampled as `:V`. Requested times without a state
stay in the list with their status. Two states are joined if the place is proved to be
defined on the whole box between them. The motion between two steps is not known.
"""
function sample_grid(source::Union{Curve,Surface}, what...; nodes=source isa Curve ? 201 : (41, 41), inset=1 // 200, constants=())
    p = source.problem; N = length(p.parameters); env = plotting_constants(p, constants)
    ranges = Dict{Symbol,Interval}(); rest = Any[]
    for x in what
        x isa Pair{Symbol,Interval} || (push!(rest, x); continue)
        x.first in p.parameters || throw(ProblemError("'$(x.first)' is not a parameter of this $(p.kind)"))
        haskey(ranges, x.first) && throw(ProblemError("the range of $(x.first) is given twice"))
        ranges[x.first] = x.second
    end
    0 < inset < 1 // 2 && !(inset isa AbstractFloat) || throw(ProblemError("inset must be a fraction between 0 and 1/2, for example 1//100"))
    counts = N == 1 ? (nodes,) : nodes
    counts isa Union{Tuple,AbstractVector} && length(counts) == N || throw(ProblemError("give the nodes for each of the $N parameters, for example (41, 81)"))
    prod(n -> n isa Integer ? big(max(n, 0)) : count(Returns(true), n), counts) <= MAX_GRID || throw(LimitError("more than $MAX_GRID nodes"))
    axes_ = [axis_nodes(p.ctx, v, i, get(ranges, v, nothing), n, inset, env) for (v, i, n) in zip(p.parameters, p.domain, counts)]; lists = Tuple(first.(axes_))
    given = [v for (v, n) in zip(p.parameters, counts) if !(n isa Integer)]
    setprecision(BigFloat, SAMPLE_BITS) do
        encl = map(xs -> [enclose(x, NOWHERE) for x in xs], lists); places = CartesianIndices(length.(lists))
        at = Nodes{N}([M0.Point(v => lists[d][I[d]] for (d, v) in enumerate(p.parameters)) for I in places],
            [Box(v => encl[d][I[d]] for (d, v) in enumerate(p.parameters)) for I in places], true)
        blank = Validity{N}(fill(:valid, size(places)), fill("", size(places)), fill(:connected, link_size(places)), fill("", link_size(places)))
        known = examined(p.ctx, domain_checks(p, env, given), at, blank)
        recipes = [Recipe(p, :X, position_of(p), env); [wanted_recipe(source, p, name, q, env) for (name, q) in wanted_quantities(rest)]]
        SampleGrid{N}(source, nothing, env, p.parameters, lists, map(xs -> [rounded(Float64, x) for x in xs], lists), Tuple(last.(axes_)),
            SampledQuantity{N}[sampled(p.ctx, r, at, known) for r in recipes])
    end
end

"The nodes of a trajectory: its valid states, then the requested times without one."
function trajectory_nodes(r::NumericalSolution{T}) where {T}
    names = r.problem.system.problem.parameters; times = Dict(x.t => with_values(x.time, r.constants) for x in r.samples)
    exactly(x) = num(Rational{BigInt}(x)); outward(x) = Enclosure(BigFloat(x, RoundDown), BigFloat(x, RoundUp))
    at_exit(x) = r.event !== nothing && abs(x.t - r.event.inside.t) <= r.diagnostics.event_tolerance
    out = [(; time=get(times, x.t, exactly(x.t)), x.t, status=at_exit(x) ? :at_exit : :valid, reason=at_exit(x) ? r.reason : "",
        point=M0.Point(zip(names, exactly.([x.t; x.state]))), box=Box(zip(names, outward.([x.t; x.state])))) for x in r.steps]
    lost(time, t, status, reason) = push!(out, (; time, t, status, reason, point=M0.Point(), box=Box()))
    open = filter(x -> x.status === :unresolved, r.samples)
    for x in open; lost(times[x.t], x.t, x.status, r.reason); end
    r.unresolved === nothing || any(x -> x.t == r.unresolved.t, open) || lost(exactly(r.unresolved.t), r.unresolved.t, :unresolved, r.reason)
    for x in r.samples; x.status === :not_reached && lost(times[x.t], x.t, x.status, r.reason); end
    out
end
function sample_grid(r::NumericalSolution, place, what...)
    s = r.problem.system; p = s.problem; t = parameter(r); rest = wanted_quantities(what)
    any(x -> x isa Pair{Symbol,Interval}, what) && throw(ProblemError("a trajectory is sampled at its own steps. Request further times with the option at of numerical_solution"))
    if place isa Surface
        q = place.problem; issubset(q.parameters, unknowns(r)) || throw(ProblemError("the parameters $(join(q.parameters, " and ")) of the patch are not unknowns of the system"))
        env = plotting_constants(q, [k => r.constants[k] for k in q.constants if haskey(r.constants, k)])
        position = Recipe(q, :X, position_of(q), env); inside = domain_checks(q, env, q.parameters); xs = Ex[substitute(x, env) for x in q.components]
    else
        place isa Union{Tuple,AbstractVector} && length(place) in (2, 3) || throw(ProblemError("a trajectory is shown on a patch or in two or three coordinates"))
        q = p; env = Dict{Symbol,Ex}(); xs = Ex[substitute(Ex(x), r.constants) for x in place]; place = Tuple(xs); inside = Check[]
        position = Recipe(p, :X, written_quantity(p, :X, xs), env; size=3)
    end
    steps = trajectory_nodes(r); n = length(steps); n <= MAX_GRID || throw(LimitError("more than $MAX_GRID nodes"))
    rate = written_quantity(p, :V, Ex[short(p.ctx, rate_of(s, x)) for x in xs],
        reduce(vcat, [derivative_conditions.(xs, Ref(p.parameters)); input_conditions.(xs); input_conditions.(collect(s.rates))]))
    function recipe(name, x)
        x isa Union{Quantity,VectorQuantity} && return place isa Surface && !belongs(x, p) ? wanted_recipe(place, q, name, x, env) : wanted_recipe(r, p, name, x, env)
        put(y) = substitute(Ex(y), r.constants)
        wanted_recipe(r, p, name, x isa Union{Tuple,AbstractVector} ? put.(collect(x)) : put(x), env)
    end
    setprecision(BigFloat, max(SAMPLE_BITS, precision(eltype(r.last.state)) + 64)) do
        at = Nodes{1}([x.point for x in steps], [x.box for x in steps], false)
        links, why = fill(:connected, max(n - 1, 0)), fill("", max(n - 1, 0))
        for k in eachindex(links)
            drawable(steps[k+1].status) && continue
            links[k] = r.status === :chart_exit && steps[k+1].status === :not_reached ? :excluded : :unresolved; why[k] = r.reason
        end
        known = examined(p.ctx, inside, at, Validity{1}([x.status for x in steps], [x.reason for x in steps], links, why))
        SampleGrid{1}(r, place, r.constants, (t,), ([x.time for x in steps],), (Float64[x.t for x in steps],), ((:cut, :cut),),
            SampledQuantity{1}[sampled(p.ctx, x, at, known) for x in [position; Recipe(p, :V, rate, env; size=3); [recipe(name, x) for (name, x) in rest]]])
    end
end

# ---- reading a grid ----
"""
    bounds(q::SampledQuantity)
    bounds(g::SampleGrid, name)

The least and the greatest value among the valid samples of a quantity, or one such pair for
each coordinate. The result is nothing if no sample is valid. Between the nodes the quantity
can be smaller or greater.
"""
function bounds(q::SampledQuantity)
    xs = collect(skipmissing(q.values))
    isempty(xs) ? nothing : first(xs) isa Tuple ? ntuple(d -> extrema(x -> x[d], xs), length(first(xs))) : extrema(xs)
end
bounds(g::SampleGrid, name::Symbol=:X) = bounds(g[name])

"The ranges of neighbours that are `valid` and `joined`. A valid one that is joined to no other is a range of its own."
function chains(valid, joined)
    out = UnitRange{Int}[]
    for k in eachindex(valid)
        valid[k] || continue
        !isempty(out) && last(out[end]) == k - 1 && joined[k-1] ? (out[end] = first(out[end]):k) : push!(out, k:k)
    end
    out
end
"The breaks of a sampled curve: nodes before and after, state and reason. Neighbouring edges with the same reason are one break."
function breaks(q::SampledQuantity{1})
    out = NamedTuple{(:from, :to, :state, :reason),Tuple{Int,Int,Symbol,String}}[]
    for (k, s) in enumerate(q.links)
        s === :connected && continue
        w = q.link_reasons[k]
        !isempty(out) && out[end].to == k && (out[end].state, out[end].reason) == (s, w) ? (out[end] = merge(out[end], (; to=k + 1))) :
            push!(out, (; from=k, to=k + 1, state=s, reason=w))
    end
    out
end
"A number with a few significant digits."
function short_number(x, digits::Int=6)
    y = round(Float64(x); sigdigits=digits)
    replace(digits <= 6 ? sprint(show, y; context=:compact => true) : string(y), r"\.0$" => "", ".0e" => "e")
end
"The significant digits that tell numbers between `lo` and `hi` apart: six for a range near zero, and more for one that is far from it."
digits_between(lo, hi) = (w = hi - lo; m = max(abs(lo), abs(hi)); 0 < w < m ? clamp(6 + floor(Int, log10(m / w)), 6, 17) : 6)
"The numbers `xs` between the bounds `b` as texts."
short_numbers(xs, b) = map(x -> short_number(x, digits_between(b...)), xs)
"A node as text: the exact value, or the number at which a solver has stopped."
node_text(g::SampleGrid, d::Int, k::Int) = (e = text(g.nodes[d][k]); length(e) > 24 ? short_number(g.numbers[d][k], digits_between(extrema(g.numbers[d])...)) : e)
range_text(b::Tuple{Float64,Float64}) = "[" * join(short_numbers(b, b), ", ") * "]"
"The value of a sample as text."
function value_text(q::SampledQuantity, I)
    x, b = q.values[I], bounds(q)
    ismissing(x) ? "no value" : x isa Tuple ? "(" * join((short_number(y, digits_between(c...)) for (y, c) in zip(x, b)), ", ") * ")" : short_number(x, digits_between(b...))
end
"Counts such as `199 of 200 edges connected`."
tally(xs, word, state) = "$(count(state, xs)) of $(length(xs)) $word"
function summary_line(q::SampledQuantity{N}) where {N}
    b = bounds(q); what = q.constant !== nothing ? "constant " * q.constant : b === nothing ? "no value" :
        b isa Tuple{Float64,Float64} ? "from " * join(short_numbers(b, b), " to ") : "within " * join(range_text.(b), " x ")
    "$(q.name): $(tally(q.status, "nodes valid", drawable)), $(tally(q.links, N == 1 ? "edges" : "cells", ==(:connected))) connected, $what"
end
Base.show(io::IO, q::SampledQuantity) = print(io, "Samples of ", summary_line(q))
function Base.show(io::IO, g::SampleGrid{N}) where {N}
    r = g.source
    print(io, "Samples of ", r isa NumericalSolution ? "a trajectory [$(r.status)] in $(g.place isa Surface ? string(g.place) : show_vector(g.place))" : string(r))
    isempty(g.constants) || print(io, "\n    with ", join(("$k = $(g.constants[k])" for k in sort!(collect(keys(g.constants)))), ", "))
    for d in 1:N
        n = length(g.nodes[d]); open = [w for (w, e) in zip(("lower", "upper"), g.ends[d]) if e === :open]
        print(io, "\n    ", g.parameters[d], ": ", n, " nodes from ", node_text(g, d, 1), " to ", node_text(g, d, n),
            isempty(open) ? "" : length(open) == 2 ? ", both ends are open" : ", the $(open[1]) end is open")
    end
    for q in g.quantities
        print(io, "\n    ", summary_line(q))
        N == 1 ? show_breaks(io, g, q) : show_reasons(io, q)
    end
end
const MAX_SHOWN_BREAKS = 6
function show_breaks(io::IO, g::SampleGrid{1}, q)
    all_ = breaks(q)
    for b in all_[1:min(end, MAX_SHOWN_BREAKS)]
        print(io, "\n        ", b.state, " between ", g.parameters[1], " = ", node_text(g, 1, b.from), " and ", node_text(g, 1, b.to), ", ", brief(b.reason))
    end
    length(all_) > MAX_SHOWN_BREAKS && print(io, "\n        and ", length(all_) - MAX_SHOWN_BREAKS, " more")
end
function show_reasons(io::IO, q::SampledQuantity)
    found = unique((s, w) for (s, w) in zip(q.links, q.link_reasons) if s !== :connected)
    for (s, w) in found[1:min(end, MAX_SHOWN_BREAKS)]
        n = count(==((s, w)), zip(q.links, q.link_reasons)); print(io, "\n        ", n, n == 1 ? " cell " : " cells ", s, ", ", brief(w))
    end
    length(found) > MAX_SHOWN_BREAKS && print(io, "\n        and ", length(found) - MAX_SHOWN_BREAKS, " more reasons")
end

# ---- patches with the same metric ----
"""
    isometric(s::Surface, q::Surface)

True if the two patches have the same parameters in the same order and the same first
fundamental form is proved. The map that sends the point of `s` with the parameters (u, v) to
the point of `q` with the same parameters is then a local isometry (do Carmo, §4-2,
Proposition 1, p. 223). `false` only means that no proof was found.

A plane patch that is isometric to `s` is a development of it. For the cylinder
(2cos(u), 2sin(u), v) it is (2u, v, 0), as in §4-2, Example 1, p. 222.
"""
function isometric(s::Surface, q::Surface)::Bool
    parameters(s) == parameters(q) || return false
    a, b = metric(s), metric(q)
    a.value !== nothing && b.value !== nothing && within_limits(() -> equivalent(a, b.value), _ -> false)
end
