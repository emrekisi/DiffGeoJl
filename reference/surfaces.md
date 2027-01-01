# Surface patches

A [`Surface`](#surface-type) is a map $X(u,v)$ from a plane domain into three-space with an order of its parameters, a unit normal and its hypotheses. Below, $W=X_u\times X_v$, and $D=\lvert W\rvert^2=EG-F^2$ is the determinant of the metric. The patch has rank two where $D\ne0$.

| Function | Result | Exists where |
|---|---|---|
| [`surface`](#surface) | The statement. [`coordinates`](curves.md#coordinates), [`parameters`](#parameters) and [`domain`](curves.md#domain) return its parts. | |
| [`specialize`](curves.md#specialize), [`restrict`](curves.md#restrict), [`reverse_normal`](#reverse_normal) | A new patch with values for constants, on a smaller domain, or with the opposite normal | |
| [`partial_derivative`](#partial_derivative), [`differential`](#differential) | $X_u$, $X_{uv}$ and so on, and $dX(w)=aX_u+bX_v$ for $w=(a,b)$ | the derivatives exist |
| [`metric`](#metric) | $g=\begin{pmatrix}E&F\\F&G\end{pmatrix}$, also for one or two velocities | the first derivatives exist |
| [`rank_at`](#rank_at) | The rank at an exact point | |
| [`area_density`](#area_density) | $\sqrt D$ | $D\ne0$ |
| [`unit_normal`](#unit_normal), [`tangent_plane`](#tangent_plane) | $N=\sigma W/\sqrt D$ and the plane $X+\operatorname{span}(X_u,X_v)$ | $D\ne0$ |
| [`second_form`](#second_form) | $h_{ij}=N\cdot X_{ij}$ | $D\ne0$ |
| [`shape_operator`](#shape_operator) | $S=-dN$ with $gS=h$, acting on columns | $D\ne0$ |
| [`normal_curvature`](#normal_curvature) | $w^\top hw/(w^\top gw)$ | $D\ne0$ and $w\ne0$ |
| [`gaussian_curvature`](#gaussian_curvature) | $K=\det S=\det h/\det g$ | $D\ne0$ |
| [`mean_curvature`](#mean_curvature), [`mean_curvature_vector`](#mean_curvature_vector) | $H=\operatorname{tr}(S)/2$ and $HN$ | $D\ne0$ |
| [`principal_curvatures`](#principal_curvatures) | $k_1\ge k_2$ with their directions | $D\ne0$. The two directions need $k_1\ne k_2$. |
| [`christoffel`](#christoffel) | `q[k, i, j]` is $\Gamma^k_{ij}$ in $X_{ij}=\Gamma^1_{ij}X_u+\Gamma^2_{ij}X_v+h_{ij}N$ | $D\ne0$ |
| [`reparametrize`](curves.md#reparametrize) | A [`ChartChange`](#chartchange-type) | the map is differentiable, its determinant is not zero, and its values lie in the domain |
| [`isometric`](#isometric) | A proof that two patches have the same metric | |
| [`surface_identities`](#surface_identities), [`surface_report`](#surface_report) | An exact check of the calculation, and every quantity in one object | |

## Sign of the normal

Here $\sigma=1$ for the normal `:ordered` along $X_u\times X_v$ and $\sigma=-1$ for `:reversed`. Neither is called outward. That depends on the surface and on the order of the parameters. Reversing the normal changes the sign of $N$, $h$, $S$, $H$ and the normal curvature, and it replaces $(k_1,k_2)$ by $(-k_2,-k_1)$. The metric, $K$, $HN$ and $\Gamma^k_{ij}$ stay. Each result whose sign depends on the normal names the choice.

With $S=-dN$ a surface that bends towards its normal has positive normal curvature. Some books use $S=dN$ or the trace instead of half the trace.

## Examples

The bowl $z=u^2+v^2$ bends towards the ordered normal, which points upwards.

```julia-repl
julia> using DiffGeoJl

julia> u, v = var(:u), var(:v);

julia> bowl = surface([u, v, u^2 + v^2], :u => real_line(), :v => real_line())
Surface patch (u, v, u^2 + v^2), u in (-inf, inf), v in (-inf, inf), N along X_u x X_v

julia> metric(bowl)
g = [1 + 4*u^2, 4*u*v; 4*u*v, 1 + 4*v^2]   [valid_on_domain]

julia> gaussian_curvature(bowl)
Gaussian curvature = 4/(1 + 4*u^2 + 4*v^2)^2   [valid_on_domain]
    1 + 4*u^2 + 4*v^2 != 0 [proved, operation]

julia> mean_curvature(bowl)
mean curvature = 2*(1 + 2*u^2 + 2*v^2)/((1 + 4*u^2 + 4*v^2)*sqrt(1 + 4*u^2 + 4*v^2))   [valid_on_domain]
    convention: N along X_u x X_v, H = trace(S)/2
    1 + 4*u^2 + 4*v^2 != 0 [proved, operation]

julia> evaluate_at(mean_curvature(reverse_normal(bowl)), :u => 0, :v => 0)
valid, -2

julia> evaluate_at(shape_operator(bowl), :u => 1, :v => 0)
valid, [2/25*sqrt(5), 0; 0, 2/5*sqrt(5)]
```

At the vertex both principal curvatures agree, so no direction is preferred there. The formulas for the directions are printed with the points where they fail.

```julia-repl
julia> k = principal_curvatures(bowl)
Principal curvatures of Surface patch (u, v, u^2 + v^2), u in (-inf, inf), v in (-inf, inf), N along X_u x X_v   [valid_on_domain]
    k1 = 2/sqrt(1 + 4*u^2 + 4*v^2), direction (v, -u)
    k2 = 2/((1 + 4*u^2 + 4*v^2)*sqrt(1 + 4*u^2 + 4*v^2)), direction (u, v)
    multiplicity: undecided, the directions hold where k1 != k2
    the directions need u^2 + v^2 != 0 [contradicted] fails at u = 0, v = 0
    1 + 4*u^2 + 4*v^2 != 0 [proved, operation]

julia> evaluate_at(k, :u => 0, :v => 0)
valid, k1 = k2 = 2, repeated
    k = 2: every tangent direction

julia> evaluate_at(k, :u => 1, :v => 0)
valid, k1 = 2/5*sqrt(5), k2 = 2/25*sqrt(5), distinct
    k = 2/5*sqrt(5): direction (0, 1)
    k = 2/25*sqrt(5): direction (1, 0)
```

Polar coordinates miss the vertex. The chart has no rank two there, although the surface has a tangent plane.

```julia-repl
julia> r, q = var(:r), var(:q);

julia> polar = reparametrize(bowl, (r*cos(q), r*sin(q)), :r => open_interval(0, Inf), :q => open_interval(0, 2PI))
Change of coordinates u = r*cos(q), v = r*sin(q)   [valid_on_domain], orientation preserved, unit normal preserved
    Jacobian [cos(q), -r*sin(q); sin(q), cos(q)*r], determinant r
    Surface patch (r*cos(q), r*sin(q), (r*cos(q))^2 + (r*sin(q))^2), r in (0, inf), q in (0, 2*pi), N along X_r x X_q
    r != 0 [proved, operation]

julia> gaussian_curvature(polar.surface).value
4/(1 + 4*r^2)^2

julia> full = surface([r*cos(q), r*sin(q), r^2], :r => real_line(), :q => real_line());

julia> rank_at(full, :r => 0, :q => 0)
exact: rank_deficient (point inside the declared domain)

julia> rank_at(bowl, :u => 0, :v => 0)
exact: rank_two (point inside the declared domain)
```

The plane and the cylinder of radius 1 have the same metric in these parameters.

```julia-repl
julia> flat = surface([u, v, 0], :u => real_line(), :v => real_line());

julia> isometric(flat, surface([cos(u), sin(u), v], :u => real_line(), :v => real_line()))
true
```

The [guide to surfaces](../M2.md) derives the formulas and shows a pole, a seam and the curvature from the metric alone.

## The statement

<!-- doc: Surface -->
### `Surface` (type)

An ordered surface patch X(u, v) in Euclidean three-space with its domain, its
hypotheses and a choice of unit normal. Build one with [`surface`](#surface).
`Surface(p)` accepts an M0 problem.

`normal` is `:ordered` for X_u x X_v / |X_u x X_v| or `:reversed` for the opposite
vector. Neither choice is called outward. That depends on the surface.

Fields: `normal`
<!-- end -->

<!-- doc: surface -->
### `surface`

```julia
surface(coordinates, u => interval, v => interval; constants, assumptions, joint, normal)
```

Surface patch with three coordinates, written with `var`, `num` and `PI`. The order
of the two pairs is the order of the parameters.

- `constants` declares the other names, for example `[:R]`.
- `assumptions` lists relations between constants, for example `Relation(R, :>, 0)`.
- `joint` lists relations that restrict both parameters, for example
  `Relation(x^2 + y^2, :<, R^2)`.
- `normal` is `:ordered` (default, along X_u x X_v) or `:reversed`.

A patch may have singular points. Each result lists the condition that excludes
them. Nothing is said about self-intersections.
<!-- end -->

<!-- doc: parameters -->
### `parameters`

```julia
parameters(s::Surface)
```

Names of the two parameters, in order.
<!-- end -->

<!-- doc: reverse_normal -->
### `reverse_normal`

```julia
reverse_normal(s)
```

The same patch with the opposite unit normal. The second fundamental form, the shape
operator, the normal curvature and the mean curvature change sign. The Gaussian
curvature and the mean curvature vector do not (do Carmo, §3-2, pp. 144 and 148).
<!-- end -->

## First derivatives and rank

<!-- doc: partial_derivative -->
### `partial_derivative`

```julia
partial_derivative(s, :u)
partial_derivative(s, :u, :v)
```

First or second partial derivative of the patch as a vector in space (do Carmo, §2-2,
pp. 54-56). The first ones, X_u and X_v, are the columns of the differential.
<!-- end -->

<!-- doc: differential -->
### `differential`

```julia
differential(s)
differential(s, w)
```

The differential of the patch. Without `w` it is the 3 x 2 matrix B with the columns X_u
and X_v (do Carmo, §2-2, pp. 55-56). With the coordinate velocity `w = (a, b)` it is the
vector B w = a X_u + b X_v in space (§2-4, pp. 86-88). It exists where the first
derivatives do, also at a singular point.
<!-- end -->

<!-- doc: tangent_plane -->
### `tangent_plane`

```julia
tangent_plane(s)
```

Tangent plane X + span(X_u, X_v) (do Carmo, §2-4, p. 86), as a [`TangentPlane`](#tangentplane-type).
`evaluate_at` returns the point, the basis, the normal and the offset at given parameters.
<!-- end -->

<!-- doc: TangentPlane -->
### `TangentPlane` (type)

The tangent plane at the points of a patch: the point X, the basis X_u, X_v and the unit
normal N. A point y of space lies in the plane if N . y = `offset`. Every part requires
rank two, because dependent derivatives span no plane.

Fields: `surface`, `point`, `basis`, `normal`, `offset`
<!-- end -->

<!-- doc: rank_at -->
### `rank_at`

```julia
rank_at(s::Surface, :u => 0, :v => 1, ...; T=nothing)
```

Exact rank of the two first derivatives at a point (do Carmo, §2-2, pp. 54-56). The report
says separately whether the point lies in the declared domain. A chart can lose rank where
the surface itself is regular, as polar coordinates do at a pole.

With `T=Float64` a floating-point diagnostic is added. It does not change when the unit of
length changes, and it never turns lost precision into a statement about the rank.
<!-- end -->

<!-- doc: RankReport -->
### `RankReport` (type)

Rank of a patch at a point. `membership` is `:inside`, `:outside`, `:undecided` or
`:invalid_point`. `exact` is `:rank_two`, `:rank_deficient`, `:undefined`,
`:not_established` or `:undecided`, and `exact_determinant` is EG - F^2. If a
floating-point type was given, `numeric` is `:resolved_rank_two` or `:unresolved`. It
compares `sine`, the sine of the angle between X_u and X_v, with `tolerance`.

Fields: `membership`, `exact`, `exact_determinant`, `numeric`, `sine`, `tolerance`, `column_error`, `determinant`, `determinant_value`, `reason`
<!-- end -->

<!-- doc: metric -->
### `metric`

```julia
metric(s)
metric(s, w)
metric(s, w, z)
```

First fundamental form g = [E F; F G] in the ordered basis X_u, X_v (do Carmo, §2-5,
Definition 1, p. 95). For coordinate velocities it is the squared length of dX(w), or the
inner product of dX(w) and dX(z). It exists also at a singular point, where det g = 0.
<!-- end -->

<!-- doc: area_density -->
### `area_density`

```julia
area_density(s::Surface)
```

|X_u x X_v| = sqrt(EG - F^2) where the patch has rank two (do Carmo, §2-5, p. 100). It does
not depend on the order of the parameters.
<!-- end -->

<!-- doc: unit_normal -->
### `unit_normal`

```julia
unit_normal(s)
```

Unit normal X_u x X_v / |X_u x X_v|, or its opposite for a patch with the reversed normal
(do Carmo, §2-4, pp. 89-90). It exists where the patch has rank two.
<!-- end -->

## Second fundamental form and curvature

<!-- doc: second_form -->
### `second_form`

```julia
second_form(s)
second_form(s, w)
second_form(s, w, z)
```

Second fundamental form h_ij = N . X_ij in the ordered basis X_u, X_v (do Carmo, §3-2,
Definition 2, p. 143, and §3-3, p. 156). For coordinate velocities it is w'hw or
w'hz. It changes sign with the normal.
<!-- end -->

<!-- doc: shape_operator -->
### `shape_operator`

```julia
shape_operator(s)
shape_operator(s, w)
```

Shape operator S = -dN (do Carmo, §3-2, p. 143, and §3-3, pp. 156-157). The matrix acts on
columns: if `w` holds the components of a tangent vector in the basis X_u, X_v, then S w
holds those of its image, and g S = h. In a basis that is not orthogonal the matrix need
not be symmetric. With the matrix (a_ij) of dN on p. 156 it is S = -(a_ij). Equation (3) on
p. 157 contains the transpose of (a_ij).
<!-- end -->

<!-- doc: normal_curvature -->
### `normal_curvature`

```julia
normal_curvature(s, w)
```

Normal curvature w'hw / w'gw in the direction of the coordinate velocity `w` (do Carmo,
§3-2, pp. 143-144). It depends on the line of `w` only and changes sign with the normal.
A zero velocity has no direction, so the result is then undefined.
<!-- end -->

<!-- doc: gaussian_curvature -->
### `gaussian_curvature`

```julia
gaussian_curvature(s::Surface; method=:normal)
```

Gaussian curvature K = det S (do Carmo, §3-2, Definition 6, p. 148). It does not depend on
the choice of the normal.

- `:normal` uses K = det h / det g (§3-3, pp. 156-158).
- `:metric` uses the metric and its derivatives alone, by the Gauss formula (§4-3,
  Equation (5), pp. 237-238) with cleared denominators. No second derivative of the patch
  and no normal is involved, which makes it an independent check.
<!-- end -->

<!-- doc: mean_curvature -->
### `mean_curvature`

```julia
mean_curvature(s)
```

Mean curvature H = trace(S)/2 = (k1 + k2)/2 (do Carmo, §3-2, Definition 6, p. 148, and §3-3,
Equation (5), p. 158). It changes sign with the normal.
<!-- end -->

<!-- doc: mean_curvature_vector -->
### `mean_curvature_vector`

```julia
mean_curvature_vector(s)
```

The vector H N in space (do Carmo, §3-5, p. 203). Reversing the normal does not change it.
<!-- end -->

<!-- doc: principal_curvatures -->
### `principal_curvatures`

```julia
principal_curvatures(s)
```

Principal curvatures k1 >= k2 of a patch, the eigenvalues of the shape operator S = -dN,
with their eigenspaces (do Carmo, §3-2, Definition 4, p. 146, and §3-3, pp. 156-158 and
163). The result is a [`PrincipalCurvatures`](#principalcurvatures-type).

Where the two values agree, the whole tangent plane is the eigenspace and no pair of
directions is preferred. If the program cannot decide whether they agree, it says so.
Reversing the normal replaces (k1, k2) by (-k2, -k1).
<!-- end -->

<!-- doc: PrincipalCurvatures -->
### `PrincipalCurvatures` (type)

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

Fields: `surface`, `status`, `k1`, `k2`, `discriminant`, `multiplicity`, `separation`, `spaces`, `reason`
<!-- end -->

<!-- doc: PrincipalSpace -->
### `PrincipalSpace` (type)

An eigenspace of the shape operator. `basis` lists one or two coordinate velocities, with
components in the basis X_u, X_v. Two vectors span the whole tangent plane.

Fields: `curvature`, `basis`
<!-- end -->

<!-- doc: PrincipalPoint -->
### `PrincipalPoint` (type)

Principal curvatures at one point. `spaces` is a list of pairs `k => basis`, where the
basis consists of one or two exact coordinate velocities. It is empty if the multiplicity
or a direction is not decided. The values of `status` are those of a `PointResult`.

Fields: `status`, `k1`, `k2`, `multiplicity`, `spaces`, `reason`
<!-- end -->

## Christoffel symbols and comparison

<!-- doc: christoffel -->
### `christoffel`

```julia
christoffel(s::Surface)
```

Christoffel symbols of the metric in the ordered coordinates (do Carmo, §4-3, pp. 235-236).
`q[k, i, j]` is Gamma^k_ij, the coefficient of X_k in the tangential part of X_ij. It is
symmetric in `i` and `j`. Each pair solves a linear system with the matrix g (Equation (2)).
Only the metric and its first derivatives are used, so the choice of the normal has no
effect. The symbols can be nonzero on a plane.
<!-- end -->

<!-- doc: isometric -->
### `isometric`

```julia
isometric(s::Surface, q::Surface)
```

True if the two patches have the same parameters in the same order and the same first
fundamental form is proved. The map that sends the point of `s` with the parameters (u, v) to
the point of `q` with the same parameters is then a local isometry (do Carmo, §4-2,
Proposition 1, p. 223). `false` only means that no proof was found.

A plane patch that is isometric to `s` is a development of it. For the cylinder
(2cos(u), 2sin(u), v) it is (2u, v, 0), as in §4-2, Example 1, p. 222.
<!-- end -->

<!-- doc: ChartChange -->
### `ChartChange` (type)

Result of a change of coordinates on a patch. `surface` is the patch in the new parameters
and `map` gives the old parameters as functions of the new ones.

- `jacobian` is the matrix J of the map. It sends the components of a velocity in the new
  coordinates to those in the old ones. `determinant` is det J.
- `orientation` is `:preserved` where det J > 0 is proved, `:reversed` where det J < 0 is
  proved, and `:undecided` otherwise.
- `normal` compares the unit normals of `surface` and `original` as vectors in space:
  `:preserved`, `:reversed` or `:undecided`.
- `status` is `:valid_on_domain` if the map is proved regular with values in the old
  domain. Otherwise it is `:conditional`, and the open conditions are imposed on `surface`.

A nonzero determinant makes the map locally invertible. It is not checked that different
new parameters give different points.

Fields: `original`, `map`, `jacobian`, `determinant`, `orientation`, `normal`, `status`, `surface`, `conditions`
<!-- end -->

## Checks and reports

<!-- doc: surface_identities -->
### `surface_identities`

```julia
surface_identities(s)
```

Check the local calculation by exact algebra: the length and the right angles of the
normal, S = -dN by differentiating the normal, g S = h, det S = K, trace S = 2H, the
quadratic equation of the principal curvatures and K from the metric alone. Each identity
is `:proved` or `:unresolved`. It holds where the patch has rank two. `:unresolved` means
that the algebra is too weak, not that the identity fails.
<!-- end -->

<!-- doc: surface_report -->
### `surface_report`

```julia
surface_report(s)
```

The derivatives, both fundamental forms, the normal, the shape operator, all curvatures and
the Christoffel symbols in one printable object. Every part keeps its own conditions.
<!-- end -->

<!-- doc: SurfaceReport -->
### `SurfaceReport` (type)

Every step of the local calculation for a patch. The fields are `surface`, `first` (X_u,
X_v), `second` (X_uu, X_uv, X_vv) and the results under the names of their functions.

Fields: `surface`, `first`, `second`, `metric`, `area_density`, `unit_normal`, `second_form`, `shape_operator`, `gaussian_curvature`, `mean_curvature`, `mean_curvature_vector`, `principal_curvatures`, `christoffel`
<!-- end -->
