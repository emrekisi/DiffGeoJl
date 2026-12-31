# Certified bounds for the integral of the speed, on request only.
#
# The path is divided into boxes. On each one the integrand is expanded at the
# midpoint, and the remainder is enclosed with outward rounding.

"""
Taylor coefficients of order 0 to 4 of `a` at every point of the box `x`, enclosed.
A coefficient is the whole line where a quotient, a root, a logarithm or an
absolute value may fail to be smooth. No derivative is written out, so the work
grows with the size of `a` only.
"""
function taylor(a::Ex, t::Symbol, x::Enclosure)::Vector{Enclosure}
    exactly = M0.enclose_number; h = a.head
    none, one_ = Enclosure(0, 0), Enclosure(1, 1)
    h === :var && a.name === t && return [x, one_, none, none, none]
    isempty(a.args) && return [enclose(a, NOWHERE); fill(none, 4)]
    vanishes(e) = iszero(e.lo) && iszero(e.hi)
    times(u, v) = map(1:5) do k
        ks = filter(j -> !vanishes(u[j]) && !vanishes(v[k+1-j]), 1:k)
        mapreduce(j -> u[j] * v[k+1-j], +, ks; init=none)
    end
    # F(u) is the sum of F_k d^k, where F_k are the coefficients of F at the values
    # u[1] and d is u without its constant term.
    function after(F, u)
        d = [none; u[2:5]]; y = [F[1]; fill(none, 4)]; power = [one_; fill(none, 4)]
        for k in 2:5
            power = times(power, d)
            y = map((s, e) -> vanishes(e) ? s : s + F[k] * e, y, power)
        end
        y
    end
    choose(n, k) = exactly(prod(Q[(n - j) // (j + 1) for j in 0:k-1]; init=Q(1)))
    raise(u, n) = after([choose(n, k) * M0.power(u[1], n - k) for k in 0:4], u)
    u = taylor(a.args[1], t, x)
    range(f) = enclose(f(var(t)), Dict(t => u[1]))
    h === :neg && return map(-, u)
    h === :^ && return raise(u, M0.exponent_of(a))
    h === :* && a.args[1] == a.args[2] && return raise(u, 2)
    if h in (:+, :-, :*, :/)
        v = taylor(a.args[2], t, x)
        return h === :+ ? map(+, u, v) : h === :- ? map(-, u, v) : times(u, h === :* ? v : raise(v, -1))
    end
    h === :abs && return u[1].lo >= 0 ? u : u[1].hi <= 0 ? map(-, u) : [range(abs); fill(M0.WHOLE_LINE, 4)]
    h === :exp && return after([range(exp) * exactly(Q(1 // factorial(k))) for k in 0:4], u)
    h === :log && return after([range(log); [exactly(Q((-1)^(k + 1) // k)) * M0.power(u[1], -k) for k in 1:4]], u)
    h === :sqrt && return after([choose(1 // 2, k) * range(sqrt) * M0.power(u[1], -k) for k in 0:4], u)
    if h in (:sin, :cos, :tan)
        s, c = range(sin), range(cos)
        wave(a, b) = after([a, b, a * exactly(Q(-1 // 2)), b * exactly(Q(-1 // 6)), a * exactly(Q(1 // 24))], u)
        return h === :sin ? wave(s, c) : h === :cos ? wave(c, -s) : times(wave(s, c), raise(wave(c, -s), -1))
    end
    throw(ProblemError("no enclosure rule for $h"))
end

"""
Function `(lo, hi; tolerance, boxes)` that returns rigorous bounds for the
integral of a nonnegative `f` over `[lo, hi]`. Every box uses the range of `f` and
the expansion at the midpoint, with the remainder enclosed on the box.
"""
function integral_enclosure(f::Ex, t::Symbol)
    exactly(q) = M0.enclose_number(q)
    meet(a, b) = Enclosure(max(a.lo, b.lo), min(a.hi, b.hi))
    between(x, y) = Enclosure(BigFloat(x, RoundDown), BigFloat(y, RoundUp))
    # Let c_k be the coefficients at the midpoint of an interval of width w. For some
    # points z and z' of the interval the integral is  w c_0 + w^3/12 c_2(z)  and also
    # w c_0 + w^3/12 c_2 + w^5/80 c_4(z'). The odd terms cancel.
    function box(x, y)
        w = y - x
        c, at = taylor(f, t, between(x, y)), taylor(f, t, exactly((x + y) / 2))
        head = at[1] * exactly(w); cubic = exactly(w^3 / 12)
        reduce(meet, (Enclosure(0, Inf), c[1] * exactly(w), head + c[3] * cubic, head + at[3] * cubic + c[5] * exactly(w^5 / 80)))
    end
    (lo::Ex, hi::Ex; tolerance=1 // 10^9, boxes=4000) -> setprecision(BigFloat, 160) do
        a, b = enclose(lo, NOWHERE), enclose(hi, NOWHERE)
        x, y = exact(a.hi), exact(b.lo)
        total = Enclosure(0, 0)
        for e in (a, b)                 # rounded ends: two slivers no wider than the rounding
            e.lo < e.hi && (total += taylor(f, t, e)[1] * Enclosure(0, exactly(exact(e.hi) - exact(e.lo)).hi))
        end
        x < y || return meet(total, Enclosure(0, Inf))
        work = [(x, y, box(x, y))]; used = 1
        while !isempty(work)            # split whole rounds, so the budget is spent evenly
            size = sum(e.hi for (_, _, e) in work) + total.hi
            goal = isfinite(size) ? BigFloat(tolerance) * size : BigFloat(0)
            next = similar(work, 0)
            for (l, r, e) in work
                if e.hi - e.lo <= goal * BigFloat((r - l) / (y - x)) || used + 2 > boxes
                    total += e; continue
                end
                m = (l + r) / 2; used += 2
                push!(next, (l, m, box(l, m)), (m, r, box(m, r)))
            end
            work = next
        end
        total
    end
end

"""
    length_bounds(v; tolerance=1//10^9)

Rigorous lower and upper bounds for an [`ArcValue`](@ref) without free constants,
as `BigFloat`s rounded outward. An exact value is enclosed directly. Otherwise the
formal integral is enclosed by subdivision. `tolerance` is a relative target. If
the subdivision limit is reached first, the bounds are wider and still correct.
"""
function length_bounds(v::ArcValue; tolerance=1 // 10^9)
    v.status === :valid || throw(ProblemError("bounds need a valid path. The status is $(v.status). $(v.reason)"))
    isempty(v.curve.problem.constants) || throw(ProblemError("bounds need a value for every constant"))
    e = if v.value !== nothing
        setprecision(() -> enclose(v.value, NOWHERE), BigFloat, 256)
    else
        i = v.integral
        back = constant_sign(i.upper - i.lower) == NEG
        measure = integral_enclosure(i.integrand, i.variable)
        back ? -measure(i.upper, i.lower; tolerance) : measure(i.lower, i.upper; tolerance)
    end
    (; lower=e.lo, upper=e.hi)
end
