# A curve is an M0 problem statement together with the number of coordinates the
# user wrote. A plane curve is stored in the plane z = 0 of three-space.

# Derived trees (compositions, pulled back inequalities) may exceed the limits on
# typed input, so they get wider ones. User input keeps the M0 defaults.
const WIDE = Limits(max_nodes=50_000, max_depth=2_000, max_exponent=10_000, max_digits=5_000,
                    max_relations=64)

"""
A parametrized curve with its interval, hypotheses and torsion convention. Build
one with [`curve`](@ref). `Curve(p)` accepts an M0 problem, for example one read
with `DiffGeoJl.M0Trial.load_request`.
"""
struct Curve
    problem::Problem
    dimension::Int                  # 2 or 3, the number of coordinates supplied
    function Curve(p::Problem, dimension::Integer=3)
        p.kind === :curve || throw(ProblemError("a curve has exactly one parameter"))
        dimension in (2, 3) || throw(ProblemError("a curve needs two or three coordinates"))
        dimension == 2 && p.components[3] != num(0) &&
            throw(ProblemError("a plane curve lies in the plane z = 0"))
        new(p, dimension)
    end
end

"""
    curve(coordinates, t => interval; constants, assumptions, joint, torsion)

Curve with two or three coordinates, written with `var`, `num` and `PI`. Two
coordinates describe a plane curve.

- `constants` declares the other names, for example `[:a, :b]`.
- `assumptions` lists relations between constants, for example `Relation(a, :>, 0)`.
- `joint` lists further relations that restrict the parameter.
- `torsion` is `:DoCarmo2016` (default, dB/ds = tau N) or `:C3` (dB/ds = -tau N).

Floating-point numbers are refused. Write `1//10` instead of `0.1`.
"""
function curve(coordinates, d::Pair{Symbol,Interval}; kw...)
    xs = Any[x for x in coordinates]
    length(xs) in (2, 3) || throw(ProblemError("a curve needs two or three coordinates"))
    Curve(statement(:curve, [d.first], length(xs) == 2 ? Any[xs; num(0)] : xs, [d.second]; kw...), length(xs))
end

"""
    parameter(c::Curve)

Name of the parameter.
"""
parameter(c::Curve) = only(c.problem.parameters)
"""
    domain(c::Curve)

Declared parameter interval.
"""
domain(c::Curve) = only(c.problem.domain)
"""
    coordinates(c::Curve)
    coordinates(s::Surface)

Coordinates as written, two for a plane curve and three otherwise.
"""
coordinates(c::Curve) = c.problem.components[1:c.dimension]
Base.:(==)(a::Curve, b::Curve) = a.dimension == b.dimension && a.problem == b.problem
Base.hash(c::Curve, h::UInt) = hash(c.problem.components, hash(c.problem.parameters, hash(c.dimension, h)))

function Base.show(io::IO, c::Curve)
    p = c.problem
    print(io, c.dimension == 2 ? "Plane curve (" : "Space curve (", join(text.(coordinates(c)), ", "), "), ",
        parameter(c), " in ", text(domain(c)))
    isempty(p.joint) || print(io, ", ", join(text.(p.joint), ", "))
    isempty(p.assumptions) || print(io, ", assuming ", join(text.(p.assumptions), ", "))
end

"The same statement with some parts replaced. `domain` is an interval, or a list of two for a surface patch."
restated(p::Problem; components=p.components, domain=p.domain, constants=p.constants,
         assumptions=p.assumptions, joint=p.joint, torsion=p.torsion) =
    statement(p.kind, p.parameters, components, domain isa Interval ? (domain,) : domain;
        constants, assumptions, joint, torsion, limits=WIDE)

"The same statement and caches, read with another torsion convention."
function with_convention(p::Problem, convention::Symbol)
    convention === p.torsion && return p
    convention in (:DoCarmo2016, :C3) || throw(ProblemError("torsion convention must be DoCarmo2016 or C3"))
    Problem(p.kind, p.parameters, p.constants, p.components, p.domain, p.joint, p.assumptions,
        convention, p.ctx, p.cache)
end

# ---- changes of the statement ----
map_interval(f, i::Interval) = Interval(i.lo === nothing ? nothing : f(i.lo),
    i.hi === nothing ? nothing : f(i.hi), i.lo_open, i.hi_open)
map_relation(f, r::Relation) = Relation(f(r.lhs), r.op, f(r.rhs))

"Values for declared constants, checked to be defined and free of the constants they replace."
function constant_values(p::Problem, values)
    env = Dict{Symbol,Ex}()
    for (k, v) in values
        s = Symbol(k)
        s in p.constants || throw(ProblemError("'$s' is not a declared constant"))
        haskey(env, s) && throw(ProblemError("'$s' is given twice"))
        env[s] = Ex(v)
    end
    rest = setdiff(p.constants, keys(env))
    for (s, v) in env
        issubset(variables(v), rest) || throw(ProblemError("the value of '$s' must use only the remaining constants"))
        all(r -> outcome(p.ctx, r) === :holds, input_conditions(v)) ||
            throw(ProblemError("the value of '$s' is not known to be defined"))
    end
    env, rest
end

"""
    specialize(c, :a => 2, ...)

The curve with constants replaced by exact values. The values must satisfy the
assumptions. An assumption that has become a true statement about numbers is dropped.
"""
specialize(c::Curve, values::Pair...) = Curve(specialized(c.problem, values), c.dimension)
function specialized(p::Problem, values)
    env, rest = constant_values(p, values)
    isempty(env) && return p
    f(e) = substitute(e, env)
    restated(p; components=f.(p.components), domain=map_interval.(f, p.domain), constants=rest,
        assumptions=remaining_assumptions(f, p), joint=map_relation.(f, p.joint))
end
"The assumptions after the substitution `f`, without those that have become true statements about numbers."
function remaining_assumptions(f, p::Problem)
    assumptions = Relation[]
    for r in p.assumptions
        q = map_relation(f, r)
        if isempty(variables(q.lhs)) && isempty(variables(q.rhs))
            s = sign_set(p.ctx, q.lhs - q.rhs)[1]; want = M0.relation_set(q.op)
            s & want == 0x00 && throw(ProblemError("the values violate the assumption $(text(r))"))
            s & ~want == 0x00 && continue
        end
        push!(assumptions, q)
    end
    assumptions
end

"""
    restrict(c, interval)

The same curve on a smaller interval. The new interval must be known to lie
inside the declared one.
"""
function restrict(c::Curve, i::Interval)
    check_inside(c.problem.ctx, i, domain(c))
    Curve(restated(c.problem; domain=i), c.dimension)
end
"Throw an error unless the interval `i` is known to lie inside `old`."
function check_inside(c::Ctx, i::Interval, old::Interval)
    function inside(new, was, new_open, was_open, outward)
        was === nothing && return true
        new === nothing && return false
        s = sign_set(c, outward(new, was))[1]
        s & NEG == 0 && (s & ZERO == 0 || new_open || !was_open)
    end
    inside(i.lo, old.lo, i.lo_open, old.lo_open, (x, y) -> x - y) &&
        inside(i.hi, old.hi, i.hi_open, old.hi_open, (x, y) -> y - x) ||
        throw(ProblemError("the interval $(text(i)) is not known to lie inside $(text(old))"))
end

"""
    reflect(c, axis)

Image under the ambient reflection that negates coordinate `axis`. It reverses
the orientation of the ambient space, keeps the parameter and changes the sign of
the torsion. Compare [`reverse_orientation`](@ref), which keeps the torsion.
"""
function reflect(c::Curve, axis::Integer)
    1 <= axis <= c.dimension || throw(ProblemError("a coordinate between 1 and $(c.dimension) is required"))
    comps = ntuple(i -> i == axis ? -c.problem.components[i] : c.problem.components[i], 3)
    Curve(restated(c.problem; components=comps), c.dimension)
end
