# Curves

A [`Curve`](#curve-type) is a map $x$ from an interval into the plane or into three-space, with its hypotheses. The parameter $t$ need not be arc length. Below, primes are derivatives with respect to $t$, and $v=x'$, $w=x'\times x''$.

| Function | Result | Exists where |
|---|---|---|
| [`curve`](#curve) | The statement. [`coordinates`](#coordinates), [`parameter`](#parameter) and [`domain`](#domain) return its parts. | |
| [`specialize`](#specialize), [`restrict`](#restrict), [`reflect`](#reflect) | A new curve with values for constants, on a smaller interval, or with one coordinate negated | |
| [`velocity`](#velocity), [`acceleration`](#acceleration), [`third_derivative`](#third_derivative) | $x'$, $x''$, $x'''$ | the derivative exists |
| [`speed`](#speed) | $\lvert v\rvert$ | $x'$ exists |
| [`curvature`](#curvature) | $k=\lvert w\rvert/\lvert v\rvert^3$, never negative | $x''$ exists and $v\ne0$ |
| [`tangent`](#tangent) | $T=v/\lvert v\rvert$ | $v\ne0$ |
| [`principal_normal`](#principal_normal), [`binormal`](#binormal) | $N=(w\times v)/(\lvert w\rvert\lvert v\rvert)$ and $B=T\times N=w/\lvert w\rvert$ | $x''$ exists, $v\ne0$ and $w\ne0$ |
| [`torsion`](#torsion) | $\tau=-(w\cdot x''')/\lvert w\rvert^2$, or the opposite sign for `:C3` | $x'''$ exists, $v\ne0$ and $w\ne0$ |
| [`frenet_frame`](#frenet_frame), [`curve_report`](#curve_report) | All of these together, each with its own conditions | |
| [`frame_identities`](#frame_identities) | An exact check of the Frenet equations | |
| [`arc_length`](#arc_length), [`arc_coordinate`](#arc_coordinate) | $\int\lvert v\rvert\,dt$ as a length, which is never negative, and as a coordinate with a sign | $x$ is continuously differentiable on the whole path |
| [`length_bounds`](#length_bounds) | Rigorous decimal bounds of a length | no constant is left open |
| [`reparametrize`](#reparametrize), [`reverse_orientation`](#reverse_orientation) | The curve $x(f(u))$ | $f$ is differentiable, $f'\ne0$, and its values lie in the domain |
| [`arc_length_parametrization`](#arc_length_parametrization), [`parameter_at`](#parameter_at) | The curve by arc length, and the parameter at a given length | $v\ne0$ on the whole domain |

## Sign of the torsion

The frame is right-handed in both conventions, $B=T\times N$. With `:DoCarmo2016`, the default, $dB/ds=\tau N$. With `:C3`, $dB/ds=-\tau N$. Books differ in this sign, so state the convention with every value. Each printed torsion names it.

A change of the direction of travel keeps the torsion. A reflection of the space changes its sign.

## Examples

```julia-repl
julia> using DiffGeoJl

julia> t, a = var(:t), var(:a);

julia> twisted = curve([t, t^2, t^3], :t => real_line())
Space curve (t, t^2, t^3), t in (-inf, inf)

julia> torsion(twisted)
torsion = -3/(1 + 9*t^2 + 9*t^4)   [valid_on_domain]
    convention: DoCarmo2016: B = T x N, dB/ds = tau N
    1 + 4*t^2 + 9*t^4 != 0 [proved, operation]
    1 + 9*t^2 + 9*t^4 != 0 [proved, operation]

julia> equivalent(torsion(twisted; convention=:C3), 3/(1 + 9t^2 + 9t^4))
true

julia> equivalent(torsion(reflect(twisted, 3)), 3/(1 + 9t^2 + 9t^4))
true

julia> equivalent(torsion(reverse_orientation(twisted).curve), -3/(1 + 9t^2 + 9t^4))
true

julia> evaluate_at(frenet_frame(twisted), :t => 0)
(tangent = valid, (1, 0, 0), normal = valid, (0, 1, 0), binormal = valid, (0, 0, 1), speed = valid, 1, curvature = valid, 2, torsion = valid, -3)
```

The program finds no closed formula for the length of this curve. The integral is the exact answer, and bounds are available.

```julia-repl
julia> piece = arc_length(twisted, 0, 1)
arc length from t = 0 to 1: integral of sqrt(1 + 4*xi^2 + 9*xi^4) for xi from 0 to 1   [valid]

julia> length_bounds(piece)
(lower = 1.8630229822926059936705039769063786490230906514572, upper = 1.8630229827306267897803313903633588580709524901923)
```

A circle of radius $a>0$ has an explicit parametrization by arc length.

```julia-repl
julia> circle = curve([a*cos(t), a*sin(t)], :t => closed_interval(0, 2PI);
                      constants=[:a], assumptions=[Relation(a, :>, 0)]);

julia> q = arc_length_parametrization(circle, 0);

julia> q.status
:explicit

julia> q.curve
Plane curve (a*cos(s/a), a*sin(s/a)), s in [0, 2*a*pi], assuming a > 0

julia> parameter_at(q, PI*a/2)
t = 1/2*pi   [exact]

julia> parameter_at(q, 7a)
t   [outside_image]
    reason: s = 7*a is not in [0, 2*a*pi]
```

The [guide to curves](../M1.md) continues with holes, cusps and implicit inverses.

## The statement

<!-- doc: Curve -->
### `Curve` (type)

A parametrized curve with its interval, hypotheses and torsion convention. Build
one with [`curve`](#curve). `Curve(p)` accepts an M0 problem, for example one read
with `DiffGeoJl.M0Trial.load_request`.

Fields: `dimension`
<!-- end -->

<!-- doc: curve -->
### `curve`

```julia
curve(coordinates, t => interval; constants, assumptions, joint, torsion)
```

Curve with two or three coordinates, written with `var`, `num` and `PI`. Two
coordinates describe a plane curve.

- `constants` declares the other names, for example `[:a, :b]`.
- `assumptions` lists relations between constants, for example `Relation(a, :>, 0)`.
- `joint` lists further relations that restrict the parameter.
- `torsion` is `:DoCarmo2016` (default, dB/ds = tau N) or `:C3` (dB/ds = -tau N).

Floating-point numbers are refused. Write `1//10` instead of `0.1`.
<!-- end -->

<!-- doc: coordinates -->
### `coordinates`

```julia
coordinates(c::Curve)
coordinates(s::Surface)
```

Coordinates as written, two for a plane curve and three otherwise.
<!-- end -->

<!-- doc: parameter -->
### `parameter`

```julia
parameter(c::Curve)
```

Name of the parameter.

```julia
parameter(s)
```

Name of the independent variable of a system, a problem or a numerical solution.
<!-- end -->

<!-- doc: domain -->
### `domain`

```julia
domain(c::Curve)
```

Declared parameter interval.

```julia
domain(s::Surface)
```

Declared intervals of the two parameters, in order. Joint relations restrict them further.

```julia
domain(s::FirstOrderSystem)
```

Declared intervals of the independent variable and of the unknowns, in order. Joint relations
restrict them further.
<!-- end -->

<!-- doc: specialize -->
### `specialize`

```julia
specialize(c, :a => 2, ...)
```

The curve with constants replaced by exact values. The values must satisfy the
assumptions. An assumption that has become a true statement about numbers is dropped.

```julia
specialize(q::ArcLengthParametrization, :a => 2, ...)
```

The same parametrization with constants replaced by exact values. Everything is examined again.

```julia
specialize(s::Surface, :R => 2, ...)
```

The patch with constants replaced by exact values, as for a curve.

```julia
specialize(s::FirstOrderSystem, :a => 2, ...)
```

The system with constants replaced by exact values, as for a curve.

```julia
specialize(q::InitialValueProblem, :a => 2, ...)
```

The problem with constants replaced by exact values. The initial values are simplified. What
they need in their original form is kept, so the result does not depend on whether the
constants are replaced at once or one after the other.
<!-- end -->

<!-- doc: restrict -->
### `restrict`

```julia
restrict(c, interval)
```

The same curve on a smaller interval. The new interval must be known to lie
inside the declared one.

```julia
restrict(s::Surface, :u => interval, ...; joint)
```

The same patch on a smaller domain. Each new interval must be known to lie inside the
declared one. `joint` adds relations between the parameters.
<!-- end -->

<!-- doc: reflect -->
### `reflect`

```julia
reflect(c, axis)
```

Image under the ambient reflection that negates coordinate `axis`. It reverses
the orientation of the ambient space, keeps the parameter and changes the sign of
the torsion. Compare [`reverse_orientation`](#reverse_orientation), which keeps the torsion.
<!-- end -->

## Derivatives, curvature and torsion

<!-- doc: velocity -->
### `velocity`

```julia
velocity(c)
```

First derivative of the coordinates (do Carmo, §1-2, p. 2).
<!-- end -->

<!-- doc: acceleration -->
### `acceleration`

```julia
acceleration(c)
```

Second derivative with respect to the given parameter.
<!-- end -->

<!-- doc: third_derivative -->
### `third_derivative`

```julia
third_derivative(c)
```

Third derivative with respect to the given parameter.
<!-- end -->

<!-- doc: speed -->
### `speed`

```julia
speed(c)
```

Speed |x'| with respect to the given parameter (do Carmo, §1-3, p. 6). It is zero at a stationary point.
<!-- end -->

<!-- doc: curvature -->
### `curvature`

```julia
curvature(c)
```

Unsigned curvature |x' x x''| / |x'|^3 at regular points. It may be zero (do
Carmo, §1-5, p. 17, and Exercise 12(b), pp. 26-27).
<!-- end -->

<!-- doc: torsion -->
### `torsion`

```julia
torsion(c; convention)
```

Torsion where the speed and the curvature are nonzero (do Carmo, §1-5, p. 19, and
Exercise 12(c), pp. 26-27). `:DoCarmo2016` has dB/ds = tau N and `:C3` has
dB/ds = -tau N, with the same frame. The default is the convention of the curve.
<!-- end -->

## The moving frame

<!-- doc: tangent -->
### `tangent`

```julia
tangent(c)
```

Unit tangent T = x'/|x'| where the speed is nonzero (do Carmo, §1-5, p. 17).
<!-- end -->

<!-- doc: principal_normal -->
### `principal_normal`

```julia
principal_normal(c)
```

Principal normal N, the direction of dT/ds. It exists where the speed and the
curvature are nonzero (do Carmo, §1-5, p. 18).
<!-- end -->

<!-- doc: binormal -->
### `binormal`

```julia
binormal(c)
```

Binormal B = T x N (do Carmo, §1-5, pp. 18-19), with the same conditions as the
principal normal. It always has three coordinates. A plane curve lies in z = 0,
so its binormal is (0, 0, 1) or (0, 0, -1) and records the sense of turning.
<!-- end -->

<!-- doc: FrenetFrame -->
### `FrenetFrame` (type)

Speed, curvature, torsion and the frame T, N, B in three-space, each with its own
conditions. A part that is undefined does not invalidate the others: on a
straight line only the tangent, the speed and the curvature exist.

Fields: `curve`, `tangent`, `normal`, `binormal`, `speed`, `curvature`, `torsion`
<!-- end -->

<!-- doc: frenet_frame -->
### `frenet_frame`

```julia
frenet_frame(c; convention)
```

The right-handed frame T, N, B = T x N with curvature and torsion (do Carmo,
§1-5, pp. 17-20). A plane curve is placed in the plane z = 0, so all three
vectors have three coordinates. `evaluate_at` returns every part at a point.
<!-- end -->

<!-- doc: frame_identities -->
### `frame_identities`

```julia
frame_identities(f)
```

Check the frame by exact algebra: lengths, right angles, T x N = B and the Frenet
equations with respect to the given parameter,

```text
T' = |x'| k N,   N' = |x'| (-k T - tau B),   B' = |x'| tau N   (DoCarmo2016).
```

For `:C3` the sign of tau changes (do Carmo, §1-5, pp. 19-20). Each identity is
`:proved` or `:unresolved`. An identity holds where the frame is defined.
`:unresolved` means that the algebra is too weak, not that the identity fails.
<!-- end -->

<!-- doc: CurveReport -->
### `CurveReport` (type)

Every step of the local calculation, for reading or for checking by hand.

Fields: `curve`, `velocity`, `acceleration`, `third_derivative`, `velocity_cross_acceleration`, `frame`
<!-- end -->

<!-- doc: curve_report -->
### `curve_report`

```julia
curve_report(c; convention)
```

The derivatives, the product x' x x'', the frame, the speed, the curvature and
the torsion in one printable object. Every part keeps its own conditions.
<!-- end -->

## Length

<!-- doc: arc_length -->
### `arc_length`

```julia
arc_length(c, a, b)
arc_length(c)
```

Length of the curve between two parameter values, in either order. It is never
negative. With one argument the declared interval must be closed and bounded.

The curve must be defined and continuously differentiable on the whole closed
segment. Valid end points alone are not enough. Zero speed on the way is allowed.
<!-- end -->

<!-- doc: ArcValue -->
### `ArcValue` (type)

Length of a path or signed increment of the arc coordinate.

| status | meaning |
|---|---|
| `:valid` | every condition is proved or assumed on the whole closed segment |
| `:conditional` | the listed conditions on constants remain |
| `:undecided` | a condition could not be decided on the segment, so no value is given |
| `:undefined` | the curve is undefined somewhere on the segment |
| `:not_established` | the derivative rule does not apply somewhere on the segment |
| `:outside_domain` | an end point or part of the segment is outside the declared domain |
| `:invalid_point` | an end point is itself undefined |

`value` is an exact closed form. It is `nothing` if no primitive was found, and
then `integral` still holds the exact answer.

Fields: `curve`, `from`, `to`, `signed`, `status`, `value`, `integral`, `conditions`, `rules`, `reason`
<!-- end -->

<!-- doc: FormalIntegral -->
### `FormalIntegral` (type)

The integral of the speed, left as it stands. The derivative with respect to the
upper end is the speed there, because the speed is continuous along the path.

Fields: `integrand`, `variable`, `lower`, `upper`
<!-- end -->

<!-- doc: arc_coordinate -->
### `arc_coordinate`

```julia
arc_coordinate(c, base)
```

Signed arc coordinate s(t), the integral of the speed from `base` to `t` (do
Carmo, §1-3, p. 6). `evaluate_at(s, :t => 2)` returns the exact increment after
examining the whole path from the base to that value.
<!-- end -->

<!-- doc: ArcCoordinate -->
### `ArcCoordinate` (type)

Arc coordinate from a base, as a function of the parameter. It is negative before
the base and positive after it.

`interval` is an interval around the base on which every condition is proved. It
may be smaller than the declared one: a hole or a gap ends it. `pieces` holds the
closed formula on consecutive parts of `interval`, and `value` the formula if one
part suffices. `integral` is always present for a valid base. The statuses are
`:valid_on_domain`, `:conditional` and those of an [`ArcValue`](#arcvalue-type) at the base.

Fields: `curve`, `base`, `status`, `interval`, `value`, `pieces`, `integral`, `conditions`, `reason`
<!-- end -->

<!-- doc: length_bounds -->
### `length_bounds`

```julia
length_bounds(v; tolerance=1//10^9)
```

Rigorous lower and upper bounds for an [`ArcValue`](#arcvalue-type) without free constants,
as `BigFloat`s rounded outward. An exact value is enclosed directly. Otherwise the
formal integral is enclosed by subdivision. `tolerance` is a relative target. If
the subdivision limit is reached first, the bounds are wider and still correct.
<!-- end -->

## Changing the parameter

<!-- doc: reparametrize -->
### `reparametrize`

```julia
reparametrize(c, f, u => interval; constants, assumptions)
```

The curve x(f(u)) for the change of parameter t = f(u) on `interval`. New
constants of `f` are declared with `constants` and `assumptions`.

The conditions are that `f` is defined and differentiable, that its derivative
has no zero and that its values lie in the domain of the curve. A map that
violates one of them everywhere raises `ProblemError`.

```julia
reparametrize(s::Surface, (f, g), p => interval, q => interval; constants, assumptions, joint, normal)
```

The patch X(f(p, q), g(p, q)) in the new coordinates. The conditions are that the map is
defined and differentiable, that its determinant has no zero and that its values lie in the
domain of the patch. The result is a [`ChartChange`](surfaces.md#chartchange-type).

`normal` selects the unit normal of the new patch: `:ordered` (default) or `:reversed` in
the order of the new parameters, or `:kept` for the same vectors in space as before. To
exchange the parameters of X(u, v), write

```text
reparametrize(s, (u, v), :v => J, :u => I; normal=:kept)
```
<!-- end -->

<!-- doc: ParameterChange -->
### `ParameterChange` (type)

Result of a change of parameter. `curve` is the curve in the new parameter and
`map` gives the old parameter as a function of the new one.

`status` is `:valid_on_domain` if the change is proved regular on the whole new
interval with respect to the original interval and joint constraints. The
coordinates of `curve` can still have holes inherited from `original`.
Otherwise the change is `:conditional`. The open conditions are listed and
imposed on `curve`, whose domain excludes the points where they fail. `orientation` is `:preserved`, `:reversed`, or `:undecided` if the sign of
the derivative depends on a constant or differs between parts of the domain.

Fields: `original`, `map`, `derivative`, `orientation`, `status`, `curve`, `conditions`
<!-- end -->

<!-- doc: reverse_orientation -->
### `reverse_orientation`

```julia
reverse_orientation(c; parameter)
```

The curve traversed backwards, x(-u) on the reflected interval (do Carmo, §1-3,
p. 7). The name of the parameter is kept unless another one is given. T and B
change sign at corresponding points, N, the curvature and the torsion do not.
Compare [`reflect`](#reflect), which reflects the ambient space.
<!-- end -->

<!-- doc: arc_length_parametrization -->
### `arc_length_parametrization`

```julia
arc_length_parametrization(c, base; parameter=:s)
```

Parametrize a regular curve by arc length measured from `base`. The speed must be
nonzero on the whole declared domain, and the domain must be one interval. Use
[`restrict`](#restrict) to leave out a stationary point or a hole.
<!-- end -->

<!-- doc: ArcLengthParametrization -->
### `ArcLengthParametrization` (type)

A curve with arc length as parameter.

- `:explicit`: `curve` is the unit-speed curve on the interval `image` of s.
  `inverse` is t as a function of s, or `nothing` if only the curve has a formula.
- `:implicit`: the inverse exists and is unique, but no formula was found.
  `dt_ds` and `d2t_ds2` are exact in terms of t, and [`parameter_at`](#parameter_at) finds t
  for a given s with a certified bracket.
- `:not_available`: check `reason` for an invalid base point, a failed condition
  or a regularity check that the program could not settle.

`arc` is the arc coordinate s(t). `checks` lists the identities that were proved.
Open `conditions` on constants are hypotheses of the result.

Fields: `original`, `arc`, `parameter`, `status`, `curve`, `image`, `inverse`, `dt_ds`, `d2t_ds2`, `conditions`, `checks`, `reason`
<!-- end -->

<!-- doc: parameter_at -->
### `parameter_at`

```julia
parameter_at(q, s1, :a => 2, ...; tolerance=1//10^9)
```

The parameter t with s(t) = `s1`. A known inverse is used directly. Otherwise t is
bracketed by exact rational numbers on which the sign of s(t) - s1 is certified,
until the bracket is shorter than `tolerance`. This needs a value for every
constant. Fractions and multiples of pi in the bracket are then tested exactly.
<!-- end -->

<!-- doc: InverseValue -->
### `InverseValue` (type)

Parameter value that belongs to an arc length, from [`parameter_at`](#parameter_at).

| status | meaning |
|---|---|
| `:exact` | `value` solves s(value) = s1 exactly |
| `:enclosed` | the unique solution lies strictly between the fractions `lower` and `upper` |
| `:outside_image` | the curve does not reach this arc length on its domain |
| `:undecided` | no certified answer was found |
| `:invalid_point` | the given arc length is itself undefined |

Fields: `parameter`, `status`, `value`, `lower`, `upper`, `reason`
<!-- end -->
