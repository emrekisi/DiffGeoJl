# DiffGeoJl

**Differential geometry of curves and surfaces in Julia**

[Worked examples](https://emrekisi.github.io/DiffGeoJl/) · [Local calculator](M5.md) · [Installation](INSTALL.md) · [Tutorials](tutorials/README.md) · [API reference](reference/README.md)

**[Explore 17 Julia calculations in your browser](https://emrekisi.github.io/DiffGeoJl/)**. Rotate the [torus](https://emrekisi.github.io/DiffGeoJl/?example=torus), inspect a [geodesic leaving its chart](https://emrekisi.github.io/DiffGeoJl/?example=cylinder) or download the [harmonic oscillator](https://emrekisi.github.io/DiffGeoJl/?example=oscillator) data. The public site displays saved results. To change a formula or run a new calculation, [start the local calculator](#use-the-calculator).

Guides to [curves](M1.md), [surfaces](M2.md), [differential equations](M3.md) and [figures](M4.md) · [Examples](examples) · [Tests](test) · [State of the release](RELEASE.md)

DiffGeoJl studies parametrized curves and surfaces in Euclidean three-space. Each symbolic calculation keeps its domain restrictions alongside the formula. For example, cancelling $t/t$ in a curve must preserve the exclusion at $t = 0$.

**Current milestone — M6, a local release candidate.** The package covers curves, surface patches, differential equations and figures. You can [add it to a project of your own](#use-it-in-your-project). A [calculator in your browser](#use-the-calculator) makes them available without writing Julia code. For plane and space curves it computes derivatives, speed, unsigned curvature, torsion, Frenet frames and arc length ([scope and limitations](M1.md#limitations)). For parametrized surface patches it computes both fundamental forms, the unit normal, the shape operator, the Gaussian, mean and principal curvatures with their directions, and the Christoffel symbols ([scope and limitations](M2.md#limitations)). You can change parameters and coordinates, reverse a normal and compare conventions.

For explicit first-order systems it checks proposed solutions exactly, solves $y' = ay + b$ in both cases $a \ne 0$ and $a = 0$, and derives the geodesic equations of a patch from its Christoffel symbols. On request it integrates them numerically with OrdinaryDiffEq.jl and reports detected chart exits and uncertain states. The core package works without a numerical solver. A solver can reach the requested time even when the exact solution blows up there. See [how to interpret a result](M3.md#how-a-run-ends) and the [limits near singularities](M3.md#limitations).

A figure starts from samples at exact parameter values. For each quantity the package decides at which nodes it exists and between which neighbouring nodes it is proved to exist. Lines and surfaces break where that proof is missing, even if the hole lies between two good samples. The samples, colours, camera, legend and caption are data that can be checked without a display. GLMakie draws them in space with a depth test, and CairoMakie writes plane figures as SVG or PDF ([scope and limitations](M4.md#limitations)). A record of the settings is written beside every image unless you decline it.

DiffGeoJl 0.1.0-DEV is not registered, and its name and API are provisional. No licence has been chosen yet. Use trusted local inputs only.

## Use it in your project

Start Julia 1.12 in the folder of your project with `julia --project=.` and add one commit of the repository.

```julia
using Pkg
Pkg.add(url="https://github.com/emrekisi/DiffGeoJl.git", rev="441146495a2f6562da6e4ef86ee3825513d9c6cf")
```

The address is that of the repository or of a clone on your computer, and `rev` is the full number of the commit. Your project then has one new dependency, and its manifest records exactly this state of the package. [Installation](INSTALL.md) explains how to begin with the tested versions, how to repeat a calculation elsewhere and what the optional packages do. The [tutorials](tutorials/README.md) begin with such a project.

## Use the calculator

The calculator is a page that works with the package on your own computer. Enter a curve, a surface patch or a system of equations, or change one of 17 examples. It shows how your input was understood, gives the exact results with their conditions, draws figures that you can turn, and tabulates samples with a status beside every value. From the repository root, run

```sh
julia --startup-file=no --project=web -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=web web/serve.jl --open
```

![The calculator with a geodesic on a cylinder. The form on the left holds the chart and its formulas. The figure on the right shows the surface with its normals, the start of the path and the place where it leaves the chart.](web/page.png)

The first installation downloads and compiles the packages that `web/Manifest.toml` fixes, which takes several minutes. The page opens at <http://127.0.0.1:8722/> and can be reached from your own computer only. An archive holds a calculation with its formulas, conditions, tables, figures and program versions. The command `web/replay.jl` calculates it again and reports every difference. See [how to begin](M5.md#first-steps), the [three worked examples](M5.md#three-worked-examples) and the [scope and limitations](M5.md#limitations).

## Run the examples

Use Julia 1.12 (tested with 1.12.1). From the repository root, run

```sh
julia --startup-file=no --project=. -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=. examples/curves.jl
julia --startup-file=no --project=. examples/surfaces.jl
julia --startup-file=no --project=. examples/equations.jl
julia --startup-file=no --project=. examples/samples.jl
julia --startup-file=no --project=. test/runtests.jl
```

The numerical examples have a second environment, which adds the solver packages.

```sh
julia --startup-file=no --project=solver -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=solver examples/trajectories.jl
julia --startup-file=no --project=solver test/solver/runtests.jl
```

The figures have a third one with the graphics packages. It needs a graphics driver with OpenGL 3.3 or later, and its first installation takes several minutes.

```sh
julia --startup-file=no --project=graphics -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=graphics examples/figures.jl my_folder
julia --startup-file=no --project=graphics test/graphics/runtests.jl
```

The first curve example follows a circle through a nonlinear change of parameter. The arc coordinate from one parameter value to an earlier one is negative. The distance travelled is positive in either direction. The next two examples show why reversing the traversal of a helix preserves torsion while reflecting the helix reverses its sign.

The surface examples begin with a sphere of radius $R$. Reversing the unit normal changes the sign of the mean curvature $-1/R$ but not the Gaussian curvature $1/R^2$. At a pole the polar coordinates lose rank, so the formula does not admit that point. A second chart covers it.

The examples with differential equations compare great circles, lines on a cylinder and an oscillator with their exact solutions. A circle of latitude has constant speed but fails the geodesic equations. A trajectory that reaches the end of a chart is cut there, and one that runs into a pole stops before it without a claim about a crossing.

The figures show both unit normals of a sphere of radius 2, whose legend gives the exact value $K = 1/4$, and the curvatures of a saddle. A computed geodesic of the cylinder appears beside the straight line on the developed strip. At the inflection of a cubic the normal is missing while the tangent stays.

## Explore the geometry

The [worked examples](https://emrekisi.github.io/DiffGeoJl/) use the same figure and result renderer as the local calculator. To reproduce a calculation, download its record from **Files and reproduction** and run the command shown there. To refresh every example, start the calculator on port 8722 from a clean checkout and run `python -B tools/build_site.py` in another terminal from the repository root. The builder reads only the built-in examples in its own session.

The [original explorer](https://emrekisi.github.io/DiffGeoJl/explorer.html) lets you move a point to a pole of the sphere of radius two. The polar parametrization loses rank. In a graph chart at the same pole the Gaussian curvature is $1/4$. Try the helix under two torsion signs, change the speed along a circle or examine the gap in a punctured line.

The original explorer uses the [M0 prototype](m0/README.md), which has its own environment. DiffGeoJl contains the same source files as its module `DiffGeoJl.M0Trial`. To reproduce these samples, replace `sphere` below with any [request name](docs/requests) and keep the output file outside the source directories.

```sh
julia --startup-file=no --project=m0 -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=m0 m0/scripts/archive.jl run docs/requests/sphere.toml sphere.archive.toml
julia --startup-file=no --project=m0 m0/scripts/archive.jl replay sphere.archive.toml
```

To check all seven requests against the published data and analytical controls, run `python tools/build_plates.py` with Python 3.11+ and Julia 1.12.1. Use `--write` to regenerate the saved data after reviewing changes. The site uses local SVG drawings and bundled [Newsreader](docs/fonts/newsreader-LICENSE.txt) and [IBM Plex Sans](docs/fonts/ibm-plex-sans-LICENSE.txt) fonts.

## A helix can be a geodesic

Consider one turn of the helix $\gamma(t) = (2\cos t, 2\sin t, t)$ for $0 \le t \le 2\pi$. It bends in space, yet its geodesic curvature on the cylinder is zero. Unrolling the cylinder sends the helix to the straight line $(2t,t)$.

![A helix from P to Q on a cylinder of radius two becomes a diagonal on a rectangle. A shorter path runs straight up the cylinder. The two upper corners represent the same point Q.](docs/assets/cylinder-geodesic.svg)

The vertical edges meet when the rectangle is rolled up, so both copies of $Q$ represent the same point. The orange helix has length $2\pi\sqrt{5}$. The blue segment reaches $Q$ in just $2\pi$. Both paths are geodesics, but only the vertical one is a shortest path between these endpoints.

### Check the geodesic equations

In the coordinates $(u, v)$ of the unrolled cylinder the helix is $u = v = t$. DiffGeoJl derives the geodesic equations of the patch and substitutes this path into them. The calculation is exact and needs no numerical solver.

```julia-repl
julia> using DiffGeoJl

julia> t, u, v = var(:t), var(:u), var(:v);

julia> cylinder = surface([2cos(u), 2sin(u), v], :u => real_line(), :v => real_line());

julia> helix = geodesic_problem(cylinder, (1, 1), :u => 0, :v => 0);

julia> check_solution(helix, :u => t, :v => t)
Solution check for t in (-inf, inf)   [verified]
    u(t) = t
    v(t) = t
    du(t) = 1
    dv(t) = 1
    residual zero for 4 of 4 equations
    residual zero for 4 of 4 initial values
```

The result says that the path is a geodesic. It says nothing about its length compared with other paths.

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
| Differential equations (M3) | First-order systems, $y' = ay + b$, geodesic equations, numerical trajectories on request | Unrolled cylinder, great circles, a chart that ends and a singular boundary |
| Figures (M4) | Checked samples of curves, moving frames, surface patches and geodesics, drawn on request | Sphere with both normals, saddle, a computed geodesic beside the developed line |
| Web calculator (M5) | Forms for curves, patches and equations, figures to turn, tables, archives and their repetition, on your own computer | The three worked examples of its guide, edits, holes and exits |
| Release candidate (M6) | Installation by revision in other projects, API reference, tutorials, [local checks](CONTRIBUTING.md#check-your-changes) and a [guide to the local service](DEPLOY.md) | A new project that adds one commit and runs all tests |
| Later | Parallel transport, Jacobi fields and curves with given curvature and torsion | Transport around a circle of latitude |

The next milestone is a trial of the calculator on a server. The [state of the release](RELEASE.md) lists what was tested, the known limitations and the decisions that are open.

## Contributing a mathematical example

[Open an issue](https://github.com/emrekisi/DiffGeoJl/issues/new) with a parametrization, its domain, the convention you use and an expected result. Please include a reference with a section or equation number. A case where a formula breaks down is especially useful for designing tests. The [contribution guide](CONTRIBUTING.md) says how to change the code and check it, and [how to cite](CITING.md) what to name in a publication.

## Mathematical reference

Manfredo P. do Carmo. *Differential Geometry of Curves and Surfaces*. Revised and updated second edition. Mineola, NY, Dover Publications, 2016. ISBN 978-0-486-80699-0.

- §1-5, pp. 17–19 and Exercise 12, pp. 26–27, for the Frenet frame, torsion sign and arbitrary parameters.
- §§3-2 and 3-3, pp. 138–158, for the shape operator and the curvatures of a surface.
- §4-2, Example 1 and Proposition 1, pp. 222–223, for the local isometry between a cylinder and a plane strip.
- §4-3, pp. 235–238, for the Christoffel symbols and the Gauss formula.
- §4-4, Example 4, pp. 249–250, for geodesics on a circular cylinder. The illustration and calculation above use a cylinder of radius two.
- §4-4, Equation (4), p. 257, and §4-7, pp. 302–303, for the geodesic equations and their reduction to first order.

The numerical methods and the packages behind them have their references in the [guide to differential equations](M3.md#sources), and the graphics package Makie has its own in the [guide to figures](M4.md#sources).
