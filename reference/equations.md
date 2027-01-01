# Differential equations

A [`FirstOrderSystem`](#firstordersystem-type) $y_i'=f_i(t,y_1,\dots,y_n)$ has an interval for the independent variable and for every unknown. Everything on this page is exact. [Numerical trajectories](trajectories.md) have a page of their own.

| Function | Result |
|---|---|
| [`first_order_system`](#first_order_system) | The system. [`parameter`](curves.md#parameter), [`unknowns`](#unknowns), [`domain`](curves.md#domain) and [`rates`](#rates) return its parts. |
| [`initial_value_problem`](#initial_value_problem) | The system with an exact start |
| [`specialize`](curves.md#specialize) | The system or the problem with values for constants |
| [`derivative_along`](#derivative_along) | The rate of change of an expression along every solution. Zero proves a conserved quantity. |
| [`check_solution`](#check_solution) | Whether proposed functions solve the problem |
| [`exact_solution`](#exact_solution) | The solution of $y'=ay+b$ with constant $a$ and $b$, with the case $a=0$ |
| [`geodesic_equations`](#geodesic_equations) | $\ddot q^k+\Gamma^k_{ij}\dot q^i\dot q^j=0$ for a patch, in an affine parameter |
| [`geodesic_problem`](#geodesic_problem) | The geodesic through a point with a given coordinate velocity |
| [`squared_speed`](#squared_speed) | $E\dot u^2+2F\dot u\dot v+G\dot v^2$ in the names of the system |

## What a check means

`:verified` says that the functions satisfy every equation and every initial value, and that they stay in the declared domain on the whole interval. It does not say that no other functions do. `:conditional` leaves conditions, which are listed. `:refuted` comes with a residual that is not zero or a condition that fails everywhere. If a residual is neither proved to be zero nor proved to differ from it, the answer is `:unresolved`. No function claims that a solution exists up to a given time.

A geodesic problem may have the velocity zero. Its solution is a constant point, which the book does not call a geodesic. Nothing is said about shortest paths.

## Examples

```julia-repl
julia> using DiffGeoJl

julia> t, y, k, m = var(:t), var(:y), var(:k), var(:m);

julia> cooling = first_order_system([-k*(y - m)], :t => real_line(), :y => real_line();
                                    constants=[:k, :m], assumptions=[Relation(k, :>, 0)]);

julia> start = initial_value_problem(cooling, :t => 0, :y => 90);

julia> r = exact_solution(start)
Exact solution of y' = -k*(y - m), y(0) = 90   [verified]
    y(t) = 90*exp(-k*t) + m - exp(-k*t)*m   [verified]
        residual zero for 1 of 1 equation
        residual zero for 1 of 1 initial value

julia> evaluate_at(r, :t => 1, :k => 1//2, :m => 20)
valid, 10*(2 + 7*exp(-1/2))

julia> check_solution(start, :y => 90 - k*t)
Solution check for t in (-inf, inf)   [refuted]
    y(t) = 90 - k*t
    residual zero for 0 of 1 equation
    y' = -k*(y - m): residual k*(89 - m - k*t)   [nonzero] at k = 1, m = 0, t = 0
    residual zero for 1 of 1 initial value
    reason: a residual is not zero
```

On the cone $(p\cos q,p\sin q,p)$ a line through the vertex is a geodesic as long as it stays in the chart. The circle $p=1$ has constant speed, but it is no geodesic.

```julia-repl
julia> p, q = var(:p), var(:q);

julia> cone = surface([p*cos(q), p*sin(q), p], :p => open_interval(0, Inf), :q => real_line());

julia> e = geodesic_equations(cone)
Geodesic equations, affine parameter t   [valid_on_domain]
    p'' - 1/2*p*q'^2 = 0
    q'' + 2/p*p'*q' = 0
    first-order system p' = dp, q' = dq, dp' = 1/2*p*dq^2, dq' = -2/p*dp*dq
    domain: t in (-inf, inf), p in (0, inf), q in (-inf, inf), dp in (-inf, inf), dq in (-inf, inf)
    p != 0 [proved, operation]

julia> ruling = geodesic_problem(e, (1, 0), :p => 1, :q => 0);

julia> check_solution(ruling, :p => 1 + t, :q => 0; on=open_interval(-1, Inf)).status
:verified

julia> check_solution(ruling, :p => 1 + t, :q => 0)
Solution check for t in (-inf, inf)   [conditional]
    p(t) = 1 + t
    q(t) = 0
    dp(t) = 1
    dq(t) = 0
    residual zero for 4 of 4 equations
    residual zero for 4 of 4 initial values
    1 + t != 0 [contradicted, input] fails at t = -1
    1 + t > 0 [contradicted, domain] fails at t = -1

julia> check_solution(geodesic_problem(e, (0, 1), :p => 1, :q => 0), :p => 1, :q => t).status
:refuted
```

The squared speed and $p^2\dot q$ are constant along every geodesic of the cone.

```julia-repl
julia> derivative_along(e.system, squared_speed(e))
d/dt of 2*dp^2 + p^2*dq^2 = 0   [valid_on_domain]
    p != 0 [proved, input]

julia> derivative_along(e.system, p^2*var(:dq)).value
0
```

The [guide to differential equations](../M3.md) treats the sphere, the cylinder and values near $a=0$.

## Systems and initial values

<!-- doc: first_order_system -->
### `first_order_system`

```julia
first_order_system(rates, t => interval, y => interval, ...; constants, assumptions, joint)
```

The system y_i' = f_i(t, y_1, ..., y_n). `rates` lists the right sides in the order of the
unknowns. The first pair names the independent variable, the others the unknowns, each with
the interval of its admissible values.

- `constants` declares the other names, for example `[:a, :b, :y0]`.
- `assumptions` lists relations between constants.
- `joint` lists relations that restrict the variables together, for example
  `Relation(p^2 + q^2, :<, 1)`.

A higher-order equation is entered by naming its lower derivatives as unknowns. Right sides
that are defined nowhere on the domain raise `ProblemError`.
<!-- end -->

<!-- doc: FirstOrderSystem -->
### `FirstOrderSystem` (type)

An explicit first-order system y_i' = f_i(t, y_1, ..., y_n) with its domain and hypotheses.
Build one with [`first_order_system`](#first_order_system).

`conditions` lists where the right sides are defined. `status` is `:valid_on_domain` if that
is proved on the whole declared domain and `:conditional` otherwise. A solution then has to
stay where the open conditions hold.

Fields: `rates`, `status`, `conditions`
<!-- end -->

<!-- doc: unknowns -->
### `unknowns`

```julia
unknowns(s)
```

Names of the unknown functions of a system, a problem or a numerical solution, in order.
<!-- end -->

<!-- doc: rates -->
### `rates`

```julia
rates(s)
```

The right sides of the equations as expressions, in the order of the unknowns.
<!-- end -->

<!-- doc: initial_value_problem -->
### `initial_value_problem`

```julia
initial_value_problem(s::FirstOrderSystem, t => t0, y => y0, ...; constants, assumptions)
```

The system `s` with a value for the independent variable and for every unknown. The values
are exact and may contain declared constants. New constants, used in the data only, are
declared with `constants` and `assumptions`.

A start outside the declared domain, or where a right side is undefined, raises
`ProblemError`. What depends on a constant is recorded as a condition.
<!-- end -->

<!-- doc: InitialValueProblem -->
### `InitialValueProblem` (type)

A first-order system with exact initial values. Build one with
[`initial_value_problem`](#initial_value_problem) or [`geodesic_problem`](#geodesic_problem).

`start` is the initial value of the independent variable and `state` holds those of the
unknowns, in order. `conditions` lists what the initial data still need, for example a sign
of a constant. `written` holds those requirements that come from the values as they were
written, such as a != 1 for 1/(a - 1) - 1/(a - 1). The simplified value 0 does not show them.
`kind` is `:general` or `:geodesic`.

Fields: `system`, `start`, `state`, `status`, `conditions`, `written`, `kind`
<!-- end -->

<!-- doc: derivative_along -->
### `derivative_along`

```julia
derivative_along(s::FirstOrderSystem, e)
```

The rate of change of the expression `e` in the variables of the system along its solutions,
that is e_t + e_y1 f_1 + ... + e_yn f_n. If it is zero, `e` is constant along every solution.
<!-- end -->

## Checking a solution

<!-- doc: check_solution -->
### `check_solution`

```julia
check_solution(q::InitialValueProblem, y => expression, ...; on)
check_solution(s::FirstOrderSystem, y => expression, ...; on)
```

Substitute proposed functions of the independent variable into the equations and, for an
initial value problem, into the initial data. All calculations are exact. The result is a
[`SolutionCheck`](#solutioncheck-type).

`on` is the interval on which the functions are proposed. The default is the declared
interval of the independent variable. If an equation of the system says that an unknown is
the derivative of another one, as in u' = du, the function for `du` may be left out.
<!-- end -->

<!-- doc: SolutionCheck -->
### `SolutionCheck` (type)

Result of [`check_solution`](#check_solution). `functions` holds the proposed functions, `equations` and
`initial` the residuals and `conditions` what the functions need in order to be a solution in
the declared domain for every value of the independent variable in `interval`. What the
initial values need as they were written belongs to it.

- `:verified`: every residual is zero and every condition holds on the interval.
- `:conditional`: every residual is zero, but a condition is open or fails somewhere.
- `:refuted`: a residual is not zero, or a condition fails everywhere.
- `:unresolved`: a residual is neither proved to be zero nor proved to differ from zero.

`:verified` says that the functions solve the problem. It does not say that no other
functions do.

Fields: `system`, `interval`, `functions`, `status`, `equations`, `initial`, `conditions`, `reason`
<!-- end -->

<!-- doc: Residual -->
### `Residual` (type)

One residual of a [`SolutionCheck`](#solutioncheck-type): the left side minus the right side after the
substitution. `status` is `:zero` if that is proved, `:nonzero` if it is proved to differ from
zero, at the exact point `witness` or everywhere if there is none, and `:unresolved` otherwise.
A point where a condition of the functions fails is no witness.

Fields: `equation`, `value`, `status`, `witness`
<!-- end -->

## The equation y' = ay + b

<!-- doc: exact_solution -->
### `exact_solution`

```julia
exact_solution(q::InitialValueProblem; on)
```

Exact solution of a scalar problem y' = a\*y + b whose coefficients do not contain the
unknown or the independent variable. Without a hypothesis that decides whether `a` vanishes,
both cases are returned, except for one that the problem itself excludes. `on` is the interval
for the check, by default the declared one.

Every branch keeps the conditions of the right side and of the initial values as they were
written. If (a - 1)/(a - 1) occurs in the equation, there is no solution for a = 1.

Any other problem gives the status `:unsupported` with the reason. No approximation takes
the place of a formula.
<!-- end -->

<!-- doc: ExactSolution -->
### `ExactSolution` (type)

Result of [`exact_solution`](#exact_solution). `coefficient` and `forcing` are a and b in y' = a\*y + b,
and `branches` holds one [`SolutionBranch`](#solutionbranch-type) for each case that the hypotheses leave.

`status` is `:verified`, `:conditional` or `:unresolved`, as for the weakest check of a
branch. It is `:unsupported` with a `reason` if the problem is not of this class. There is
then no formula, and nothing is computed numerically instead. Otherwise `reason` can name a
case that the problem excludes. It has no branch.

Fields: `problem`, `interval`, `status`, `coefficient`, `forcing`, `branches`, `reason`
<!-- end -->

<!-- doc: SolutionBranch -->
### `SolutionBranch` (type)

One case of an [`ExactSolution`](#exactsolution-type). `case` says for which constants it applies, or is
empty. `value` is the solution as an expression in the independent variable, and `check` is
the [`SolutionCheck`](#solutioncheck-type) of its substitution into the equation and the initial data.

Fields: `case`, `value`, `check`
<!-- end -->

## Geodesics

<!-- doc: geodesic_equations -->
### `geodesic_equations`

```julia
geodesic_equations(s::Surface; parameter=:t, velocity=(:du, :dv))
```

The equations q_k'' + sum Gamma^k_ij q_i' q_j' = 0 for the coordinates of a geodesic in an
affine parameter (do Carmo, §4-4, Equation (4), p. 257), from [`christoffel`](surfaces.md#christoffel).

`parameter` names the affine parameter and `velocity` the derivatives of the two coordinates.
The default names are the coordinates with a leading `d`. The names must differ from those of
the patch. No solver is involved.
<!-- end -->

<!-- doc: GeodesicEquations -->
### `GeodesicEquations` (type)

The geodesic equations of a patch, as [`geodesic_equations`](#geodesic_equations) returns them. `system` is
the first-order system for the coordinates and their derivatives. `connection` holds the
Christoffel symbols, and `conditions` lists where they exist. The domain of `system`
excludes the points where an open condition fails.

Fields: `surface`, `connection`, `system`, `status`, `conditions`
<!-- end -->

<!-- doc: geodesic_problem -->
### `geodesic_problem`

```julia
geodesic_problem(s::Surface, w, u => u0, v => v0; start=0, parameter, velocity, constants, assumptions)
geodesic_problem(e::GeodesicEquations, w, u => u0, v => v0; start=0, constants, assumptions)
```

The initial value problem for the geodesic through the point with the coordinates `u0` and
`v0` whose initial velocity is `w[1]*X_u + w[2]*X_v`. The components of `w` refer to the
coordinate basis, not to arc length. Constants that occur in the data only are declared with
`constants` and `assumptions`.

The result is an [`InitialValueProblem`](#initialvalueproblem-type). Use [`check_solution`](#check_solution) for a proposed
solution and [`numerical_solution`](trajectories.md#numerical_solution) for a numerical one. A zero velocity is accepted.
The solution is then a constant point, which do Carmo does not call a geodesic. Nothing is
claimed about shortest paths.
<!-- end -->

<!-- doc: squared_speed -->
### `squared_speed`

```julia
squared_speed(e::GeodesicEquations)
```

The expression E du^2 + 2 F du dv + G dv^2 in the names of the first-order system. It is
constant along every geodesic in an affine parameter (do Carmo, §4-4, p. 248), which
[`derivative_along`](#derivative_along) proves for a given patch.
<!-- end -->
