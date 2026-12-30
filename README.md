# DiffGeoJl

**Differential geometry of curves and surfaces in Julia**

[Interactive explorer](https://emrekisi.github.io/DiffGeoJl/) · [Julia guide](m0/README.md) · [Mathematical examples](docs/requests) · [Tests](m0/test)

DiffGeoJl studies parametrized curves and surfaces in Euclidean three-space. Each symbolic calculation keeps its domain restrictions alongside the formula. For example, cancelling $t/t$ in a curve must preserve the exclusion at $t = 0$.

**Status** — M0Trial 0.0.2 is an experimental Julia project. It implements speed, curvature, torsion, the metric, area density, Gaussian curvature and Christoffel symbols. The API, package name and licensing arrangements are provisional. This prototype is unregistered. Use trusted local inputs only.

## Run the prototype

Use Julia 1.12 (tested with 1.12.1). From the repository root, run

```sh
julia --startup-file=no --project=m0 -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=m0 m0/examples/tour.jl
julia --startup-file=no --project=m0 m0/test/runtests.jl
```

The [limitations](m0/README.md#limitations) include three identities that the algebra cannot yet prove. The test suite records them as known failures.

## Explore the geometry

[Move a point to a pole](https://emrekisi.github.io/DiffGeoJl/) of the sphere of radius two. The polar parametrization loses rank. In a graph chart at the same pole the Gaussian curvature is $1/4$. Try the helix under two torsion signs, change the speed along a circle or examine the gap in a punctured line.

The site displays saved Julia samples. To reproduce them, replace `sphere` below with any [request name](docs/requests) and keep the output file outside the source directories.

```sh
julia --startup-file=no --project=m0 m0/scripts/archive.jl run docs/requests/sphere.toml sphere.archive.toml
julia --startup-file=no --project=m0 m0/scripts/archive.jl replay sphere.archive.toml
```

To check all seven requests against the published data and analytical controls, run `python tools/build_plates.py` with Python 3.11+ and Julia 1.12.1. Use `--write` to regenerate the saved data after reviewing changes. The site uses local SVG drawings and bundled [Newsreader](docs/fonts/newsreader-LICENSE.txt) and [IBM Plex Sans](docs/fonts/ibm-plex-sans-LICENSE.txt) fonts.

## A helix can be a geodesic

This analytical example illustrates a future geodesic calculation. M0 computes the space curvature and torsion.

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

**Why the sign matters.** With $B = T \times N$ and arc length $s$, this example uses $dB/ds = -\tau N$. With do Carmo’s convention, $dB/ds = \tau N$, the same helix has torsion $-1/5$. M0 uses do Carmo’s sign by default. Pass `torsion=:C3` to `curve` to reproduce the positive sign above.

## Planned scope

| Area | First calculations | Reference cases |
| --- | --- | --- |
| Curves | Arc length, curvature, torsion and Frenet frames | Line, reparametrized circle and helix |
| Surfaces | Fundamental forms, shape operator, principal, Gaussian and mean curvatures | Plane, sphere and cylinder with specified normals |
| Differential equations | Geodesics, parallel transport and Jacobi fields | Unrolled cylinder and great circles on a sphere |
| 3D visualization | Curves, moving frames, surface patches and geodesics | Compare a computed trajectory with an analytical path |

The next milestone focuses on arc length, regular parameter changes and Frenet frames. Differential equation solvers, general 3D plotting and a web interface for user-defined symbolic input are planned.

## Contributing a mathematical example

[Open an issue](https://github.com/emrekisi/DiffGeoJl/issues/new) with a parametrization, its domain, the convention you use and an expected result. Please include a reference with a section or equation number. A case where a formula breaks down is especially useful for designing tests.

## Mathematical reference

Manfredo P. do Carmo. *Differential Geometry of Curves and Surfaces*. Revised and updated second edition. Mineola, NY, Dover Publications, 2016. ISBN 978-0-486-80699-0.

- §1-5, pp. 17–19 and Exercise 12, pp. 26–27, for the Frenet frame, torsion sign and arbitrary parameters.
- §4-4, Example 4, pp. 249–250, for geodesics on a circular cylinder. The illustration and calculation above use a cylinder of radius two.
