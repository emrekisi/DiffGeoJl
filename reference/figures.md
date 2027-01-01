# Samples and figures

A figure starts from samples at exact parameter values. They need no graphics package, and neither does the description of a figure with its layers, legend and limits. Only [`save_figure`](#save_figure), [`show_figure`](#show_figure) and [`draw_figure`](#draw_figure) need GLMakie or CairoMakie. [Installation](../INSTALL.md#optional-packages) says which versions are supported.

| Function | Result | Needs |
|---|---|---|
| [`sample_grid`](#sample_grid) | Checked samples of a curve, a patch or a trajectory as a [`SampleGrid`](#samplegrid-type). `g[:K]` is one [`SampledQuantity`](#sampledquantity-type). | |
| [`bounds`](#bounds) | The least and the greatest sample | |
| [`patch_layer`](#patch_layer), [`path_layer`](#path_layer), [`arrow_layer`](#arrow_layer), [`frame_layers`](#frame_layers), [`point_layer`](#point_layer) | The parts of a figure | |
| [`ColorScale`](#colorscale-type), [`color_at`](#color_at) | The colours of a scalar | |
| [`space_figure`](#space_figure), [`plane_figure`](#plane_figure), [`side_by_side`](#side_by_side) | A [`FigureDescription`](#figuredescription-type) | |
| [`figure_record`](#figure_record) | Everything that determines the figure, as a dictionary | |
| [`save_figure`](#save_figure) | A file with its record | GLMakie for figures in space, CairoMakie for SVG and PDF, either one for a plane figure as PNG |
| [`show_figure`](#show_figure) | A window | GLMakie |
| [`draw_figure`](#draw_figure) | The `Makie.Figure` for your own changes | one of them |

## Statuses of samples

| Where | Status | Meaning |
|---|---|---|
| Node | `:valid` | Every condition holds, and the value is a finite number. |
| | `:outside_domain`, `:undefined`, `:not_established`, `:undecided` | As for the [value at a point](results.md#pointresult-type) |
| | `:numerically_unresolved` | The value exists but cannot be given in `Float64`. |
| Edge or cell | `:connected` | The quantity is proved to exist on the whole closed edge or cell. |
| | `:excluded` | A condition is proved to fail somewhere on it. |
| | `:unresolved` | Neither is proved. |
| End of a range | `:closed`, `:open`, `:cut` | It belongs to the domain, it does not, or the domain goes on. |

Lines and surfaces are drawn across `:connected` edges and cells only.

## Examples

The bowl $z=u^2+v^2$ on a square. Its Gaussian curvature is greatest at the vertex.

```julia-repl
julia> using DiffGeoJl

julia> t, u, v = var(:t), var(:u), var(:v);

julia> bowl = surface([u, v, u^2 + v^2], :u => real_line(), :v => real_line());

julia> g = sample_grid(bowl, :u => closed_interval(-1, 1), :v => closed_interval(-1, 1),
                       :K => gaussian_curvature(bowl), :N => unit_normal(bowl); nodes=(21, 21))
Samples of Surface patch (u, v, u^2 + v^2), u in (-inf, inf), v in (-inf, inf), N along X_u x X_v
    u: 21 nodes from -1 to 1
    v: 21 nodes from -1 to 1
    X: 441 of 441 nodes valid, 400 of 400 cells connected, within [-1, 1] x [-1, 1] x [0, 2]
    K: 441 of 441 nodes valid, 400 of 400 cells connected, from 0.0493827 to 4
    N: 441 of 441 nodes valid, 400 of 400 cells connected, within [-0.894427, 0.894427] x [-0.894427, 0.894427] x [0.333333, 1]

julia> f = space_figure(patch_layer(g; color=:K), arrow_layer(g, :N; every=5); title="Bowl")
Figure "Bowl", 900 x 680
    space, axes x [-1.08, 1.08], y [-1.08, 1.08], z [-0.08, 2.08], equal units, azimuth -60, elevation 25
        patch: 400 of 400 cells drawn, Gaussian curvature K, sequential scale on [0.0493827, 4], samples in [0.0493827, 4]
        16 arrows: unit normal N along X_u x X_v, drawn at 1/5 of the true length

julia> color_at(ColorScale(g[:K]), 4)
"#a41f25"
```

The line $(t,(3t-1)/(3t-1))$ has a hole at $t=1/3$. No node meets it, and the line still breaks there.

```julia-repl
julia> h = sample_grid(curve([t, (3t - 1)/(3t - 1)], :t => closed_interval(0, 1)); nodes=11);

julia> h[:X].links[3:5]
3-element Vector{Symbol}:
 :connected
 :excluded
 :connected

julia> plane_figure(path_layer(h); title="A hole")
Figure "A hole", 760 x 560
    plane, axes x [-0.04, 1.04], y [0.85, 1.15], equal units
        path: 9 of 10 edges drawn, marks: 2 closed_end, 2 excluded
```

With a graphics package loaded the same descriptions become files.

```julia
import GLMakie, CairoMakie             # `import`, because both export a name `surface`
save_figure("bowl.png", f)
save_figure("hole.svg", plane_figure(path_layer(h)))
```

The [guide to figures](../M4.md) explains the marks, the colours and the axes.

## Samples

<!-- doc: sample_grid -->
### `sample_grid`

```julia
sample_grid(c::Curve, what...; nodes=201, inset=1//200, constants=())
sample_grid(s::Surface, what...; nodes=(41, 41), inset=1//200, constants=())
sample_grid(r::NumericalSolution, place, what...)
```

Checked samples for a figure, as a [`SampleGrid`](#samplegrid-type). They need no graphics package.

`what` lists ranges and quantities as pairs. `:u => closed_interval(-1, 1)` samples the
parameter `u` on this range only, which is necessary if its interval is unbounded.
`:K => gaussian_curvature(s)` samples a result of the same curve or patch under the name `:K`.
An expression or a list of expressions in the parameters is accepted, too. A
[`FrenetFrame`](curves.md#frenetframe-type) without a name adds `:T`, `:N`, `:B`, `:speed`, `:curvature` and
`:torsion`. The position is always there and has the name `:X`.

- `nodes` is the number of equally spaced nodes for each parameter, or a list of exact values.
- An end that does not belong to the interval is not sampled. The last node keeps the distance
  `inset` from it, as a fraction of the length of the range.
- `constants` gives every constant an exact value, for example `(:R => 2,)`. The symbolic
  statement stays as it is.

Every quantity has its own status at each node, and its own state on each edge or cell between
them. Neighbours are `:connected` only if the quantity is proved to exist on everything
between them, so a hole that no node meets still breaks the line or removes the cell.

For a numerical solution the nodes are the valid states after its steps. `place` is a patch
whose parameters are unknowns of the system, or a list of two or three expressions in the
variables. The velocity of the image is sampled as `:V`. Requested times without a state
stay in the list with their status. Two states are joined if the place is proved to be
defined on the whole box between them. The motion between two steps is not known.
<!-- end -->

<!-- doc: SampleGrid -->
### `SampleGrid` (type)

Checked samples of a curve, a surface patch or a trajectory. [`sample_grid`](#sample_grid) builds them.

`g[:X]` is the position and `g[:K]` the quantity that was sampled under the name `:K`, each as
a [`SampledQuantity`](#sampledquantity-type) with its own statuses, links and values. `keys(g)` lists the names.

- `source` is the curve, the patch or the numerical solution with its symbolic statement, and
  `constants` holds the values that were put in for the samples.
- `nodes` holds the exact parameter values, one list for each parameter, and `numbers` the same
  in Float64. For a trajectory they are the times.
- `ends` says for each parameter how the samples end below and above. `:closed` is an end of the
  declared interval that belongs to it. `:open` is one that does not, and the last node keeps a
  distance from it. `:cut` means that the declared interval goes on.
- `place` is the patch or the list of coordinates in which a trajectory is shown.

Fields: `source`, `place`, `constants`, `parameters`, `nodes`, `numbers`, `ends`, `quantities`
<!-- end -->

<!-- doc: SampledQuantity -->
### `SampledQuantity` (type)

A quantity on the nodes of a [`SampleGrid`](#samplegrid-type).

- `status` holds one entry for each node. It is `:valid`, `:outside_domain`, `:undefined`,
  `:not_established`, `:undecided` or `:numerically_unresolved`. A trajectory adds `:at_exit`,
  `:unresolved` and `:not_reached`, as in a [`TrajectorySample`](trajectories.md#trajectorysample-type).
- `values` holds a number or a tuple of numbers, and `missing` where the status gives none.
- `links` describes each edge between two neighbouring nodes, or each cell between four of
  them. It is `:connected` if the quantity is proved to exist on the whole closed edge or cell,
  `:excluded` if one of its conditions is proved to fail at a point there and `:unresolved`
  otherwise.
- `reasons` and `link_reasons` explain every other status than `:valid` and `:connected`.
- `formula`, `conditions` and `convention` describe the calculation behind the values, with the
  constants as symbols. `constant` is the exact value at all nodes if the formula contains no
  parameter, and nothing otherwise.

Fields: `name`, `title`, `formula`, `conditions`, `convention`, `constant`, `status`, `values`, `links`, `reasons`, `link_reasons`
<!-- end -->

<!-- doc: bounds -->
### `bounds`

```julia
bounds(q::SampledQuantity)
bounds(g::SampleGrid, name)
```

The least and the greatest value among the valid samples of a quantity, or one such pair for
each coordinate. The result is nothing if no sample is valid. Between the nodes the quantity
can be smaller or greater.
<!-- end -->

## Layers and colours

<!-- doc: patch_layer -->
### `patch_layer`

```julia
patch_layer(g::SampleGrid; color=nothing, range=nothing, lines=nothing, over=:position, label="")
```

The part of a patch that is known to exist, for a figure. A cell is drawn only if the position
is `:connected` on it.

- `color` is the name of a sampled scalar such as `:K`, or a colour such as `"#dfe6ee"`. A cell on
  which the scalar is not known stays grey. See [`ColorScale`](#colorscale-type) for the colours. `range`
  replaces the range of the samples. In space the colour is interpolated between the corners of
  a cell. In the plane a cell has the colour of the mean value at its corners.
- `lines=(4, 8)` draws every fourth line u = const and every eighth line v = const, and
  `lines=false` none. The default gives about ten of each.
- `over=:parameters` draws a map of the parameter domain in place of the surface. Neighbouring
  nodes must then differ as numbers of type Float64, which 10^17 and 10^17 + 1 do not.
<!-- end -->

<!-- doc: path_layer -->
### `path_layer`

```julia
path_layer(g::SampleGrid; color="#257de0", range=nothing, marks=true, width=2.5, label="")
path_layer(g::SampleGrid, name; ...)
```

A sampled curve or trajectory for a figure, or the graph of the scalar `name` over the parameter.
Two samples are joined only if the quantity is `:connected` between them. For a graph, neighbouring
nodes must differ as numbers of type Float64, which 10^17 and 10^17 + 1 do not.

Symbols mark the ends, the exit from a chart and both sides of every gap, unless `marks` is
false. `color` is the name of a sampled scalar or a colour, as for [`patch_layer`](#patch_layer).
<!-- end -->

<!-- doc: arrow_layer -->
### `arrow_layer`

```julia
arrow_layer(g::SampleGrid, name; at=nothing, every=nothing, scale=nothing, color="#191919", label="")
```

The sampled vectors `name` as arrows that start at their points.

- `at` lists nodes by exact parameter values, such as `[0, PI]` for a curve or a trajectory and
  `[(PI/2, PI)]` for a patch. `every` takes every `k`th node. On a patch it can be a pair of steps.
- `scale` is the drawn length divided by the true one, the same for all arrows. Without it the
  longest arrow gets about a sixth of the size of the object. The legend states the scale.

A node where the position or the vector does not exist gets no arrow.
<!-- end -->

<!-- doc: frame_layers -->
### `frame_layers`

```julia
frame_layers(g::SampleGrid, names=(:T, :N, :B); at, every, scale)
```

One [`arrow_layer`](#arrow_layer) for each vector of a moving frame, in blue, orange and green, with the
same nodes and the same scale. A vector is left out where it does not exist, and the others stay.
<!-- end -->

<!-- doc: point_layer -->
### `point_layer`

```julia
point_layer(g::SampleGrid; at=nothing, every=nothing, names=String[], offset=(10, 7), color="#191919", label="")
```

Single samples as dots. `at` and `every` select nodes as for [`arrow_layer`](#arrow_layer), and `names`
gives a short text for each of them. `offset` moves it to the right and upwards, by one pair for
all names or by a list with one pair for each. Equal parameter values on a surface and on its
development show which points correspond.
<!-- end -->

<!-- doc: ColorScale -->
### `ColorScale` (type)

```julia
ColorScale(q::SampledQuantity, range=nothing)
```

The colours of a scalar quantity. The sign selects the hue. Negative values are blue, positive
ones are red and zero is light grey. The colour gets darker away from zero. `range` replaces the
range of the samples.

- `kind` is `:constant` if the formula has a single value, given exactly in `constant`. It is
  `:uniform` if the samples differ by no more than a relative 1e-6, `:diverging` if both signs
  occur and `:sequential` otherwise.
- `range` belongs to the first and the last entry of `colors`, which are equally spaced.
  [`color_at`](#color_at) gives the colour of a number.
- `samples` holds the least and the greatest valid sample. `clipped` counts the samples below and
  above a range that was chosen by hand. They get the colour of the nearer end.

Fields: `quantity`, `label`, `kind`, `range`, `colors`, `constant`, `samples`, `clipped`
<!-- end -->

<!-- doc: color_at -->
### `color_at`

```julia
color_at(s::ColorScale, x)
```

The colour of the number `x` on the scale as text of the form `#rrggbb`.
<!-- end -->

## Figures

<!-- doc: space_figure -->
### `space_figure`

```julia
space_figure(layers...; title="", note="", size=(900, 680), camera=(-60, 25), perspective=0,
             labels=("`x`", "`y`", "`z`"))
```

A figure in space. One unit has the same length on all three axes. `camera` gives the azimuth and
the elevation of the viewer in degrees. The azimuth is counted from the x axis towards the y
axis. The viewer is so far away that equal lengths in front and at the back differ by less than
one percent in the image, unless `perspective`, a number up to 1, is positive.

An axis far from zero shows the differences to a round number, and one with very small or large
numbers is divided by a power of ten. Its name says so, for example `x - 10^6`. A figure that
numbers of type Float64 cannot resolve is refused.

Backticks in a title, a label or a note enclose formulas in the notation of this package.
<!-- end -->

<!-- doc: plane_figure -->
### `plane_figure`

```julia
plane_figure(layers...; title="", note="", size=(760, 560), labels=nothing, equal=nothing)
```

A figure in the plane, for plane curves, graphs over the parameter, maps of the parameter domain
and developed patches. Positions are drawn with equal units on both axes. Every position must
have the third coordinate 0. Graphs have different units, so `equal` is false for them.
<!-- end -->

<!-- doc: side_by_side -->
### `side_by_side`

```julia
side_by_side(figures...; title="", note="", size=nothing, same_limits=false)
```

One figure with the panels of the given ones in a row. Their titles become the titles of the
panels. With `same_limits` all panels get the same axes, so that equal objects have equal size.
<!-- end -->

<!-- doc: FigureDescription -->
### `FigureDescription` (type)

A figure as data, made by [`space_figure`](#space_figure), [`plane_figure`](#plane_figure) and
[`side_by_side`](#side_by_side). It holds the checked samples, the limits, the camera, the legend and the
caption. [`save_figure`](#save_figure) and [`show_figure`](#show_figure) draw it, and [`figure_record`](#figure_record)
returns everything that is needed to repeat it.

Fields: `title`, `note`, `panels`, `size`
<!-- end -->

<!-- doc: figure_record -->
### `figure_record`

```julia
figure_record(f::FigureDescription)
```

Everything that determines a figure, as a dictionary that can be written to a TOML file:

- each statement with its constants, the exact nodes, and for a trajectory the equations, the
  solver, its settings and the computed states
- for each quantity its formula, conditions, convention and bounds, the status of every node and
  the state of every edge or cell as rows of letters, with a key and the reasons
- panels with their limits, axes and camera, layers with colours, ranges, arrow scales, gaps and
  marks, the legend and the caption
- the versions of Julia and of the symbolic packages

[`save_figure`](#save_figure) writes the record beside the image and adds the settings of the image.
<!-- end -->

## Drawing

<!-- doc: save_figure -->
### `save_figure`

```julia
save_figure(path, f::FigureDescription; scale=3, record=true)
```

Draw the figure into a file and return its path. The end of the name selects the format.

- `.png` works for every figure. A figure in space is drawn by GLMakie, whose depth test hides
  what lies behind a surface. `scale` is the number of pixels for each unit of the size, so the
  size (900, 680) gives 2700 x 2040 pixels.
- `.svg` and `.pdf` are for plane figures only and need CairoMakie. It draws one object over the
  other without a depth test, so a figure in space is refused. One unit is 3/4 of a point.

No window appears. Unless `record` is false, the [`figure_record`](#figure_record) is written beside the
image, under the same name followed by `.toml`.
<!-- end -->

<!-- doc: show_figure -->
### `show_figure`

```julia
show_figure(f::FigureDescription)
```

Open the figure in a window of GLMakie and return its screen. The mouse turns and enlarges a view
in space. Pointing at a cell or an edge shows the values of the sample at one of its corners. If
a curve carries arrows, a slider moves them from one valid sample to the next. Nothing is
interpolated. GLMakie becomes the active backend of Makie.

In a script, `wait(show_figure(f))` keeps the window open until it is closed.
<!-- end -->

<!-- doc: draw_figure -->
### `draw_figure`

```julia
draw_figure(f::FigureDescription)
```

The figure as a `Makie.Figure`, for changes that this package does not offer. It needs GLMakie or
CairoMakie. A figure that was changed by hand has no record of the change. Its axes hold the numbers
that they show. If an axis is named `x - 10^6`, for example, these are the differences to 10^6.
<!-- end -->
