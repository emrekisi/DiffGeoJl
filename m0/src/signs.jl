# Sign rules. A sign set lists the signs a quantity may take under the stated
# hypotheses, always as a superset. Requirement R is proved when the set lies
# inside R, and fails everywhere when the two are disjoint.
#
#   S1 literal sign          S5 sum of terms of compatible sign
#   S2 stated hypothesis     S6 even powers, square roots, |.|, exp
#   S3 parameter interval    S7 sin and cos on an interval between
#   S4 product of signs         consecutive zeros
#                            S8 rigorous outward-rounded enclosure

const NEG, ZERO, POS = 0x01, 0x02, 0x04
const ANY = NEG | ZERO | POS
const REQUIRED = Dict(:nonzero => NEG | POS, :positive => POS, :nonnegative => ZERO | POS)

flipset(s::UInt8) = (s & ZERO) | (s & NEG != 0 ? POS : 0x00) | (s & POS != 0 ? NEG : 0x00)
function mulset(a::UInt8, b::UInt8)
    r = 0x00
    (a & ZERO != 0 || b & ZERO != 0) && (r |= ZERO)
    a & POS != 0 && (r |= b & (NEG | POS))
    a & NEG != 0 && (r |= flipset(b) & (NEG | POS))
    r
end
function addset(a::UInt8, b::UInt8)
    (a & NEG != 0 && b & POS != 0) || (a & POS != 0 && b & NEG != 0) ? ANY :
        a & b & ZERO | (a | b) & (NEG | POS)
end
powset(s::UInt8, n::Int) = n == 0 ? POS : iseven(n) ?
    (s & ZERO) | (s & (NEG | POS) != 0 ? POS : 0x00) : s
sign_of(q::Q) = q > 0 ? POS : q < 0 ? NEG : ZERO
const Signs = Tuple{UInt8,Vector{String}}

meet(a::Signs, b::Signs)::Signs = a[1] & b[1] == a[1] ? a :
    a[1] & b[1] == b[1] ? b : (a[1] & b[1], because(a[2], b[2]))

# --- intervals ---
"""
    Interval(lower, upper, lower_open, upper_open)

Interval with exact end points. `nothing` means unbounded. The last two arguments say whether an end
is left out, so `Interval(num(0), num(1), false, true)` contains 0 but not 1.
"""
struct Interval
    lo::Union{Nothing,Ex}
    hi::Union{Nothing,Ex}
    lo_open::Bool
    hi_open::Bool
end
end_point(x) = x === nothing || x isa AbstractFloat && isinf(x) ? nothing : Ex(x)
open_interval(a, b) = Interval(end_point(a), end_point(b), true, true)
closed_interval(a, b) = Interval(end_point(a), end_point(b), false, false)
real_line() = Interval(nothing, nothing, true, true)
function text(i::Interval)
    string(i.lo_open || i.lo === nothing ? "(" : "[", i.lo === nothing ? "-inf" : text(i.lo), ", ",
        i.hi === nothing ? "inf" : text(i.hi), i.hi_open || i.hi === nothing ? ")" : "]")
end
Base.show(io::IO, i::Interval) = print(io, text(i))

function enclosure_sign(c::Ctx, a::Ex)::Signs
    e = setprecision(BigFloat, 256) do
        box = Dict{Symbol,Enclosure}()
        for v in variables(a)
            i = get(c.bounds, v, nothing)
            i === nothing && continue
            lo = i.lo === nothing ? WHOLE_LINE : enclose(i.lo, Dict{Symbol,Enclosure}())
            hi = i.hi === nothing ? WHOLE_LINE : enclose(i.hi, Dict{Symbol,Enclosure}())
            box[v] = Enclosure(lo.lo, hi.hi)
        end
        enclose(a, box)
    end
    e.lo > 0 ? (POS, ["S8 enclosure of $(text(a)) is positive"]) :
    e.hi < 0 ? (NEG, ["S8 enclosure of $(text(a)) is negative"]) :
    e.lo == 0 ? (ZERO | POS, ["S8 enclosure of $(text(a)) is nonnegative"]) :
    e.hi == 0 ? (ZERO | NEG, ["S8 enclosure of $(text(a)) is nonpositive"]) : (ANY, String[])
end

function fact_sign(c::Ctx, b::Poly)::Signs
    s::Signs = (ANY, String[])
    for f in c.facts
        f.poly == b && (s = meet(s, (f.set, ["S2 " * f.label])))
    end
    s
end

function interval_sign(c::Ctx, v::Symbol)::Signs
    i = get(c.bounds, v, nothing)
    i === nothing && return (ANY, String[])
    s::Signs = (ANY, String[])
    if i.lo !== nothing
        l = sign_set(c, i.lo)[1]
        l & NEG == 0 && (s = meet(s, (i.lo_open || l == POS ? POS : ZERO | POS, ["S3 $v in $(text(i))"])))
    end
    if i.hi !== nothing
        h = sign_set(c, i.hi)[1]
        h & POS == 0 && (s = meet(s, (i.hi_open || h == NEG ? NEG : ZERO | NEG, ["S3 $v in $(text(i))"])))
    end
    s
end

# sin > 0 on (2k pi, (2k+1) pi). cos is the same statement shifted by pi/2.
function wave_sign(c::Ctx, a::Ex)::Signs
    x = a.args[1]
    x.head === :var || return (ANY, String[])
    i = get(c.bounds, x.name, nothing)
    (i === nothing || i.lo === nothing || i.hi === nothing) && return (ANY, String[])
    shift = a.head === :sin ? Q(0) : Q(1 // 2)
    for k in -4:3
        left = sign_set(c, i.lo - num(k - shift) * PI)[1]
        right = sign_set(c, num(k + 1 - shift) * PI - i.hi)[1]
        (left & NEG == 0 && right & NEG == 0) || continue
        strict = (i.lo_open || left == POS) && (i.hi_open || right == POS)
        s = iseven(k) ? POS : NEG
        return (strict ? s : s | ZERO, ["S7 $(text(a)) keeps one sign for $(x.name) in $(text(i))"])
    end
    (ANY, String[])
end

function atom_sign(c::Ctx, v::PVar)::Signs
    i = c.info[v]
    s = fact_sign(c, topoly(v))
    i.kind === :var && return meet(s, interval_sign(c, i.name))
    i.kind === :pi && return (POS, String[])
    i.kind === :exp && return (POS, ["S6 exp is positive"])
    if i.kind in (:sqrt, :abs)
        r = sign_set(c, i.ex.args[1])
        nonzero = r[1] & ZERO == 0
        return meet(s, (nonzero ? POS : ZERO | POS, nonzero ? r[2] : String[]))
    end
    i.kind in (:sin, :cos) && return meet(meet(s, wave_sign(c, i.ex)), enclosure_sign(c, i.ex))
    meet(s, enclosure_sign(c, i.ex))
end

function base_sign(c::Ctx, b::Poly)::Signs
    ts = terms_of(b)
    if length(ts) == 1 && MP.maxdegree(b) == 1 && ts[1][1] == 1
        return atom_sign(c, monomial_powers(ts[1][2])[1][1])
    end
    s = fact_sign(c, b)
    total = 0x00; why = String[]
    for (n, (q, m)) in enumerate(ts)
        t = sign_of(q)
        for (v, e) in monomial_powers(m)
            a = atom_sign(c, v)
            t = mulset(t, powset(a[1], e))
            (isodd(e) || a[1] & ZERO == 0) && (why = because(why, a[2]))
        end
        total = n == 1 ? t : addset(total, t)
        total == ANY && break
    end
    total == ANY || (s = meet(s, (total, because(why, ["S5 $(text(poly_ex(c, b))) by the signs of its terms"]))))
    count_ones(s[1]) == 1 ? s : meet(s, enclosure_sign(c, poly_ex(c, b)))
end

function sign_set(c::Ctx, p::Poly)::Signs
    isconst(p) && return (sign_of(constval(p)), String[])
    haskey(c.signmemo, p) && return c.signmemo[p]
    k, fs = factorize(c, p)
    s = sign_of(k); why = String[]
    for (b, e) in fs
        a = base_sign(c, b)
        s = mulset(s, powset(a[1], e))
        a[1] == ANY || (why = because(why, a[2]))
    end
    s == ANY && (why = String[])
    c.signmemo[p] = (s, why)
end

"Possible signs of `a` where it is defined."
function sign_set(c::Ctx, a::Ex)::Signs
    s = normal_sign(c, a)
    count_ones(s[1]) == 1 ? s : meet(s, tree_sign(c, a))
end
function normal_sign(c::Ctx, a::Ex)::Signs
    r = normal(c, a)
    iszero(r.num) && return (ZERO, ["normal form of $(brief(text(a))) is zero"])
    d = sign_set(c, r.den)
    n = sign_set(c, r.num)
    (mulset(n[1], d[1] & (NEG | POS)), because(n[2], d[2]))
end
# Same rules on the unreduced tree, where sums of squares are still visible.
function tree_sign(c::Ctx, a::Ex)::Signs
    h = a.head
    h === :num && return (sign_of(a.value), String[])
    (h === :pi || h === :exp) && return (POS, String[])
    h === :var && return sign_set(c, normal(c, a).num)
    h in (:sqrt, :abs) && return (tree_sign(c, a.args[1])[1] & ZERO == 0 ? POS : ZERO | POS, ["S6 root or absolute value"])
    h in (:sin, :cos, :tan, :log) && return h in (:sin, :cos) ? wave_sign(c, a) : (ANY, String[])
    x = tree_sign(c, a.args[1])
    h === :neg && return (flipset(x[1]), x[2])
    h === :^ && return (powset(x[1], abs(exponent_of(a))), because(x[2], ["S6 even power"]))
    if h === :* && a.args[1] == a.args[2]
        return (powset(x[1], 2), because(x[2], ["S6 even power"]))
    end
    y = tree_sign(c, a.args[2])
    s = h === :* ? mulset(x[1], y[1]) : h === :/ ? mulset(x[1], y[1] & (NEG | POS)) :
        h === :+ ? addset(x[1], y[1]) : addset(x[1], flipset(y[1]))
    s == ANY || return (s, because(x[2], y[2]))
    h in (:+, :-) || return (ANY, String[])
    # An inner sum may match a stated hypothesis once it is normalized.
    try normal_sign(c, a) catch e
        e isa Union{LimitError,UndefinedExpression} || rethrow()
        (ANY, String[])
    end
end
