# Conditions on a surface patch or on the domain of a system. M0 decides first. These rules
# look only at what it left open.
#
#   R5  A + B w for w = sin(x) or cos(x) lies between A - B and A + B, because it is
#       linear in w and -1 <= w <= 1. If both ends are positive, so is the value. In the
#       same way A + B w^2 lies between A and A + B.
#   R6  If f >= 0 is a hypothesis and k > 0, then e = k f + rest is at least `rest`.
#   R7  A z^2 + B z + C = A (z + B/(2A))^2 + (4AC - B^2)/(4A) has the sign of A if
#       4AC - B^2 > 0. If 4AC - B^2 >= 0, it can only have that sign or vanish.
#
# A condition often contains only one of the parameters. It is then examined on the interval
# of that parameter by the rules R1 to R4 of `realline.jl`. A sign proved there holds on the
# patch. A point where it fails counts only if it extends to a point of the patch.

"""
The statement for a patch, reduced to the only parameter that occurs in `e`, or nothing if
there are more. It keeps the hypotheses of the patch and the joint inequalities in that
parameter alone, so its interval contains every value that occurs on the patch.
"""
function one_parameter(p::Problem, e::Ex)
    k = findall(in(variables(e)), collect(p.parameters))
    length(k) > 1 && return nothing
    k = isempty(k) ? 1 : k[1]
    others = setdiff(p.parameters, (p.parameters[k],))
    joint = Tuple(r for r in p.joint if isdisjoint(union(variables(r.lhs), variables(r.rhs)), others))
    Problem(:curve, (p.parameters[k],), p.constants, p.components, (p.domain[k],), joint, p.assumptions,
        p.torsion, p.ctx, Dict{Symbol,Any}())
end
"Is `t = x` the coordinate of some point of the declared domain?"
function occurs(p::Problem, t::Symbol, x::Ex)
    isempty(p.joint) && return true
    others = setdiff(p.parameters, (t,)); values = Iterators.product(trial_values.(Ref(p), others)...)
    any(ys -> membership(p, Dict(t => x, (o => y for (o, y) in zip(others, ys))...)) === :inside, Iterators.take(values, 150))
end
function patch_finding(p::Problem, e::Ex, want::UInt8)
    c = p.ctx; q = one_parameter(p, e)
    if q === nothing
        s, why = root_rule(p, normal(c, e))
        s != ANY && s & ~want == 0x00 && return Finding(s, why, nothing, nothing)
    else
        f = finding(q, e, want)
        (f.set & ~want == 0x00 || f.at !== nothing || f.between !== nothing) && return f
    end
    r = normal(c, e); s = POS; why = ""
    for x in (r.num, r.den), (b, n) in factors(c, x)[2]
        t, rules = combined_sign(c, b)
        s = M0.mulset(s, M0.powset(t, n)); startswith(string(rules...), "R") && (why = rules[1])
    end
    s = M0.mulset(s, M0.sign_of(factors(c, r.num)[1]))
    s & ~want == 0x00 ? Finding(s, why, nothing, nothing) : NOTHING_FOUND
end

"The coefficients of z^0, z^1, ..., z^n in a polynomial of degree n in `z`."
function by_powers(b::Poly, z)
    out = [M0.cpoly(0) for _ in 0:MP.maxdegree(b, z)]
    for (q, m) in terms_of(b)
        n = MP.degree(m, z)
        out[n+1] = M0.add(out[n+1], M0.topoly(MP.term(q, n == 0 ? m : MP.div_multiple(m, z^n))))
    end
    out
end

const MAX_COMBINED = 12         # terms. A longer sum is not examined by R5 to R7.
"The sign of an irreducible polynomial by the rules of M0 and then by R5 to R7."
function combined_sign(c::Ctx, b::Poly, depth::Int=2)::M0.Signs
    s = sign_set(c, b)
    (count_ones(s[1]) <= 1 || depth == 0 || MP.nterms(b) > MAX_COMBINED) && return s
    better(t, why) = t & s[1] != s[1] && (s = (t & s[1], ["$why in $(brief(text(poly_ex(c, b))))"]))
    for v in MP.variables(b)
        c.info[v].kind in (:sin, :cos) || continue
        q = by_powers(b, v); w = text(c.info[v].ex)
        length(q) == 2 || length(q) == 3 && iszero(q[2]) || continue
        low, high = length(q) == 2 ? (M0.add(q[1], M0.scale(-1, q[2])), M0.add(q[1], q[2])) : (q[1], M0.add(q[1], q[3]))
        ends = combined_sign(c, low, depth - 1)[1] | combined_sign(c, high, depth - 1)[1]
        # A value between two numbers without opposite signs. It can vanish only if one of them can.
        ends & POS == 0x00 || ends & NEG == 0x00 || continue
        better(ends, length(q) == 2 ? "R5 -1 <= $w <= 1" : "R5 0 <= $w^2 <= 1")
        count_ones(s[1]) == 1 && return s
    end
    for v in MP.variables(b)
        MP.maxdegree(b, v) == 2 || continue
        C, B, A = by_powers(b, v)
        gap = M0.reduce_squares(c, M0.add(M0.scale(4, M0.mul(A, C)), M0.scale(-1, M0.mul(B, B))))
        low = combined_sign(c, gap, depth - 1)[1]; a = combined_sign(c, A, depth - 1)[1]
        low & NEG == 0x00 && a in (POS, NEG) || continue
        better(low == POS ? a : a | ZERO, "R7 the square in $(text(c.info[v].ex)) is completed")
        count_ones(s[1]) == 1 && return s
    end
    for f in copy(c.facts), k in shares(b, f.poly)
        part = M0.mulset(f.set, M0.sign_of(k))
        part & POS == 0x00 || part & NEG == 0x00 || continue
        rest = M0.add(b, M0.scale(-k, f.poly))
        better(M0.addset(part, combined_sign(c, rest, depth - 1)[1]), "R6 a multiple of $(f.label)")
        count_ones(s[1]) == 1 && return s
    end
    s
end
"Numbers `k` for which `b - k f` loses a term."
function shares(b::Poly, f::Poly)
    of_f = Dict(monomial_powers(m) => q for (q, m) in terms_of(f) if MP.degree(m) > 0)
    unique(q / of_f[monomial_powers(m)] for (q, m) in terms_of(b) if haskey(of_f, monomial_powers(m)))
end
"""
Record the signs of the factors of `e` that only R5 to R7 can find. They follow from the
hypotheses and hold on the whole domain, so they are added to the facts from which M0 works.
An absolute value of such a factor can then be written without bars.
"""
function learn_signs(c::Ctx, e::Ex)
    found = M0.SignFact[]
    ahead((e,)) do x
        r = normal(c, x)
        for y in (r.num, r.den), (b, _) in factors(c, y)[2]
            old = sign_set(c, b)[1]
            count_ones(old) == 1 && continue
            s, why = combined_sign(c, b)
            s == old || push!(found, M0.SignFact(b, s, "derived, " * why[1], false))
        end
    end
    isempty(found) && return
    append!(c.facts, found)
    M0.forget!(c)                                       # results stored so far do not use the new facts
    nothing
end
