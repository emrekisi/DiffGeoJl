# First and second fundamental form, shape operator and curvatures of a patch.
#
# Source: M. P. do Carmo, Differential Geometry of Curves and Surfaces, revised and
# updated 2nd ed., Dover, 2016. The location is given at each operation.
#
# Notation. B = [X_u X_v] has the first derivatives as columns, g = B'B is the metric,
# W = X_u x X_v and D = det g = |W|^2. With s = 1 for the ordered and s = -1 for the
# reversed normal, N = s W/|W| and h_ij = N . X_ij = s A_ij/|W| with A_ij = W . X_ij.
# A column w holds the components of the tangent vector w1 X_u + w2 X_v.
#
#   S = -dN acts on columns, g S = h, so S = s [G -F; -F E] A / (D |W|)
#   K = det h / det g = (A11 A22 - A12^2) / D^2
#   H = trace(S) / 2 = s (E A22 - 2 F A12 + G A11) / (2 D |W|)
#
# K and the vector H N contain neither s nor a root.

# ---- first derivatives ----
"""
    partial_derivative(s, :u)
    partial_derivative(s, :u, :v)

First or second partial derivative of the patch as a vector in space (do Carmo, §2-2,
pp. 54-56). The first ones, X_u and X_v, are the columns of the differential.
"""
function partial_derivative(s::Surface, names::Symbol...)
    p = s.problem
    length(names) in (1, 2) || throw(ProblemError("name one or two parameters"))
    all(in(p.parameters), names) || throw(ProblemError("the parameters are $(join(p.parameters, " and "))"))
    idx = sort!([findfirst(==(t), p.parameters) for t in names])
    vector_quantity(p, partial_name(p, idx), 3) do p
        X, reqs = patch_jets(p, length(idx)); x = X(idx)
        reqs, () -> x
    end
end

"""
    differential(s)
    differential(s, w)

The differential of the patch. Without `w` it is the 3 x 2 matrix B with the columns X_u
and X_v (do Carmo, §2-2, pp. 55-56). With the coordinate velocity `w = (a, b)` it is the
vector B w = a X_u + b X_v in space (§2-4, pp. 86-88). It exists where the first
derivatives do, also at a singular point.
"""
differential(s::Surface) = array_quantity(s.problem, "dX", [1 4; 2 5; 3 6]) do p
    i = first_order(p); i.reqs, () -> [i.xu; i.xv]
end
function differential(s::Surface, w)
    ws, extra = coordinate_velocity(s.problem, w)
    vector_quantity(s.problem, "dX(w)", 3; convention="w = " * velocity_text(s.problem, ws)) do p
        i = first_order(p)
        vcat(i.reqs, extra), () -> Ex[ws[1] * x + ws[2] * y for (x, y) in zip(i.xu, i.xv)]
    end
end

"""
    metric(s)
    metric(s, w)
    metric(s, w, z)

First fundamental form g = [E F; F G] in the ordered basis X_u, X_v (do Carmo, §2-5,
Definition 1, p. 95). For coordinate velocities it is the squared length of dX(w), or the
inner product of dX(w) and dX(z). It exists also at a singular point, where det g = 0.
"""
metric(s::Surface) = array_quantity(s.problem, "g", SYMMETRIC) do p
    i = first_order(p); i.reqs, () -> [i.E, i.F, i.G]
end
bilinear(E, F, G, w, z) = E * w[1] * z[1] + F * (w[1] * z[2] + w[2] * z[1]) + G * w[2] * z[2]
metric(s::Surface, w) = quadratic(s, w, w, "g(w,w)", "w = " * velocity_text(s.problem, coordinate_velocity(s.problem, w)[1]))
metric(s::Surface, w, z) = quadratic(s, w, z, "g(w,z)", pair_text(s.problem, w, z))
pair_text(p::Problem, w, z) = "w = $(show_vector(coordinate_velocity(p, w)[1])) and z = " * velocity_text(p, coordinate_velocity(p, z)[1])
function quadratic(s::Surface, w, z, name, convention)
    (ws, a), (zs, b) = coordinate_velocity.(Ref(s.problem), (w, z))
    scalar_quantity(s.problem, name; convention) do p
        i = first_order(p); vcat(i.reqs, a, b), () -> bilinear(i.E, i.F, i.G, ws, zs)
    end
end

"""
    area_density(s::Surface)

|X_u x X_v| = sqrt(EG - F^2) where the patch has rank two (do Carmo, §2-5, p. 100). It does
not depend on the order of the parameters.
"""
area_density(s::Surface) = scalar_quantity(s.problem, "area density") do p
    i = first_order(p); vcat(i.reqs, rank_two(i)), () -> i.area
end

"""
    unit_normal(s)

Unit normal X_u x X_v / |X_u x X_v|, or its opposite for a patch with the reversed normal
(do Carmo, §2-4, pp. 89-90). It exists where the patch has rank two.
"""
unit_normal(s::Surface) = vector_quantity(s.problem, "N", 3; convention=normal_text(s)) do p
    i = first_order(p); vcat(i.reqs, rank_two(i)), () -> Ex[signed(s, x) / i.area for x in i.w]
end

"""
The tangent plane at the points of a patch: the point X, the basis X_u, X_v and the unit
normal N. A point y of space lies in the plane if N . y = `offset`. Every part requires
rank two, because dependent derivatives span no plane.
"""
struct TangentPlane
    surface::Surface
    point::VectorQuantity
    basis::Tuple{VectorQuantity,VectorQuantity}
    normal::VectorQuantity
    offset::Quantity
end
"""
    tangent_plane(s)

Tangent plane X + span(X_u, X_v) (do Carmo, §2-4, p. 86), as a [`TangentPlane`](@ref).
`evaluate_at` returns the point, the basis, the normal and the offset at given parameters.
"""
function tangent_plane(s::Surface)
    p = s.problem
    part(f, name, convention="") = vector_quantity(p, name, 3; convention) do p
        i = first_order(p); vcat(i.reqs, rank_two(i)), () -> f(i)
    end
    offset = scalar_quantity(p, "N.X"; convention=normal_text(s)) do p
        i = first_order(p); vcat(i.reqs, rank_two(i)), () -> signed(s, inner(i.w, p.components)) / i.area
    end
    TangentPlane(s, part(i -> collect(p.components), "X"), (part(i -> i.xu, partial_name(p, 1)),
        part(i -> i.xv, partial_name(p, 2))), unit_normal(s), offset)
end
function Base.show(io::IO, t::TangentPlane)
    print(io, "Tangent plane of ", t.surface, "   [", t.normal.status, "]")
    print(io, "\n    through X = ", show_value(t.point.value))
    for v in t.basis; print(io, "\n    spanned by ", v.name, " = ", show_value(v.value)); end
    print(io, "\n    N = ", show_value(t.normal.value), "\n    equation N.y = ", show_value(t.offset.value))
    isempty(t.normal.reason) || print(io, "\n    reason: ", t.normal.reason)
    show_conditions(io, t.normal.conditions)
end
evaluate_at(t::TangentPlane, xs::Pair...) = (point=evaluate_at(t.point, xs...), basis=evaluate_at.(t.basis, xs...),
    normal=evaluate_at(t.normal, xs...), offset=evaluate_at(t.offset, xs...))

# ---- the normal and its derivative ----
shape_text(s::Surface) = normal_text(s) * ", S = -dN acts on columns"
"""
    second_form(s)
    second_form(s, w)
    second_form(s, w, z)

Second fundamental form h_ij = N . X_ij in the ordered basis X_u, X_v (do Carmo, §3-2,
Definition 2, p. 143, and §3-3, p. 156). For coordinate velocities it is w'hw or
w'hz. It changes sign with the normal.
"""
second_form(s::Surface) = array_quantity(s.problem, "h", SYMMETRIC; convention=normal_text(s)) do p
    i = second_order(p); vcat(i.reqs, rank_two(i)), () -> Ex[signed(s, A) / i.area for A in (i.A11, i.A12, i.A22)]
end
second_form(s::Surface, w) = second_quadratic(s, w, w, "h(w,w)", "w = " * velocity_text(s.problem, coordinate_velocity(s.problem, w)[1]))
second_form(s::Surface, w, z) = second_quadratic(s, w, z, "h(w,z)", pair_text(s.problem, w, z))
function second_quadratic(s::Surface, w, z, name, words)
    (ws, a), (zs, b) = coordinate_velocity.(Ref(s.problem), (w, z))
    scalar_quantity(s.problem, name; convention=words * ", " * normal_text(s)) do p
        i = second_order(p)
        vcat(i.reqs, a, b, rank_two(i)), () -> signed(s, bilinear(i.A11, i.A12, i.A22, ws, zs)) / i.area
    end
end

"The four entries of `[G -F; -F E] A`, row by row. Divided by `D |W|` they give the shape operator."
adjugate_product(i) = Ex[i.G * i.A11 - i.F * i.A12, i.G * i.A12 - i.F * i.A22, i.E * i.A12 - i.F * i.A11, i.E * i.A22 - i.F * i.A12]
"""
    shape_operator(s)
    shape_operator(s, w)

Shape operator S = -dN (do Carmo, §3-2, p. 143, and §3-3, pp. 156-157). The matrix acts on
columns: if `w` holds the components of a tangent vector in the basis X_u, X_v, then S w
holds those of its image, and g S = h. In a basis that is not orthogonal the matrix need
not be symmetric. With the matrix (a_ij) of dN on p. 156 it is S = -(a_ij). Equation (3) on
p. 157 contains the transpose of (a_ij).
"""
shape_operator(s::Surface) = array_quantity(s.problem, "S", GENERAL; convention=shape_text(s)) do p
    i = second_order(p); vcat(i.reqs, rank_two(i)), () -> Ex[signed(s, x) / (i.D * i.area) for x in adjugate_product(i)]
end
function shape_operator(s::Surface, w)
    ws, extra = coordinate_velocity(s.problem, w)
    vector_quantity(s.problem, "S(w)", 2; convention="w = $(velocity_text(s.problem, ws)), $(normal_text(s)), S = -dN") do p
        i = second_order(p); a = adjugate_product(i)
        vcat(i.reqs, extra, rank_two(i)), () -> Ex[signed(s, x * ws[1] + y * ws[2]) / (i.D * i.area) for (x, y) in ((a[1], a[2]), (a[3], a[4]))]
    end
end

"""
    normal_curvature(s, w)

Normal curvature w'hw / w'gw in the direction of the coordinate velocity `w` (do Carmo,
§3-2, pp. 143-144). It depends on the line of `w` only and changes sign with the normal.
A zero velocity has no direction, so the result is then undefined.
"""
function normal_curvature(s::Surface, w)
    ws, extra = coordinate_velocity(s.problem, w)
    convention = "w = $(velocity_text(s.problem, ws)), $(normal_text(s))"
    scalar_quantity(s.problem, "normal curvature"; convention) do p
        i = second_order(p)
        vcat(i.reqs, extra, rank_two(i), M0.operation(:nonzero, ws[1]^2 + ws[2]^2, "a direction, w is not zero")),
            () -> signed(s, bilinear(i.A11, i.A12, i.A22, ws, ws)) / (i.area * bilinear(i.E, i.F, i.G, ws, ws))
    end
end

"""
    gaussian_curvature(s::Surface; method=:normal)

Gaussian curvature K = det S (do Carmo, §3-2, Definition 6, p. 148). It does not depend on
the choice of the normal.

- `:normal` uses K = det h / det g (§3-3, pp. 156-158).
- `:metric` uses the metric and its derivatives alone, by the Gauss formula (§4-3,
  Equation (5), pp. 237-238) with cleared denominators. No second derivative of the patch
  and no normal is involved, which makes it an independent check.
"""
function gaussian_curvature(s::Surface; method::Symbol=:normal)
    method === :metric && return metric_curvature(s.problem)
    method === :normal || throw(ProblemError("the method must be :normal or :metric"))
    scalar_quantity(s.problem, "Gaussian curvature") do p
        i = second_order(p); vcat(i.reqs, rank_two(i)), () -> i.d / i.D^2
    end
end
"""
    mean_curvature(s)

Mean curvature H = trace(S)/2 = (k1 + k2)/2 (do Carmo, §3-2, Definition 6, p. 148, and §3-3,
Equation (5), p. 158). It changes sign with the normal.
"""
mean_curvature(s::Surface) = scalar_quantity(s.problem, "mean curvature"; convention=normal_text(s) * ", H = trace(S)/2") do p
    i = second_order(p); vcat(i.reqs, rank_two(i)), () -> signed(s, i.m) / (2 * i.D * i.area)
end
"""
    mean_curvature_vector(s)

The vector H N in space (do Carmo, §3-5, p. 203). Reversing the normal does not change it.
"""
mean_curvature_vector(s::Surface) = vector_quantity(s.problem, "H N", 3; convention="the same for both normals") do p
    i = second_order(p); vcat(i.reqs, rank_two(i)), () -> Ex[i.m * x / (2 * i.D^2) for x in i.w]
end

# ---- the connection ----
"""
The products X_ij . X_u and X_ij . X_v for X_uu, X_uv and X_vv as trees. They are first
derivatives of E, F and G (do Carmo, §4-3, pp. 235-236).
"""
products(p::Problem) = get!(p.cache, :products) do
    i = first_order(p); c = p.ctx; u, v = p.parameters
    d(e, t) = short(c, derivative_ex(e, t))
    Eu, Ev, Fu, Fv, Gu, Gv = d(i.E, u), d(i.E, v), d(i.F, u), d(i.F, v), d(i.G, u), d(i.G, v)
    (Eu / 2, Fu - Ev / 2), (Ev / 2, Gu / 2), (Fv - Gu / 2, Gv / 2)
end

"""
    christoffel(s::Surface)

Christoffel symbols of the metric in the ordered coordinates (do Carmo, §4-3, pp. 235-236).
`q[k, i, j]` is Gamma^k_ij, the coefficient of X_k in the tangential part of X_ij. It is
symmetric in `i` and `j`. Each pair solves a linear system with the matrix g (Equation (2)).
Only the metric and its first derivatives are used, so the choice of the normal has no
effect. The symbols can be nonzero on a plane.
"""
function christoffel(s::Surface)
    pattern = [k + 2 * (i + j - 2) for k in 1:2, i in 1:2, j in 1:2]
    array_quantity(s.problem, "Gamma", pattern) do p
        i = first_order(p); c = p.ctx
        solve((a, b)) = Ex[short(c, (i.G * a - i.F * b) / i.D), short(c, (i.E * b - i.F * a) / i.D)]
        vcat(i.reqs, rank_two(i)), () -> reduce(vcat, solve.(products(p)))
    end
end

"""
K from the metric alone. Let a, b and c be the products of X_uu, X_uv and X_vv with X_u and
X_v. Then a2_v - b2_u = X_uu . X_vv - X_uv . X_uv. The normal parts of the second derivatives
contribute det h = K D, and their tangential parts

    (G (a1 c1 - b1^2) - F (a1 c2 + a2 c1 - 2 b1 b2) + E (a2 c2 - b2^2)) / D.

This is the Gauss formula of do Carmo, §4-3, Equation (5), pp. 237-238, multiplied out so
that D^2 is the only denominator. The derivatives of quotients in (5) become very long.
"""
metric_curvature(p::Problem) = scalar_quantity(p, "Gaussian curvature"; convention="from the metric alone, by the Gauss formula") do p
    i = first_order(p); c = p.ctx; u, v = p.parameters
    vcat(i.reqs, rank_two(i)), function ()
        (a1, a2), (b1, b2), (c1, c2) = products(p)
        whole = short(c, derivative_ex(a2, v) - derivative_ex(b2, u))
        tangential = short(c, i.G * (a1 * c1 - b1^2) - i.F * (a1 * c2 + a2 * c1 - 2 * b1 * b2) + i.E * (a2 * c2 - b2^2))
        (i.D * whole - tangential) / i.D^2
    end
end
