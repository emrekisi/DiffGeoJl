# Principal curvatures and the eigenspaces of the shape operator.
#
# Source: do Carmo, §3-2, Definition 4, p. 146, §3-3, Equation (6), p. 158 for the
# quadratic equation k^2 - 2 H k + K = 0 and p. 163 for the directions.
#
# Notation of `forms.jl`. With m = E A22 - 2 F A12 + G A11 and d = A11 A22 - A12^2,
#
#   k = (s m +- r) / (2 D |W|),   r = sqrt(q),   q = m^2 - 4 D d = 4 D^3 (H^2 - K).
#
# q is never negative at a regular point, because
#
#   E^2 q = ((D - F^2) A11 + 2 E F A12 - E^2 A22)^2 + 4 D (E A12 - F A11)^2.
#
# This is an identity between polynomials in the products E, F, G and A_ij with
# D = EG - F^2, so it also holds for every real value of the atoms in a normal form. The
# roots are distinct where q != 0 and equal where q = 0. There h = k g, and every
# tangent direction is principal.
#
# With T = 2 D A - m g the eigenspaces of k1 and k2 are the kernels of s T - r g and
# s T + r g. Each matrix is symmetric and singular, and has rank one where q != 0. Its
# kernel is spanned by (-M12, M11) or by (M22, -M12), whichever is not zero.

"""
An eigenspace of the shape operator. `basis` lists one or two coordinate velocities, with
components in the basis X_u, X_v. Two vectors span the whole tangent plane.
"""
struct PrincipalSpace
    curvature::Quantity
    basis::Tuple{Vararg{VectorQuantity}}
end
"""
Principal curvatures of a patch, ordered `k1 >= k2`, with the eigenspaces of the shape
operator.

| `multiplicity` | meaning | `spaces` |
|---|---|---|
| `:distinct` | k1 != k2 is proved wherever the conditions of k1 hold | one direction for each root |
| `:repeated` | k1 = k2 is proved wherever the conditions of k1 hold | one space, the whole tangent plane |
| `:undecided` | neither is proved, or it changes from point to point | directions that hold only where k1 != k2 |

`separation` is the condition k1 != k2 as the program decided it under the conditions of k1.
`discriminant` is H^2 - K, the square of (k1 - k2)/2. A direction can need a condition of its
own. If formulas for the directions would be very long, `spaces` is empty and `reason` says
so. Evaluate at a point to decide the multiplicity and the directions there.
"""
struct PrincipalCurvatures
    surface::Surface
    status::Symbol
    k1::Quantity
    k2::Quantity
    discriminant::Quantity
    multiplicity::Symbol
    separation::Union{Nothing,Condition}
    spaces::Tuple{Vararg{PrincipalSpace}}
    reason::String
end
"""
Principal curvatures at one point. `spaces` is a list of pairs `k => basis`, where the
basis consists of one or two exact coordinate velocities. It is empty if the multiplicity
or a direction is not decided. The values of `status` are those of a `PointResult`.
"""
struct PrincipalPoint
    status::Symbol
    k1::Union{Nothing,Ex}
    k2::Union{Nothing,Ex}
    multiplicity::Symbol
    spaces::Vector{Pair{Ex,Vector{Vector{Ex}}}}
    reason::String
end

"The number q = m^2 - 4 D d, which is 4 D^3 (H^2 - K)."
root_square(i) = i.m^2 - 4 * i.D * i.d
"""
The larger and the smaller root and `r`, from trees or exact values in `i`. If q is beyond
the limits of the algebra, `r` is the root as it is written.
"""
function principal_roots(c::Ctx, s::Surface, i; repeated::Bool)
    m, bottom = signed(s, i.m), 2 * i.D * i.area
    repeated && return m / bottom, m / bottom, num(0)
    q = root_square(i)
    r = within_limits(() -> (normal(c, q); root(c, short(c, q); sum_of_squares=true)), _ -> sqrt(q))
    (m + r) / bottom, (m - r) / bottom, r
end
"""
A multiple of the direction `w` without denominators and common factors, or nothing if `w`
is zero. A removed factor can have zeros, so the caller checks that the result still solves
its equation. With `removable` only the factors for which it returns true are removed.
"""
function primitive_direction(c::Ctx, w, removable=nothing)
    a, b = normal(c, w[1]), normal(c, w[2])
    iszero(a.num) && iszero(b.num) && return nothing
    g = common_divisor(a.den, b.den)
    xs = (M0.mul(a.num, divided(b.den, g)), M0.mul(b.num, divided(a.den, g)))
    g = iszero(xs[1]) ? xs[2] : iszero(xs[2]) ? xs[1] : common_divisor(xs...)
    without(f) = map(x -> iszero(x) ? x : M0.pdiv(x, f), xs)
    if removable === nothing
        xs = without(g)
    else                                                        # a factor of `g` need not divide a normal form exactly
        for (f, n) in factors(c, g)[2], _ in 1:n
            removable(f) && (ys = without(f); any(isnothing, ys) || (xs = ys))
        end
    end
    scales = [primitive(c, x)[1] for x in xs if !iszero(x)]
    k = 1 / (reduce(gcd, abs.(scales)) * sign(scales[1]))
    xs = map(x -> whole(M0.scale(k, x)), xs)
    Ex[is_long(c, x) ? poly_ex(c, x.num) : rat_ex(c, x) for x in xs]
end
terms_in(c::Ctx, v) = sum(x -> term_count(c, normal(c, x)), v)
"""
A vector in the kernel of the symmetric singular matrix [M1 M2; M2 M3], and whether it is
known to be nonzero. If neither candidate is, the shorter one is returned, and nothing if
both have more than MAX_SHOWN terms.
"""
function kernel_direction(c::Ctx, M, is_nonzero)
    found = nothing; fits(v) = terms_in(c, v) <= MAX_SHOWN
    solves(v) = all(x -> iszero(normal(c, x).num), (M[1] * v[1] + M[2] * v[2], M[2] * v[1] + M[3] * v[2]))
    for w in (Ex[-M[2], M[1]], Ex[M[3], -M[2]])
        v = primitive_direction(c, w)
        v !== nothing && fits(v) || continue
        solves(v) || (v = primitive_direction(c, w, f -> sign_set(c, f)[1] & ZERO == 0x00))
        fits(v) || continue
        is_nonzero(v) && return v, true
        (found === nothing || sum(M0.node_count, v) < sum(M0.node_count, found)) && (found = v)
    end
    found, false
end
"""
The same at a point, where the entries are numbers. Only factors that are known to be
nonzero are removed, so the equation need not be checked again. Long numbers are kept.
"""
function kernel_at(c::Ctx, M, is_nonzero)
    for w in (Ex[-M[2], M[1]], Ex[M[3], -M[2]])
        v = any(x -> is_long(c, x), w) ? w : primitive_direction(c, w, f -> nonzero(c, poly_ex(c, f)))
        v !== nothing && is_nonzero(v) && return v, true
    end
    nothing, false
end
"Directions for the larger and the smaller root, found by `kernel`, each with the answer to `is_nonzero`."
function principal_directions(kernel, c::Ctx, s::Surface, i, r::Ex, is_nonzero)
    g = (i.E, i.F, i.G)
    T = [signed(s, 2 * i.D * A - i.m * x) for (A, x) in zip((i.A11, i.A12, i.A22), g)]
    map(e -> kernel(c, [short(c, x + e * r * y) for (x, y) in zip(T, g)], is_nonzero), (-1, 1))
end
"""
The condition that the roots differ, decided where the open conditions `ks` of the patch
hold, and the statement that was used. `terms` is the length of q, or nothing beyond the
limits. No new statement is built with a long formula. A point where the roots agree could
then be a singular point, so it is not reported.
"""
function compared(p::Problem, ks, i, terms)
    c = p.ctx; open_ = filter(!holds, collect(ks))
    r = M0.operation(:nonzero, root_square(i), "distinct principal curvatures, H^2 - K is not zero")
    unknown(e) = Condition(r, e, :unresolved, false, (), ())
    on = something(terms, Inf) > MAX_SHOWN || any(k -> is_long(c, k.reduced), open_) ? p : assuming(p, open_)
    k = terms === nothing ? unknown(r.expr) : only(decide_all(on, [r]))
    (holds(k) || k.everywhere) && return k, on
    # K < 0 is enough, because q = m^2 - 4 D d and D > 0 where the patch has rank two.
    negative = within_limits(() -> strong_sign(on, i.d; want=NEG)[1] == NEG, _ -> false)
    negative && return Condition(r, k.reduced, :proved, false, (), ("K < 0",)), on
    on === p && !isempty(open_) ? unknown(k.reduced) : k, on
end

"""
    principal_curvatures(s)

Principal curvatures k1 >= k2 of a patch, the eigenvalues of the shape operator S = -dN,
with their eigenspaces (do Carmo, §3-2, Definition 4, p. 146, and §3-3, pp. 156-158 and
163). The result is a [`PrincipalCurvatures`](@ref).

Where the two values agree, the whole tangent plane is the eigenspace and no pair of
directions is preferred. If the program cannot decide whether they agree, it says so.
Reversing the normal replaces (k1, k2) by (-k2, -k1).
"""
function principal_curvatures(s::Surface)
    p = s.problem; c = p.ctx; convention = shape_text(s) * ", k1 >= k2"
    base(p) = (i = second_order(p); (vcat(i.reqs, rank_two(i)), i))
    gap = scalar_quantity(p, "H^2 - K") do p
        reqs, i = base(p); reqs, () -> root_square(i) / (4 * i.D^3)
    end
    curvature(name, tree) = scalar_quantity(p, name; convention) do p
        reqs, i = base(p); reqs, () -> tree(i)
    end
    if gap.value === nothing
        k1, k2 = (curvature(name, i -> principal_roots(c, s, i; repeated=false)[n]) for (n, name) in enumerate(("k1", "k2")))
        return PrincipalCurvatures(s, gap.status, k1, k2, gap, :undecided, nothing, (), gap.reason)
    end
    i = second_order(p); q = root_square(i)
    terms = within_limits(() -> term_count(c, normal(c, q)), _ -> nothing); long = something(terms, Inf) > MAX_SHOWN
    long || learn_signs(c, q)                                   # then the root of q needs no absolute value
    separation, on = compared(p, gap.conditions, i, terms)
    repeated = separation.everywhere || !long && same(c, q, num(0))
    multiplicity = repeated ? :repeated : holds(separation) ? :distinct : :undecided
    x1, x2, r = principal_roots(c, s, i; repeated)
    k1, k2 = curvature("k1", _ -> x1), curvature("k2", _ -> x2)
    result(spaces, reason="") = PrincipalCurvatures(s, k1.status, k1, k2, gap, multiplicity, separation, spaces, reason)
    direction(name, reqs, v) = vector_quantity(p, name, 2; convention="components in the basis $(partial_name(p, 1)), $(partial_name(p, 2))") do p
        vcat(base(p)[1], reqs), () -> v
    end
    repeated && return result((PrincipalSpace(k1, (direction("e1", [], [num(1), num(0)]), direction("e2", [], [num(0), num(1)]))),))
    advice = "more than $MAX_SHOWN terms, so no formula is given for the principal directions. Evaluate at a point"
    long && return result((), "H^2 - K has " * advice)
    is_nonzero(v) = any(x -> strong_sign(on, x)[1] & ZERO == 0x00, v) ||
        terms_in(c, v) <= 2MAX_COMBINED && strong_sign(on, v[1]^2 + v[2]^2)[1] & ZERO == 0x00
    found = within_limits(() -> principal_directions(kernel_direction, c, s, i, r, is_nonzero), identity)
    found isa String && return result((), "the principal directions exceed the limits: " * found)
    any(isnothing ∘ first, found) && return result((), "a direction would have " * advice)
    implied = on !== p && holds(separation)                     # by the conditions that are listed anyway
    spaces = map(zip(("w1", "w2"), (k1, k2), found)) do (name, k, (v, proved))
        w = direction(name, proved ? [] : [M0.operation(:nonzero, v[1]^2 + v[2]^2, "the direction is not zero")], v)
        PrincipalSpace(k, (implied ? w : with_condition(w, separation),))
    end
    result(Tuple(spaces))
end
"The result `v` with one more condition, which is decided already."
function with_condition(v::VectorQuantity, k::Condition)
    v.value === nothing && return v
    VectorQuantity(v.name, v.problem, v.dimension, holds(k) ? v.status : :conditional, v.value,
        Tuple(unique(condition_key, [v.conditions..., k])), v.convention, v.rules, v.reason)
end
function Base.show(io::IO, k::PrincipalCurvatures)
    print(io, "Principal curvatures of ", k.surface, "   [", k.status, "]")
    foreach(x -> print(io, "\n    ", x), principal_lines(k))
    show_conditions(io, k.k1.conditions)
end
"Conditions of the directions that are not settled. The values k1 and k2 do not need them."
function direction_conditions(k::PrincipalCurvatures)
    needed = text.(k.k1.conditions)
    unique(text, Condition[x for s in k.spaces for w in s.basis for x in w.conditions if !holds(x) && !(text(x) in needed)])
end
"The values, the directions, the multiplicity in words and what the directions need."
function principal_lines(k::PrincipalCurvatures)
    pair = length(k.spaces) == 2                                # one direction for each value
    out = [string(q.name, " = ", show_value(q.value), pair ? ", direction " * show_value(k.spaces[n].basis[1].value) : "")
        for (n, q) in enumerate((k.k1, k.k2))]
    push!(out, "multiplicity: " * (k.multiplicity === :repeated ? "repeated, every tangent direction is principal" :
        k.multiplicity === :distinct ? "distinct" : pair ? "undecided, the directions hold where k1 != k2" : "undecided"))
    open_ = isempty(k.spaces) && k.multiplicity === :undecided && k.separation !== nothing ? [k.separation] : direction_conditions(k)
    for x in open_
        push!(out, string(pair ? "the directions need " : "k1 != k2 needs ", brief(text(x), 120), " [", x.status, "]",
            isempty(x.witness) ? "" : " fails at " * witness_text(x)))
    end
    isempty(k.reason) ? out : push!(out, "reason: " * k.reason)
end

"""
    evaluate_at(k::PrincipalCurvatures, :u => 0, :v => 1, ...)

Principal curvatures, multiplicity and eigenspaces at an exact point, as a
[`PrincipalPoint`](@ref). They are calculated from the two forms at that point, so they are
available also where a formula for the directions fails.
"""
function evaluate_at(k::PrincipalCurvatures, xs::Pair...)
    s = k.surface; p = s.problem; c = p.ctx; pt = M0.read_point(p, xs)
    none(status, reason) = PrincipalPoint(status, nothing, nothing, :undecided, [], reason)
    z = k.discriminant                                          # its conditions: the point, the domain and the rank
    r = evaluate_checked(Quantity(z.name, p, z.status, z.value === nothing ? nothing : num(0), z.conditions, "", (), z.reason), pt)
    r.status === :valid || return none(r.status, r.reason)
    calculate() = defined(() -> principal_at(c, s, second_order(p), pt), nothing)
    out = within_limits(calculate, why -> none(:undecided, why))
    out === nothing ? none(:undecided, "simplified formula cannot be evaluated here") : out
end
"Is `x` proved to be nonzero, by an enclosure of a number or by the sign rules?"
nonzero(c::Ctx, x::Ex) = isempty(variables(x)) && (z = enclose(x, NOWHERE); z.lo > 0 || z.hi < 0) || sign_set(c, x)[1] & ZERO == 0x00
function principal_at(c::Ctx, s::Surface, trees, pt)
    at(e) = simplify_ex(c, substitute(e, pt))
    E, F, G, A11, A12, A22, D, area = at.((trees.E, trees.F, trees.G, trees.A11, trees.A12, trees.A22, trees.D, trees.area))
    i = (; E, F, G, A11, A12, A22, D, area, m=simplify_ex(c, E * A22 - 2 * F * A12 + G * A11), d=simplify_ex(c, A11 * A22 - A12^2))
    q = simplify_ex(c, root_square(i))
    distinct = nonzero(c, q); repeated = !distinct && same(c, q, num(0))
    k1, k2, r = principal_roots(c, s, i; repeated)
    k1, k2 = readable(c, k1), readable(c, k2)
    repeated && return PrincipalPoint(:valid, k1, k1, :repeated, [k1 => [Ex[num(1), num(0)], Ex[num(0), num(1)]]], "")
    distinct || return PrincipalPoint(:valid, k1, k2, :undecided, [], "it is not decided whether $(brief(text(q))) is zero")
    is_nonzero(v) = any(x -> nonzero(c, x), v) || nonzero(c, v[1]^2 + v[2]^2)
    found = principal_directions(kernel_at, c, s, i, r, is_nonzero)
    all(last, found) || return PrincipalPoint(:valid, k1, k2, :distinct, [], "no direction is known to be nonzero")
    PrincipalPoint(:valid, k1, k2, :distinct, [k => [readable.(Ref(c), v)] for (k, (v, _)) in zip((k1, k2), found)], "")
end
function Base.show(io::IO, r::PrincipalPoint)
    print(io, r.status)
    r.k1 === nothing || print(io, ", ", r.multiplicity === :repeated ? "k1 = k2 = $(r.k1)" : "k1 = $(r.k1), k2 = $(r.k2)", ", ", r.multiplicity)
    isempty(r.reason) || print(io, " (", r.reason, ")")
    for (k, basis) in r.spaces
        print(io, "\n    k = ", k, ": ", length(basis) == 2 ? "every tangent direction" : "direction " * show_vector(basis[1]))
    end
end
