# Numerical trajectories

[`numerical_solution`](#numerical_solution) is the only function that calls a numerical solver. It works after a package with an explicit one-step method has been loaded, for example `using OrdinaryDiffEqTsit5`. [Installation](../INSTALL.md#optional-packages) says which versions are supported. `method` has no default, and no exact function falls back to a numerical one.

| Function | Result |
|---|---|
| [`numerical_solution`](#numerical_solution) | A [`NumericalSolution`](#numericalsolution-type) with the states at the requested times, all valid steps and the reason for the end |
| [`evaluate_along`](#evaluate_along) | Values of an expression along the trajectory |
| [`compare_along`](#compare_along) | The deviation from an exact reference or from a conserved quantity |

## What the statuses claim

| `status` of a run | Meaning |
|---|---|
| `:completed` | The solver reached the end inside the declared domain. This is no proof that the solution exists up to there. |
| `:chart_exit` | The trajectory left the domain through a boundary beyond which the equations continue smoothly. `event` encloses the exit in time. |
| `:unresolved_exit` | The trajectory came close to a boundary where the equations may end. No crossing is claimed. |
| `:step_budget`, `:interrupted`, `:failed` | The number of steps was used up, the run was stopped, or the solver gave up. |

| `status` of a sample | Meaning |
|---|---|
| `:valid` | The state lies in the domain, and nothing below applies. This is no statement about its error. |
| `:at_exit` | The time agrees with that of the exit, so rounding decides on which side the state lies. |
| `:unresolved` | The state or its time is too close to a protected boundary or to a failure of the solver. |
| `:not_reached` | The run ended earlier, and there is no state. |

The tolerances bound the estimated error of single steps, not the error of the trajectory. Compare with a known solution, a conserved quantity or a second run with a smaller tolerance before you use a number.

## Examples

These sessions need `OrdinaryDiffEqTsit5`. On the cone $(p\cos q,p\sin q,p)$ the geodesic that starts at $p=1$ across the rulings with $\dot q=1$ satisfies $p^2=1+t^2/2$, and $p^2\dot q=1$ is constant. This follows from the development of the cone, on which the geodesic is a straight line at the distance $\sqrt2$ from the vertex.

```julia-repl
julia> using OrdinaryDiffEqTsit5

julia> using DiffGeoJl

julia> t, p, q = var(:t), var(:p), var(:q);

julia> cone = surface([p*cos(q), p*sin(q), p], :p => open_interval(0, Inf), :q => real_line());

julia> across = geodesic_problem(cone, (0, 1), :p => 1, :q => 0);

julia> r = numerical_solution(across, 2; method=Tsit5(), at=[0, 1, 2], abstol=1e-10)
Numerical solution of p' = dp, q' = dq, dp' = 1/2*p*dq^2, dq' = -2/p*dp*dq
    for t from 0 to 2   [completed]
    last valid state at t = 2.0: p = 1.732050807564518, q = 1.3510217177147428, dp = 0.5773502691883668, dq = 0.3333333333342994
    valid states at 3 of 3 requested times
    boundaries: p > 0 (protected)
    Tsit5 (OrdinaryDiffEqTsit5 1.12.0, OrdinaryDiffEqCore 3.33.1), Float64 with 53 bits, abstol 1.0e-10, reltol 1.0e-10
    54 of at most 10000 trial steps: 54 accepted, 0 rejected, 0 of them at a boundary; 327 evaluations

julia> compare_along(r, p^2 => 1 + t^2/2, p^2*var(:dq) => 1)
Deviation at 3 common times, absolute values
    p^2: largest 1.51e-11, last 1.51e-11
    p^2*dq: largest 2.14e-12, last 2.14e-12

julia> evaluate_along(r, :p)
3-element Vector{Float64}:
 1.0
 1.2247448713886346
 1.732050807564518
```

The geodesic that runs towards the vertex ends there. The program stops before and does not claim a crossing.

```julia-repl
julia> r = numerical_solution(geodesic_problem(cone, (-1, 0), :p => 1, :q => 0), 2; method=Tsit5(), at=[1//2, 2]);

julia> r.status, [s.status for s in r.samples]
(:unresolved_exit, [:valid, :not_reached])

julia> r.reason
"at t = 0.9999999877224858 the trajectory would reach the boundary of p > 0 at its present rate sooner than the tolerances can resolve. The equations are not known to continue beyond it, and whether the solution reaches it is not decided"
```

The [guide to differential equations](../M3.md#numerical-solutions) explains every option, the treatment of boundaries and the observed accuracy.

## Running the solver

<!-- doc: numerical_solution -->
### `numerical_solution`

```julia
numerical_solution(q::InitialValueProblem, to; method, at, constants, T, abstol, reltol,
                   max_steps, minimum_step, event_tolerance, stop)
```

Integrate an initial value problem numerically from its start to `to`. This is the only
function of the package that calls a numerical solver, and `method` has no default. With
OrdinaryDiffEqTsit5 or OrdinaryDiffEqVerner loaded it can be `Tsit5()` or `Vern9()`.

- `to` and the requested times `at` are exact. The default for `at` is the end alone. The
  solver stops at each of them, so no value is interpolated. Every time becomes a number of
  the type `T`, the nearest one unless the problem ends there. Different times are refused
  if they become the same number or change places.
- `constants` gives every constant an exact value, for example `(:R => 2,)`.
- `T` is the number type, for example `Float64` or `BigFloat` in its current precision.
- `abstol` and `reltol` are the tolerances for the estimated error of a step. The default is
  `1e-8`, or `100*eps(T)` if that is larger, for both.
- `max_steps` limits the trial steps (default 10000), rejected ones included.
- `minimum_step` ends the integration when the solver asks for smaller steps (default
  `1e-12` of the time span). Only the step to a requested time can be shorter.
  `event_tolerance` is the width in time to which a regular exit is located (default `1e-10`
  of the time span).
- `stop(t, state)` is called with the start and with every further valid state. It ends the
  integration if it returns `true`. An interrupt from the keyboard also returns the part that
  was computed.

The result is a [`NumericalSolution`](#numericalsolution-type). Its status says whether the end was reached. The
integration stops at the boundary of the declared domain and never continues in another chart.
It also stops when a state can no longer be told from one on a protected boundary. That state
is reported as unresolved and is not among the valid ones. The same holds for the states right
before a failure of the solver, because the solution may have ended there.
<!-- end -->

<!-- doc: NumericalSolution -->
### `NumericalSolution` (type)

Result of [`numerical_solution`](#numerical_solution). All states are raw results of the solver. None is
projected or corrected afterwards.

- `status` is `:completed`, `:chart_exit` (the trajectory left the declared domain through a
  regular boundary), `:unresolved_exit` (it came close to a protected boundary, and nothing is
  claimed about a crossing), `:step_budget`, `:interrupted` or `:failed`. `reason` explains it.
- `samples` holds one [`TrajectorySample`](#trajectorysample-type) for each requested time.
- `steps` holds every valid state after an accepted step as a [`TrajectoryPoint`](#trajectorypoint-type), and
  `last` is the last of them.
- `event` is a [`DomainExit`](#domainexit-type) if one was located, or nothing.
- `unresolved` is the last computed point if it is not valid, because it is too close to a
  protected boundary or the solver failed there, and nothing otherwise. It belongs to the
  diagnosis and not to the trajectory.
- `boundaries` lists the restrictions and how they were treated, `diagnostics` is a
  [`SolverReport`](#solverreport-type), and `constants` holds the values that were put in.

The tolerances control the estimated error of single steps. They are no bound for the error
of the trajectory. Shortly before the end of a solution, where its rate is unbounded, the
error of a valid state can be much larger. `:completed` says that the solver reached the end.
It does not prove that the solution exists up to there.

Fields: `problem`, `constants`, `target`, `status`, `reason`, `samples`, `steps`, `last`, `event`, `unresolved`, `boundaries`, `diagnostics`
<!-- end -->

<!-- doc: TrajectorySample -->
### `TrajectorySample` (type)

The state at a requested time. `time` is the exact value, and `t` is the number the solver
stopped at. `status` is

- `:valid` if the state lies in the declared domain and none of the reasons below applies.
  This says nothing about the size of its error.
- `:at_exit` if the time differs from that of a located exit by no more than the event
  tolerance. The state is given, but rounding decides on which side of the boundary it lies.
- `:unresolved` if the state is too close to a protected boundary for the tolerances, or its
  time too close to the one at which the solver failed. Whether the solution exists at this
  time is not known. The state is kept for a diagnosis and is no value of the solution.
- `:not_reached` with a missing `state` if the integration ended before.

Fields: `time`, `t`, `status`, `state`
<!-- end -->

<!-- doc: TrajectoryPoint -->
### `TrajectoryPoint` (type)

A state `state` at the number `t`, with the unknowns in their order.

Fields: `t`, `state`
<!-- end -->

## Ends and settings of a run

<!-- doc: DomainExit -->
### `DomainExit` (type)

A located exit from the declared domain through a regular boundary. The trajectory satisfies
`restriction` at `inside` and violates it at `outside`. The times differ by at most the event
tolerance unless the reason of the solution says otherwise.

Fields: `restriction`, `inside`, `outside`
<!-- end -->

<!-- doc: DomainBoundary -->
### `DomainBoundary` (type)

One restriction of the declared domain, as [`numerical_solution`](#numerical_solution) treats it. `kind` is
`:regular` if the equations are proved to continue smoothly beyond the boundary and
`:protected` otherwise. A restriction that is not declared, such as `y != 0` for a right side
`1/y`, is protected as well.

Fields: `restriction`, `kind`
<!-- end -->

<!-- doc: SolverReport -->
### `SolverReport` (type)

What a numerical solution was computed with. `attempts` counts trial steps, `rejected` the
ones that were repeated with a smaller step, and `refused` those of them that would have left
the region where the equations may be evaluated. `located` counts the additional steps for
the location of an exit. `code` is the last answer of the solver.

Fields: `solver`, `type`, `precision`, `abstol`, `reltol`, `max_steps`, `minimum_step`, `event_tolerance`, `accepted`, `rejected`, `refused`, `located`, `evaluations`, `smallest_step`, `largest_step`, `code`
<!-- end -->

## Using a trajectory

<!-- doc: evaluate_along -->
### `evaluate_along`

```julia
evaluate_along(r::NumericalSolution, e; at=:samples)
```

Values of an expression in the independent variable, the unknowns and the constants, computed
from the raw states at the requested times, or at every accepted step with `at=:steps`. `e`
can be the name of an unknown or a tuple of expressions, such as `coordinates(s)` for a
geodesic on the patch `s`. A value is `missing` where the sample is `:unresolved` or
`:not_reached` and where the expression is not defined.
<!-- end -->

<!-- doc: compare_along -->
### `compare_along`

```julia
compare_along(r::NumericalSolution, quantity => reference, ...)
```

Deviation of quantities from exact references at the requested times whose sample is `:valid`.
A quantity is the name of an unknown or an expression in the variables. The reference may use
the independent variable and the constants. Use it for a known solution, `:u => t`, or for a
number that should not change, `p^2 + q^2 => 1`.

The state is taken as it is, and the reference is evaluated at the exact time with 256 bits.
The deviation therefore contains no rounding error of the comparison itself.
<!-- end -->

<!-- doc: TrajectoryComparison -->
### `TrajectoryComparison` (type)

Result of [`compare_along`](#compare_along). `errors[i]` holds the deviation of the `i`th quantity at
each of the `times`, `largest` the greatest absolute value of each and `final` the last one.

Fields: `names`, `times`, `errors`, `largest`, `final`
<!-- end -->
