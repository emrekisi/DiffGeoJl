# Point evaluation. Exact status first, floating point second. A floating-point
# result never decides rank loss or removes a restriction.

struct PointResult
    # :valid, :outside_domain, :undefined, :not_established, :undecided, or
    # :invalid_point when a supplied coordinate is itself undefined
    status::Symbol
    value::Union{Nothing,Ex}
    reason::String
end
Base.show(io::IO, r::PointResult) = print(io, r.status,
    r.value === nothing ? "" : ", " * text(r.value), isempty(r.reason) ? "" : " (" * r.reason * ")")

"""
    evaluate_at(q, name => value, ...)

Exact value of a quantity at an exact point. Constants may be left symbolic.
Supplied values are checked first. An undefined one such as `1/0` gives
`:invalid_point`, even for a constant result. Repeated, unknown and missing names
throw `ProblemError`.
"""
evaluate_at(q::Quantity, xs::Pair...) = evaluate_checked(q, read_point(q.problem, xs))
evaluate_at(q::Quantity, xs::AbstractDict) = evaluate_checked(q, read_point(q.problem, xs))
function evaluate_checked(q::Quantity, pt::Point)
    p = q.problem
    state, why = check_values(p, pt)
    state === :invalid_point && return PointResult(state, nothing, why)
    m = membership(p, pt)
    m === :outside && return PointResult(:outside_domain, nothing, "")
    undecided = state === :undecided ? why : m === :undecided ? "domain membership" : ""
    for k in q.conditions
        o = at_point(p, k.requirement, pt)
        what = relation_text(k.requirement.relation, k.reduced)
        o === :fails && return PointResult(k.requirement.necessary ? :undefined : :not_established, nothing,
            "requires " * brief(what) * ", " * brief(k.requirement.detail))
        o === :undecided && isempty(undecided) && (undecided = what)
    end
    isempty(undecided) || return PointResult(:undecided, nothing, brief(undecided))
    q.value === nothing && return PointResult(q.status === :undefined ? :undefined : :not_established, nothing, q.reason)
    try PointResult(:valid, simplify_ex(p.ctx, substitute(q.value, pt)), "") catch e
        e isa LimitError && return PointResult(:undecided, nothing, e.msg)
        e isa UndefinedExpression || rethrow()
        PointResult(:undecided, nothing, "simplified formula cannot be evaluated here: " * e.msg)
    end
end

"Evaluate a tree in floating-point type `T`, with no safeguards."
function evaluate_float(a::Ex, env::AbstractDict{Symbol,<:Any}, ::Type{T}) where {T<:AbstractFloat}
    h = a.head
    h === :num && return T(a.value)
    h === :pi && return T(pi)
    h === :var && return T(env[a.name])
    x = evaluate_float(a.args[1], env, T)
    h === :neg && return -x
    h === :^ && return x^exponent_of(a)
    h in FUNCTIONS && return getfield(Base, h)(x)::T
    y = evaluate_float(a.args[2], env, T)
    h === :+ ? x + y : h === :- ? x - y : h === :* ? x * y : x / y
end

const REFERENCE_BITS = 256
"""
Compare direct evaluation in `T` with a 256-bit enclosure at the same exact point.
Returns `(; value, reference, relative_error)`.
"""
function float_reference_error(a::Ex, pt::Point, ::Type{T}) where {T<:AbstractFloat}
    env = Dict(k => evaluate_float(v, Dict{Symbol,T}(), T) for (k, v) in pt)
    value = try evaluate_float(a, env, T) catch e
        e isa DomainError || rethrow(); T(NaN)
    end
    setprecision(BigFloat, REFERENCE_BITS) do
        e = enclose(substitute(a, pt), Dict{Symbol,Enclosure}())
        reference = (e.lo + e.hi) / 2
        resolved = isfinite(value) && isfinite(reference) && e.hi - e.lo <= abs(reference) * BigFloat(2)^-60
        err = resolved ? Float64(abs(BigFloat(value) - reference) / max(abs(reference), floatmin(BigFloat))) : Inf
        (; value, reference, relative_error=iszero(value) && e.lo == e.hi == 0 ? 0.0 : err)
    end
end

struct Sample{T}
    point::NamedTuple              # exact coordinates and constants
    status::Symbol                 # PointResult status, or :numerically_unresolved
    exact::Union{Nothing,Ex}
    value::Union{Missing,T}
    relative_error::Float64
end
"""
    sample(q, points; constants, T=Float64, tolerance=sqrt(eps(T)))

Values and validity flags at exact points. `constants` is a plotting
substitution and leaves the symbolic result unchanged. A value whose relative
error against a 256-bit enclosure exceeds `tolerance` is withheld.
"""
function sample(q::Quantity, points; constants=Dict{Symbol,Any}(), T::Type{<:AbstractFloat}=Float64,
                tolerance=Float64(sqrt(eps(T))))
    p = q.problem
    c = named_constants(p, constants)
    length(points) > LIMITS.max_points && throw(LimitError("more than $(LIMITS.max_points) sample points"))
    map(points) do xs
        ys = xs isa Union{Tuple,AbstractVector} ? xs : (xs,)
        pt = sample_point(p, c, ys)
        r = evaluate_checked(q, pt)
        at = NamedTuple(pt)
        r.status === :valid || return Sample{T}(at, r.status, nothing, missing, NaN)
        r.value == num(0) && return Sample{T}(at, :valid, r.value, zero(T), 0.0)
        f = float_reference_error(q.value, pt, T)
        f.relative_error <= tolerance ? Sample{T}(at, :valid, r.value, f.value, f.relative_error) :
            Sample{T}(at, :numerically_unresolved, r.value, missing, f.relative_error)
    end
end

"Sampling constants, as a list of pairs. Every declared constant is needed."
function named_constants(p::Problem, xs)
    out = Pair{Symbol,Ex}[Symbol(k) => Ex(v) for (k, v) in xs]
    issubset(first.(out), p.constants) || throw(ProblemError("sampling constants may only name declared constants"))
    issubset(p.constants, first.(out)) || throw(ProblemError("sampling needs a value for every constant"))
    out
end
function sample_point(p::Problem, constants, ys)
    length(ys) == length(p.parameters) || throw(ProblemError("wrong number of coordinates in a sample point"))
    read_point(p, vcat(constants, Pair{Symbol,Ex}[s => Ex(y) for (s, y) in zip(p.parameters, ys)]))
end

"""
    connected_edges(q, samples)

Edges of a sampled curve that may be drawn. An edge is `true` only when both ends
are valid and every condition and joint inequality is proved on the whole closed
parameter interval between them, so a hole between two samples breaks the line.
"""
function connected_edges(q::Quantity, samples::Vector{<:Sample}; splits=8)
    p = q.problem
    need(p, :curve)
    t = p.parameters[1]
    map(zip(samples[1:end-1], samples[2:end])) do (a, b)
        a.status === :valid && b.status === :valid || return false
        checks = [(k.requirement.relation, k.requirement.expr) for k in q.conditions if !holds(k)]
        for r in p.joint
            d = r.op in (:<, :<=) ? r.rhs - r.lhs : r.lhs - r.rhs
            push!(checks, (r.op === :!= ? :nonzero : r.op in (:<, :>) ? :positive : :nonnegative, d))
        end
        all(checks) do (relation, expr)
            e = substitute(expr, Point(s => v for (s, v) in pairs(a.point) if s !== t))
            setprecision(BigFloat, 128) do
                x = enclose(a.point[t], Dict{Symbol,Enclosure}())
                y = enclose(b.point[t], Dict{Symbol,Enclosure}())
                proved_on(e, relation, t, min(x.lo, y.lo), max(x.hi, y.hi), splits)
            end
        end
    end
end
function proved_on(e, rel, t, lo, hi, splits)
    r = enclose(e, Dict(t => Enclosure(lo, hi)))
    r.lo > 0 && return true
    r.hi < 0 && return rel === :nonzero
    r.lo >= 0 && rel === :nonnegative && return true
    splits == 0 && return false
    m = (lo + hi) / 2
    proved_on(e, rel, t, lo, m, splits - 1) && proved_on(e, rel, t, m, hi, splits - 1)
end

struct RankReport
    membership::Symbol        # :inside, :outside, :undecided, :invalid_point
    exact::Symbol             # :rank_two, :rank_deficient, :undefined, :not_established, :undecided
    exact_determinant::Union{Nothing,Ex}
    numeric::Symbol           # :resolved_rank_two, :unresolved, :not_requested
    sine::Float64             # |Xu x Xv| / (|Xu||Xv|) in the requested precision
    tolerance::Float64
    column_error::Float64     # relative rounding error of the columns themselves
    determinant::Symbol       # is EG - F^2 resolved in this precision?
    determinant_value::Any
    reason::String
end
function Base.show(io::IO, r::RankReport)
    print(io, "exact: ", r.exact, " (", r.membership === :invalid_point ? "invalid point" :
        r.membership === :undecided ? "domain membership undecided" : "point $(r.membership) the declared domain", ")")
    isempty(r.reason) || print(io, "; ", r.reason)
    r.numeric === :not_requested || print(io, "; floating point: ", r.numeric, ", sine ", r.sine,
        ", tolerance ", r.tolerance, ", column error ", r.column_error, ", EG-F^2 ", r.determinant)
end
"""
    rank_at(p, name => value, ...; T=nothing)

Exact rank decision at a point, plus an optional floating-point diagnostic.

The diagnostic uses the sine of the angle between the two derivative columns, so
it does not change when a column is rescaled. Write `r` for the relative error of
the columns, measured against a reference with 64 extra bits (at least 256 bits).
The diagnostic reports `:unresolved` when the sine is at most `16 eps(T) + 2r`.
The first term is a margin over the rounding of the normalized cross product. The
second bounds, to first order, how far the two directions can move. It never
reports exact rank loss.
"""
function rank_at(p::Problem, xs::Pair...; T::Union{Nothing,Type{<:AbstractFloat}}=nothing)
    need(p, :surface)
    pt = read_point(p, xs)
    none = (; numeric=:not_requested, sine=NaN, tolerance=NaN, column_error=NaN, determinant=:not_requested, determinant_value=nothing)
    state, why = check_values(p, pt)
    state === :invalid_point && return RankReport(state, :undefined, nothing, none..., why)
    m = membership(p, pt)
    out(ex, d, n=none; reason="") = RankReport(m, ex, d, n..., reason)
    state === :undecided && return out(:undecided, nothing; reason=why)
    f = try first_form(p) catch e
        e isa UndefinedExpression || rethrow()
        return out(:undefined, nothing; reason=e.msg)
    end
    for (o, necessary, status) in ((:fails, true, :undefined), (:fails, false, :not_established),
                                   (:undecided, true, :undecided), (:undecided, false, :undecided))
        i = findfirst(r -> r.necessary == necessary && at_point(p, r, pt) === o, f.reqs)
        i === nothing && continue
        r = f.reqs[i]
        return out(status, nothing; reason="requires " * brief(relation_text(r.relation, r.expr)))
    end
    det, s = try
        d = simplify_ex(p.ctx, substitute(f.D, pt)); (d, sign_set(p.ctx, d)[1])
    catch e
        e isa LimitError || rethrow()
        return out(:undecided, nothing; reason=e.msg)
    end
    exact = s == ZERO ? :rank_deficient : s & ZERO == 0 ? :rank_two : :undecided
    T === nothing && return out(exact, det)
    issubset(p.constants, keys(pt)) || throw(ProblemError("a floating-point diagnostic needs every constant"))
    b, d, _ = jets(p, 1)
    env = Dict(k => evaluate_float(v, Dict{Symbol,T}(), T) for (k, v) in pt)
    trees(i) = Ex[from_num(b, z) for z in partial(p, b, d, [i])]
    column(i) = T[evaluate_float(z, env, T) for z in trees(i)]
    x, y = column(1), column(2)
    r = max(column_error(x, trees(1), pt), column_error(y, trees(2), pt))
    out(exact, det, rank_numeric(x, y, r))
end
function column_error(x::Vector{T}, trees, pt) where {T<:AbstractFloat}
    all(isfinite, x) && any(!iszero, x) || return Inf
    setprecision(BigFloat, max(REFERENCE_BITS, precision(T) + 64)) do
        e = [enclose(substitute(z, pt), Dict{Symbol,Enclosure}()) for z in trees]
        gap = [max(abs(w.hi - z), abs(z - w.lo)) for (z, w) in zip(BigFloat.(x), e)]
        Float64(hypot(gap...) / hypot(BigFloat.(x)...))
    end
end
function rank_numeric(a::Vector{T}, b::Vector{T}, r::Float64) where {T<:AbstractFloat}
    na, nb = hypot(a...), hypot(b...)
    tol = Float64(16 * eps(T)) + 2r
    ok = isfinite(na) && isfinite(nb) && na > 0 && nb > 0
    sine = ok ? hypot(cross(a ./ na, b ./ nb)...) : T(NaN)
    e, f, g = dot(a, a), dot(a, b), dot(b, b)
    det = e * g - f^2
    # |fl(EG - F^2) - (EG - F^2)| is at most about 8 eps EG for three-term dots.
    resolved = isfinite(det) && isfinite(r) && det > 8 * (eps(T) + T(r)) * e * g
    (; numeric=ok && sine > tol ? :resolved_rank_two : :unresolved, sine=Float64(sine),
        tolerance=tol, column_error=r, determinant=resolved ? :resolved : :unresolved, determinant_value=det)
end
