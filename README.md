# DiffGeoJl

**Differential geometry of curves and surfaces in Julia**

DiffGeoJl aims to give researchers and students a free, open-source way to compute and visualize the geometry of parametrized curves and surfaces. Each calculation will document its assumptions, sign conventions and mathematical source, with an example that can be checked independently.

> **Project status** — Research and design. There is no installable package yet. The example below runs in Julia with the standard library alone.

## A helix can be a geodesic

Consider one turn of the helix $\gamma(t) = (2\cos t, 2\sin t, t)$ for $0 \le t \le 2\pi$. It bends in space, yet its geodesic curvature on the cylinder is zero. Unrolling the cylinder sends the helix to the straight line $(2t,t)$.

![A helix from P to Q on a cylinder of radius two becomes a diagonal on a rectangle. A shorter path runs straight up the cylinder. The two upper corners represent the same point Q.](docs/assets/cylinder-geodesic.svg)

The vertical edges meet when the rectangle is rolled up, so both copies of $Q$ represent the same point. The orange helix has length $2\pi\sqrt{5}$. The blue segment reaches $Q$ in just $2\pi$. Both paths are geodesics, but only the vertical one is a shortest path between these endpoints.

### Check the space curve in Julia

The first three derivatives with respect to $t$ give the **space curvature** $\kappa = 2/5$ and **torsion** $\tau = 1/5$ under the convention below. Run this snippet in the Julia REPL to check both values at 17 points.

```julia
using LinearAlgebra

for t in range(0, 2π, length=17)
    v = [-2sin(t),  2cos(t), 1.0]  # first derivative
    a = [-2cos(t), -2sin(t), 0.0]  # second derivative
    j = [ 2sin(t), -2cos(t), 0.0]  # third derivative
    w = cross(v, a)

    κ = norm(w) / norm(v)^3
    τ = dot(w, j) / dot(w, w)

    @assert κ ≈ 2/5
    @assert τ ≈ 1/5
end

println("Helix checks passed at all 17 points.")
```

Here $v$ and $v \times a$ are nonzero everywhere. On a regular straight line the curvature is zero, but the Frenet frame and the torsion formula above are undefined.

**Why the sign matters.** With $B = T \times N$ and arc length $s$, this example uses $dB/ds = -\tau N$. With do Carmo’s convention, $dB/ds = \tau N$, the same helix has torsion $-1/5$. The package default is still open.

## Planned scope

| Area | First calculations | Reference cases |
| --- | --- | --- |
| Curves | Arc length, curvature, torsion and Frenet frames | Line, reparametrized circle and helix |
| Surfaces | Fundamental forms, shape operator, principal, Gaussian and mean curvatures | Plane, sphere and cylinder with specified normals |
| Differential equations | Geodesics, parallel transport and Jacobi fields | Unrolled cylinder and great circles on a sphere |
| 3D visualization | Curves, moving frames, surface patches and geodesics | Compare a computed trajectory with an analytical path |

The first milestone is to reproduce the line, circle and helix cases under regular changes of parameter. The core geometry calculations should work independently of the optional differential equation and plotting tools.

## Contributing a mathematical example

[Open an issue](https://github.com/emrekisi/DiffGeoJl/issues/new) with a parametrization, its domain, the convention you use and an expected result. Please include a reference with a section or equation number. A case where a formula breaks down is especially useful for designing tests.

## Mathematical reference

Manfredo P. do Carmo. *Differential Geometry of Curves and Surfaces*. Revised and updated second edition. Mineola, NY, Dover Publications, 2016. ISBN 978-0-486-80699-0.

- §1-5, pp. 17–19 and Exercise 12, pp. 26–27, for the Frenet frame, torsion sign and arbitrary parameters.
- §4-4, Example 4, pp. 249–250, for geodesics on a circular cylinder. The illustration and calculation above use a cylinder of radius two.
