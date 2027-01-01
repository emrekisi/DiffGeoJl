# Tutorial 2: Two surfaces with the same metric

A helicoid and a catenoid look very different, and yet they have the same first fundamental form at corresponding points (do Carmo, §4-2, Example 2, pp. 224–225, in other parameters). You prove this here by exact calculation, and you see which quantities have to agree and which do not.

The tutorial needs a project with DiffGeoJl. The [first one](helix.md#1-a-project) shows how to make it.

## 1. Two charts

A horizontal line that turns around the $z$ axis while it climbs sweeps the helicoid

$$X(u,s)=(s\cos u,\ s\sin u,\ u).$$

The catenoid is the surface of revolution of a hanging chain. With the arc length $s$ of the chain as a parameter it is

$$Y(u,s)=(w\cos u,\ w\sin u,\ \log(s+w)),\qquad w=\sqrt{1+s^2}.$$

```julia-repl
julia> using DiffGeoJl

julia> u, s = var(:u), var(:s);

julia> helicoid = surface([s*cos(u), s*sin(u), u], :u => real_line(), :s => real_line())
Surface patch (s*cos(u), s*sin(u), u), u in (-inf, inf), s in (-inf, inf), N along X_u x X_s

julia> w = sqrt(1 + s^2);

julia> catenoid = surface([w*cos(u), w*sin(u), log(s + w)], :u => real_line(), :s => real_line());
```

The order of the parameters matters. It decides that the unit normal points along $X_u\times X_s$.

## 2. One metric

```julia-repl
julia> metric(helicoid)
g = [1 + s^2, 0; 0, 1]   [valid_on_domain]

julia> metric(catenoid)
g = [1 + s^2, 0; 0, 1]   [valid_on_domain]
    1 + s^2 >= 0 [proved, input]
    s + sqrt(1 + s^2) > 0 [proved, input]
    1 + s^2 > 0 [proved, derivative]

julia> isometric(helicoid, catenoid)
true
```

Both patches have $E=1+s^2$, $F=0$ and $G=1$. The root and the logarithm of the catenoid bring conditions with them, and all of them are proved. The map that sends $X(u,s)$ to $Y(u,s)$ is therefore a local isometry (§4-2, Proposition 1, p. 223).

## 3. What has to agree

Lengths, angles and everything that follows from $g$ alone. Gauss's theorem says that the curvature $K$ is among them.

```julia-repl
julia> gaussian_curvature(helicoid)
Gaussian curvature = -1/(1 + s^2)^2   [valid_on_domain]
    1 + s^2 != 0 [proved, operation]

julia> equivalent(gaussian_curvature(catenoid), gaussian_curvature(helicoid).value)
true
```

These two values were computed with the unit normals. The same formula comes out of the metric and its derivatives.

```julia-repl
julia> equivalent(gaussian_curvature(catenoid; method=:metric), -1/(1 + s^2)^2)
true
```

The Christoffel symbols depend on the metric only, and so do the equations of the geodesics.

```julia-repl
julia> equivalent(christoffel(catenoid), christoffel(helicoid).value)
true

julia> rates(geodesic_equations(catenoid)) == rates(geodesic_equations(helicoid))
true
```

## 4. What may differ

The second fundamental form describes how a surface lies in space.

```julia-repl
julia> second_form(helicoid)
h = [0, 1/sqrt(1 + s^2); 1/sqrt(1 + s^2), 0]   [valid_on_domain]
    convention: N along X_u x X_s
    1 + s^2 != 0 [proved, operation]

julia> second_form(catenoid)
h = [-1, 0; 0, 1/(1 + s^2)]   [valid_on_domain]
    convention: N along X_u x X_s
    1 + s^2 >= 0 [proved, input]
    s + sqrt(1 + s^2) > 0 [proved, input]
    1 + s^2 > 0 [proved, derivative]
    1 + s^2 != 0 [proved, operation]

julia> mean_curvature(helicoid).value, mean_curvature(catenoid).value
(0, 0)
```

Both mean curvatures are zero. That is a property of these two surfaces and no consequence of the isometry. The plane and a cylinder have the same metric too, but not the same mean curvature.

The curves $s=0$ correspond to each other. On the helicoid this is the $z$ axis, a straight line. On the catenoid it is the smallest circle.

```julia-repl
julia> evaluate_at(normal_curvature(helicoid, (1, 0)), :u => 0, :s => 0)
valid, 0

julia> evaluate_at(normal_curvature(catenoid, (1, 0)), :u => 0, :s => 0)
valid, -1
```

The principal curvatures are $\pm1/(1+s^2)$ on both surfaces. Their directions are not the same.

```julia-repl
julia> evaluate_at(principal_curvatures(helicoid), :u => 0, :s => 0)
valid, k1 = 1, k2 = -1, distinct
    k = 1: direction (1, 1)
    k = -1: direction (1, -1)

julia> evaluate_at(principal_curvatures(catenoid), :u => 0, :s => 0)
valid, k1 = 1, k2 = -1, distinct
    k = 1: direction (0, 1)
    k = -1: direction (1, 0)
```

## 5. Local, not global

After one turn the catenoid is back where it started, and the helicoid is one floor higher.

```julia-repl
julia> evaluate_at(catenoid, :u => 0, :s => 0)
valid, (1, 0, 0)

julia> evaluate_at(catenoid, :u => 2PI, :s => 0)
valid, (1, 0, 0)

julia> evaluate_at(helicoid, :u => 2PI, :s => 0)
valid, (0, 0, 2*pi)
```

So many points of the helicoid correspond to one point of the catenoid. `isometric` compares the metric at equal parameters. It says nothing about a map of whole surfaces, and its answer `false` would only mean that no proof was found.

## 6. Check the calculation

`surface_identities` tests the results against each other by exact algebra, among them $S=-dN$ by differentiating the normal.

```julia-repl
julia> all(==(:proved) ∘ last, surface_identities(catenoid))
true
```

The [third tutorial](geodesic.md) follows two geodesics on both surfaces at once.

## Source

Manfredo P. do Carmo, *Differential Geometry of Curves and Surfaces*, revised and updated second edition, Dover, 2016, ISBN 978-0-486-80699-0. Helicoid, §2-5, Example 3, pp. 96–97. Catenoid, §3-5, Example 5, pp. 204–205. Their local isometry, §4-2, Example 2, pp. 224–225. Equality of $K$, §4-3, p. 238. The book uses $a\sinh v$ where this page has $s$, with $a=1$.
