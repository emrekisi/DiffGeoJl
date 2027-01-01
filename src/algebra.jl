# The algebra of M0 with the common divisors of `divisors.jl`.
#
# The functions below have the names and the meaning of their M0 counterparts.
# Normal forms and factorizations are computed here and stored where M0 looks them
# up, in `memo` and `factors`. What a call into M0 will ask for is computed ahead of
# it, so M0 seldom needs the gcd of its polynomial library. If it does and the
# library fails, the error becomes a `LimitError`, or an open condition or point. No
# value depends on this, because M0 also divides exactly. An expression beyond the
# limits is not handed to M0, which would start again with longer polynomials.

"""
Write `p = content * primitive`, as `M0.primitive`. The sign is that of the first
term in the printed order, and only terms of lowest degree can come first.
"""
function primitive(c::Ctx, p::Poly)
    ts = terms_of(p); low = minimum(MP.degree(m) for (_, m) in ts)
    g = reduce(gcd, (abs(numerator(q)) for (q, _) in ts))
    l = reduce(lcm, (denominator(q) for (q, _) in ts))
    first_term = argmin(((_, m),) -> M0.monomial_key(c, m), Iterators.filter(((_, m),) -> MP.degree(m) == low, ts))
    content = Q(g, l) * sign(first_term[1])
    content, M0.scale(1 / content, p)
end
# A normal form with more terms than this helps no reader. Rules that only shorten or
# re-express a formula are not tried on it.
const MAX_SHOWN = 100
const MAX_NODES = 600           # in a longer tree the partial sums of long sums are not examined
"The number of terms of a normal form, those inside its roots and other atoms included. The printed form has about twice as many nodes."
term_count(c::Ctx, r::Rat) = MP.nterms(r.num) + MP.nterms(r.den) +
    sum((M0.node_count(c.info[v].ex) ÷ 2 for v in union(MP.variables(r.num), MP.variables(r.den))); init=0)
is_long(c::Ctx, r::Rat) = term_count(c, r) > MAX_SHOWN
"An expression whose normal form is beyond the limits of M0 also counts as long."
is_long(c::Ctx, a::Ex) = within_limits(() -> is_long(c, normal(c, a)), _ -> true)
shorter(a::Ex, b::Ex) = M0.node_count(b) < M0.node_count(a) ? b : a
"Is the normal form `r` of `a` long, and longer than `a`?"
outgrows(c::Ctx, r::Rat, a::Ex) = is_long(c, r) && 2term_count(c, r) > M0.node_count(a)
"`a / b` for a divisor `b` of `a`."
divided(a::Poly, b::Poly)::Poly = b == M0.cpoly(1) ? a : M0.pdiv(a, b)

"`n / d` in lowest terms, as `M0.make`."
function fraction(c::Ctx, n::Poly, d::Poly, why=String[])::Rat
    n, d = M0.reduce_squares(c, n), M0.reduce_squares(c, d)
    (iszero(n) || iszero(d)) && return M0.make(c, n, d, why)        # zero, or undefined
    isconst(d) && return Rat(M0.scale(1 / constval(d), n), M0.cpoly(1), why)
    for v in MP.variables(d)                           # no square root divides the denominator
        x = M0.topoly(v)
        c.info[v].kind === :sqrt && MP.mindegree(d, v) > 0 && return fraction(c, M0.mul(n, x), M0.mul(d, x), why)
    end
    g = common_divisor(n, d)
    kn, n = primitive(c, divided(n, g)); kd, d = primitive(c, divided(d, g))
    Rat(M0.scale(kn / kd, n), d, why)
end
"""
`(n1 / d1) (n2 / d2)` for two quotients in lowest terms. Only a numerator and the
other denominator can share a factor, so the divisors are taken from small polynomials.
"""
function crosswise(c::Ctx, n1::Poly, d1::Poly, n2::Poly, d2::Poly, why)::Rat
    g, h = common_divisor(n1, d2), common_divisor(n2, d1)
    fraction(c, M0.mul(divided(n1, g), divided(n2, h)), M0.mul(divided(d1, h), divided(d2, g)), why)
end

"""
Exact normal form, as `M0.normal`. A search in `memo` reads the whole tree, so only the
given tree, inner sums and the arguments of functions are looked up and stored.
"""
function normal(c::Ctx, a::Ex)::Rat
    known = get(c.memo, a, nothing)
    known === nothing || return known
    isempty(a.args) ? M0.normal(c, a) : (c.memo[a] = compute(c, a))
end
const PRODUCTS = (:*, :/, :^, :neg)
part(c::Ctx, a::Ex) = a.head in PRODUCTS ? compute(c, a) : normal(c, a)
compute(c::Ctx, a::Ex) = a.head in (:+, :-) ? total(c, a) :
    combine(c, a, Rat[a.head in PRODUCTS ? part(c, x) : normal(c, x) for x in a.args])
"A sum of any length, added in pairs. Partial sums are not looked up, except for the first operand."
function total(c::Ctx, a::Ex)::Rat
    parts = Rat[]; e = a
    while e.head in (:+, :-)
        x = part(c, e.args[2]); push!(parts, e.head === :+ ? x : M0.rneg(x))
        e = e.args[1]
        length(parts) == 1 && haskey(c.memo, e) && break
    end
    push!(parts, part(c, e)); reverse!(parts)
    while length(parts) > 1
        parts = Rat[i < length(parts) ? plus(c, parts[i], parts[i+1]) : parts[i] for i in 1:2:length(parts)]
    end
    only(parts)
end
function plus(c::Ctx, x::Rat, y::Rat)::Rat
    why = because(x.why, y.why)
    isconst(x.den) && isconst(y.den) && return Rat(M0.add(x.num, y.num), M0.cpoly(1), why)
    g = common_divisor(x.den, y.den); p, q = divided(x.den, g), divided(y.den, g)
    fraction(c, M0.add(M0.mul(x.num, q), M0.mul(y.num, p)), M0.mul(p, y.den), why)
end
function combine(c::Ctx, a::Ex, xs)::Rat
    h = a.head; x, y = xs[1], xs[end]
    why = because(x.why, y.why)
    h === :neg && return M0.rneg(x)
    h === :* && return crosswise(c, x.num, x.den, y.num, y.den, why)
    h === :/ && return crosswise(c, x.num, x.den, y.den, y.num, why)
    if h === :^
        n = M0.exponent_of(a); p, q = n < 0 ? (x.den, x.num) : (x.num, x.den)
        return fraction(c, M0.ppow(p, abs(n)), M0.ppow(q, abs(n)), x.why)
    end
    h === :abs && return absolute(c, x)
    # The other functions are left to M0, which asks for the factors of the argument
    # and, for a root, for the sign of the product of all factors of odd order.
    h === :sqrt ? foreach(p -> sign_set(c, p), (x.num, x.den, odd_part(c, x))) : factored(c, x)
    sound(() -> M0.normal(c, a))
end
"`|x|`, as `M0.abs_rat`."
function absolute(c::Ctx, x::Rat)::Rat
    iszero(x.num) && return x
    why = x.why
    function side(fs)
        p = M0.cpoly(1)
        for (b, e) in fs
            r = iseven(e) ? whole(b) : (sign_set(c, b); sound(() -> M0.abs_rat(c, b)))
            p = M0.mul(p, M0.ppow(r.num, e)); why = because(why, r.why)
        end
        p
    end
    (kn, fn), (kd, fd) = factors(c, x.num), factors(c, x.den)
    n, d = side(fn), side(fd)
    fraction(c, M0.scale(abs(kn / kd), n), d, why)
end
odd_part(c::Ctx, x::Rat) = reduce(M0.mul, (b for p in (x.num, x.den) for (b, e) in factors(c, p)[2] if isodd(e)); init=M0.cpoly(1))

"`p` with sin(a)^2 written as 1 - cos(a)^2, as `M0.sine_squares_out`. Terms with the same power go together."
function sine_squares_out(c::Ctx, p::Poly)::Poly
    for v in collect(values(c.atoms))
        c.info[v].kind === :cos && MP.maxdegree(p, v) > 0 || continue
        s = only(MP.variables(c.info[v].square)); groups = Dict{Int,Vector{Any}}()
        for (q, m) in terms_of(p)
            k = MP.degree(m, s) ÷ 2
            push!(get!(() -> [], groups, k), MP.term(q, k == 0 ? m : MP.div_multiple(m, s^(2k))))
        end
        square = M0.add(M0.cpoly(1), M0.scale(-1, M0.topoly(v^2)))
        p = reduce(M0.add, (M0.mul(M0.topoly(MP.polynomial([ts...])), M0.ppow(square, k)) for (k, ts) in groups))
    end
    p
end
"Factors of `p` with multiplicities, as `M0.factorize`: single names, stated hypotheses, cosines and repeated factors."
function factors(c::Ctx, p::Poly)::Tuple{Q,Vector{Tuple{Poly,Int}}}
    haskey(c.factors, p) && return c.factors[p]
    isconst(p) && return constval(p), Tuple{Poly,Int}[]
    k, b = primitive(c, p); out = Tuple{Poly,Int}[]
    function put(b, e)
        i = findfirst(x -> x[1] == b, out)
        i === nothing ? push!(out, (b, e)) : (out[i] = (b, out[i][2] + e))
    end
    # `d = q x^n` is recorded as the power `n` of `x`.
    simple(b) = Iterators.flatten((
        ((x = M0.topoly(v); (x, x, 1, Q(1))) for v in MP.variables(b) if MP.mindegree(b, v) > 0),
        ((f.poly, f.poly, 1, Q(1)) for f in c.facts if !isconst(f.poly) && f.poly != b),
        (((q, d) = primitive(c, c.info[v].square); (d, M0.topoly(v), 2, q)) for v in collect(values(c.atoms)) if c.info[v].kind === :cos)))
    function split(b, e)
        isconst(b) && return
        for (d, x, n, q) in simple(b)
            r = quotient(b, d)
            r === nothing && continue
            put(x, n * e); l, r = primitive(c, r); k *= (l / q)^e
            return split(r, e)
        end
        for b1 in unique((b, sine_squares_out(c, b))), v in MP.variables(b1)
            g = common_divisor(b1, M0.topoly(MP.differentiate(b1, v)))
            isconst(g) && continue
            g = primitive(c, g)[2]; l, r = primitive(c, M0.pdiv(b1, g)); k *= l^e
            split(g, e); return split(r, e)
        end
        put(b, e)
    end
    split(b, 1)
    c.factors[M0.scale(-1, p)] = (-k, out)              # M0 also asks for the opposite sign
    c.factors[p] = (k, out)
end
"The product `k * prod(b^e)` rewritten with pairwise coprime bases."
function coprime(c::Ctx, k::Q, factors)
    work = copy(factors); out = Tuple{Poly,Int}[]
    function put(x, e)
        q, x = primitive(c, x); k *= q^e
        isconst(x) || push!(work, (x, e))
    end
    while !isempty(work)
        b, e = popfirst!(work)
        i = findfirst(x -> !isconst(common_divisor(x[1], b)), out)
        i === nothing && (push!(out, (b, e)); continue)
        a, f = popat!(out, i)
        g = primitive(c, common_divisor(a, b))[2]
        put(g, e + f); put(M0.pdiv(a, g), f); put(M0.pdiv(b, g), e)
    end
    k, out
end
"""
Factors of `p` with pairwise coprime bases. M0 finds the repeated factor `q` of
`q^2 r` but leaves the product `q r` in one piece.
"""
coprime_factors(c::Ctx, p::Poly) = coprime(c, factors(c, p)...)

# ---- calls into M0 ----
"""
Did the library cause the current exception? Either it was raised inside `gcd`, with
one of several types, or the result was no divisor and M0 passes on `nothing`
instead of a quotient. Any other error is left alone.
"""
from_library(e) = !(e isa InterruptException) && (e isa MethodError && e.f === M0.primitive ||
    any(f -> f.func === :gcd, stacktrace(catch_backtrace())))
"Run `f`, a call into M0. A failure of the polynomial library becomes a `LimitError`."
function sound(f)
    try f() catch e
        from_library(e) || rethrow()
        throw(LimitError("the polynomial library failed: " * brief(sprint(showerror, e))))
    end
end
"""
Run `f` for every `x`, so that M0 finds the results. Returns nothing, or the message of
the last limit reached. An undefined expression comes up again in the call that follows.
"""
function ahead(f, xs)
    message = nothing
    for x in xs
        try f(x) catch e
            e isa LimitError ? (message = e.msg) : e isa UndefinedExpression || rethrow()
        end
    end
    message
end

whole(p::Poly) = Rat(p, M0.cpoly(1), String[])
"The normal form with both factorizations stored, which is all that its printed form needs."
factored(c::Ctx, r::Rat) = (factors(c, r.num); factors(c, r.den); r)
factored(c::Ctx, a::Ex) = factored(c, normal(c, a))
rat_ex(c::Ctx, r::Rat)::Ex = (factored(c, r); sound(() -> M0.rat_ex(c, r)))
"The normal form as a tree. It is stored with the tree, so the tree need not be taken apart again."
function simplify_ex(c::Ctx, a::Ex)::Ex
    r = normal(c, a); e = rat_ex(c, r)
    get!(c.memo, e, Rat(r.num, r.den, String[]))
    e
end

function sign_set(c::Ctx, p::Poly)::M0.Signs
    haskey(c.signmemo, p) && return c.signmemo[p]
    isconst(p) && return M0.sign_set(c, p)
    k, fs = factors(c, p); long = false
    for (b, _) in fs, v in MP.variables(b)
        factors(c, b)
        MP.maxdegree(b, v) > 0 && c.info[v].kind in (:sqrt, :abs) || continue
        long |= M0.node_count(c.info[v].ex) > MAX_ROOT
        long || sign_set(c, c.info[v].ex.args[1])       # a root has the sign facts of its argument
    end
    long || return sound(() -> M0.sign_set(c, p))
    length(fs) == 1 && fs[1] == (p, 1) && return c.signmemo[p] = long_root_sign(c, p)
    s = foldl((s, (b, e)) -> M0.mulset(s, M0.powset(sign_set(c, b)[1], e)), fs; init=M0.sign_of(k))
    c.signmemo[p] = (s, s == ANY ? String[] : ["S4 product of signs"])
end
const MAX_ROOT = 150            # nodes. M0 would examine every partial sum inside a longer root.
"The sign of an irreducible polynomial with a long root: that of the root itself, or unknown."
function long_root_sign(c::Ctx, b::Poly)::M0.Signs
    v = findfirst(v -> M0.topoly(v) == b, MP.variables(b))
    v === nothing && return M0.fact_sign(c, b)
    inner = sign_set(c, c.info[MP.variables(b)[v]].ex.args[1])[1]
    (inner & ZERO == 0x00 ? POS : ZERO | POS), ["S6 root or absolute value"]
end
function sign_set(c::Ctx, a::Ex)::M0.Signs
    r = normal(c, a); sign_set(c, r.num); sign_set(c, r.den)
    s = sound(() -> M0.normal_sign(c, a))
    count_ones(s[1]) == 1 ? s : M0.meet(s, written_sign(c, M0.node_count(a) > MAX_NODES ? abbreviated(a, 60) : a))
end
"The sign rules of M0 for the tree as written, where squares are still visible."
function written_sign(c::Ctx, a::Ex)::M0.Signs
    partial_signs(c, a) ? sound(() -> M0.tree_sign(c, a)) : (ANY, String[])
end
"""
A tree with new names for its long sums and for the bases of its squares, if they have more
than `size` nodes. Equal parts get equal names. What the rules say about the result holds
for all real values of the names.
"""
function abbreviated(a::Ex, size::Int, names=Dict{Ex,Ex}())::Ex
    long(x) = M0.node_count(x) > size
    named(x) = get!(() -> var(Symbol("#", length(names) + 1)), names, x)
    long(a) || return a
    if a.head === :* && a.args[1] == a.args[2] || a.head === :^ && iseven(M0.exponent_of(a))
        return M0.rebuild(a, map(x -> long(x) ? named(x) : x, a.args))
    end
    n, e = 1, a
    while e.head in (:+, :-); n += 1; e = e.args[1]; end
    n > 8 ? named(a) : M0.rebuild(a, map(x -> abbreviated(x, size, names), a.args))
end
"If the sign of a sum is not clear, M0 looks at every partial sum. False if a limit is reached."
function partial_signs(c::Ctx, a::Ex)::Bool
    all(x -> partial_signs(c, x), a.args) || return false
    a.head in (:+, :-) || return true
    message = ahead((a,)) do x
        r = normal(c, x); sign_set(c, r.num); sign_set(c, r.den)
    end
    message === nothing
end
"True when `a - b` has zero normal form, as `M0.equivalent`."
equal_forms(c::Ctx, a::Ex, b::Ex) = iszero(normal(c, a - b).num)

"Run `f`, or return `other` if the expression is undefined."
defined(f, other) = try f() catch e
    e isa UndefinedExpression || rethrow()
    other
end
"Run `f`, or return `other(message)` if a limit is reached."
within_limits(f, other) = try f() catch e
    e isa LimitError || rethrow()
    other(e.msg)
end
"As `M0.outcome`: `:holds`, `:fails` or `:undecided`."
function outcome(c::Ctx, r::Requirement)::Symbol
    s = within_limits(() -> defined(() -> sign_set(c, r.expr)[1], nothing), _ -> ANY); want = M0.REQUIRED[r.relation]
    s === nothing || s & want == 0x00 ? :fails : s & ~want == 0x00 ? :holds : :undecided
end
"As `M0.decide`. A long expression is not tried at points, and it is shown as it was built."
function decide(p::Problem, r::Requirement)::Condition
    c = p.ctx; want = M0.REQUIRED[r.relation]; nowhere = Pair{Symbol,Ex}[]
    try
        (is_long(c, r.expr) || M0.node_count(r.expr) > MAX_NODES) && return decide_long(p, r)
        s = sign_set(c, r.expr)[1]
        open = [b for (b, _) in factors(c, normal(c, r.expr).num)[2] if sign_set(c, b)[1] & ZERO != 0x00]
        factors(c, reduce(M0.mul, open; init=M0.cpoly(1)))      # M0 prints these factors
        reduced = sound(() -> M0.reduced_requirement(c, r))
        (s & want == 0x00 || s & ~want == 0x00) && return sound(() -> M0.decide(p, r, reduced))
        at = find_witness(p, r, reduced)
        at === nothing ? Condition(r, reduced, :unresolved, false, nowhere, String[]) :
            Condition(r, reduced, :contradicted, false, at, ["exact substitution"])
    catch e
        e isa UndefinedExpression && return Condition(r, r.expr, :contradicted, true, nowhere, [e.msg])
        e isa LimitError ? decide_long(p, r) : rethrow()
    end
end
function decide_long(p::Problem, r::Requirement)::Condition
    c = p.ctx; want = M0.REQUIRED[r.relation]
    result(status, red, rules) = Condition(r, red, status, status === :contradicted, Pair{Symbol,Ex}[], rules)
    within_limits(function ()
        s, why = sign_set(c, r.expr)
        red = is_long(c, r.expr) ? r.expr : shorter(r.expr, simplify_ex(c, r.expr))
        result(s & ~want == 0x00 ? :proved : s & want == 0x00 ? :contradicted : :unresolved, red, why)
    end, function (message)                                     # no normal form: only the written tree is left
        s, why = within_limits(() -> written_sign(c, abbreviated(r.expr, 8)), _ -> (ANY, String[]))
        note = "algebra limit reached: " * message
        s & ~want == 0x00 ? result(:proved, r.expr, [why; note]) : result(:unresolved, r.expr, [note])
    end)
end
"""
An exact point of the domain where the requirement fails, or nothing. A few simple
values are tried, as in `M0.find_witness`.
"""
function find_witness(p::Problem, r::Requirement, reduced::Ex; budget=150)
    c = p.ctx; names = sort!(collect(variables(reduced)))
    for xs in Iterators.take(Iterators.product(trial_values.(Ref(p), names)...), budget)
        pt = M0.Point(zip(names, xs)); at(e) = substitute(e, pt)
        inside = all(M0.domain_relations(p)) do q               # relations without these names are not tested
            vs = union(variables(q.lhs), variables(q.rhs))
            isdisjoint(vs, names) || issubset(vs, names) &&
                within_limits(() -> defined(() -> sign_set(c, at(q.lhs - q.rhs))[1], ANY), _ -> ANY) & ~M0.relation_set(q.op) == 0x00
        end
        inside && outcome(c, Requirement(r.relation, at(r.expr), r.origin, r.necessary, r.detail)) === :fails &&
            return [v => pt[v] for v in names]
    end
    nothing
end
"A few simple values for the name `v`. They need not lie in the domain."
function trial_values(p::Problem, v::Symbol)
    i = get(p.ctx.bounds, v, nothing)
    ends = i === nothing ? Ex[] : Ex[x for x in (i.lo, i.hi) if x !== nothing]
    length(ends) == 2 && push!(ends, (ends[1] + ends[2]) / 2)
    unique(Ex[num(0); ends; num(1); num(-1); (v in p.parameters ? Ex[PI / 2, PI, -PI / 2] : Ex[])])
end
"Conditions with the same reduced form are equivalent on the domain. One of them is enough."
condition_key(k::Condition) = (k.requirement.relation, text(k.reduced), k.requirement.necessary)
const UNSIMPLIFIED = "formula left unsimplified: "
"""
As `M0.finish`, with the algebra of this file. The formula is kept as it was built if
its normal form is beyond the limits, or long and longer than the formula.
"""
function finish(p::Problem, name, reqs, value; convention="")::Quantity
    c = p.ctx; ks = unique(condition_key, Condition[decide(p, r) for r in reqs])
    result(status, x, rules, reason) = Quantity(name, p, status, x, Tuple(ks), convention, rules, reason)
    for (necessary, status) in ((true, :undefined), (false, :not_established))
        i = findfirst(k -> k.everywhere && k.requirement.necessary == necessary, ks)
        i === nothing || return result(status, nothing, (),
            "fails everywhere: $(text(ks[i])) ($(brief(ks[i].requirement.detail)))")
    end
    status = all(holds, ks) ? :valid_on_domain : :conditional
    raw = value(); kept(why) = result(status, raw, (), UNSIMPLIFIED * why)
    try
        r = normal(c, raw)
        outgrows(c, r, raw) ? kept("its normal form is longer") : result(status, rat_ex(c, r), Tuple(r.why), "")
    catch e
        e isa UndefinedExpression ? result(:undefined, nothing, (), e.msg) : e isa LimitError ? kept(e.msg) : rethrow()
    end
end
"As `M0.guarded`: undefined input becomes a result, not an error."
guarded(f, p::Problem, name; convention="") = try f() catch e
    e isa UndefinedExpression || rethrow()
    finish(p, name, reduce(vcat, input_conditions.(p.components)), () -> throw(e); convention)
end

# ---- exact points ----
"The signs that M0 needs to check the values of a point and its place in the domain."
point_signs(p::Problem, pt) = ahead(e -> sign_set(p.ctx, e), Ex[(r.expr for v in values(pt) for r in input_conditions(v))...;
    (substitute(r.lhs - r.rhs, pt) for r in M0.domain_relations(p))...])
function check_values(p::Problem, pt)
    message = point_signs(p, pt)
    message === nothing ? sound(() -> M0.check_values(p, pt)) : (:undecided, message)
end
membership(p::Problem, pt)::Symbol = point_signs(p, pt) === nothing ? sound(() -> M0.membership(p, pt)) : :undecided
"Prepare the value at a point and its conditions. Returns the message of a limit, or nothing."
function value_ahead(q::Quantity, pt)
    c = q.problem.ctx
    messages = (point_signs(q.problem, pt), ahead(k -> sign_set(c, substitute(k.requirement.expr, pt)), q.conditions),
        q.value === nothing ? nothing : ahead(e -> factored(c, substitute(e, pt)), (q.value,)))
    i = findfirst(!isnothing, messages)
    i === nothing ? nothing : messages[i]
end
function evaluate_checked(q::Quantity, pt)::PointResult
    message = value_ahead(q, pt)
    message === nothing && return within_limits(() -> sound(() -> M0.evaluate_checked(q, pt)), why -> PointResult(:undecided, nothing, why))
    state, why = check_values(q.problem, pt)
    state === :invalid_point && return PointResult(state, nothing, why)
    membership(q.problem, pt) === :outside ? PointResult(:outside_domain, nothing, "") : PointResult(:undecided, nothing, message)
end
"""
    evaluate_at(q, name => value, ...)

Exact value of a result at an exact point, with the reason if there is none.
Constants may be left symbolic. The values are checked first: an undefined one
such as `1/0` gives `:invalid_point`, even for a constant result. Repeated, unknown
and missing names raise `ProblemError`.
"""
evaluate_at(q::Quantity, xs::Pair...) = evaluate_checked(q, M0.read_point(q.problem, xs))
evaluate_at(q::Quantity, xs::AbstractDict) = evaluate_checked(q, M0.read_point(q.problem, xs))
"""
    sample(q, points; constants, T=Float64, tolerance=sqrt(eps(T)))

Floating-point values of a scalar result at exact points, with a status for each.
`constants` gives every constant a value for this purpose. Each entry of the list has the
fields `point`, `status`, `exact`, `value` and `relative_error`.

The statuses are those of a [`PointResult`](@ref) and `:numerically_unresolved`. The latter
withholds a value whose relative error against a 256-bit enclosure exceeds `tolerance`.
"""
function sample(q::Quantity, points; constants=Dict{Symbol,Any}(), T::Type{<:AbstractFloat}=Float64, kw...)
    p = q.problem; m0(xs) = sound(() -> M0.sample(q, xs; constants, T, kw...))
    length(points) > M0.LIMITS.max_points && return m0(points)                  # raises the error of M0
    map(points) do xs
        pt = M0.sample_point(p, M0.named_constants(p, constants), xs isa Union{Tuple,AbstractVector} ? xs : (xs,))
        value_ahead(q, pt) === nothing ? only(m0((xs,))) : M0.Sample{T}(NamedTuple(pt), :undecided, nothing, missing, NaN)
    end
end

# ---- statements ----
"""
Add relations to a context, with factors from `factors`. `assumed` marks the relations between
constants. The hypotheses must not contradict each other, and both sides must be defined.
"""
function add_hypotheses!(c::Ctx, relations, assumed, limits)
    try
        for (r, given) in zip(relations, assumed)
            foreach(e -> M0.check_size(e, limits), (r.lhs, r.rhs))
            x = normal(c, r.lhs - r.rhs)                        # M0 asks for the factors of num * den and their signs
            (k1, over), (k2, under) = coprime_factors(c, x.num), coprime_factors(c, x.den)
            fs = [over; under]; foreach(((b, _),) -> sign_set(c, b), fs)
            c.factors[M0.mul(x.num, x.den)] = (k1 * k2, fs)
            sound(() -> M0.add_fact!(c, r, (given ? "assumption " : "domain ") * text(r), given))
        end
        for f in c.facts
            sign_set(c, f.poly)[1] == 0x00 && throw(ProblemError("contradictory hypotheses near $(f.label)"))
        end
        for r in relations, e in (r.lhs, r.rhs), k in input_conditions(e)
            s = sign_set(c, k.expr)[1]
            s != 0x00 && s & ~M0.REQUIRED[k.relation] == 0x00 ||
                throw(ProblemError("a bound or hypothesis is not known to be defined: $(text(k.expr)) must be $(k.relation)"))
        end
    catch e
        e isa UndefinedExpression && throw(ProblemError("a bound or hypothesis is undefined: $(e.msg)"))
        rethrow()
    end
    nothing
end
const MAX_GIVEN = 20            # terms. A longer hypothesis is not left to the polynomial library.
"The number of terms of a hypothesis written as one fraction. One that is not defined counts as short, and M0 reports it."
hypothesis_terms(r::Relation) =
    within_limits(() -> defined(() -> (c = Ctx(); term_count(c, normal(c, r.lhs - r.rhs))), 0), _ -> typemax(Int))
"""
A statement of M0. For every hypothesis M0 factorizes a polynomial with its library, which
can fail and, for a long polynomial in several names, can run for minutes. Long hypotheses,
and on a patch all that contain a parameter, are therefore added here, with factors from
`factors`. In their place M0 sees a relation in the same names that is always true, so it
still checks the rest of the statement. A bound such as `a > 2` always stays with M0, which
uses it for enclosures, too.

There is a second attempt in two cases. If the library fails on one of the others, only the
shortest are left to it. If M0 refuses the statement, it gets to see the long hypotheses
between constants, because an interval such as (0, sqrt(e)) can depend on one.
"""
function statement(kind, parameters, components, domain; assumptions=Relation[], joint=Relation[], limits=M0.LIMITS, kw...)::Problem
    given = [collect(Relation, assumptions); collect(Relation, joint)]; n = length(assumptions)
    names(r) = union(variables(r.lhs), variables(r.rhs))
    is_bound(r) = any(((x, y),) -> x.head === :var && isempty(variables(y)), ((r.lhs, r.rhs), (r.rhs, r.lhs)))
    stand_in(r) = (e = reduce(+, var.(sort!(collect(names(r)))); init=num(0)); Relation(e, :!=, e + 1))
    on_parameters(r) = kind === :surface && !isdisjoint(names(r), parameters)
    longer_than(size) = Bool[on_parameters(r) || !is_bound(r) && hypothesis_terms(r) > size for r in given]
    function start(late)
        seen = Relation[l ? stand_in(r) : r for (r, l) in zip(given, late)]
        Problem(kind, parameters, components, domain; assumptions=seen[1:n], joint=seen[n+1:end], limits, kw...)
    end
    late = longer_than(MAX_GIVEN)
    p = try start(late) catch e
        e isa ProblemError || from_library(e) || rethrow()
        again = longer_than(e isa ProblemError ? typemax(Int) : 3)      # a > b has three terms with its denominator 1
        e isa ProblemError && again == late && rethrow()
        late = again
        sound(() -> start(again))
    end
    any(late) || return p
    c = p.ctx
    add_hypotheses!(c, given[late], findall(late) .<= n, limits)
    Problem(p.kind, p.parameters, p.constants, p.components, p.domain, Tuple(given[n+1:end]), Tuple(given[1:n]), p.torsion, c, p.cache)
end
const NO_STATEMENT = Union{ProblemError,LimitError}
