# Shared by the test files.
using Test
using DiffGeoJl
const DG = DiffGeoJl
const M0 = DiffGeoJl.M0

const t, u, s, a, b, R = var.((:t, :u, :s, :a, :b, :R))
const line = real_line()

status(q) = q.status
value(q) = q.value
all_proved(pairs) = all(p -> p.second === :proved, pairs)
"Coordinates of an exact vector as rational numbers."
rationals(v) = Tuple(DG.rational_value(x) for x in v)
"The conditions of a result that are not settled."
unsettled(q) = [k for k in q.conditions if !(k.status in (:proved, :assumed))]

# ---- an independent numerical route ----
# Central differences of the written coordinates in 512-bit arithmetic. No symbolic
# derivative, normal form or sign rule takes part. Floating point appears only here.
number(e, env=Dict{Symbol,BigFloat}()) = M0.evaluate_float(Ex(e), env, BigFloat)
number(x::BigFloat, env=nothing) = x
cross3(x, y) = [x[2] * y[3] - x[3] * y[2], x[3] * y[1] - x[1] * y[3], x[1] * y[2] - x[2] * y[1]]
dot3(x, y) = sum(x .* y)
norm3(x) = sqrt(dot3(x, x))
function position(c::Curve, x::BigFloat, constants)
    env = Dict{Symbol,BigFloat}(k => number(v) for (k, v) in constants)
    env[parameter(c)] = x
    [number(e, env) for e in c.problem.components]
end
function differences(c::Curve, x, constants=())
    h = big(2.0)^-60; x = number(x)
    f(k) = position(c, x + k * h, constants)
    p1, p2, m1, m2, o = f(1), f(2), f(-1), f(-2), f(0)
    (p1 - m1) / 2h, (p1 - 2o + m1) / h^2, (p2 - 2p1 + 2m1 - m2) / 2h^3
end
"Frame, speed, curvature and torsion (do Carmo's sign) from the differences."
function numeric_frame(c::Curve, x, constants=())
    setprecision(BigFloat, 512) do
        d1, d2, d3 = differences(c, x, constants)
        w = cross3(d1, d2); v = norm3(d1); k = norm3(w)
        T, B = d1 / v, w / k
        (; tangent=T, normal=cross3(B, T), binormal=B, speed=v, curvature=k / v^3, torsion=-dot3(w, d3) / k^2)
    end
end
"Length by the composite Simpson rule on the numerical speed. Kinks of the speed belong in `cuts`."
function numeric_length(c::Curve, lo, hi; cuts=(), constants=(), n=400)
    setprecision(BigFloat, 256) do
        h = big(2.0)^-40
        speed_at(x) = norm3((position(c, x + h, constants) - position(c, x - h, constants)) / 2h)
        ends = number.([lo; collect(cuts); hi])
        total = big(0.0)
        for (l, r) in zip(ends[1:end-1], ends[2:end])
            w = (r - l) / 2n
            total += w / 3 * sum((k in (0, 2n) ? 1 : isodd(k) ? 4 : 2) * speed_at(l + k * w) for k in 0:2n)
        end
        total
    end
end
close_to(x, y; tolerance=1e-25) = abs(x - y) <= tolerance * max(1, abs(y))

"Compare every part of the exact frame at a point with the numerical route."
function agrees(c::Curve, x; constants=())
    r = evaluate_at(frenet_frame(c), parameter(c) => x, constants...)
    n = numeric_frame(c, x, constants)
    vectors = all(v -> getfield(r, v).status === :valid &&
        all(close_to(number(p), q) for (p, q) in zip(getfield(r, v).value, getfield(n, v))), (:tangent, :normal, :binormal))
    vectors && all(v -> getfield(r, v).status === :valid && close_to(number(getfield(r, v).value), getfield(n, v)),
        (:speed, :curvature, :torsion))
end
