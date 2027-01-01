# Tutorial 3: From geodesic equations to a figure

You follow two geodesics that start at the same point with the same speed. A constant that you find by exact calculation predicts where each of them goes. A numerical solver then follows them, the constant checks the numbers, and a figure shows both paths on the two surfaces of the [second tutorial](isometry.md).

Besides DiffGeoJl your project needs a solver and a graphics package.

```julia
using Pkg
Pkg.add(["OrdinaryDiffEqTsit5", "GLMakie"])
```

[Installation](../INSTALL.md#optional-packages) says which versions were tested and what they need. Everything up to section 3 works without them.

## 1. The equations

```julia-repl
julia> using DiffGeoJl

julia> u, s = var(:u), var(:s);

julia> w = sqrt(1 + s^2);

julia> helicoid = surface([s*cos(u), s*sin(u), u], :u => real_line(), :s => real_line());

julia> catenoid = surface([w*cos(u), w*sin(u), log(s + w)], :u => real_line(), :s => real_line());

julia> e = geodesic_equations(helicoid)
Geodesic equations, affine parameter t   [valid_on_domain]
    u'' + 2*s/(1 + s^2)*u'*s' = 0
    s'' - s*u'^2 = 0
    first-order system u' = du, s' = ds, du' = -2*s/(1 + s^2)*du*ds, ds' = s*du^2
    domain: t in (-inf, inf), u in (-inf, inf), s in (-inf, inf), du in (-inf, inf), ds in (-inf, inf)
    1 + s^2 != 0 [proved, operation]
```

The velocities have the names `du` and `ds`, so that the system is of first order. The catenoid has the same metric and therefore the same equations. Every solution whose velocity is not zero is a geodesic on both surfaces. A solution with the velocity zero stays at its point, and do Carmo does not call it a geodesic.

## 2. Two constants

The metric does not depend on $u$. This makes $c=(1+s^2)\,\dot u$ constant along every geodesic. On the catenoid, a surface of revolution, this is Clairaut's relation (do Carmo, §4-4, Example 5, pp. 259–260). The squared speed is constant too. The program proves both from the equations.

```julia-repl
julia> c = (1 + s^2)*var(:du);

julia> derivative_along(e.system, c)
d/dt of (1 + s^2)*du = 0   [valid_on_domain]
    1 + s^2 != 0 [proved, input]

julia> derivative_along(e.system, squared_speed(e))
d/dt of (1 + s^2)*du^2 + ds^2 = 0   [valid_on_domain]
    1 + s^2 != 0 [proved, input]
```

For a geodesic with speed 1 the two constants give

$$\dot s^2=1-\frac{c^2}{1+s^2}.$$

The right side must not be negative. If $\lvert c\rvert<1$, it is at least $1-c^2$, and a geodesic that runs towards the curve $s=0$ crosses it. If $\lvert c\rvert>1$, the geodesic cannot come closer to this curve than $s^2=c^2-1$ and has to turn back there.

## 3. Two starts

Both geodesics start at $u=0$, $s=1$, where the squared speed is $2\dot u^2+\dot s^2$. The velocities $(4/9,-7/9)$ and $(2/3,-1/3)$ have the length 1 there, and both point towards $s=0$. Their constants are $c=8/9$ and $c=4/3$. So the first geodesic should cross, and the second should turn back at $s=\sqrt7/3\approx0.8819$.

```julia-repl
julia> crossing = geodesic_problem(e, (4//9, -7//9), :u => 0, :s => 1)
Geodesic problem in t   [valid_on_domain]
    u' = du
    s' = ds
    du' = -2*s/(1 + s^2)*du*ds
    ds' = s*du^2
    u(0) = 0, s(0) = 1, du(0) = 4/9, ds(0) = -7/9
    domain: t in (-inf, inf), u in (-inf, inf), s in (-inf, inf), du in (-inf, inf), ds in (-inf, inf)

julia> turning = geodesic_problem(e, (2//3, -1//3), :u => 0, :s => 1);
```

The two components of a velocity refer to $X_u$ and $X_s$, which need not have the length 1.

## 4. Follow them

The package does not choose a solver for you. Load one and name its method. The times `at` are exact, and the solver stops at each of them.

```julia-repl
julia> using OrdinaryDiffEqTsit5

julia> r1 = numerical_solution(crossing, 4; method=Tsit5(), at=0:4, abstol=1e-10);

julia> r2 = numerical_solution(turning, 3; method=Tsit5(), at=0:3, abstol=1e-10);

julia> r1.status, r2.status
(:completed, :completed)

julia> evaluate_along(r1, (u, s))
5-element Vector{Vector{Float64}}:
 [0.0, 1.0]
 [0.6278437648072923, 0.3389922743142883]
 [1.4937399041110093, -0.14035857909141125]
 [2.248997672859164, -0.7100205717294951]
 [2.666020353120838, -1.5015656111897344]

julia> evaluate_along(r2, (u, s))
4-element Vector{Vector{Float64}}:
 [0.0, 1.0]
 [0.7283900173085576, 0.9047657743315148]
 [1.362525914922654, 1.2783047973375827]
 [1.741976058293095, 1.978107394405043]
```

The coordinate $s$ of the first path changes its sign, and that of the second grows again. Type `r1` alone to see the solver with its version, the tolerances and the number of steps.

`completed` means that the solver reached the last time. It is no statement about the error.

## 5. Check the numbers

The solver does not know the two constants. How well it keeps them is a test of its result.

```julia-repl
julia> compare_along(r1, c => 8//9, squared_speed(e) => 1)
Deviation at 5 common times, absolute values
    (1 + s^2)*du: largest 5.98e-12, last 5.98e-12
    (1 + s^2)*du^2 + ds^2: largest 8.48e-12, last 8.48e-12

julia> compare_along(r2, c => 4//3, squared_speed(e) => 1)
Deviation at 4 common times, absolute values
    (1 + s^2)*du: largest 7.14e-12, last 7.14e-12
    (1 + s^2)*du^2 + ds^2: largest 4.3e-12, last 4.3e-12

julia> minimum(evaluate_along(r2, :s; at=:steps)), sqrt(7)/3
(0.8819733859765246, 0.8819171036881969)
```

The smallest $s$ among the steps lies just above the predicted turning point, because no step ends exactly there.

These tests are necessary and not sufficient. They show that each computed state lies close to a geodesic with the same two constants. They do not show that it is the right state at its time. The case between the two, $c=1$, makes the difference visible. Two kinds of geodesics with speed 1 have this constant. One is the curve $s=0$ itself. On all others $s$ never vanishes. The one that starts at $s=1$ and runs towards $s=0$ comes closer and closer to this curve, but its exact $s$ stays positive.

```julia-repl
julia> between = geodesic_problem(e, (1//2, -sqrt(num(2))/2), :u => 0, :s => 1);

julia> r3 = numerical_solution(between, 30; method=Tsit5(), at=[10, 30], abstol=1e-10);

julia> all(<(1e-8), compare_along(r3, c => 1, squared_speed(e) => 1).largest)
true

julia> abs.(evaluate_along(r3, :s)) .< 1e-3
2-element BitVector:
 1
 0
```

Both constants are kept very well. On the exact path $\dot s=-s/\sqrt{1+s^2}\le-s/\sqrt2$, so $0<s\le e^{-t/\sqrt2}$, which is less than $10^{-9}$ at $t=30$. The computed $\lvert s\rvert$ is not even below $10^{-3}$ there, so the computed state has departed from the correct trajectory.

Near $s=0$, where $\dot u$ is close to $1$, the second equation is close to $\ddot s=s$. Its solutions combine a part that grows like $e^t$ with a part that decays like $e^{-t}$. The exact path follows the decaying part. Errors of the solver can excite the growing part, which then takes over. A second run with another tolerance makes other errors and can expose such a sensitivity.

```julia-repl
julia> follow(problem, times, tol) = evaluate_along(
           numerical_solution(problem, last(times); method=Tsit5(), at=times, abstol=tol), :s);

julia> abs.(follow(crossing, [2, 4], 1e-9) - follow(crossing, [2, 4], 1e-11)) .< 1e-6
2-element BitVector:
 1
 1

julia> abs.(follow(between, [10, 30], 1e-9) - follow(between, [10, 30], 1e-11)) .< 1e-6
2-element BitVector:
 1
 0
```

Within $10^{-6}$ the two runs agree at both times for the geodesic with $c=8/9$, and only at $t=10$ for the one with $c=1$. Make this comparison before you use a number. A difference shows that digits depend on the tolerance. Agreement does not certify any digits, because both runs can share an error.

## 6. Draw them

A figure has three steps: sample the objects, describe the figure, draw it. Only the last one needs GLMakie. `sample_grid(r, patch)` puts a trajectory on a patch with the same parameters, and here the same numbers go onto both surfaces.

```julia-repl
julia> window = (:u => closed_interval(-PI/2, 3PI/2), :s => closed_interval(-2, 2));

julia> path(r, patch; style...) = path_layer(sample_grid(r, patch); width=4, style...);

julia> picture(patch, title, camera) = space_figure(
           patch_layer(sample_grid(patch, window...; nodes=(61, 41)); lines=(5, 5)),
           path(r1, patch; color="#d95f02", label="c = 8/9, crosses s = 0"),
           path(r2, patch; color="#257de0", label="c = 4/3, turns back"); title, camera);

julia> f = side_by_side(picture(helicoid, "Helicoid", (30, 20)), picture(catenoid, "Catenoid", (60, 10));
                        title="Two geodesics on two surfaces with the same metric")
Figure "Two geodesics on two surfaces with the same metric", 1040 x 640
    space "Helicoid", axes x [-2.25133, 2.25133], y [-2.25133, 2.25133], z [-1.82212, 4.96372], equal units, azimuth 30, elevation 20
        patch: 2400 of 2400 cells drawn
        path: 97 of 97 edges drawn
        path: 66 of 66 edges drawn
    space "Catenoid", axes x [-2.41495, 2.41495], y [-2.41495, 2.41495], z [-1.62252, 1.62252], equal units, azimuth 60, elevation 10
        patch: 2400 of 2400 cells drawn
        path: 97 of 97 edges drawn
        path: 66 of 66 edges drawn
```

The description counts what will be drawn. A cell or an edge is left out if the object is not known to exist there. Here nothing is missing.

```julia-repl
julia> import GLMakie

julia> save_figure("geodesics.png", f)
"geodesics.png"
```

![Two paths start at the same point on a helicoid and on a catenoid. The orange path crosses the axis of the helicoid and the waist of the catenoid. The blue path turns back before it reaches them.](geodesics.png)

On the helicoid the curve $s=0$ is the axis, on the catenoid the waist. The orange path crosses it and the blue one turns back, as the constants predicted.

The record `geodesics.png.toml` beside the image holds the formulas, the nodes, the solver with its settings and the computed states. Keep it with the image. The caption in the image names the formulas and the tolerances.

## Going on

- Choose a velocity with $c=0$. Which curve do you expect on each surface? `check_solution` can prove your answer without a solver.
- The cone in the [reference](../reference/trajectories.md#examples) shows what happens when a geodesic runs to the edge of its chart.
- The [guide to differential equations](../M3.md#numerical-solutions) explains the options of the solver and the treatment of boundaries, and the [guide to figures](../M4.md) explains colours, arrows and the plane development.

## Source

Manfredo P. do Carmo, *Differential Geometry of Curves and Surfaces*, revised and updated second edition, Dover, 2016, ISBN 978-0-486-80699-0. Equations of the geodesics, §4-4, Equation (4), p. 257. Clairaut's relation, §4-4, Example 5, pp. 259–260.
