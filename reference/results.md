# Results and their values

A calculation returns a formula together with everything it needs. Read the status first. The formula itself is in the field `value` as an expression, and it is `nothing` if there is none.

| Name | Use |
|---|---|
| [`Quantity`](#quantity-type), [`VectorQuantity`](#vectorquantity-type), [`ArrayQuantity`](#arrayquantity-type) | A scalar, a vector, and a matrix or the Christoffel symbols |
| [`Condition`](#condition-type) | One requirement of a formula with the decision about it |
| [`evaluate_at`](#evaluate_at) | The exact value at an exact point |
| [`equivalent`](#equivalent) | A proof that a result equals an expression |
| [`sample`](#sample), [`connected_edges`](#connected_edges) | Floating-point values for a table or a plot |

## Examples

The corner of $\lvert t\rvert$ and the pole of $a/t$ lie at the same place. Both restrictions are listed, one from the written coordinates and one from the rule for the derivative.

```julia-repl
julia> using DiffGeoJl

julia> t, a = var(:t), var(:a);

julia> c = curve([t, abs(t), a/t], :t => closed_interval(-2, 2); constants=[:a]);

julia> v = speed(c)
speed = sqrt(a^2 + 2*t^4)/t^2   [conditional]
    t != 0 [contradicted, input] fails at t = 0
    t != 0 [contradicted, derivative] fails at t = 0

julia> v.status, v.value
(:conditional, sqrt(a^2 + 2*t^4)/t^2)

julia> [k.status for k in v.conditions]
2-element Vector{Symbol}:
 :contradicted
 :contradicted
```

At a point the answer is exact, or it names the reason why there is none. Constants may stay symbolic.

```julia-repl
julia> evaluate_at(v, :t => 1)
valid, sqrt(2 + a^2)

julia> evaluate_at(v, :t => 1, :a => 2)
valid, sqrt(6)

julia> evaluate_at(v, :t => 0, :a => 2)
undefined (requires t != 0, denominator of a/t)

julia> evaluate_at(v, :t => 3, :a => 2)
outside_domain

julia> evaluate_at(v, :t => num(1)/0, :a => 2)
invalid_point (t = 1/0 requires 0 != 0)
```

If a requirement fails everywhere, there is no formula. A straight line has no torsion.

```julia-repl
julia> torsion(curve([t, 2t, 3t], :t => real_line()))
torsion = undefined   [undefined]
    convention: DoCarmo2016: B = T x N, dB/ds = tau N
    reason: fails everywhere: 0 != 0 (squared norm of x' x x'' (nonzero curvature))
    14 != 0 [proved, operation]
    0 != 0 [contradicted, operation]
```

`equivalent` looks for a proof. The answer `false` is no proof of the contrary.

```julia-repl
julia> equivalent(v, sqrt(2 + a^2/t^4))
true
```

A sample has a status of its own, and its value is `missing` where the status gives none. Neighbouring samples may be joined by a line only if the quantity is proved to exist between them.

```julia-repl
julia> points = sample(v, [-2, -1, 1, 2]; constants=(:a => 2,));

julia> [s.value for s in points]
4-element Vector{Float64}:
 1.5
 2.449489742783178
 2.449489742783178
 1.5

julia> connected_edges(v, points)
3-element Vector{Bool}:
 1
 0
 1
```

`sample` accepts at most 400 points. For figures use [`sample_grid`](figures.md#sample_grid), which makes the same decision for curves, patches and trajectories.

## Formulas with conditions

<!-- doc: Quantity -->
### `Quantity` (type)

A scalar result. `value` is the formula, or `nothing`. `status` is
`:valid_on_domain`, `:conditional`, `:undefined` or `:not_established`.
`conditions` lists what the formula needs, each as a [`Condition`](#condition-type).

Fields: `name`, `status`, `value`, `conditions`, `convention`, `rules`, `reason`
<!-- end -->

<!-- doc: VectorQuantity -->
### `VectorQuantity` (type)

A vector-valued result. All coordinates share the conditions. `v[i]` is the
`i`th coordinate as a `Quantity`, which can be sampled or evaluated by itself.
The statuses are those of a `Quantity`.

Fields: `name`, `dimension`, `status`, `value`, `conditions`, `convention`, `rules`, `reason`
<!-- end -->

<!-- doc: ArrayQuantity -->
### `ArrayQuantity` (type)

A result with several indices, such as the metric. `q[i, j]` is one entry as a
`Quantity`, and `value` is an array of expressions, or `nothing`. All entries share the
conditions. The statuses are those of a `Quantity`.

Fields: `name`, `dimensions`, `status`, `value`, `conditions`, `convention`, `rules`, `reason`
<!-- end -->

<!-- doc: Condition -->
### `Condition` (type)

One condition of a result. `status` is `:proved`, `:assumed`, `:contradicted` (it
fails somewhere on the domain, at `witness` if a point is known) or `:unresolved`.

Fields: `requirement`, `reduced`, `status`, `everywhere`, `witness`, `rules`
<!-- end -->

## Values at a point

<!-- doc: evaluate_at -->
### `evaluate_at`

```julia
evaluate_at(q, name => value, ...)
```

Exact value of a result at an exact point, with the reason if there is none.
Constants may be left symbolic. The values are checked first: an undefined one
such as `1/0` gives `:invalid_point`, even for a constant result. Repeated, unknown
and missing names raise `ProblemError`.

```julia
evaluate_at(c::Curve, :t => 1, ...)
```

Exact position of the point with the given parameter value.

```julia
evaluate_at(v::ArcValue, :a => 2, ...)
```

The same length or increment with constants replaced. The path is examined again.

```julia
evaluate_at(s::ArcCoordinate, :t => 2, :a => 1, ...)
```

Exact signed increment from the base to a parameter value, as an [`ArcValue`](curves.md#arcvalue-type).
Constants may be fixed at the same time.

```julia
evaluate_at(q::ArcLengthParametrization, :s => s1, ...)
```

Exact point of the curve at arc length `s1` from the base. If the parameter value
is only enclosed, there is no exact point and the bracket is given as the reason.

```julia
evaluate_at(s::Surface, :u => 1, :v => 2, ...)
```

Exact position of the point with the given parameter values.

```julia
evaluate_at(k::PrincipalCurvatures, :u => 0, :v => 1, ...)
```

Principal curvatures, multiplicity and eigenspaces at an exact point, as a
[`PrincipalPoint`](surfaces.md#principalpoint-type). They are calculated from the two forms at that point, so they are
available also where a formula for the directions fails.

```julia
evaluate_at(r::ExactSolution, t => 1, :a => 0, ...)
```

Exact value of the solution. Constants may stay symbolic if they leave no doubt about the
case. The value belongs to the solution that starts at the initial point. The constants have
to admit this point, and the result is `:undecided` if the solution is not known to stay in
the domain between the start and the given time, even if the formula satisfies the equation
there.
<!-- end -->

<!-- doc: PointResult -->
### `PointResult` (type)

Exact value at a point, or the reason there is none. `status` is `:valid`,
`:outside_domain`, `:undefined`, `:not_established`, `:undecided` or `:invalid_point`.

Fields: `status`, `value`, `reason`
<!-- end -->

<!-- doc: VectorResult -->
### `VectorResult` (type)

Exact vector at an exact point, or the reason there is none. Statuses as in `PointResult`.

Fields: `status`, `value`, `reason`
<!-- end -->

<!-- doc: ArrayResult -->
### `ArrayResult` (type)

Exact array at an exact point, or the reason there is none. Statuses as in `PointResult`.

Fields: `status`, `value`, `reason`
<!-- end -->

## Comparison and samples

<!-- doc: equivalent -->
### `equivalent`

```julia
equivalent(q, x)
```

True if the value of `q` is proved equal to `x` on the common domain, by the M0
normal form or the rules A1 to A7. `false` only means that no proof was found. A
vector is compared with a list of coordinates.
<!-- end -->

<!-- doc: sample -->
### `sample`

```julia
sample(q, points; constants, T=Float64, tolerance=sqrt(eps(T)))
```

Floating-point values of a scalar result at exact points, with a status for each.
`constants` gives every constant a value for this purpose. Each entry of the list has the
fields `point`, `status`, `exact`, `value` and `relative_error`.

The statuses are those of a [`PointResult`](#pointresult-type) and `:numerically_unresolved`. The latter
withholds a value whose relative error against a 256-bit enclosure exceeds `tolerance`.

```julia
sample(r::ExactSolution, points; constants, T=Float64, tolerance=sqrt(eps(T)))
```

Floating-point values of an exact solution at exact values of the independent variable. They
are computed with a form of the solution that stays accurate where `a` is close to zero. Each
value is compared with an enclosure of the exact formula, whose precision is raised until the
enclosure is narrow. A value with a larger relative error than `tolerance` is withheld.
`constants` gives every constant an exact value.
<!-- end -->

<!-- doc: connected_edges -->
### `connected_edges`

```julia
connected_edges(q, samples)
```

Edges of a sampled curve that may be drawn. An edge is `true` only when both ends
are valid and every condition and joint inequality is proved on the whole closed
parameter interval between them, so a hole between two samples breaks the line.
<!-- end -->
