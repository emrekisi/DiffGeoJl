# Figures described by data. Nothing in this file draws.
#
# A figure consists of panels, and a panel of layers. A layer lists the points, edges and cells
# to be drawn. All of them come from checked samples. The legend, the caption, the limits of the
# axes and the colours are fixed here as well, so they can be tested without a display. A package
# extension turns the description into an image and adds no geometry of its own.

const Point = NTuple{3,Float64}

# ---- colours ----
const INK, GREY_INK = "#191919", "#666666"
const SERIES = ("#257de0", "#f47230", "#00b894")            # T, N, B and other sets of vectors
const PLAIN, NO_VALUE = "#dfe6ee", "#a9a9a9"                # a patch without a scalar, a cell where the scalar is not known
# Two ramps of equal lightness, from light to dark. The sign of a value selects the ramp.
const NEGATIVE = ["#cce3fd", "#b6d5f8", "#9dc8f7", "#84b9f3", "#6aabf1", "#519ced", "#338ced", "#257de0", "#2370cd", "#1b64be", "#1757ac"]
const POSITIVE = ["#ffd5d1", "#fac2bc", "#f9ada6", "#f49790", "#f1827b", "#ea6b66", "#e74f4e", "#d83e3f", "#c53537", "#b6292e", "#a41f25"]
const NEUTRAL = "#efefef"

is_color(s) = occursin(r"^#[0-9a-fA-F]{6}$", s)
rgb(s::AbstractString) = ntuple(k -> parse(Int, s[2k:2k+1]; base=16), 3)
"The color at `x` in [0, 1] between equally spaced colors."
function between(colors, x)
    y = clamp(x, 0, 1) * (length(colors) - 1); k = min(floor(Int, y), length(colors) - 2); w = y - k
    "#" * join(string(round(Int, (1 - w) * a + w * b); base=16, pad=2) for (a, b) in zip(rgb(colors[k+1]), rgb(colors[k+2])))
end

"""
    ColorScale(q::SampledQuantity, range=nothing)

The colours of a scalar quantity. The sign selects the hue. Negative values are blue, positive
ones are red and zero is light grey. The colour gets darker away from zero. `range` replaces the
range of the samples.

- `kind` is `:constant` if the formula has a single value, given exactly in `constant`. It is
  `:uniform` if the samples differ by no more than a relative 1e-6, `:diverging` if both signs
  occur and `:sequential` otherwise.
- `range` belongs to the first and the last entry of `colors`, which are equally spaced.
  [`color_at`](@ref) gives the colour of a number.
- `samples` holds the least and the greatest valid sample. `clipped` counts the samples below and
  above a range that was chosen by hand. They get the colour of the nearer end.
"""
struct ColorScale
    quantity::Symbol
    label::String
    kind::Symbol
    range::NTuple{2,Float64}
    colors::Vector{String}
    constant::String
    samples::NTuple{2,Float64}
    clipped::NTuple{2,Int}
end
"Do the samples agree to about six digits?"
uniform((lo, hi)) = hi - lo <= 1e-6 * max(abs(lo), abs(hi))
function ColorScale(q::SampledQuantity, range=nothing)
    xs = collect(skipmissing(q.values))
    isempty(xs) && throw(ProblemError("the quantity :$(q.name) has no valid sample to colour"))
    first(xs) isa Tuple && throw(ProblemError("colours show a scalar quantity, and :$(q.name) is a vector"))
    samples = extrema(xs); label = quantity_label(q); constant = something(q.constant, "")
    if range === nothing && (q.constant !== nothing || uniform(samples))
        x = samples[1]; color = iszero(x) ? NEUTRAL : between(x < 0 ? NEGATIVE : POSITIVE, 0.2)
        return ColorScale(q.name, label, q.constant === nothing ? :uniform : :constant, samples, [color], constant, samples, (0, 0))
    end
    lo, hi = range === nothing ? samples : length(range) == 2 ? map(x -> x isa AbstractFloat ? Float64(x) : rounded(Float64, Ex(x)), Tuple(range)) : (NaN, NaN)
    lo < hi && isfinite(hi - lo) || throw(ProblemError("a range of colours needs two increasing numbers with a finite difference"))
    m = max(abs(lo), abs(hi)); near = lo <= 0 <= hi ? 0.0 : min(abs(lo), abs(hi))
    colors = map(Base.range(lo, hi; length=65)) do x
        arm = x < 0 ? NEGATIVE : POSITIVE
        between(iszero(near) ? [NEUTRAL; arm] : arm, (abs(x) - near) / (m - near))
    end
    ColorScale(q.name, label, lo < 0 < hi ? :diverging : :sequential, (lo, hi), colors, constant, samples, (count(<(lo), xs), count(>(hi), xs)))
end
"The place of `x` in the range of the colours, from 0 to 1."
on_scale(s::ColorScale, x) = (x - s.range[1]) / (s.range[2] - s.range[1])
"""
    color_at(s::ColorScale, x)

The colour of the number `x` on the scale as text of the form `#rrggbb`.
"""
color_at(s::ColorScale, x::Real) = length(s.colors) == 1 ? s.colors[1] : between(s.colors, on_scale(s, x))
function Base.show(io::IO, s::ColorScale)
    print(io, plain(s.label), s.kind === :constant ? " = $(s.constant) (constant)" : s.kind === :uniform ? " = $(short_number(s.samples[1])) (samples agree to 6 digits)" :
        ", $(s.kind) scale on $(range_text(s.range)), samples in $(range_text(s.samples))")
    sum(s.clipped) == 0 || print(io, ", ", s.clipped[1], " samples below and ", s.clipped[2], " above it")
end

# ---- text ----
# Labels are text in which backticks enclose the notation of this package, such as `X_u x X_v`.
const GREEK = Dict("alpha" => "α", "beta" => "β", "gamma" => "γ", "delta" => "δ", "epsilon" => "ε", "theta" => "θ", "kappa" => "κ",
    "lambda" => "λ", "mu" => "μ", "rho" => "ρ", "sigma" => "σ", "tau" => "τ", "phi" => "φ", "psi" => "ψ", "omega" => "ω", "pi" => "π")
plain(s::AbstractString) = replace(s, "`" => "")
"""
The parts of a label with their style, for a renderer. `:text` is upright, `:symbol` is a
variable in italics, `:upper` and `:lower` are raised and lowered.
"""
function typeset(s::AbstractString)
    out = Tuple{String,Symbol}[]
    put(x, style) = isempty(x) ? out : !isempty(out) && out[end][2] === style ? (out[end] = (out[end][1] * x, style)) : push!(out, (x, style))
    greek(x) = get(GREEK, x, x)
    for (k, part) in enumerate(split(s, '`'))
        isodd(k) && (put(String(part), :text); continue)
        f = replace(part, r"\b1/(\d+)\*pi\b" => s"pi/\1", r"\b(\d+)/(\d+)\*pi\b" => s"\1*pi/\2", r"\b1e(-?\d+)\b" => s"10^(\1)", r"\b(\d+(?:\.\d+)?)e(-?\d+)\b" => s"\1×10^(\2)")
        f = replace(f, r"(/\d+(?:\^\d+)?)\*" => s"\1·", r"(?<=\d)\*(?=\d)" => "·", r"(?<![\^\w./])(\d+)\*(?=[A-Za-z(])" => s"\1", "*" => " ", " x " => " × ", "<=" => "≤", ">=" => "≥",
            "!=" => "≠", "->" => "→", "-" => "−", "'" => "′", r"\binf\b" => "∞", r" in (?=[(\[])" => " ∈ ")
        for m in eachmatch(r"\^\(([^()]*)\)|\^(−?\w+)|_(\w+)|([A-Za-z]+)|([^A-Za-z_^]+|.)", f)
            raised = something(m[1], m[2], "")
            isempty(raised) || (put(greek(raised), :upper); continue)
            m[3] === nothing || (put(greek(m[3]), :lower); continue)
            m[4] === nothing ? put(String(m[5]), :text) : put(greek(m[4]), m[4] != "pi" && (haskey(GREEK, m[4]) || occursin(r"^d?[A-Za-z]$", m[4])) ? :symbol : :text)
        end
    end
    out
end
"Lines of at most `width` characters. A formula stays on one line."
function wrapped(s::AbstractString, width::Int)
    lines, line = String[], ""
    shown(x) = sum(p -> length(p[1]), typeset(replace(x, '\u00a0' => ' ')); init=0)
    for word in split(replace(s, r"`[^`]*`" => x -> replace(x, ' ' => '\u00a0')), ' ')
        longer = isempty(line) ? String(word) : "$line $word"
        shown(longer) > width && !isempty(line) ? (push!(lines, line); line = String(word)) : (line = longer)
    end
    replace.(push!(lines, line), '\u00a0' => ' ')
end
"A sampled quantity in words with its sign, for example the unit normal N and its direction."
function quantity_label(q::SampledQuantity)
    name = get((; curvature="kappa", torsion="tau"), q.name, string(q.name)); title = q.title == "N" ? "unit normal" : q.title
    symbol = haskey(GREEK, name) || occursin(r"^[A-Za-z]\d*(_\w+)?$", name)
    out = title == name ? (symbol ? "`$name`" : name) : symbol ? "$title `$name`" : title
    m = match(r"N along (X_\w+ x X_\w+)( \(reversed\))?", q.convention); d = match(r"dB/ds = -?tau N", q.convention)
    m === nothing || (out *= (title == "unit normal" ? " along " : ", `N` along ") * "`$(m[1])`" * something(m[2], ""))
    d === nothing || !startswith(title, "torsion") || (out *= ", `$(d.match)`")
    out
end

# ---- layers ----
"One part of a picture. All of its points are checked samples."
abstract type Layer end
"""
A sample that marks the end of a line or the edge of a gap. `kind` is one of

- `:closed_end` for an end that belongs to the interval, `:open_end` for the last sample before
  one that does not
- `:excluded` for a sample next to a point that is proved not to belong to the domain, and
  `:unresolved` for one next to an edge or cell without a proof in either direction
- `:exit` for the last state before a trajectory leaves its domain
- `:isolated` for a valid sample without a connected edge
"""
struct Mark
    kind::Symbol
    point::Point
    text::String
end
const MARK_TEXTS = (closed_end="end of the interval", open_end="open end, not sampled", excluded="gap", unresolved="not resolved from here",
    exit="exit from the chart", isolated="single sample")
mark_text(kind, reason) = isempty(reason) || kind in (:closed_end, :open_end, :isolated) ? MARK_TEXTS[kind] : "$(MARK_TEXTS[kind]), $reason"

"The cells of a surface patch. `cells` lists the corners of each cell, counterclockwise seen from the tip of the normal."
struct PatchLayer <: Layer
    grid::SampleGrid{2}
    over::Symbol                            # :position, or :parameters for a map of the parameter domain
    points::Vector{Point}
    nodes::Vector{CartesianIndex{2}}        # the node of each point
    cells::Vector{NTuple{4,Int}}
    bare::Vector{NTuple{4,Int}}             # cells where the scalar is not known
    lines::Vector{Vector{Int}}              # parameter lines
    marks::Vector{Mark}
    values::Vector{Float64}                 # of the scalar at each point, NaN if there is none
    scale::Union{Nothing,ColorScale}
    color::String
    label::String
end
"A sampled curve, or the graph of a scalar over the parameter. `runs` lists the points that are joined."
struct PathLayer <: Layer
    grid::SampleGrid{1}
    quantity::Symbol
    points::Vector{Point}
    nodes::Vector{Int}
    runs::Vector{UnitRange{Int}}
    bare::Vector{UnitRange{Int}}
    marks::Vector{Mark}
    gaps::Vector{Tuple{Float64,Float64,Symbol}}     # intervals of the parameter that are not drawn
    values::Vector{Float64}
    scale::Union{Nothing,ColorScale}
    color::String
    width::Float64
    label::String
end
"Vectors at checked samples. The drawn length is `factor` times the true one. `omitted` counts chosen nodes without a vector."
struct ArrowLayer <: Layer
    grid::SampleGrid
    quantity::Symbol
    nodes::Vector{CartesianIndex}
    tails::Vector{Point}
    vectors::Vector{Point}
    factor::Float64
    factor_text::String
    omitted::Int
    color::String
    label::String
end
"Single samples with an optional name beside each, moved by its offset in units of the picture."
struct PointLayer <: Layer
    grid::SampleGrid
    nodes::Vector{CartesianIndex}
    points::Vector{Point}
    names::Vector{String}
    offsets::Vector{NTuple{2,Float64}}
    color::String
    label::String
end
arrow_tips(l::ArrowLayer) = Point[t .+ l.factor .* v for (t, v) in zip(l.tails, l.vectors)]
"The tails and the vectors in their drawn length. A vector that is zero has no arrow."
drawn_arrows(l::ArrowLayer) = (k = findall(v -> any(!iszero, v), l.vectors); (l.tails[k], Point[l.factor .* v for v in l.vectors[k]]))
outline(l::PatchLayer) = l.points[sort!(unique(k for c in Iterators.flatten((l.cells, l.bare)) for k in c))]
outline(l::Union{PathLayer,PointLayer}) = l.points
outline(l::ArrowLayer) = [l.tails; arrow_tips(l)]

checked_color(c) = c isa AbstractString && is_color(c) ? String(c) : throw(ProblemError("a colour has the form \"#257de0\""))
"The scalar that a layer shows by colour, or nothing, and its plain colour."
coloring(g, color, default) = color isa Symbol ? (g[color], default) : (nothing, color === nothing ? default : checked_color(color))

"""
A graph or a map puts a parameter on an axis. Its nodes must have different numbers there. Near
10^17, for example, numbers of type Float64 are 16 apart, so close exact values become equal.
"""
function check_apart(g::SampleGrid, d::Int, nodes=eachindex(g.nodes[d]))
    length(nodes) > 1 || return
    xs = g.numbers[d][nodes]; way = sign(xs[end] - xs[1])                # a trajectory can run backwards
    k = findfirst(k -> way * (xs[k+1] - xs[k]) <= 0, 1:length(xs)-1)
    k === nothing && return
    v = g.parameters[d]; a, b = (brief(text(g.nodes[d][j])) for j in nodes[k:k+1])
    throw(ProblemError("$v = $a and $v = $b are the same number of type Float64, so no axis for $v can separate them. " *
        "Use a parameter that starts near zero, for example s with $v = $a + s. The samples stay valid, and figures of the position do not need this"))
end

"""
    patch_layer(g::SampleGrid; color=nothing, range=nothing, lines=nothing, over=:position, label="")

The part of a patch that is known to exist, for a figure. A cell is drawn only if the position
is `:connected` on it.

- `color` is the name of a sampled scalar such as `:K`, or a colour such as `"#dfe6ee"`. A cell on
  which the scalar is not known stays grey. See [`ColorScale`](@ref) for the colours. `range`
  replaces the range of the samples. In space the colour is interpolated between the corners of
  a cell. In the plane a cell has the colour of the mean value at its corners.
- `lines=(4, 8)` draws every fourth line u = const and every eighth line v = const, and
  `lines=false` none. The default gives about ten of each.
- `over=:parameters` draws a map of the parameter domain in place of the surface. Neighbouring
  nodes must then differ as numbers of type Float64, which 10^17 and 10^17 + 1 do not.
"""
function patch_layer(g::SampleGrid{2}; color=nothing, range=nothing, lines=nothing, over::Symbol=:position, label::AbstractString="")
    over in (:position, :parameters) || throw(ProblemError("over must be :position or :parameters"))
    scalar, paint = coloring(g, color, PLAIN); X = g[:X]; scale = scalar === nothing ? nothing : ColorScale(scalar, range)
    over === :parameters && foreach(d -> check_apart(g, d), 1:2)
    nodes = findall(drawable, X.status); index = Dict(I => k for (k, I) in enumerate(nodes))
    points = Point[over === :position ? X.values[I] : (g.numbers[1][I[1]], g.numbers[2][I[2]], 0.0) for I in nodes]
    turned = g.source.normal !== :ordered; around(I) = (i = Tuple(I); c = (I, CartesianIndex(i .+ (1, 0)), CartesianIndex(i .+ (1, 1)), CartesianIndex(i .+ (0, 1))); turned ? c[[1, 4, 3, 2]] : c)
    corners(I) = map(J -> index[J], around(I)); there = X.links .=== :connected
    shown(I) = scalar === nothing || scalar.links[I] === :connected; found = CartesianIndices(X.links)
    marks = unique(m -> m.point, Mark[Mark(:unresolved, points[index[J]], "") for I in found if X.links[I] === :unresolved for J in around(I) if haskey(index, J)])
    PatchLayer(g, over, points, nodes, [corners(I) for I in found if there[I] && shown(I)], [corners(I) for I in found if there[I] && !shown(I)],
        parameter_lines(there, lines, (i, j) -> index[CartesianIndex(i, j)]), marks,
        Float64[scalar === nothing ? NaN : coalesce(scalar.values[I], NaN) for I in nodes], scale, paint, String(label))
end
"Lists of points along every `lines[d]`th parameter line, with a break wherever no cell beside the line is drawn."
function parameter_lines(there, lines, index)
    lines === false && return Vector{Int}[]
    m, n = size(there); steps = lines === nothing ? map(k -> max(1, round(Int, k / 10)), (m, n)) : Tuple(lines)
    length(steps) == 2 && all(>(0), steps) || throw(ProblemError("give two positive steps for lines, for example (4, 8)"))
    out = Vector{Int}[]; drawn(i, j) = 1 <= i <= m && 1 <= j <= n && there[i, j]
    for (len, step, count_, edge, node) in ((m, steps[1], n, (i, j) -> drawn(i - 1, j) || drawn(i, j), (i, j) -> index(i, j)),
                                          (n, steps[2], m, (j, i) -> drawn(i, j - 1) || drawn(i, j), (j, i) -> index(i, j)))
        for i in unique([1:step:len+1; len + 1])
            joined = [edge(i, j) for j in 1:count_]
            for r in chains([(j > 1 && joined[j-1]) || (j <= count_ && joined[j]) for j in 1:count_+1], joined); push!(out, [node(i, j) for j in r]); end
        end
    end
    out
end

"""
    path_layer(g::SampleGrid; color="#257de0", range=nothing, marks=true, width=2.5, label="")
    path_layer(g::SampleGrid, name; ...)

A sampled curve or trajectory for a figure, or the graph of the scalar `name` over the parameter.
Two samples are joined only if the quantity is `:connected` between them. For a graph, neighbouring
nodes must differ as numbers of type Float64, which 10^17 and 10^17 + 1 do not.

Symbols mark the ends, the exit from a chart and both sides of every gap, unless `marks` is
false. `color` is the name of a sampled scalar or a colour, as for [`patch_layer`](@ref).
"""
function path_layer(g::SampleGrid{1}, name::Symbol=:X; color=nothing, range=nothing, marks::Bool=true, width::Real=2.5, label::AbstractString="")
    q = g[name]; graph = name !== :X; scalar, paint = coloring(g, color, SERIES[1])
    0 < width < Inf || throw(ProblemError("the width of a line must be positive"))
    graph && eltype(q.values) !== Union{Missing,Float64} && throw(ProblemError("a graph shows a scalar quantity, and :$name is a vector"))
    nodes = findall(drawable, q.status); graph && check_apart(g, 1, nodes)
    points = Point[graph ? (g.numbers[1][k], q.values[k], 0.0) : q.values[k] for k in nodes]
    joined = q.links .=== :connected; shown = scalar === nothing ? joined : joined .& (scalar.links .=== :connected)
    pieces(edges, keep) = [r .- (first(r) - searchsortedfirst(nodes, first(r))) for r in chains(map(drawable, q.status), edges) if keep(r)]
    lost = breaks(q); point(k) = points[searchsortedfirst(nodes, k)]; found = Mark[]
    for (k, e, lower) in ((1, g.ends[1][1], true), (length(q.status), g.ends[1][2], false))
        e === :cut || !drawable(q.status[k]) || push!(found, Mark(e === :open ? :open_end : :closed_end, point(k), ""))
    end
    for k in nodes
        q.status[k] === :at_exit ? push!(found, Mark(:exit, point(k), exit_text(g))) :
            all(j -> !(1 <= j <= length(joined)) || !joined[j], (k - 1, k)) && push!(found, Mark(:isolated, point(k), ""))
    end
    for b in lost, k in (b.from, b.to)
        q.status[k] === :valid && push!(found, Mark(b.state, point(k), startswith(b.reason, "requires ") ? "requires `$(b.reason[10:end])`" : ""))
    end
    PathLayer(g, name, points, nodes, pieces(shown, r -> scalar === nothing || length(r) > 1), scalar === nothing ? UnitRange{Int}[] : pieces(joined .& .!shown, r -> length(r) > 1),
        marks ? found : Mark[], [(g.numbers[1][b.from], g.numbers[1][b.to], b.state) for b in lost],
        Float64[scalar === nothing ? NaN : coalesce(scalar.values[k], NaN) for k in nodes], scalar === nothing ? nothing : ColorScale(scalar, range), paint, width, String(label))
end
exit_text(g) = g.source isa NumericalSolution && g.source.event !== nothing ? "requires `$(g.source.event.restriction)`" : ""

"""
The nodes that were asked for by exact values, by a step, or by neither. In the last case there
are at most `most` along each parameter. Steps on a patch begin half a step inside.
"""
function chosen(g::SampleGrid{N}, at, every, most::Int) where {N}
    sizes = length.(g.nodes)
    if at === nothing
        steps = every === nothing ? map(n -> cld(n, most), sizes) : every isa Integer ? ntuple(_ -> every, N) : Tuple(every)
        length(steps) == N && all(>(0), steps) || throw(ProblemError("every needs a positive step for each of the $N parameters"))
        first_ = N == 1 ? (1,) : map((n, k) -> min(1 + k ÷ 2, n), sizes, steps)
        return CartesianIndex{N}[CartesianIndex(x) for x in Iterators.product(ntuple(d -> first_[d]:steps[d]:sizes[d], N)...)][:]
    end
    every === nothing || throw(ProblemError("give either at or every"))
    function node(d, x)
        e = Ex(x); only_names(e, (), "a node"); near = rounded(Float64, e)
        k = findfirst(k -> isapprox(g.numbers[d][k], near; atol=1e-9, rtol=1e-9) && constant_sign(g.nodes[d][k] - e) == ZERO, 1:sizes[d])
        k === nothing ? throw(ProblemError("$(g.parameters[d]) = $(text(e)) is not a node of these samples")) : k
    end
    map(collect(Any, at)) do x
        xs = N == 1 ? (x,) : x
        xs isa Union{Tuple,AbstractVector} && length(xs) == N || throw(ProblemError("a node needs $N values, for example (0, 1)"))
        CartesianIndex(ntuple(d -> node(d, xs[d]), N))
    end
end
"The greatest number of the form 1, 2 or 5 times a power of ten that is not above `x`, exactly."
function round_factor(x)
    0 < x < Inf || throw(ProblemError("no scale is known for arrows of this length. Give one with scale"))
    k = floor(Int, log10(x)); m = x / 10.0^k; (m >= 5 ? 5 : m >= 2 ? 2 : 1) * (k >= 0 ? big(10)^k // 1 : 1 // big(10)^-k)
end
longest_side(b) = maximum(x -> x[2] - x[1], b)
"""
    arrow_layer(g::SampleGrid, name; at=nothing, every=nothing, scale=nothing, color="#191919", label="")

The sampled vectors `name` as arrows that start at their points.

- `at` lists nodes by exact parameter values, such as `[0, PI]` for a curve or a trajectory and
  `[(PI/2, PI)]` for a patch. `every` takes every `k`th node. On a patch it can be a pair of steps.
- `scale` is the drawn length divided by the true one, the same for all arrows. Without it the
  longest arrow gets about a sixth of the size of the object. The legend states the scale.

A node where the position or the vector does not exist gets no arrow.
"""
function arrow_layer(g::SampleGrid{N}, name::Symbol; at=nothing, every=nothing, scale=nothing, color=INK, label::AbstractString="") where {N}
    X, q = g[:X], g[name]; nodes = chosen(g, at, every, 8)
    eltype(q.values) === Union{Missing,Float64} && throw(ProblemError("arrows show a vector, and :$name is a scalar"))
    kept = filter(I -> drawable(X.status[I]) && drawable(q.status[I]), nodes)
    isempty(kept) && throw(ProblemError("the vector :$name exists at none of the chosen nodes" * (isempty(nodes) ? "" : ". The first one has the status $(q.status[first(nodes)])")))
    size_ = maximum(I -> hypot(q.values[I]...), kept); space = longest_side(bounds(X))
    exact = scale !== nothing ? scale : iszero(size_) || iszero(space) ? 1 : round_factor(space / 5 / size_)
    exact isa Real && !isfinite(exact) && throw(ProblemError("the scale of arrows must be positive"))
    factor = rounded(Float64, exact isa AbstractFloat ? num(Rational{BigInt}(exact)) : Ex(exact))
    factor > 0 && isfinite(factor) || throw(ProblemError("the scale of arrows must be positive"))
    words = exact isa AbstractFloat ? short_number(exact) : text(Ex(exact)); exact isa Rational && length(words) > 8 && (words = short_number(factor))
    ArrowLayer(g, name, kept, Point[X.values[I] for I in kept], Point[q.values[I] for I in kept], factor, words, length(nodes) - length(kept), checked_color(color), String(label))
end
"""
    frame_layers(g::SampleGrid, names=(:T, :N, :B); at, every, scale)

One [`arrow_layer`](@ref) for each vector of a moving frame, in blue, orange and green, with the
same nodes and the same scale. A vector is left out where it does not exist, and the others stay.
"""
function frame_layers(g::SampleGrid, names=(:T, :N, :B); at=nothing, every=nothing, scale=nothing)
    1 <= length(names) <= 3 || throw(ProblemError("a frame has at most three vectors"))
    nodes = chosen(g, at, every, 8); longest(n) = maximum(I -> drawable(g[n].status[I]) ? hypot(g[n].values[I]...) : 0.0, nodes; init=0.0)
    names = collect(Symbol, names); size_ = maximum(longest, names); space = longest_side(bounds(g))
    scale === nothing && !iszero(size_) && !iszero(space) && (scale = round_factor(space / 5 / size_))
    Layer[arrow_layer(g, n; at, every, scale, color=c) for (n, c) in zip(names, SERIES) if !iszero(longest(n))]
end
"""
    point_layer(g::SampleGrid; at=nothing, every=nothing, names=String[], offset=(10, 7), color="#191919", label="")

Single samples as dots. `at` and `every` select nodes as for [`arrow_layer`](@ref), and `names`
gives a short text for each of them. `offset` moves it to the right and upwards, by one pair for
all names or by a list with one pair for each. Equal parameter values on a surface and on its
development show which points correspond.
"""
function point_layer(g::SampleGrid; at=nothing, every=nothing, names=String[], offset=(10, 7), color=INK, label::AbstractString="")
    nodes = chosen(g, at, every, 8); X = g[:X]; kept = findall(I -> drawable(X.status[I]), nodes)
    isempty(kept) && throw(ProblemError("the position exists at none of the chosen nodes"))
    isempty(names) || length(names) == length(nodes) || throw(ProblemError("give one name for each of the $(length(nodes)) points"))
    moves = offset isa AbstractVector ? offset : fill(offset, length(nodes))
    length(moves) == length(nodes) && all(m -> length(m) == 2 && all(isfinite, m), moves) || throw(ProblemError("offset is a pair of numbers, or a list with one pair for each of the $(length(nodes)) points"))
    PointLayer(g, nodes[kept], Point[X.values[I] for I in nodes[kept]], isempty(names) ? fill("", length(kept)) : String[string(names[k]) for k in kept],
        NTuple{2,Float64}[Float64.(Tuple(moves[k])) for k in kept], checked_color(color), String(label))
end

# ---- panels and figures ----
"A set of axes with its layers. `camera` is `(azimuth, elevation)` in degrees and `perspective` lies between 0 and 1."
struct Panel
    kind::Symbol                            # :space or :plane
    layers::Vector{Layer}
    title::String
    labels::NTuple{3,String}
    limits::NTuple{3,NTuple{2,Float64}}
    equal::Bool                             # one unit has the same length on all axes
    camera::NTuple{2,Float64}
    perspective::Float64
end
"The origin and the unit of each axis. Axes with equal units have the same unit."
axis_frames(p::Panel) = map(b -> axis_frame(b, p.equal ? longest_side(p.limits) : b[2] - b[1]), p.limits)
axis_names(p::Panel) = map(axis_name, p.labels, axis_frames(p))
"""
A figure as data, made by [`space_figure`](@ref), [`plane_figure`](@ref) and
[`side_by_side`](@ref). It holds the checked samples, the limits, the camera, the legend and the
caption. [`save_figure`](@ref) and [`show_figure`](@ref) draw it, and [`figure_record`](@ref)
returns everything that is needed to repeat it.
"""
struct FigureDescription
    title::String
    note::String
    panels::Vector{Panel}
    size::NTuple{2,Int}
end
"The layers in one list. A part can be a list itself, as `frame_layers` returns it."
function flat_layers(parts)
    xs = [x for part in parts for x in (part isa Union{Tuple,AbstractVector} ? part : (part,))]
    all(x -> x isa Layer, xs) || throw(ProblemError("a figure consists of layers, for example path_layer(g) for samples g of a curve"))
    Vector{Layer}(xs)
end
function checked_names(labels, n)
    labels isa Union{Tuple,AbstractVector} && length(labels) == n && all(x -> x isa AbstractString, labels) || throw(ProblemError("give a name for each of the $n axes"))
    Tuple(String.(labels))
end
"""
Limits around all points, with a margin of 4 percent of the longest side, or of each side if the
units differ. With equal units no side is shorter than 0.3 times the longest one. With different
units, values that agree to six digits are shown as a constant, except on the first `named` axes.
Those belong to parameters.
"""
function limits_around(layers, equal::Bool, named::Int=0)
    points = reduce(vcat, outline.(layers); init=Point[])
    isempty(points) && throw(ProblemError("the figure has nothing to draw. No sample is valid, or no two of them are joined"))
    box = ntuple(d -> extrema(x -> x[d], points), 3); whole = longest_side(box)
    equal && return map(((a, b),) -> (m = iszero(whole) ? 1.0 : max(0.04 * whole, (0.3 * whole - (b - a)) / 2); (a - m, b + m)), box)
    ntuple(3) do d
        a, b = box[d]; m = a == b || d > named && uniform((a, b)) ? (iszero(a) ? 1.0 : abs(a) / 2) : 0.04 * (b - a); (a - m, b + m)
    end
end
const LEAST_STEPS = 10_000          # steps between numbers of type Float64 along an axis. Rounding moves a sample by at most half a step.
"The limits `box`, if numbers of type Float64 resolve them. Otherwise the message names the axis and a remedy."
function resolved(box, names)
    for (d, (lo, hi)) in enumerate(box)
        name = isempty(names[d]) ? "coordinate $d" : plain(names[d]); step = eps(max(abs(lo), abs(hi)))
        isfinite(hi - lo) || throw(ProblemError("the values of $name are too large for a picture. Divide them by a constant"))
        hi - lo >= LEAST_STEPS * step || throw(ProblemError("a picture cannot resolve $name between $lo and $hi, where numbers of type Float64 are $step apart. " *
            "Subtract a constant from $name, so that it starts near zero, or choose a longer range"))
    end
    box
end
"The number of type Float64 nearest to ten to the power `k`. The operator ^ can miss it by a rounding error."
power_of_ten(k) = parse(Float64, "1e$k")
"""
The origin and the unit of an axis with the limits `b`. A picture shows the numbers
`(x - origin) / unit`. The origin is 0 unless the axis is short compared with its distance from
zero. Then it is a number near the axis with as few digits as possible. The unit is 1 unless the
axis is shorter than 0.001 or longer than 100000. Then it is a power of ten. `size_` is the length
that decides about the unit.

Without this the labels of the ticks would need many digits. A graphics card, whose numbers have
32 bits, could not separate the points.
"""
function axis_frame(b, size_=b[2] - b[1])
    lo, hi = b; k = floor(Int, log10(size_)); w = hi - lo; middle_ = lo + w / 2; near(x) = abs(x - middle_) <= 10w
    origin = max(abs(lo), abs(hi)) <= 1000w ? 0.0 : first(x for x in (round(middle_; sigdigits=n) for n in 1:17) if near(x))
    (; origin, unit=-3 <= k <= 4 ? 1.0 : power_of_ten(k))
end
"The name of an axis with its origin and unit, for example `x - 10^10`. What follows a comma in `label` stays at the end."
function axis_name(label::String, (; origin, unit))
    iszero(origin) && isone(unit) && return label
    head = match(r"^(?:`[^`]*`|[^,`])*", label).match; rest = label[ncodeunits(head)+1:end]
    number(x) = (k = round(Int, log10(x)); x == power_of_ten(k) && abs(k) > 3 ? (k > 0 ? "10^$k" : "10^($k)") : isinteger(x) && x < 1e15 ? string(Int(x)) : string(x))
    isempty(head) && (head = "value"); iszero(origin) || (head = "$head `$(origin > 0 ? '-' : '+') $(number(abs(origin)))`")
    isone(unit) || (head = (iszero(origin) ? head : "($head)") * " / `$(number(unit))`")
    head * rest
end
function checked_size(size)
    length(size) == 2 && all(x -> x isa Integer && 200 <= x <= 10_000, size) || throw(ProblemError("a figure needs a width and a height between 200 and 10000 units"))
    Int.(Tuple(size))
end

"""
    space_figure(layers...; title="", note="", size=(900, 680), camera=(-60, 25), perspective=0,
                 labels=("`x`", "`y`", "`z`"))

A figure in space. One unit has the same length on all three axes. `camera` gives the azimuth and
the elevation of the viewer in degrees. The azimuth is counted from the x axis towards the y
axis. The viewer is so far away that equal lengths in front and at the back differ by less than
one percent in the image, unless `perspective`, a number up to 1, is positive.

An axis far from zero shows the differences to a round number, and one with very small or large
numbers is divided by a power of ten. Its name says so, for example `x - 10^6`. A figure that
numbers of type Float64 cannot resolve is refused.

Backticks in a title, a label or a note enclose formulas in the notation of this package.
"""
function space_figure(parts...; title::AbstractString="", note::AbstractString="", size=(900, 680), camera=(-60, 25), perspective::Real=0, labels=("`x`", "`y`", "`z`"))
    layers = flat_layers(parts)
    for l in layers
        l isa PathLayer && l.quantity !== :X && throw(ProblemError("the graph of :$(l.quantity) belongs into a plane figure"))
        l isa PatchLayer && l.over === :parameters && throw(ProblemError("a map of the parameter domain belongs into a plane figure"))
    end
    camera isa Union{Tuple,AbstractVector} && length(camera) == 2 && all(x -> x isa Real && isfinite(x), camera) && abs(camera[2]) <= 90 || throw(ProblemError("the camera needs an azimuth and an elevation between -90 and 90 degrees"))
    0 <= perspective <= 1 || throw(ProblemError("perspective lies between 0 and 1"))
    names = checked_names(labels, 3); box = resolved(limits_around(layers, true), names)
    FigureDescription(title, note, [Panel(:space, layers, "", names, box, true, Float64.(Tuple(camera)), perspective)], checked_size(size))
end
"""
    plane_figure(layers...; title="", note="", size=(760, 560), labels=nothing, equal=nothing)

A figure in the plane, for plane curves, graphs over the parameter, maps of the parameter domain
and developed patches. Positions are drawn with equal units on both axes. Every position must
have the third coordinate 0. Graphs have different units, so `equal` is false for them.
"""
function plane_figure(parts...; title::AbstractString="", note::AbstractString="", size=(760, 560), labels=nothing, equal::Union{Nothing,Bool}=nothing)
    layers = flat_layers(parts); graph(l) = l isa PathLayer && l.quantity !== :X; map_(l) = l isa PatchLayer && l.over === :parameters
    kinds = unique(map(l -> graph(l) ? "graphs" : map_(l) ? "maps of parameters" : "positions", layers))
    length(kinds) <= 1 || throw(ProblemError("one pair of axes cannot show $(join(kinds, " and ")) together"))
    all(l -> all(x -> iszero(x[3]), outline(l)), layers) || throw(ProblemError("a plane figure needs positions whose third coordinate is 0"))
    same = something(equal, kinds != ["graphs"]); names = labels === nothing ? axis_labels(layers) : (checked_names(labels, 2)..., "")
    box = resolved(limits_around(layers, same, kinds == ["graphs"] ? 1 : kinds == ["maps of parameters"] ? 2 : 0), names)
    FigureDescription(title, note, [Panel(:plane, layers, "", names, box, same, (0.0, 90.0), 0.0)], checked_size(size))
end
"Names for the axes of a plane figure: the parameter and the quantity, the parameters, or short coordinates such as 2*u."
function axis_labels(layers)
    isempty(layers) && return ("", "", "")
    l = first(layers); g = l.grid; name(v) = "`$v`"
    l isa PathLayer && l.quantity !== :X && return (name(g.parameters[1]), length(unique(x.quantity for x in layers)) == 1 ? quantity_label(g[l.quantity]) : "", "")
    l isa PatchLayer && l.over === :parameters && return (name.(g.parameters)..., "")
    xs = g.place isa Tuple ? g.place : g.source isa Surface ? Tuple(substitute(x, g.constants) for x in g.source.problem.components) : ()
    length(xs) >= 2 && all(x -> length(text(x)) <= 8, xs[1:2]) ? (name(text(xs[1])), name(text(xs[2])), "") : ("`x`", "`y`", "")
end
"""
    side_by_side(figures...; title="", note="", size=nothing, same_limits=false)

One figure with the panels of the given ones in a row. Their titles become the titles of the
panels. With `same_limits` all panels get the same axes, so that equal objects have equal size.
"""
function side_by_side(figures::FigureDescription...; title::AbstractString="", note::AbstractString="", size=nothing, same_limits::Bool=false)
    panels = Panel[Panel(p.kind, p.layers, length(f.panels) == 1 && isempty(p.title) ? f.title : p.title, p.labels, p.limits, p.equal, p.camera, p.perspective) for f in figures for p in f.panels]
    1 <= length(panels) <= 4 || throw(ProblemError("a row holds up to four panels"))
    if same_limits
        allequal(p -> p.kind, panels) || throw(ProblemError("panels in space and in the plane cannot have the same limits"))
        box = ntuple(d -> (minimum(p -> p.limits[d][1], panels), maximum(p -> p.limits[d][2], panels)), 3)
        panels = Panel[Panel(p.kind, p.layers, p.title, p.labels, resolved(box, p.labels), p.equal, p.camera, p.perspective) for p in panels]
    end
    notes = [note; [f.note for f in figures]]
    FigureDescription(title, join(filter(!isempty, notes), " "), panels, checked_size(something(size, (520 * length(panels), 640))))
end
layers_of(f::FigureDescription) = Layer[l for p in f.panels for l in p.layers]

# ---- legend and caption ----
"One line of a legend. `kind` is `:patch`, `:line`, `:arrow`, `:point` or the kind of a [`Mark`](@ref)."
struct LegendEntry
    kind::Symbol
    color::String
    text::String
end
Base.:(==)(a::LegendEntry, b::LegendEntry) = (a.kind, a.color, a.text) == (b.kind, b.color, b.text)
Base.hash(e::LegendEntry, h::UInt) = hash((e.kind, e.color, e.text), h)
scale_text(l::ArrowLayer) = l.factor == 1 ? "true length" : l.factor < 1 ? "drawn at `$(l.factor_text)` of the true length" : "drawn at `$(l.factor_text)` times the true length"
function entries(l::PatchLayer)
    s = l.scale; out = LegendEntry[]
    s !== nothing && length(s.colors) == 1 ? push!(out, LegendEntry(:patch, s.colors[1], single_value(s) * (isempty(l.label) ? "" : ", $(l.label)"))) :
        isempty(l.label) || s !== nothing || push!(out, LegendEntry(:patch, l.color, l.label))
    isempty(l.bare) || push!(out, LegendEntry(:patch, NO_VALUE, "`$(s.quantity)` is not known here"))
    out
end
"The only value of a scalar, exactly if the formula gives one."
function single_value(s::ColorScale)
    name = replace(s.label, r"(, `N` along.*)$" => ""); rest = s.label[length(name)+1:end]
    s.kind === :constant ? "$name = `$(s.constant)` (constant)$rest" : "$name = $(short_number(s.samples[1])), equal to 6 digits at all samples$rest"
end
function entries(l::PathLayer)
    s = l.scale; label = !isempty(l.label) ? l.label : l.quantity === :X ? "" : quantity_label(l.grid[l.quantity])
    out = isempty(label) || s !== nothing && length(s.colors) > 1 ? LegendEntry[] : [LegendEntry(:line, s === nothing ? l.color : s.colors[1], label)]
    s !== nothing && length(s.colors) == 1 && push!(out, LegendEntry(:line, s.colors[1], single_value(s)))
    isempty(l.bare) ? out : push!(out, LegendEntry(:line, NO_VALUE, "`$(s.quantity)` is not known here"))
end
entries(l::ArrowLayer) = [LegendEntry(:arrow, l.color, (isempty(l.label) ? quantity_label(l.grid[l.quantity]) : l.label) * ", " * scale_text(l) *
    (l.omitted == 0 ? "" : ", no value at $(some(l.omitted, "chosen node"))"))]
entries(l::PointLayer) = isempty(l.label) ? LegendEntry[] : [LegendEntry(:point, l.color, l.label)]
marks_of(l::Layer) = l isa Union{PatchLayer,PathLayer} ? l.marks : Mark[]
"The lines of the legend for some layers, without repetition: areas, lines, arrows, points, then the marks."
function legend_entries(layers)
    out = unique(e for l in layers for e in entries(l)); order = (:patch, :line, :arrow, :point)
    names = unique(quantity_label(l.grid[l.quantity]) for l in layers if l isa PathLayer && l.quantity !== :X)
    length(names) == 1 && filter!(e -> !(e.kind === :line && e.text == names[1]), out)      # a single graph is named by its axis
    sort!(out; by=e -> findfirst(==(e.kind), order))
    append!(out, unique(LegendEntry(m.kind, INK, mark_text(m.kind, m.text)) for l in layers for m in marks_of(l)))
end
legend_entries(f::FigureDescription) = legend_entries(layers_of(f))
"The scales that need a bar with numbers."
color_bars(layers) = unique(s -> (s.label, s.range), ColorScale[l.scale for l in layers if l isa Union{PatchLayer,PathLayer} && l.scale !== nothing && length(l.scale.colors) > 1])

grids_of(f::FigureDescription) = unique(objectid, SampleGrid[l.grid for l in layers_of(f)])
"What is drawn of a sampled quantity and why the rest is not, for example `199 of 200 edges are drawn`."
function amount(q::SampledQuantity{N}, name="") where {N}
    word = N == 1 ? "edges" : "cells"; n, whole = count(==(:connected), q.links), length(q.links)
    n == whole && return "$(name)all $whole $word are drawn."
    missing_ = [(s, w, count(==((s, w)), zip(q.links, q.link_reasons))) for (s, w) in unique(zip(q.links, q.link_reasons)) if s !== :connected]
    why(w) = startswith(w, "requires ") ? " because `$(w[10:end])` is required" : startswith(w, "the trajectory leaves") ? " after the exit" : ""
    "$name$n of $whole $word are drawn, " * join(("$k $(k == 1 ? "is" : "are") $s$(why(w))" for (s, w, k) in missing_[1:min(end, 3)]), "; ") * "."
end
some(n, word) = "$n $word" * (n == 1 ? "" : "s")
"The nodes of a parameter in words, with the declared interval."
function range_words(g::SampleGrid, d::Int)
    n = length(g.nodes[d]); v = g.parameters[d]; i = text(map_interval(x -> with_values(x, g.constants), g.source.problem.domain[d]))
    ends = "from `$(node_text(g, d, 1))` to `$(node_text(g, d, n))`"
    :cut in g.ends[d] ? "`$v`: $n nodes $ends, a part of `$i`." : "`$v in $i`: $n nodes $ends."
end
constants_text(g) = isempty(g.constants) ? "" : " with `" * join(("$k = $(text(g.constants[k]))" for k in sort!(collect(keys(g.constants)))), ", ") * "`"
"10^(-8) for 1.0e-8, and the number itself unless it is a power of ten."
power_text(x) = (k = round(Int, log10(x)); isapprox(x, 10.0^k; rtol=1e-12) ? "10^($k)" : string(x))
function grid_caption(g::SampleGrid, layers)
    shown = unique(l isa PathLayer ? l.quantity : :X for l in layers if l.grid === g && l isa Union{PatchLayer,PathLayer})
    parts = join([[uppercasefirst(amount(g[n], length(shown) == 1 ? "" : n === :X ? "position: " : "$(quantity_label(g[n])): ")) for n in shown]; colored(g, layers)], " ")
    if g.source isa NumericalSolution
        r = g.source; q = r.problem; d = r.diagnostics; t = parameter(r); names = join(unknowns(r), ", ")
        return "$(q.kind === :geodesic ? "Geodesic" : "Solution") with `($names) = $(show_vector(q.state))` at `$t = $(text(q.start))`$(constants_text(g)), computed by $(first(split(d.solver, " ("))) " *
            "with the tolerances `$(power_text(d.abstol))` (absolute) and `$(power_text(d.reltol))` (relative) up to `$t = $(node_text(g, 1, length(r.steps)))` [$(replace(string(r.status), '_' => ' '))]. $parts"
    end
    p = g.source.problem; name = g.source isa Curve ? "alpha" : "X"
    formula = "`$name($(join(p.parameters, ", "))) = $(show_vector(p.kind === :curve && p.components[3] == num(0) ? p.components[1:2] : p.components))`"
    "$formula$(constants_text(g)). $(join((range_words(g, d) for d in eachindex(g.nodes)), " ")) $parts"
end
"The least and the greatest sample of every scalar that has a bar of colours, since the bar does not show them."
function colored(g::SampleGrid, layers)
    [string(uppercasefirst(first(split(s.label, ", "))), " lies between ", join(("`$x`" for x in short_numbers(s.samples, s.samples)), " and "), " at the nodes",
        sum(s.clipped) == 0 ? "." : ", and $(sum(s.clipped)) of them lie outside the range of the colours.") for s in color_bars(l for l in layers if l.grid === g)]
end
"The text below a figure: the note, then what was sampled and how."
function caption(f::FigureDescription)
    lines = unique(String(strip(grid_caption(g, layers_of(f)))) for g in grids_of(f))
    String[filter(!isempty, [f.note]); filter(x -> !any(y -> y != x && startswith(y, x), lines), lines)]    # the same samples can appear in several layers
end

function describe(l::PatchLayer)
    string("patch: ", tally(l.grid[:X].links, "cells", ==(:connected)), " drawn", l.over === :parameters ? " over the parameters" : "",
        isempty(l.bare) ? "" : ", $(length(l.bare)) of them without a value", l.scale === nothing ? "" : ", $(l.scale)")
end
function describe(l::PathLayer)
    string(l.quantity === :X ? "path: " : "graph of $(l.quantity): ", tally(l.grid[l.quantity].links, "edges", ==(:connected)), " drawn",
        isempty(l.bare) ? "" : ", part of them without a value", l.scale === nothing ? "" : ", $(l.scale)",
        isempty(l.marks) ? "" : ", marks: " * join(("$(count(m -> m.kind === k, l.marks)) $k" for k in unique(m.kind for m in l.marks)), ", "))
end
function describe(l::ArrowLayer)
    n = length(drawn_arrows(l)[1]); zero_ = length(l.vectors) - n
    string(some(n, "arrow"), ": ", plain(only(entries(l)).text), zero_ == 0 ? "" : ", $(some(zero_, "zero vector"))")
end
describe(l::PointLayer) = string(some(length(l.points), "point"), isempty(l.label) ? "" : ": " * plain(l.label))
Base.show(io::IO, l::Layer) = print(io, "Layer, ", describe(l))
function Base.show(io::IO, f::FigureDescription)
    print(io, "Figure ", isempty(f.title) ? "without a title" : "\"$(plain(f.title))\"", ", ", f.size[1], " x ", f.size[2])
    for p in f.panels
        d = p.kind === :space ? 3 : 2
        print(io, "\n    ", p.kind, isempty(p.title) ? "" : " \"$(plain(p.title))\"", ", axes ", join(("$(isempty(plain(p.labels[k])) ? "?" : plain(p.labels[k])) $(range_text(p.limits[k]))" for k in 1:d), ", "),
            p.equal ? ", equal units" : ", different units", p.kind === :space ? ", azimuth $(short_number(p.camera[1])), elevation $(short_number(p.camera[2]))" : "")
        for l in p.layers; print(io, "\n        ", describe(l)); end
    end
end

# ---- the record of a figure ----
const RECORD_SCHEMA = "DiffGeoJl.figure.1"
const STATUS_KEY = Dict(:valid => 'v', :at_exit => 'e', :outside_domain => 'o', :undefined => 'u', :not_established => 'n', :undecided => 'd',
    :numerically_unresolved => 'r', :unresolved => '?', :not_reached => '-')
const LINK_KEY = Dict(:connected => '+', :excluded => 'x', :unresolved => '?')
as_rows(a::Vector{Symbol}, key) = [String([key[x] for x in a])]
as_rows(a::Matrix{Symbol}, key) = [String([key[x] for x in r]) for r in eachrow(a)]
pairs_of(b) = b === nothing ? Vector{Float64}[] : b isa Tuple{Float64,Float64} ? [collect(b)] : [collect(x) for x in b]
"How often each state other than `usual` occurs, and why."
reason_data(states, reasons, usual) = [Dict{String,Any}("state" => string(s), "reason" => w, "count" => count(==((s, w)), zip(states, reasons)))
    for (s, w) in unique(x for x in zip(states, reasons) if x[1] !== usual)]
quantity_data(q::SampledQuantity) = Dict{String,Any}("name" => string(q.name), "title" => q.title, "formula" => q.formula, "conditions" => q.conditions,
    "convention" => q.convention, "constant" => something(q.constant, ""), "bounds" => pairs_of(bounds(q)), "status" => as_rows(q.status, STATUS_KEY), "links" => as_rows(q.links, LINK_KEY),
    "status_reasons" => reason_data(q.status, q.reasons, :valid), "link_reasons" => reason_data(q.links, q.link_reasons, :connected))
function statement_data(s::Union{Curve,Surface})
    d = M0.request_data(M0.Request("", s.problem, String[]))
    foreach(k -> delete!(d, k), ("title", "quantities", "schema"))
    s isa Surface ? (d["normal"] = string(s.normal)) : (d["dimension"] = s.dimension)
    d
end
"A number for a TOML file. More digits than those of Float64 are kept as text."
digits_of(x::AbstractFloat) = x isa Union{Float64,Float32} ? Float64(x) : string(x)
plain_value(x) = x isa Union{Bool,Integer,String} ? x : x isa AbstractFloat ? digits_of(x) : string(x)
function run_data(r::NumericalSolution)
    q = r.problem; d = r.diagnostics
    Dict{String,Any}("equations" => ["$y' = $(text(f))" for (y, f) in zip(unknowns(r), q.system.rates)], "domain" => ["$v in $(text(i))" for (v, i) in zip(q.system.problem.parameters, q.system.problem.domain)],
        "joint" => String[text(x) for x in q.system.problem.joint], "start" => text(q.start), "initial_state" => text.(collect(q.state)), "target" => text(r.target), "status" => string(r.status), "reason" => r.reason,
        "requested" => Dict{String,Any}("times" => [text(x.time) for x in r.samples], "status" => String([STATUS_KEY[x.status] for x in r.samples])),
        "states" => [Any[digits_of(x.t); digits_of.(x.state)] for x in r.steps], "solver" => Dict{String,Any}(string(k) => plain_value(getfield(d, k)) for k in fieldnames(SolverReport)))
end
function grid_data(g::SampleGrid)
    d = Dict{String,Any}("parameters" => collect(string.(g.parameters)), "constants" => Dict{String,Any}(string(k) => text(x) for (k, x) in g.constants),
        "ends" => [collect(string.(e)) for e in g.ends], "quantities" => quantity_data.(g.quantities))
    if g.source isa NumericalSolution
        d["trajectory"] = run_data(g.source); d["place"] = g.place isa Surface ? statement_data(g.place) : text.(collect(g.place)); d["times"] = g.numbers[1]
    else
        d["statement"] = statement_data(g.source); d["nodes"] = [text.(xs) for xs in g.nodes]
    end
    d
end
scale_data(::Nothing) = Dict{String,Any}()
scale_data(s::ColorScale) = Dict{String,Any}("scale" => Dict{String,Any}("quantity" => string(s.quantity), "label" => plain(s.label), "kind" => string(s.kind), "range" => collect(s.range),
    "colors" => s.colors, "constant" => s.constant, "samples" => collect(s.samples), "samples_below_and_above" => collect(s.clipped)))
marks_data(l) = [Dict{String,Any}("kind" => string(m.kind), "point" => collect(m.point), "text" => plain(mark_text(m.kind, m.text))) for m in l.marks]
layer_data(l::PatchLayer) = merge(scale_data(l.scale), Dict{String,Any}("kind" => "patch", "over" => string(l.over), "cells" => length(l.cells), "cells_without_value" => length(l.bare),
    "parameter_lines" => length(l.lines), "color" => l.color, "label" => plain(l.label), "marks" => marks_data(l)))
layer_data(l::PathLayer) = merge(scale_data(l.scale), Dict{String,Any}("kind" => "path", "quantity" => string(l.quantity), "runs" => [[l.nodes[first(r)], l.nodes[last(r)]] for r in l.runs],
    "gaps" => [Dict{String,Any}("from" => a, "to" => b, "state" => string(s)) for (a, b, s) in l.gaps], "color" => l.color, "width" => l.width, "label" => plain(l.label), "marks" => marks_data(l)))
layer_data(l::ArrowLayer) = Dict{String,Any}("kind" => "arrows", "quantity" => string(l.quantity), "nodes" => [collect(Tuple(I)) for I in l.nodes], "nodes_without_vector" => l.omitted,
    "drawn_length_per_unit" => l.factor, "drawn_length_exact" => l.factor_text, "color" => l.color, "label" => plain(l.label))
layer_data(l::PointLayer) = Dict{String,Any}("kind" => "points", "nodes" => [collect(Tuple(I)) for I in l.nodes], "names" => plain.(l.names), "offsets" => collect.(l.offsets), "color" => l.color, "label" => plain(l.label))

"""
    figure_record(f::FigureDescription)

Everything that determines a figure, as a dictionary that can be written to a TOML file:

- each statement with its constants, the exact nodes, and for a trajectory the equations, the
  solver, its settings and the computed states
- for each quantity its formula, conditions, convention and bounds, the status of every node and
  the state of every edge or cell as rows of letters, with a key and the reasons
- panels with their limits, axes and camera, layers with colours, ranges, arrow scales, gaps and
  marks, the legend and the caption
- the versions of Julia and of the symbolic packages

[`save_figure`](@ref) writes the record beside the image and adds the settings of the image.
"""
function figure_record(f::FigureDescription)
    grids = grids_of(f); place(l) = findfirst(g -> g === l.grid, grids)
    Dict{String,Any}("schema" => RECORD_SCHEMA, "title" => plain(f.title), "note" => plain(f.note), "size" => collect(f.size), "caption" => plain.(caption(f)),
        "legend" => [Dict{String,Any}("kind" => string(e.kind), "color" => e.color, "text" => plain(e.text)) for e in legend_entries(f)],
        "panels" => [Dict{String,Any}("kind" => string(p.kind), "title" => plain(p.title), "axes" => [plain(x) for x in axis_names(p)[1:(p.kind === :space ? 3 : 2)]],
            "limits" => [collect(x) for x in p.limits[1:(p.kind === :space ? 3 : 2)]], "origins" => [x.origin for x in axis_frames(p)[1:(p.kind === :space ? 3 : 2)]],
            "units" => [x.unit for x in axis_frames(p)[1:(p.kind === :space ? 3 : 2)]], "equal_units" => p.equal,
            "layers" => [merge(layer_data(l), Dict{String,Any}("grid" => place(l))) for l in p.layers],
            (p.kind === :space ? ("camera" => Dict{String,Any}("azimuth_degrees" => p.camera[1], "elevation_degrees" => p.camera[2], "perspective" => p.perspective),) : ())...) for p in f.panels],
        "grids" => grid_data.(grids), "key" => Dict{String,Any}("status" => Dict{String,Any}(string(v) => string(k) for (k, v) in STATUS_KEY), "links" => Dict{String,Any}(string(v) => string(k) for (k, v) in LINK_KEY)),
        "environment" => merge(M0.environment(), Dict{String,Any}("DiffGeoJl" => string(pkgversion(@__MODULE__)))))
end

# ---- drawing on request ----
# The package extensions add methods for the graphics packages that are loaded.
"Is the extension for this graphics package loaded?"
loaded(::Val) = false
function render end
function write_image end
function open_window end
needed(package, what) = loaded(Val(package)) || throw(ProblemError("$what needs $package. Load it first with `import $package`"))

"""
    draw_figure(f::FigureDescription)

The figure as a `Makie.Figure`, for changes that this package does not offer. It needs GLMakie or
CairoMakie. A figure that was changed by hand has no record of the change. Its axes hold the numbers
that they show. If an axis is named `x - 10^6`, for example, these are the differences to 10^6.
"""
draw_figure(f::FigureDescription) = loaded(Val(:Makie)) ? render(f) : throw(ProblemError("a drawing needs GLMakie or CairoMakie. Load one of them first with `import`"))
"""
    save_figure(path, f::FigureDescription; scale=3, record=true)

Draw the figure into a file and return its path. The end of the name selects the format.

- `.png` works for every figure. A figure in space is drawn by GLMakie, whose depth test hides
  what lies behind a surface. `scale` is the number of pixels for each unit of the size, so the
  size (900, 680) gives 2700 x 2040 pixels.
- `.svg` and `.pdf` are for plane figures only and need CairoMakie. It draws one object over the
  other without a depth test, so a figure in space is refused. One unit is 3/4 of a point.

No window appears. Unless `record` is false, the [`figure_record`](@ref) is written beside the
image, under the same name followed by `.toml`.
"""
function save_figure(path::AbstractString, f::FigureDescription; scale::Real=3, record::Bool=true)
    ending = lowercase(splitext(path)[2]); space = any(p -> p.kind === :space, f.panels)
    ending in (".png", ".svg", ".pdf") || throw(ProblemError("the name of the file must end in .png, .svg or .pdf"))
    ending == ".png" || !space || throw(ProblemError("a figure in space is saved as .png. The formats .svg and .pdf come from CairoMakie, which has no depth test"))
    isdir(dirname(abspath(path))) || throw(ProblemError("the folder of the file does not exist"))
    0 < scale <= 10 || throw(ProblemError("scale lies between 0 and 10"))
    package = space || ending == ".png" && loaded(Val(:GLMakie)) && !loaded(Val(:CairoMakie)) ? :GLMakie : :CairoMakie
    needed(package, space ? "an image of a figure in space" : "a file of the type $ending")
    image = write_image(Val(package), path, f, scale)
    record && M0.save_archive(path * ".toml", merge(figure_record(f), Dict{String,Any}("image" => merge(image, Dict{String,Any}("file" => basename(path))))))
    path
end
"""
    show_figure(f::FigureDescription)

Open the figure in a window of GLMakie and return its screen. The mouse turns and enlarges a view
in space. Pointing at a cell or an edge shows the values of the sample at one of its corners. If
a curve carries arrows, a slider moves them from one valid sample to the next. Nothing is
interpolated. GLMakie becomes the active backend of Makie.

In a script, `wait(show_figure(f))` keeps the window open until it is closed.
"""
show_figure(f::FigureDescription; visible::Bool=true) = (needed(:GLMakie, "a window"); open_window(f; visible))
