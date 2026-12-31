# Greatest common divisors of polynomials with rational coefficients.
#
# M0 takes them from MultivariatePolynomials 0.5.13. The default algorithm of that
# library fails for some polynomials with missing terms, and in three or more
# names it can run for minutes on polynomials of moderate size. Here a divisor is
# read off from the gcd of two integers and then proved: it divides both
# polynomials, and images modulo a prime show that the quotients are coprime.

const Table = Vector{Tuple{BigInt,Vector{Int}}}     # coefficient and exponents of every term
const PRIME = UInt64(2)^31 - 1                      # products of two residues fit in 64 bits

"The terms of `p`, scaled to coprime integer coefficients. The exponents follow `names`."
function table(p::Poly, names)::Table
    ts = terms_of(p)
    l = reduce(lcm, (denominator(q) for (q, _) in ts))
    g = reduce(gcd, (numerator(q * l) for (q, _) in ts); init=big(0))
    [(numerator(q * l) ÷ g, [MP.degree(m, v) for v in names]) for (q, m) in ts]
end
function polynomial(f::Table, names)::Poly
    empty_ = MP.leading_monomial(M0.cpoly(1))
    M0.topoly(MP.polynomial([MP.term(Q(c), prod((v^k for (v, k) in zip(names, e) if k > 0); init=empty_)) for (c, e) in f]))
end
top(f::Table, i) = maximum(e[i] for (_, e) in f)

# ---- images in one name modulo the prime ----
"Coefficients of `f` in name `i`, with the residues `at` in place of the other names."
function image(f::Table, i, at)
    out = zeros(UInt64, top(f, i) + 1)
    for (c, e) in f
        x = UInt64(mod(c, PRIME))
        for j in eachindex(e)
            j == i || e[j] == 0 || (x = x * powermod(at[j], e[j], PRIME) % PRIME)
        end
        out[e[i]+1] = (out[e[i]+1] + x) % PRIME
    end
    out
end
residues(n, round) = [powermod(UInt64(48271), 97round + 13j, PRIME) for j in 1:n]
"Degree of the greatest common divisor of two images, or -1 if both are zero."
function divisor_degree(f, g)
    cut(h) = h[1:something(findlast(!iszero, h), 0)]
    f, g = cut(f), cut(g)
    while !isempty(g)
        n = length(g); inverse = powermod(g[n], PRIME - 2, PRIME)
        for k in length(f):-1:n                         # remainder of f by g
            q = PRIME - f[k] * inverse % PRIME
            for j in 1:n; f[k-n+j] = (f[k-n+j] + q * g[j]) % PRIME; end
        end
        f, g = g, cut(f[1:min(n - 1, length(f))])
    end
    length(f) - 1
end
"""
Upper bounds for the degree of a common divisor in every name. If the leading
coefficient of `f` in a name has a nonzero image, then so has that of the divisor,
whose image keeps the degree and divides both images. If all bounds are zero, `f` and
`g` are proved to be coprime.
"""
function degree_bounds(f::Table, g::Table)
    n = length(f[1][2])
    map(1:n) do i
        d = min(top(f, i), top(g, i))
        for round in 1:2
            d == 0 && break
            x, y = image(f, i, residues(n, round)), image(g, i, residues(n, round))
            iszero(x[end]) || (d = min(d, divisor_degree(x, y)))
        end
        d
    end
end
"False if images show that `d` does not divide `f`."
function may_divide(d::Table, f::Table)
    n = length(f[1][2])
    all(1:n) do i
        top(d, i) == 0 && return true
        top(d, i) <= top(f, i) || return false
        x, y = image(d, i, residues(n, 3)), image(f, i, residues(n, 3))
        iszero(x[end]) || divisor_degree(y, x) == top(d, i)
    end
end
"`a / b` if `b` divides `a`, otherwise nothing."
function quotient(a::Poly, b::Poly)
    isconst(b) && return M0.pdiv(a, b)
    names = union(MP.variables(a), MP.variables(b))
    may_divide(table(b, names), table(a, names)) ? M0.pdiv(a, b) : nothing
end

# ---- a divisor from two integers ----
const MAX_BITS = 4_000_000
"""
A proposal for the greatest common divisor, with the given bounds for its degrees. A
name in the divisor is replaced by an integer that exceeds all values of the earlier
names, so a polynomial can be read off from its value digit by digit. The other names
get small values. The greatest common divisor of the two integers is the value of a
divisor times a small number. The proposal can be wrong, so the caller divides.
"""
function proposal(f::Table, g::Table, degree, round)
    names = eachindex(degree)
    height(h) = maximum(abs(c) for (c, _) in h)
    at = BigInt[]; next = (2min(height(f), height(g)) + 1) << (8round)
    for i in names
        push!(at, degree[i] == 0 ? big(997 + 2i + 100round) : next + 2i + 1)
        ndigits(at[i]; base=2) * (max(top(f, i), top(g, i)) + 1) > MAX_BITS && return nothing
        degree[i] == 0 || (next = 4at[i]^(degree[i] + 1))
    end
    function value(h, i)                                # Horner's scheme, the last name first
        i == 0 && return sum(first, h)
        x = big(0)
        for k in top(h, i):-1:0
            x *= at[i]; part = filter(((_, e),) -> e[i] == k, h)
            isempty(part) || (x += value(part, i - 1))
        end
        x
    end
    out = Table(); e = zeros(Int, length(names))
    function read(x, i)
        i == 0 && return (iszero(x) || push!(out, (x, copy(e))); length(out) <= M0.MAX_TERMS)
        for k in 0:degree[i]
            half = at[i] ÷ 2
            digit = degree[i] == 0 ? x : mod(x + half, at[i]) - half
            e[i] = k
            read(digit, i - 1) || return false
            x = (x - digit) ÷ at[i]
        end
        e[i] = 0
        iszero(x)
    end
    n = length(names)
    read(gcd(value(f, n), value(g, n)), n) && !isempty(out) || return nothing
    c = reduce(gcd, first.(out))
    [(x ÷ c, e) for (x, e) in out]
end
"""
Greatest common divisor of two polynomials, up to a constant factor. If no proposal
passes the test the answer is 1. Then a quotient stays unreduced, which is correct
but longer.
"""
function common_divisor(a::Poly, b::Poly)::Poly
    (isconst(a) || isconst(b)) && return M0.cpoly(1)
    names = union(MP.variables(a), MP.variables(b))
    f, g = table(a, names), table(b, names)
    degree = degree_bounds(f, g)
    all(iszero, degree) && return M0.cpoly(1)
    for round in 1:4
        h = proposal(f, g, degree, round)
        h === nothing && continue
        d = polynomial(h, names)
        (isconst(d) || !may_divide(h, f) || !may_divide(h, g)) && continue
        x, y = M0.pdiv(a, d), M0.pdiv(b, d)
        (x === nothing || y === nothing) && continue
        return M0.mul(d, common_divisor(x, y))          # usually times 1
    end
    M0.cpoly(1)
end
