# DiffGeoJl

**Differential geometry of curves and surfaces in Julia**

[Guide to curves](M1.md) · [Guide to surfaces](M2.md) · [Examples](examples) · [Tests](test) · [Interactive explorer](https://emrekisi.github.io/DiffGeoJl/)

DiffGeoJl studies parametrized curves and surfaces in Euclidean three-space. Each symbolic calculation keeps its domain restrictions alongside the formula. For example, cancelling $t/t$ in a curve must preserve the exclusion at $t = 0$.

**Current milestone — M2.** The Julia project at the repository root covers curves and surface patches. For plane and space curves it computes derivatives, speed, unsigned curvature, torsion, Frenet frames and arc length ([scope and limitations](M1.md#limitations)). For parametrized surface patches it computes both fundamental forms, the unit normal, the shape operator, the Gaussian, mean and principal curvatures with their directions, and the Christoffel symbols ([scope and limitations](M2.md#limitations)). You can change parameters and coordinates, reverse a normal and compare conventions.

DiffGeoJl 0.1.0-DEV is unregistered. The package name, API and licence are provisional. Use trusted local inputs only.

## Run the examples

Use Julia 1.12 (tested with 1.12.1). From the repository root, run

```sh
julia --startup-file=no --project=. -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=. examples/curves.jl
julia --startup-file=no --project=. examples/surfaces.jl
julia --startup-file=no --project=. test/runtests.jl
```

The first curve example follows a circle through a nonlinear change of parameter. The arc coordinate from one parameter value to an earlier one is negative. The distance travelled is positive in either direction. The next two examples show why reversing the traversal of a helix preserves torsion while reflecting the helix reverses its sign.

The surface examples begin with a sphere of radius $R$. Reversing the unit normal changes the sign of the mean curvature $-1/R$ but not the Gaussian curvature $1/R^2$. At a pole the polar coordinates lose rank, so the formula does not admit that point. A second chart covers it.

## Explore the geometry

[Move a point to a pole](https://emrekisi.github.io/DiffGeoJl/) of the sphere of radius two. The polar parametrization loses rank. In a graph chart at the same pole the Gaussian curvature is $1/4$. Try the helix under two torsion signs, change the speed along a circle or examine the gap in a punctured line.

The site displays saved samples from the [M0 prototype](m0/README.md), which has its own environment. Keep the `m0` directory alongside the root project, which uses it as a local dependency.

To reproduce the site samples, replace `sphere` below with any [request name](docs/requests) and keep the output file outside the source directories.

```sh
julia --startup-file=no --project=m0 -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=m0 m0/scripts/archive.jl run docs/requests/sphere.toml sphere.archive.toml
julia --startup-file=no --project=m0 m0/scripts/archive.jl replay sphere.archive.toml
```

To check all seven requests against the published data and analytical controls, run `python tools/build_plates.py` with Python 3.11+ and Julia 1.12.1. Use `--write` to regenerate the saved data after reviewing changes. The site uses local SVG drawings and bundled [Newsreader](docs/fonts/newsreader-LICENSE.txt) and [IBM Plex Sans](docs/fonts/ibm-plex-sans-LICENSE.txt) fonts.

## A helix can be a geodesic

This analytical example illustrates a future geodesic calculation. The curve interface already computes the space curvature and torsion.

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

**Why the sign matters.** With $B = T \times N$ and arc length $s$, this example uses $dB/ds = -\tau N$. With do Carmo’s convention, $dB/ds = \tau N$, the same helix has torsion $-1/5$. DiffGeoJl uses do Carmo’s sign by default. Pass `torsion=:C3` to `curve` to reproduce the positive sign above.

## Roadmap

| Area | First calculations | Reference cases |
| --- | --- | --- |
| Curves (M1) | Arc length, curvature, torsion and Frenet frames | Line, reparametrized circle and helix |
| Surfaces (M2) | Fundamental forms, shape operator, principal, Gaussian and mean curvatures, Christoffel symbols | Plane, sphere, cylinder, saddle and torus with specified normals |
| Differential equations | Geodesics, parallel transport and Jacobi fields | Unrolled cylinder and great circles on a sphere |
| 3D visualization | Curves, moving frames, surface patches and geodesics | Compare a computed trajectory with an analytical path |

The next milestone focuses on differential equations, among them the geodesic equations of a surface patch. General 3D plotting and a web interface for user-defined symbolic input are planned.

## Contributing a mathematical example

[Open an issue](https://github.com/emrekisi/DiffGeoJl/issues/new) with a parametrization, its domain, the convention you use and an expected result. Please include a reference with a section or equation number. A case where a formula breaks down is especially useful for designing tests.

## Mathematical reference

Manfredo P. do Carmo. *Differential Geometry of Curves and Surfaces*. Revised and updated second edition. Mineola, NY, Dover Publications, 2016. ISBN 978-0-486-80699-0.

- §1-5, pp. 17–19 and Exercise 12, pp. 26–27, for the Frenet frame, torsion sign and arbitrary parameters.
- §§3-2 and 3-3, pp. 138–158, for the shape operator and the curvatures of a surface.
- §4-3, pp. 235–238, for the Christoffel symbols and the Gauss formula.
- §4-4, Example 4, pp. 249–250, for geodesics on a circular cylinder. The illustration and calculation above use a cylinder of radius two.
