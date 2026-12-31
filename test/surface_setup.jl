# Shared by the test files for surface patches.
include("setup.jl")

const v, x, y, c, d, r = var.((:v, :x, :y, :c, :d, :r))
const POSITIVE_R = (; constants=[:R], assumptions=[Relation(R, :>, 0)])
sphere(; colatitude=open_interval(0, PI), longitude=open_interval(0, 2PI), normal=:ordered) =
    surface([R * sin(u) * cos(v), R * sin(u) * sin(v), R * cos(u)], :u => colatitude, :v => longitude; POSITIVE_R..., normal)
cap() = surface([x, y, sqrt(R^2 - x^2 - y^2)], :x => line, :y => line; POSITIVE_R..., joint=[Relation(x^2 + y^2, :<, R^2)])
cylinder(; normal=:ordered) = surface([R * cos(u), R * sin(u), v], :u => open_interval(0, 2PI), :v => line;
    constants=[:R, :c, :d], assumptions=[Relation(R, :>, 0)], normal)
oblique_cylinder() = surface([R * cos(s + t), R * sin(s + t), t], :s => line, :t => line; POSITIVE_R...)
graph(f; kw...) = surface([u, v, f], :u => line, :v => line; kw...)
saddle() = graph(v^2 - u^2)
torus() = surface([(2 + cos(v)) * cos(u), (2 + cos(v)) * sin(u), sin(v)], :u => line, :v => line)
nums(xs) = num.(xs)
at(q, xs...) = evaluate_at(q, xs...).value
conditions_of(q) = [text(k) => k.status for k in q.conditions]

# ---- an independent numerical route ----
# Central differences of the written coordinates in 512-bit arithmetic, with the shape
# operator as the derivative of the numerical normal. No second fundamental form, symbolic
# derivative or sign rule takes part.
solve2(g, b) = (D = g[1, 1] * g[2, 2] - g[1, 2] * g[2, 1]; [(g[2, 2] * b[1] - g[1, 2] * b[2]) / D, (g[1, 1] * b[2] - g[2, 1] * b[1]) / D])
function numeric_patch(s::Surface, a, b, constants=())
    env = Dict{Symbol,BigFloat}(k => number(z) for (k, z) in constants); a, b = number(a), number(b)
    h = big(2.0)^-60; p1, p2 = parameters(s)
    X(i, j) = (env[p1] = a + i * h; env[p2] = b + j * h; [number(e, env) for e in coordinates(s)])
    Xu(i, j) = (X(i + 1, j) - X(i - 1, j)) / 2h
    Xv(i, j) = (X(i, j + 1) - X(i, j - 1)) / 2h
    N(i, j) = (w = cross3(Xu(i, j), Xv(i, j)); (s.normal === :ordered ? 1 : -1) * w / norm3(w))
    B = (Xu(0, 0), Xv(0, 0)); g = [dot3(B[i], B[j]) for i in 1:2, j in 1:2]
    components(z) = solve2(g, [dot3(z, B[1]), dot3(z, B[2])])          # of the tangential part of z
    S = hcat(-components((N(1, 0) - N(-1, 0)) / 2h), -components((N(0, 1) - N(0, -1)) / 2h))
    second = ((X(1, 0) - 2X(0, 0) + X(-1, 0)) / h^2, (X(1, 1) - X(1, -1) - X(-1, 1) + X(-1, -1)) / 4h^2, (X(0, 1) - 2X(0, 0) + X(0, -1)) / h^2)
    (; metric=g, area_density=norm3(cross3(B...)), unit_normal=N(0, 0), shape_operator=S, gaussian_curvature=S[1, 1] * S[2, 2] - S[1, 2] * S[2, 1],
        mean_curvature=(S[1, 1] + S[2, 2]) / 2, christoffel=[components(second[i+j-1])[k] for k in 1:2, i in 1:2, j in 1:2])
end
"""
Compare the exact principal curvatures and directions at a point with the numerical shape
operator. The values must be the ordered roots of its characteristic equation.
"""
function principal_agrees(s::Surface, a, b; constants=())
    setprecision(BigFloat, 512) do
        n = numeric_patch(s, a, b, constants); H, S = n.mean_curvature, n.shape_operator; w = sqrt(H^2 - n.gaussian_curvature)
        r = evaluate_at(principal_curvatures(s), parameters(s)[1] => a, parameters(s)[2] => b, constants...)
        r.multiplicity === :distinct && close_to(number(r.k1), H + w) && close_to(number(r.k2), H - w) && all(r.spaces) do (k, basis)
            z = number.(basis[1]); size_ = maximum(abs, z)
            size_ > 0 && all(j -> abs(S[j, 1] * z[1] + S[j, 2] * z[2] - number(k) * z[j]) <= 1e-25 * size_, 1:2)
        end
    end
end
"Compare every operation at a point with the numerical route."
function agrees(s::Surface, a, b; constants=())
    setprecision(BigFloat, 512) do
        n = numeric_patch(s, a, b, constants); xs = (parameters(s)[1] => a, parameters(s)[2] => b, constants...)
        near(e, z) = (r = evaluate_at(e, xs...); r.status === :valid && all(close_to(number(p), q) for (p, q) in zip(r.value isa Ex ? (r.value,) : r.value, z)))
        all(f -> near(f(s), getfield(n, nameof(f))), (metric, area_density, unit_normal, shape_operator, gaussian_curvature, mean_curvature, christoffel)) &&
            near(gaussian_curvature(s; method=:metric), n.gaussian_curvature) &&
            near(mean_curvature_vector(s), n.mean_curvature * n.unit_normal)
    end
end
