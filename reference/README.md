# API reference

`using DiffGeoJl` makes 138 names available. Each one has an entry here with the help text that `?curvature`, for example, prints in Julia. The pages add the conditions, the sign conventions and examples. The version is 0.1.0-DEV, and names can still change before a release.

| Page | Content |
|---|---|
| [Expressions and domains](expressions.md) | Exact input, hypotheses, intervals and errors |
| [Results and their values](results.md) | Formulas with conditions, exact values at a point and samples |
| [Curves](curves.md) | Curvature, torsion, the moving frame, arc length and changes of parameter |
| [Surface patches](surfaces.md) | Both fundamental forms, the normal, curvatures, directions and Christoffel symbols |
| [Differential equations](equations.md) | Systems, exact checks, $y'=ay+b$ and geodesic equations |
| [Numerical trajectories](trajectories.md) | Integration on request. It needs a solver package. |
| [Samples and figures](figures.md) | Samples with validity, figure descriptions and drawing. Only drawing needs a graphics package. |

To install the package see [Installation](../INSTALL.md), to learn it step by step the [tutorials](../tutorials/README.md). The guides [M1](../M1.md), [M2](../M2.md), [M3](../M3.md) and [M4](../M4.md) explain the mathematics, the rules of proof and the limitations. The [guide to the calculator](../M5.md#requests) describes its requests.

## What all functions have in common

- **Input is exact.** Integers, fractions, `PI` and names. Floating-point numbers are refused.
- **A result keeps its conditions.** They are collected before anything is simplified, so $t/t$ excludes $t=0$.
- **Statements do not change.** A function such as `restrict` returns a new curve or patch.
- **No silent approximation.** Floating-point numbers appear only where you ask for samples, bounds or a trajectory.
- **A proof is made by the program.** `:proved` means that the program derived the statement by the rules in the guides. The program is tested, not formally verified.

A name that is not exported is internal, and so is the field `problem` of a curve, a patch or a quantity. The prototype M0 is included as the module `DiffGeoJl.M0Trial`. Its [own page](../m0/README.md) describes its file format.

## Statuses

Each result says how far it goes. No status is raised to a stronger one later.

**A formula** has one of four.

| Status | Meaning |
|---|---|
| `:valid_on_domain` | Every condition is proved on the declared domain or is one of the assumptions. |
| `:conditional` | The formula holds wherever the listed conditions hold. At least one is open or fails somewhere. |
| `:undefined` | A condition fails everywhere. There is no formula. |
| `:not_established` | The rule for a derivative applies nowhere. This does not say that the derivative is missing. |

**A condition** is `:proved`, `:assumed` (one of your hypotheses), `:contradicted` (it fails somewhere, at `witness` if a point is known) or `:unresolved`.

**A value at a point** is `:valid`, `:outside_domain`, `:undefined`, `:not_established`, `:undecided` or `:invalid_point`. The last one means that a given value, such as `1/0`, is itself undefined.

The other statuses belong to single functions.

| Result of | Statuses |
|---|---|
| [`arc_length`](curves.md#arcvalue-type) | `:valid`, `:conditional`, `:undecided`, `:undefined`, `:not_established`, `:outside_domain`, `:invalid_point` |
| [`arc_length_parametrization`](curves.md#arclengthparametrization-type) | `:explicit`, `:implicit`, `:not_available` |
| [`parameter_at`](curves.md#inversevalue-type) | `:exact`, `:enclosed`, `:outside_image`, `:undecided`, `:invalid_point` |
| [`reparametrize`](curves.md#parameterchange-type) | `:valid_on_domain`, `:conditional`, with the orientation `:preserved`, `:reversed` or `:undecided` |
| [`frame_identities`](curves.md#frame_identities), [`surface_identities`](surfaces.md#surface_identities) | `:proved`, `:unresolved` for each identity |
| [`principal_curvatures`](surfaces.md#principalcurvatures-type) | The multiplicity `:distinct`, `:repeated` or `:undecided` beside the status |
| [`rank_at`](surfaces.md#rankreport-type) | `:rank_two`, `:rank_deficient`, `:undefined`, `:not_established`, `:undecided` |
| [`check_solution`](equations.md#solutioncheck-type) | `:verified`, `:conditional`, `:refuted`, `:unresolved` |
| [`exact_solution`](equations.md#exactsolution-type) | `:verified`, `:conditional`, `:unresolved`, `:unsupported` |
| [`numerical_solution`](trajectories.md#what-the-statuses-claim) | `:completed`, `:chart_exit`, `:unresolved_exit`, `:step_budget`, `:interrupted`, `:failed` |
| [`sample_grid`](figures.md#statuses-of-samples) | A status for each node, edge, cell and end |

## Conventions

| Object | Convention |
|---|---|
| Curvature of a curve | $k\ge0$. There is no signed curvature of a plane curve. |
| Frame | $B=T\times N$, right-handed. A plane curve lies in $z=0$. |
| Torsion | `:DoCarmo2016`, the default, has $dB/ds=\tau N$. `:C3` has $dB/ds=-\tau N$. |
| Arc coordinate | Negative before the base. A length is never negative. |
| Unit normal | `:ordered` along $X_u\times X_v$ or `:reversed`. Neither is called outward. |
| Shape operator | $S=-dN$. The matrix acts on columns of components in the basis $X_u,X_v$, and $gS=h$. |
| Mean curvature | $H=\operatorname{tr}(S)/2=(k_1+k_2)/2$ with $k_1\ge k_2$. It changes sign with the normal. |
| Christoffel symbols | `q[k, i, j]` is $\Gamma^k_{ij}$, the coefficient of $X_k$. |
| Coordinate velocity | $w=(a,b)$ stands for $aX_u+bX_v$. It is not normalized. |
| Geodesic | In an affine parameter, $\ddot q^k+\Gamma^k_{ij}\dot q^i\dot q^j=0$ |

The formulas follow Manfredo P. do Carmo, *Differential Geometry of Curves and Surfaces*, revised and updated second edition, Dover, 2016, ISBN 978-0-486-80699-0. The help texts give the locations.

## All names

<!-- index -->
| Name | Content |
|---|---|
| [`acceleration`](curves.md#acceleration) | Second derivative with respect to the given parameter |
| [`arc_coordinate`](curves.md#arc_coordinate) | Signed arc coordinate s(t), the integral of the speed from `base` to `t` |
| [`arc_length`](curves.md#arc_length) | Length of the curve between two parameter values, in either order |
| [`arc_length_parametrization`](curves.md#arc_length_parametrization) | Parametrize a regular curve by arc length measured from `base` |
| [`ArcCoordinate`](curves.md#arccoordinate-type) (type) | Arc coordinate from a base, as a function of the parameter |
| [`ArcLengthParametrization`](curves.md#arclengthparametrization-type) (type) | A curve with arc length as parameter |
| [`ArcValue`](curves.md#arcvalue-type) (type) | Length of a path or signed increment of the arc coordinate |
| [`area_density`](surfaces.md#area_density) | \|X_u x X_v\| = sqrt(EG - F^2) where the patch has rank two |
| [`ArrayQuantity`](results.md#arrayquantity-type) (type) | A result with several indices, such as the metric |
| [`ArrayResult`](results.md#arrayresult-type) (type) | Exact array at an exact point, or the reason there is none |
| [`arrow_layer`](figures.md#arrow_layer) | The sampled vectors `name` as arrows that start at their points |
| [`BackendError`](expressions.md#backenderror-type) (type) | Error for a derivative that Symbolics.jl returns in an unsupported form |
| [`binormal`](curves.md#binormal) | Binormal B = T x N, with the same conditions as the principal normal |
| [`bounds`](figures.md#bounds) | The least and the greatest value among the valid samples of a quantity, or one such pair for each coordinate |
| [`ChartChange`](surfaces.md#chartchange-type) (type) | Result of a change of coordinates on a patch |
| [`check_solution`](equations.md#check_solution) | Substitute proposed functions of the independent variable into the equations and, for an initial value problem, into the initial data |
| [`christoffel`](surfaces.md#christoffel) | Christoffel symbols of the metric in the ordered coordinates |
| [`closed_interval`](expressions.md#closed_interval) | The interval from `a` to `b` with both ends |
| [`color_at`](figures.md#color_at) | The colour of the number `x` on the scale as text of the form `#rrggbb` |
| [`ColorScale`](figures.md#colorscale-type) (type) | The colours of a scalar quantity |
| [`compare_along`](trajectories.md#compare_along) | Deviation of quantities from exact references at the requested times whose sample is `:valid` |
| [`Condition`](results.md#condition-type) (type) | One condition of a result |
| [`connected_edges`](results.md#connected_edges) | Edges of a sampled curve that may be drawn |
| [`coordinates`](curves.md#coordinates) | Coordinates as written, two for a plane curve and three otherwise |
| [`curvature`](curves.md#curvature) | Unsigned curvature \|x' x x''\| / \|x'\|^3 at regular points |
| [`Curve`](curves.md#curve-type) (type) | A parametrized curve with its interval, hypotheses and torsion convention |
| [`curve`](curves.md#curve) | Curve with two or three coordinates, written with `var`, `num` and `PI` |
| [`curve_report`](curves.md#curve_report) | The derivatives, the product x' x x'', the frame, the speed, the curvature and the torsion in one printable object |
| [`CurveReport`](curves.md#curvereport-type) (type) | Every step of the local calculation, for reading or for checking by hand |
| [`derivative_along`](equations.md#derivative_along) | The rate of change of the expression `e` in the variables of the system along its solutions, that is e_t + e_y1 f_1 + ... + e_yn f_n |
| [`differential`](surfaces.md#differential) | The differential of the patch |
| [`domain`](curves.md#domain) | Declared parameter interval |
| [`DomainBoundary`](trajectories.md#domainboundary-type) (type) | One restriction of the declared domain, as [`numerical_solution`](trajectories.md#numerical_solution) treats it |
| [`DomainExit`](trajectories.md#domainexit-type) (type) | A located exit from the declared domain through a regular boundary |
| [`draw_figure`](figures.md#draw_figure) | The figure as a `Makie.Figure`, for changes that this package does not offer |
| [`equivalent`](results.md#equivalent) | True if the value of `q` is proved equal to `x` on the common domain, by the M0 normal form or the rules A1 to A7 |
| [`evaluate_along`](trajectories.md#evaluate_along) | Values of an expression in the independent variable, the unknowns and the constants, computed from the raw states at the requested times, or at every accepted step with `at=:steps` |
| [`evaluate_at`](results.md#evaluate_at) | Exact value of a result at an exact point, with the reason if there is none |
| [`Ex`](expressions.md#ex-type) (type) | An exact expression |
| [`exact_solution`](equations.md#exact_solution) | Exact solution of a scalar problem y' = a\*y + b whose coefficients do not contain the unknown or the independent variable |
| [`ExactSolution`](equations.md#exactsolution-type) (type) | Result of [`exact_solution`](equations.md#exact_solution) |
| [`figure_record`](figures.md#figure_record) | Everything that determines a figure, as a dictionary that can be written to a TOML file |
| [`FigureDescription`](figures.md#figuredescription-type) (type) | A figure as data, made by [`space_figure`](figures.md#space_figure), [`plane_figure`](figures.md#plane_figure) and [`side_by_side`](figures.md#side_by_side) |
| [`first_order_system`](equations.md#first_order_system) | The system y_i' = f_i(t, y_1, ..., y_n) |
| [`FirstOrderSystem`](equations.md#firstordersystem-type) (type) | An explicit first-order system y_i' = f_i(t, y_1, ..., y_n) with its domain and hypotheses |
| [`FormalIntegral`](curves.md#formalintegral-type) (type) | The integral of the speed, left as it stands |
| [`frame_identities`](curves.md#frame_identities) | Check the frame by exact algebra: lengths, right angles, T x N = B and the Frenet equations with respect to the given parameter |
| [`frame_layers`](figures.md#frame_layers) | One [`arrow_layer`](figures.md#arrow_layer) for each vector of a moving frame, in blue, orange and green, with the same nodes and the same scale |
| [`frenet_frame`](curves.md#frenet_frame) | The right-handed frame T, N, B = T x N with curvature and torsion |
| [`FrenetFrame`](curves.md#frenetframe-type) (type) | Speed, curvature, torsion and the frame T, N, B in three-space, each with its own conditions |
| [`gaussian_curvature`](surfaces.md#gaussian_curvature) | Gaussian curvature K = det S |
| [`geodesic_equations`](equations.md#geodesic_equations) | The equations q_k'' + sum Gamma^k_ij q_i' q_j' = 0 for the coordinates of a geodesic in an affine parameter, from [`christoffel`](surfaces.md#christoffel) |
| [`geodesic_problem`](equations.md#geodesic_problem) | The initial value problem for the geodesic through the point with the coordinates `u0` and `v0` whose initial velocity is `w[1]*X_u + w[2]*X_v` |
| [`GeodesicEquations`](equations.md#geodesicequations-type) (type) | The geodesic equations of a patch, as [`geodesic_equations`](equations.md#geodesic_equations) returns them |
| [`initial_value_problem`](equations.md#initial_value_problem) | The system `s` with a value for the independent variable and for every unknown |
| [`InitialValueProblem`](equations.md#initialvalueproblem-type) (type) | A first-order system with exact initial values |
| [`Interval`](expressions.md#interval-type) (type) | Interval with exact end points |
| [`InverseValue`](curves.md#inversevalue-type) (type) | Parameter value that belongs to an arc length, from [`parameter_at`](curves.md#parameter_at) |
| [`isometric`](surfaces.md#isometric) | True if the two patches have the same parameters in the same order and the same first fundamental form is proved |
| [`length_bounds`](curves.md#length_bounds) | Rigorous lower and upper bounds for an [`ArcValue`](curves.md#arcvalue-type) without free constants, as `BigFloat`s rounded outward |
| [`LimitError`](expressions.md#limiterror-type) (type) | Error for a calculation that exceeds a size limit or that the polynomial library cannot finish |
| [`mean_curvature`](surfaces.md#mean_curvature) | Mean curvature H = trace(S)/2 = (k1 + k2)/2 |
| [`mean_curvature_vector`](surfaces.md#mean_curvature_vector) | The vector H N in space |
| [`metric`](surfaces.md#metric) | First fundamental form g = [E F; F G] in the ordered basis X_u, X_v |
| [`normal_curvature`](surfaces.md#normal_curvature) | Normal curvature w'hw / w'gw in the direction of the coordinate velocity `w` |
| [`num`](expressions.md#num) | `num(2)` and `num(1//3)` are exact numbers as expressions |
| [`numerical_solution`](trajectories.md#numerical_solution) | Integrate an initial value problem numerically from its start to `to` |
| [`NumericalSolution`](trajectories.md#numericalsolution-type) (type) | Result of [`numerical_solution`](trajectories.md#numerical_solution) |
| [`open_interval`](expressions.md#open_interval) | The interval from `a` to `b` without its ends |
| [`parameter`](curves.md#parameter) | Name of the parameter |
| [`parameter_at`](curves.md#parameter_at) | The parameter t with s(t) = `s1` |
| [`ParameterChange`](curves.md#parameterchange-type) (type) | Result of a change of parameter |
| [`parameters`](surfaces.md#parameters) | Names of the two parameters, in order |
| [`parse_expression`](expressions.md#parse_expression) | Read one expression in the portable grammar, for example `"a*cos(2*t)/3 + pi"` |
| [`parse_relation`](expressions.md#parse_relation) | Read two expressions with one of the signs <, <=, >, >= or != between them, for example `"a > 0"` |
| [`ParseError`](expressions.md#parseerror-type) (type) | Error for text that [`parse_expression`](expressions.md#parse_expression) or [`parse_relation`](expressions.md#parse_relation) cannot read |
| [`partial_derivative`](surfaces.md#partial_derivative) | First or second partial derivative of the patch as a vector in space |
| [`patch_layer`](figures.md#patch_layer) | The part of a patch that is known to exist, for a figure |
| [`path_layer`](figures.md#path_layer) | A sampled curve or trajectory for a figure, or the graph of the scalar `name` over the parameter |
| [`PI`](expressions.md#pi-constant) (constant) | The number pi as an expression |
| [`plane_figure`](figures.md#plane_figure) | A figure in the plane, for plane curves, graphs over the parameter, maps of the parameter domain and developed patches |
| [`point_layer`](figures.md#point_layer) | Single samples as dots |
| [`PointResult`](results.md#pointresult-type) (type) | Exact value at a point, or the reason there is none |
| [`principal_curvatures`](surfaces.md#principal_curvatures) | Principal curvatures k1 >= k2 of a patch, the eigenvalues of the shape operator S = -dN, with their eigenspaces |
| [`principal_normal`](curves.md#principal_normal) | Principal normal N, the direction of dT/ds |
| [`PrincipalCurvatures`](surfaces.md#principalcurvatures-type) (type) | Principal curvatures of a patch, ordered `k1 >= k2`, with the eigenspaces of the shape operator |
| [`PrincipalPoint`](surfaces.md#principalpoint-type) (type) | Principal curvatures at one point |
| [`PrincipalSpace`](surfaces.md#principalspace-type) (type) | An eigenspace of the shape operator |
| [`ProblemError`](expressions.md#problemerror-type) (type) | Error for a statement that is not admissible, for example with an undeclared name or a floating-point number |
| [`Quantity`](results.md#quantity-type) (type) | A scalar result |
| [`rank_at`](surfaces.md#rank_at) | Exact rank of the two first derivatives at a point |
| [`RankReport`](surfaces.md#rankreport-type) (type) | Rank of a patch at a point |
| [`rates`](equations.md#rates) | The right sides of the equations as expressions, in the order of the unknowns |
| [`real_line`](expressions.md#real_line) | The interval from minus infinity to infinity |
| [`reflect`](curves.md#reflect) | Image under the ambient reflection that negates coordinate `axis` |
| [`Relation`](expressions.md#relation-type) (type) | A relation between two expressions, such as `Relation(a, :>, 0)` |
| [`reparametrize`](curves.md#reparametrize) | The curve x(f(u)) for the change of parameter t = f(u) on `interval` |
| [`Residual`](equations.md#residual-type) (type) | One residual of a [`SolutionCheck`](equations.md#solutioncheck-type): the left side minus the right side after the substitution |
| [`restrict`](curves.md#restrict) | The same curve on a smaller interval |
| [`reverse_normal`](surfaces.md#reverse_normal) | The same patch with the opposite unit normal |
| [`reverse_orientation`](curves.md#reverse_orientation) | The curve traversed backwards, x(-u) on the reflected interval |
| [`sample`](results.md#sample) | Floating-point values of a scalar result at exact points, with a status for each |
| [`sample_grid`](figures.md#sample_grid) | Checked samples for a figure, as a [`SampleGrid`](figures.md#samplegrid-type) |
| [`SampledQuantity`](figures.md#sampledquantity-type) (type) | A quantity on the nodes of a [`SampleGrid`](figures.md#samplegrid-type) |
| [`SampleGrid`](figures.md#samplegrid-type) (type) | Checked samples of a curve, a surface patch or a trajectory |
| [`save_figure`](figures.md#save_figure) | Draw the figure into a file and return its path |
| [`second_form`](surfaces.md#second_form) | Second fundamental form h_ij = N . X_ij in the ordered basis X_u, X_v |
| [`shape_operator`](surfaces.md#shape_operator) | Shape operator S = -dN |
| [`show_figure`](figures.md#show_figure) | Open the figure in a window of GLMakie and return its screen |
| [`side_by_side`](figures.md#side_by_side) | One figure with the panels of the given ones in a row |
| [`SolutionBranch`](equations.md#solutionbranch-type) (type) | One case of an [`ExactSolution`](equations.md#exactsolution-type) |
| [`SolutionCheck`](equations.md#solutioncheck-type) (type) | Result of [`check_solution`](equations.md#check_solution) |
| [`SolverReport`](trajectories.md#solverreport-type) (type) | What a numerical solution was computed with |
| [`space_figure`](figures.md#space_figure) | A figure in space |
| [`specialize`](curves.md#specialize) | The curve with constants replaced by exact values |
| [`speed`](curves.md#speed) | Speed \|x'\| with respect to the given parameter |
| [`squared_speed`](equations.md#squared_speed) | The expression E du^2 + 2 F du dv + G dv^2 in the names of the first-order system |
| [`Surface`](surfaces.md#surface-type) (type) | An ordered surface patch X(u, v) in Euclidean three-space with its domain, its hypotheses and a choice of unit normal |
| [`surface`](surfaces.md#surface) | Surface patch with three coordinates, written with `var`, `num` and `PI` |
| [`surface_identities`](surfaces.md#surface_identities) | Check the local calculation by exact algebra: the length and the right angles of the normal, S = -dN by differentiating the normal, g S = h, det S = K, trace S = 2H, the quadratic equation of the principal curvatures and K from the metric alone |
| [`surface_report`](surfaces.md#surface_report) | The derivatives, both fundamental forms, the normal, the shape operator, all curvatures and the Christoffel symbols in one printable object |
| [`SurfaceReport`](surfaces.md#surfacereport-type) (type) | Every step of the local calculation for a patch |
| [`tangent`](curves.md#tangent) | Unit tangent T = x'/\|x'\| where the speed is nonzero |
| [`tangent_plane`](surfaces.md#tangent_plane) | Tangent plane X + span(X_u, X_v), as a [`TangentPlane`](surfaces.md#tangentplane-type) |
| [`TangentPlane`](surfaces.md#tangentplane-type) (type) | The tangent plane at the points of a patch: the point X, the basis X_u, X_v and the unit normal N |
| [`text`](expressions.md#text) | Printed form of an expression, a relation, an interval or a condition |
| [`third_derivative`](curves.md#third_derivative) | Third derivative with respect to the given parameter |
| [`torsion`](curves.md#torsion) | Torsion where the speed and the curvature are nonzero |
| [`TrajectoryComparison`](trajectories.md#trajectorycomparison-type) (type) | Result of [`compare_along`](trajectories.md#compare_along) |
| [`TrajectoryPoint`](trajectories.md#trajectorypoint-type) (type) | A state `state` at the number `t`, with the unknowns in their order |
| [`TrajectorySample`](trajectories.md#trajectorysample-type) (type) | The state at a requested time |
| [`UndefinedExpression`](expressions.md#undefinedexpression-type) (type) | An expression that is undefined for every value of its variables |
| [`unit_normal`](surfaces.md#unit_normal) | Unit normal X_u x X_v / \|X_u x X_v\|, or its opposite for a patch with the reversed normal |
| [`unknowns`](equations.md#unknowns) | Names of the unknown functions of a system, a problem or a numerical solution, in order |
| [`var`](expressions.md#var) | `var(:t)` is the name `t` as an expression |
| [`VectorQuantity`](results.md#vectorquantity-type) (type) | A vector-valued result |
| [`VectorResult`](results.md#vectorresult-type) (type) | Exact vector at an exact point, or the reason there is none |
| [`velocity`](curves.md#velocity) | First derivative of the coordinates |
<!-- end -->
