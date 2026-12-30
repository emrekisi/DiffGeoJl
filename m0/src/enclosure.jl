# Outward-rounded enclosures over BigFloat. MPFR rounds each elementary function
# correctly in the requested direction, so a sign read off an enclosure is
# rigorous. The working precision is the current BigFloat precision.

struct Enclosure
    lo::BigFloat
    hi::BigFloat
end
const WHOLE_LINE = Enclosure(BigFloat(-Inf), BigFloat(Inf))
down(f) = setrounding(f, BigFloat, RoundDown)
up(f) = setrounding(f, BigFloat, RoundUp)
tidy(lo, hi) = Enclosure(isnan(lo) ? BigFloat(-Inf) : lo, isnan(hi) ? BigFloat(Inf) : hi)

enclose_integer(n::BigInt) = Enclosure(BigFloat(n, RoundDown), BigFloat(n, RoundUp))
enclose_pi() = Enclosure(BigFloat(pi, RoundDown), BigFloat(pi, RoundUp))

Base.:+(a::Enclosure, b::Enclosure) = tidy(down(() -> a.lo + b.lo), up(() -> a.hi + b.hi))
Base.:-(a::Enclosure) = Enclosure(-a.hi, -a.lo)
Base.:-(a::Enclosure, b::Enclosure) = a + (-b)
times(x, y) = (iszero(x) || iszero(y)) ? BigFloat(0) : x * y   # 0*Inf bound is 0
Base.:*(a::Enclosure, b::Enclosure) = tidy(
    down(() -> min(times(a.lo, b.lo), times(a.lo, b.hi), times(a.hi, b.lo), times(a.hi, b.hi))),
    up(() -> max(times(a.lo, b.lo), times(a.lo, b.hi), times(a.hi, b.lo), times(a.hi, b.hi))))
has_zero(a::Enclosure) = a.lo <= 0 <= a.hi
function Base.inv(a::Enclosure)
    has_zero(a) && return WHOLE_LINE      # values where the quotient exists
    tidy(down(() -> 1 / a.hi), up(() -> 1 / a.lo))
end
# Numerator and denominator are rounded separately, so long integers stay enclosed.
enclose_number(q::Q) = isinteger(q) ? enclose_integer(numerator(q)) :
    enclose_integer(numerator(q)) * inv(enclose_integer(denominator(q)))
function power(a::Enclosure, n::Int)
    n < 0 && return inv(power(a, -n))
    n == 0 && return Enclosure(1, 1)
    if isodd(n) || a.lo >= 0
        return tidy(down(() -> a.lo^n), up(() -> a.hi^n))
    elseif a.hi <= 0
        return tidy(down(() -> a.hi^n), up(() -> a.lo^n))
    end
    tidy(BigFloat(0), up(() -> max(a.lo^n, a.hi^n)))
end
# |sin'|, |cos'| <= 1, so the value at the midpoint plus the radius bounds the range.
function wave(f, a::Enclosure)
    (isfinite(a.lo) && isfinite(a.hi)) || return Enclosure(-1, 1)
    m = (a.lo + a.hi) / 2
    r = up(() -> max(a.hi - m, m - a.lo))
    Enclosure(max(down(() -> f(m) - r), -1), min(up(() -> f(m) + r), 1))
end

"Enclose the values of `a` where it is defined, for variables ranging over `box`."
function enclose(a::Ex, box::AbstractDict{Symbol,Enclosure})::Enclosure
    h = a.head
    h === :num && return enclose_number(a.value)
    h === :pi && return enclose_pi()
    h === :var && return get(box, a.name, WHOLE_LINE)
    x = enclose(a.args[1], box)
    h === :+ && return x + enclose(a.args[2], box)
    h === :- && return x - enclose(a.args[2], box)
    h === :* && return a.args[1] == a.args[2] ? power(x, 2) : x * enclose(a.args[2], box)
    h === :/ && return x * inv(enclose(a.args[2], box))
    h === :neg && return -x
    h === :^ && return power(x, exponent_of(a))
    h === :sin && return wave(sin, x)
    h === :cos && return wave(cos, x)
    h === :tan && return wave(sin, x) * inv(wave(cos, x))
    h === :abs && return x.lo >= 0 ? x : x.hi <= 0 ? -x : Enclosure(0, max(-x.lo, x.hi))
    h === :sqrt && return x.hi < 0 ? WHOLE_LINE :
        tidy(down(() -> sqrt(max(x.lo, 0))), up(() -> sqrt(x.hi)))
    h === :exp && return tidy(down(() -> exp(x.lo)), up(() -> exp(x.hi)))
    h === :log && return x.hi <= 0 ? WHOLE_LINE :
        tidy(down(() -> log(max(x.lo, 0))), up(() -> log(x.hi)))
    throw(ProblemError("no enclosure rule for $h"))
end
