# Draws a figure description with Makie. Every point, cell, limit, colour and text comes from
# src/figures.jl. This file decides about layout, fonts, light and the size of symbols only.
module DiffGeoJlMakieExt

import DiffGeoJl, Makie
using DiffGeoJl: FigureDescription, Panel, Layer, PatchLayer, PathLayer, ArrowLayer, PointLayer, Mark, LegendEntry, ColorScale,
    SampleGrid, typeset, wrapped, legend_entries, caption, color_bars, color_at, on_scale, drawn_arrows, marks_of, layers_of,
    axis_frame, axis_frames, axis_name, axis_names, drawable, node_text, value_text, plain, INK, GREY_INK, NO_VALUE
using Makie: Point2f, Point2d, Point3d, Label, Legend, Axis, Axis3, GridLayout, Observable, rich
using Makie.LinearAlgebra: cross, dot, norm

DiffGeoJl.loaded(::Val{:Makie}) = true

const FAINT, BORDER = "#c9ced4", "#8b9299"
const TEXT_SIZE, SMALL, TITLE = 15, 13, 20
look() = merge(Makie.Theme(fontsize=TEXT_SIZE, textcolor=INK, backgroundcolor=:white, figure_padding=(22, 22, 18, 16), rowgap=10, colgap=18), Makie.theme_latexfonts())

"A label with italics for variables and raised or lowered parts."
function styled(s::AbstractString; bold::Bool=false, kw...)
    parts = map(isempty(s) ? [(" ", :text)] : typeset(s)) do (x, style)              # Makie cannot place a text without a letter
        style === :text ? x : style === :symbol ? slanted(x, bold) : style === :upper ? Makie.superscript(x) : Makie.subscript(slanted(x, bold))
    end
    rich(parts...; font=bold ? :bold : :regular, kw...)
end
"A variable in italics. Greek letters come from the font for mathematics, because the alpha of the italic one looks like an a."
function slanted(x, bold::Bool)
    length(x) == 1 && 'α' <= only(x) <= 'ω' || return rich(x; font=bold ? :bolditalic : :italic)
    rich(string(only(x) + ((bold ? 0x1d736 : 0x1d6fc) - 0x3b1)); font=Makie.MathTeXEngine.texfont(:math))
end

# ---- symbols ----
# Marks differ in shape and in the legend text, not only in colour.
const SHAPES = (closed_end=(:circle, true, 10), open_end=(:circle, false, 11), excluded=(:rect, false, 10), unresolved=(:xcross, true, 11),
    exit=(:diamond, true, 14), isolated=(:circle, true, 7), point=(:circle, true, 11))
function symbol_style(kind::Symbol, color)
    shape, filled, size = SHAPES[kind]
    (; marker=shape, markersize=size, color=filled ? color : "#ffffff", strokecolor=filled ? "#ffffff" : color, strokewidth=filled ? 1.2 : 2)
end
function key(e::LegendEntry)
    at(x) = [Point2f(x, 0.5)]
    e.kind === :patch && return Makie.PolyElement(color=e.color, strokecolor=BORDER, strokewidth=0.8)
    e.kind === :line && return Makie.LineElement(color=e.color, linewidth=3)
    e.kind === :arrow && return [Makie.LineElement(color=e.color, linewidth=3, points=Point2f[(0, 0.5), (0.72, 0.5)]),
        Makie.MarkerElement(color=e.color, marker=:rtriangle, markersize=13, points=at(0.82))]
    Makie.MarkerElement(; symbol_style(e.kind, e.color)..., points=at(0.5))
end

# ---- layers ----
# In space, lines and arrows lie on the triangles of a surface or slightly behind them. A line also
# has a single depth across its width, and the surface has not. They are therefore moved towards
# the viewer. A shift of 1 means about 0.9 times the longest side of the box. So the depth test
# decides rightly between them and their own surface and hides them behind any part of it that is
# farther away than that. An arrow that starts on a patch is moved the other way. Otherwise the end
# of its shaft would be seen through the surface from behind.
const LINE_SHIFT, PATH_SHIFT, ARROW_SHIFT, TAIL_SHIFT = -0.003f0, -0.01f0, -0.014f0, 0.0015f0
# Symbols and names are larger, and the depth test would cut them in two near the outline of a surface.
# They are placed in the image and not in space, in front of everything else: as a whole if their point
# is seen, and not at all if a surface hides it. A surface does not count if it is closer in front of
# the point than this part of the longest side, because the point can lie on it.
const NEAR = 0.02
const FRONT = 9900                  # on the scale of the image, which reaches from -10000 to 10000
# The search takes about 0.1 s for this number of pairs of a point and a triangle, at every turn of
# the view. If there are more, the depth test decides, and the symbols are moved by this shift.
const MANY, CROWD_SHIFT = 2 * 10^7, -0.04f0

"Points in the numbers that the axes show. Both the graphics card and the labels of Makie use 32 bits, so the numbers have a moderate size."
places(p::Panel, xs) = (fs = axis_frames(p); of_kind(p, [map((y, f) -> (y - f.origin) / f.unit, x, fs) for x in xs]))
"Vectors in the same numbers."
moves(p::Panel, vs) = (fs = axis_frames(p); of_kind(p, [map((y, f) -> y / f.unit, v, fs) for v in vs]))
of_kind(p::Panel, xs) = p.kind === :space ? Point3d[Point3d(x) for x in xs] : Point2d[Point2d(x[1], x[2]) for x in xs]
"The points of several polylines in one list, separated by NaN."
polyline(p::Panel, lists) = places(p, reduce(vcat, [[xs; (NaN, NaN, NaN)] for xs in lists]; init=DiffGeoJl.Point[]))
shift(p::Panel, x) = p.kind === :space ? x : 0.0f0
"Axes with their panel. In the plane every new object is raised above the earlier ones, for both backends. `triangles` are the surfaces in space."
struct Canvas
    axes::Union{Axis,Axis3}
    panel::Panel
    level::Base.RefValue{Int}
    triangles::Vector{NTuple{3,Point3d}}
end
function Canvas(ax, p::Panel)
    c = Canvas(ax, p, Ref(0), [])
    for l in p.layers
        p.kind === :space && l isa PatchLayer || continue
        xs = places(p, l.points)
        for cells in (l.cells, l.bare), (i, j, m, n) in cells; push!(c.triangles, (xs[i], xs[j], xs[m]), (xs[i], xs[m], xs[n])); end
    end
    c
end
put!(c::Canvas, plot) = (c.panel.kind === :plane && Makie.translate!(plot, 0, 0, c.level[] += 1); plot)
"Does the segment from `x` to the viewer meet the triangle, farther away from `x` than `near`? The three unknowns come from Cramer's rule."
function hides((a, b, c)::NTuple{3,Point3d}, x::Point3d, viewer::Point3d, near)
    d, e, f, s = viewer - x, b - a, c - a, x - a; n, m = cross(d, f), cross(s, e); k = dot(e, n)          # x + w d = a + u e + v f
    iszero(k) && return false
    u, v, w = dot(s, n) / k, dot(d, m) / k, dot(f, m) / k
    u >= 0 && v >= 0 && u + v <= 1 && w < 1 && w * norm(d) > near
end
"The places of points in the image, for every position of the viewer. A point that a surface hides or that lies outside the axes has no place."
function spots(c::Canvas, points)
    ax, scene = c.axes, c.axes.scene; near = NEAR * DiffGeoJl.longest_side(c.panel.limits) / first(axis_frames(c.panel)).unit
    Makie.lift(scene.camera.eyeposition) do eye                          # Makie changes it last, after the other parts of the view
        viewer = Point3d((inv(scene.transformation.model[]) * Makie.Vec4d(eye..., 1))[1:3]); view = scene.viewport[]
        corner = minimum(view) - minimum(ax.blockscene.viewport[])
        map(points) do x
            place = Makie.project(scene, x)
            all(0 .<= place .<= Makie.widths(view)) && !any(t -> hides(t, x, viewer, near), c.triangles) ? Point2f(corner + place) : Point2f(NaN)
        end
    end
end
"Draw symbols or names in front of everything else with `plot!(parent, places, options)`."
function in_front!(plot!, c::Canvas, points)
    if c.panel.kind === :plane
        put!(c, plot!(c.axes, Observable(points), (;)))
    elseif length(points) * length(c.triangles) > MANY
        plot!(c.axes, Observable(points), (; depth_shift=CROWD_SHIFT))
    else
        # The places are pixels. Some versions of Makie give this scene the camera of the axes, so the space has to be named.
        Makie.translate!(plot!(c.axes.blockscene, spots(c, points), (; space=:pixel)), 0, 0, FRONT)
    end
end
symbols!(c::Canvas, points; style...) = in_front!((parent, xs, more) -> Makie.scatter!(parent, xs; style..., more..., inspectable=false), c, points)
# Both sides of a surface are lit alike, whatever its normal. Most of the light has no direction,
# so the colours stay close to those of the legend. The rest comes from the upper left of the viewer.
const AMBIENT = 0.76
const LIT = (; diffuse=0.3, specular=0.0, backlight=1.0)

function draw!(c::Canvas, l::PatchLayer, words)
    ax, p = c.axes, c.panel
    for (cells, color) in ((l.cells, l.scale === nothing ? l.color : length(l.scale.colors) == 1 ? l.scale.colors[1] : nothing), (l.bare, NO_VALUE))
        isempty(cells) && continue
        if p.kind === :space
            corners = Int[k for (i, j, m, n) in cells for k in (i, j, m, i, m, n)]
            paint = color === nothing ? (; color=on_scale.(Ref(l.scale), l.values), colormap=l.scale.colors, colorrange=(0, 1)) : (; color)
            put!(c, Makie.mesh!(ax, places(p, l.points), corners; paint..., LIT..., inspector_label=(_, i, _) -> words(l, i)))
        else                                                # one polygon for each cell, in the colour of the mean value
            colors = [color === nothing ? color_at(l.scale, sum(l.values[k] for k in x) / 4) : color for x in cells]
            put!(c, Makie.poly!(ax, [places(p, [l.points[k] for k in x]) for x in cells]; color=colors, strokecolor=colors, strokewidth=0.7, inspectable=false))
        end
    end
    isempty(l.lines) || put!(c, Makie.lines!(ax, polyline(p, (l.points[r] for r in l.lines)); color=(INK, 0.3), linewidth=0.9, depth_shift=shift(p, LINE_SHIFT), inspectable=false))
end
function draw!(c::Canvas, l::PathLayer, words)
    ax, p = c.axes, c.panel
    for (a, b, _) in (l.quantity === :X ? () : l.gaps)
        put!(c, Makie.vspan!(ax, extrema(first.(places(p, [(a, 0.0, 0.0), (b, 0.0, 0.0)])))...; color=(NO_VALUE, 0.25), inspectable=false))
    end
    style = (; linewidth=l.width, linecap=:round, joinstyle=:round, depth_shift=shift(p, PATH_SHIFT)); coloured = l.scale !== nothing && length(l.scale.colors) > 1
    isempty(l.bare) || put!(c, Makie.lines!(ax, polyline(p, (l.points[r] for r in l.bare)); color=NO_VALUE, inspectable=false, style...))
    long = filter(r -> length(r) > 1, l.runs)
    isempty(long) && return
    at = reduce(vcat, [[collect(r); 0] for r in long]); label = (_, i, _) -> words(l, max(at[clamp(i, 1, length(at))], 1))
    paint = coloured ? (; color=[k == 0 ? NaN : on_scale(l.scale, l.values[k]) for k in at], colormap=l.scale.colors, colorrange=(0, 1)) : (; color=l.scale === nothing ? l.color : l.scale.colors[1])
    # Colours near zero are almost white, so a coloured line gets a border.
    coloured && put!(c, Makie.lines!(ax, polyline(p, (l.points[r] for r in long)); color=BORDER, inspectable=false, style..., linewidth=l.width + 1.6, depth_shift=shift(p, 0.9f0 * PATH_SHIFT)))
    put!(c, Makie.lines!(ax, polyline(p, (l.points[r] for r in long)); paint..., inspector_label=label, style...))
end
draw!(c::Canvas, l::ArrowLayer, _) = arrows!(c, l, Observable(drawn_arrows(l)))
"""
The arrows `state`, a list of tails and one of vectors in their drawn length. Shaft and tip have
the same thickness for all arrows. It is a part of the longest side of the box in space, which
Axis3 makes 2 units long, and a number of units of the picture in the plane. Only an arrow
shorter than its tip gets smaller parts.
"""
function arrows!(c::Canvas, l::ArrowLayer, state::Observable)
    ax, p = c.axes, c.panel
    if p.kind === :space
        Makie.arrows3d!(ax, Makie.lift(x -> places(p, x[1]), state), Makie.lift(x -> Makie.Vec3d.(moves(p, x[2])), state); color=l.color, markerscale=2.0, shaftradius=0.0052, tipradius=0.0145,
            tiplength=0.047, minshaftlength=0.0, LIT..., quality=24, depth_shift=l.grid isa SampleGrid{2} ? TAIL_SHIFT : ARROW_SHIFT, inspectable=false)
    else
        shapes = Makie.lift(state, ax.finallimits, ax.scene.viewport) do (tails, vectors), box, view
            units = Makie.widths(view) ./ Makie.widths(box)                         # of the picture, for each unit of the axes
            [Makie.Polygon([Point2d(x ./ units) for x in arrow_shape(a .* units, b .* units)]) for (a, b) in zip(places(p, tails), moves(p, vectors))]
        end
        put!(c, Makie.poly!(ax, shapes; color=l.color, strokewidth=0, xautolimits=false, yautolimits=false, inspectable=false))
    end
end
"The outline of a plane arrow with the tail `a` and the vector `d`. Makie draws a mesh here, which would put an image into an SVG or PDF file."
function arrow_shape(a, d)
    len = hypot(d...); k = min(1, len / 13); e = d / len; n = Point2d(-e[2], e[1]); tip = a + d; neck = tip - 13k * e
    [a + 1.6k * n, neck + 1.6k * n, neck + 6k * n, tip, neck - 6k * n, neck - 1.6k * n, a - 1.6k * n]
end
function draw!(c::Canvas, l::PointLayer, words)
    points = places(c.panel, l.points); symbols!(c, points; symbol_style(:point, l.color)...)
    for (point, name, (right, up)) in zip(points, l.names, l.offsets)
        isempty(name) || in_front!(c, [point]) do parent, xs, more
            Makie.text!(parent, xs; text=[styled(name; bold=true)], offset=(right, up), align=(right < 0 ? :right : :left, up < 0 ? :top : :bottom),
                fontsize=TEXT_SIZE + 1, color=INK, visible=Makie.lift(x -> !isnan(only(x)), xs), more..., inspectable=false)
        end
    end
end
function draw_marks!(c::Canvas, l::Layer)
    for kind in unique(m.kind for m in marks_of(l))
        symbols!(c, places(c.panel, [m.point for m in marks_of(l) if m.kind === kind]); symbol_style(kind, kind === :isolated && l isa PathLayer ? l.color : INK)...)
    end
end

# ---- axes ----
function axes_for(position, p::Panel, moving::Bool)
    names = map(styled, axis_names(p)); x, y, z = map((b, f) -> (b .- f.origin) ./ f.unit, p.limits, axis_frames(p))
    if p.kind === :plane
        return Axis(position; xlabel=names[1], ylabel=names[2], limits=(x..., y...), aspect=p.equal ? Makie.DataAspect() : nothing,
            xgridcolor="#ececec", ygridcolor="#ececec", topspinevisible=false, rightspinevisible=false, leftspinecolor=BORDER, bottomspinecolor=BORDER,
            xtickcolor=BORDER, ytickcolor=BORDER, xticklabelsize=SMALL, yticklabelsize=SMALL, xticklabelcolor="#444444", yticklabelcolor="#444444")
    end
    each(name, value) = (Symbol(d, name) => value for d in (:x, :y, :z))
    azimuth, elevation = p.camera; towards = (cosd(elevation) * cosd(azimuth), cosd(elevation) * sind(azimuth), sind(elevation))
    legible(d) = moving || 1 - towards[d]^2 > 0.09                   # not on an axis that is seen almost from its end
    scales = [Symbol(name, part) => legible(d) for (d, name) in enumerate((:x, :y, :z)) for part in (:ticksvisible, :ticklabelsvisible, :labelvisible)]
    # Makie puts the names of x and y above the box unless the viewer is higher than its middle. Beside a horizontal edge they need more room.
    elevation == 0 && (elevation = 1e-6); names_ = abs(rem(azimuth, 90, RoundNearest)) < 10 ? 58 : 44; room_below, room_above = elevation < 0 ? (6, names_) : (names_, 6)
    ticks((a, b)) = 2 * (b - a) < DiffGeoJl.longest_side((x, y, z)) ? Makie.WilkinsonTicks(3; k_min=2) : Makie.WilkinsonTicks(5; k_min=3)     # fewer on a short side
    # Makie centres the name of an axis beside it. A long name needs a greater distance, unless the axis runs across the image.
    up = (-sind(elevation) * cosd(azimuth), -sind(elevation) * sind(azimuth), cosd(elevation)); steep(d) = moving ? 1.0 : abs(up[d]) / sqrt(1 - towards[d]^2 + 1e-9)
    room = map(d -> 3.7 * steep(d) * max(0, sum(part -> length(part[1]), typeset(axis_names(p)[d]); init=0) - 3), (1, 2, 3)); side = 48 + 2 * maximum(room)
    ax = Axis3(position; xlabel=names[1], ylabel=names[2], zlabel=names[3], limits=(x, y, z), xticks=ticks(x), yticks=ticks(y), zticks=ticks(z), aspect=:data, viewmode=moving ? :fit : :fitzoom,
        azimuth=deg2rad(azimuth), elevation=deg2rad(elevation), perspectiveness=p.perspective, protrusions=(side, side, room_below, room_above), scales...,
        xypanelvisible=false, yzpanelvisible=false, xzpanelvisible=false, each(:gridcolor, "#e6e6e6")..., each(:gridwidth, 1.0)..., each(:spinecolor_1, BORDER)..., each(:spinecolor_2, FAINT)...,
        each(:spinecolor_3, FAINT)..., each(:tickcolor, BORDER)..., each(:ticklabelsize, SMALL)..., each(:ticklabelcolor, "#444444")..., xlabeloffset=36 + room[1], ylabeloffset=36 + room[2], zlabeloffset=46 + room[3], each(:labelrotation, 0.0)..., each(:labelsize, TEXT_SIZE + 1)...)
    Makie.set_ambient_light!(ax.scene, Makie.RGBf(AMBIENT, AMBIENT, AMBIENT))
    Makie.set_lights!(ax.scene, [Makie.DirectionalLight(Makie.RGBf(1, 1, 1), Makie.Vec3f(0.55, -0.65, -1), true)])
    ax
end

"""
A bar of colours, made of rectangles. Each one reaches up to the end of the bar, so that no seam
appears between two of them. The Colorbar of Makie would put an image into an SVG or PDF file.
A triangle at an end shows that samples lie outside the range.
"""
function bar!(position, s::ColorScale)
    f = axis_frame(s.range); lo, hi = (s.range .- f.origin) ./ f.unit; steps = range(lo, hi; length=129); frame = "#444444"
    ax = Axis(position; width=13, height=Makie.Relative(0.72), limits=(0, 1, lo, hi), yaxisposition=:right, ylabel=styled(axis_name(s.label, f)), flip_ylabel=false, ylabelsize=SMALL + 1, yticklabelsize=SMALL, yticklabelcolor=frame,
        ytickwidth=0.8, ytickcolor=frame, ygridvisible=false, xgridvisible=false, xticksvisible=false, xticklabelsvisible=false, spinewidth=0.6, bottomspinecolor=frame, topspinecolor=frame, leftspinecolor=frame, rightspinecolor=frame,
        xzoomlock=true, yzoomlock=true, xpanlock=true, ypanlock=true, xrectzoom=false, yrectzoom=false)
    Makie.poly!(ax, [Makie.Rect2d(0, a, 1, hi - a) for a in steps[1:end-1]]; color=[DiffGeoJl.between(s.colors, (k - 0.5) / 128) for k in 1:128], strokewidth=0, inspectable=false)
    for (count_, color, top) in ((s.clipped[1], s.colors[1], false), (s.clipped[2], s.colors[end], true))
        count_ == 0 && continue
        corners = Makie.lift(ax.scene.viewport) do r
            (x, y), (w, h) = Makie.minimum(r), Makie.widths(r); z = top ? y + h : y
            Point2f[(x, z), (x + w, z), (x + w / 2, z + (top ? 11 : -11))]
        end
        Makie.poly!(ax.blockscene, corners; color, strokecolor=frame, strokewidth=0.6, inspectable=false)
    end
    ax
end

"The words for the sample with the number `i` in a layer, shown where the mouse points. It is a corner of the cell or an end of the edge there."
function sample_words(l, i)
    g = l.grid; I = l.nodes[clamp(i, 1, length(l.nodes))]; at = join(("$v = $(node_text(g, d, Tuple(I)[d]))" for (d, v) in enumerate(g.parameters)), ", ")
    join([at; ["$(q.name) = $(value_text(q, I))" for q in g.quantities]], "\n")
end

# ---- the figure ----
"""
Draw the description `f`. With `moving`, the arrows on curves are replaced by one set of arrows
that a slider below the caption moves along the valid samples.
"""
function DiffGeoJl.render(f::FigureDescription; moving::Bool=false)
    Makie.with_theme(look()) do
        fig = Makie.Figure(; size=f.size); row = 0; next() = row += 1; wide = max(40, round(Int, (f.size[1] - 44) / 5.9))
        isempty(f.title) || Label(fig[next(), 1], styled(f.title; bold=true); fontsize=TITLE, halign=:left, tellwidth=false)
        panels = fig[next(), 1] = GridLayout(); tracks = tracks_of(f, moving); titled = any(p -> !isempty(p.title), f.panels)
        letters = max(20, round(Int, ((f.size[1] - 26) / length(f.panels) - 62) / 6.5)); bars = Axis[]        # in a line of the legend
        for (k, p) in enumerate(f.panels)
            titled && Label(panels[1, k], styled(p.title; bold=true); fontsize=TEXT_SIZE + 1, tellwidth=false)
            cell = panels[1+titled, k] = GridLayout(; alignmode=Makie.Outside()); c = Canvas(axes_for(cell[1, 1], p, moving), p)
            for l in sort(p.layers; by=l -> l isa PointLayer)            # symbols and names come last
                track = findfirst(x -> any(y -> y === l, x.layers), tracks)
                track === nothing ? draw!(c, l, sample_words) : follow!(c, l, tracks[track])
            end
            for l in p.layers; draw_marks!(c, l); end
            for (j, s) in enumerate(color_bars(p.layers)); push!(bars, bar!(cell[1, 1+j], s)); end
            found = legend_entries(p.layers)                # its own legend, since equal symbols can differ between panels
            isempty(found) || Legend(panels[2+titled, k], key.(found), Any[styled(join(wrapped(e.text, letters), "\n")) for e in found]; framevisible=false, halign=:left, valign=:top, tellwidth=false, tellheight=true,
                labelsize=SMALL + 1, patchsize=(30, 14), patchlabelgap=10, rowgap=3, padding=(4, 0, 0, 0))
        end
        space = maximum(Makie.tight_yticklabel_spacing!, bars; init=0.0); for b in bars; b.yticklabelspace = space; end       # so that equal panels get equal sizes
        lines = [x for s in caption(f) for x in wrapped(s, wide)]; words = fig[next(), 1] = GridLayout(; tellwidth=false, halign=:left)
        for (k, x) in enumerate(lines)
            Label(words[k, 1], styled(x); fontsize=SMALL - 1, color=GREY_INK, halign=:left, tellwidth=false, tellheight=false); Makie.rowsize!(words, k, Makie.Fixed(16))
        end
        Makie.rowgap!(words, 0)
        for x in tracks; slider!(fig[next(), 1], x); end
        fig
    end
end

# ---- moving arrows ----
"Arrow layers on curves with the same nodes, the nodes where at least one of the vectors exists, and the place in that list."
struct Track
    layers::Vector{ArrowLayer}
    grid::SampleGrid{1}
    nodes::Vector{Int}
    place::Observable{Int}
end
function tracks_of(f::FigureDescription, moving::Bool)
    moving || return Track[]
    out = Track[]
    for l in layers_of(f)
        l isa ArrowLayer && l.grid isa SampleGrid{1} || continue
        k = findfirst(x -> x.grid.parameters == l.grid.parameters && x.grid.nodes == l.grid.nodes, out)
        k === nothing ? push!(out, Track([l], l.grid, Int[], Observable(1))) : push!(out[k].layers, l)
    end
    has(l, k) = drawable(l.grid[:X].status[k]) && drawable(l.grid[l.quantity].status[k])
    for x in out; append!(x.nodes, filter(k -> any(l -> has(l, k), x.layers), eachindex(x.grid.nodes[1]))); end
    for x in out; x.place[] = something(findfirst(==(Tuple(first(x.layers).nodes[1])[1]), x.nodes), 1); end
    out
end
function follow!(c::Canvas, l::ArrowLayer, x::Track)
    X, q = l.grid[:X], l.grid[l.quantity]; there(k) = drawable(X.status[k]) && drawable(q.status[k])
    arrows!(c, l, Makie.lift(x.place) do j
        k = x.nodes[j]
        there(k) && any(!iszero, q.values[k]) ? ([X.values[k]], [l.factor .* q.values[k]]) : (DiffGeoJl.Point[], DiffGeoJl.Point[])
    end)
end
function slider!(position, x::Track)
    row = position[1, 1] = GridLayout(); t = x.grid.parameters[1]
    Label(row[1, 1], Makie.lift(j -> styled("`$t = $(node_text(x.grid, 1, x.nodes[j]))`"), x.place); width=150, halign=:left, justification=:left)
    s = Makie.Slider(row[1, 2]; range=eachindex(x.nodes), startvalue=x.place[], color_active="#257de0", color_active_dimmed="#9dc8f7", color_inactive="#e3e6ea")
    Makie.on(j -> x.place[] = j, s.value)
    s
end

# Compile the construction of a figure at installation, which shortens the first one. It takes no backend and no display.
DiffGeoJl.@compile_workload begin
    let t = DiffGeoJl.var(:t), u = DiffGeoJl.var(:u), v = DiffGeoJl.var(:v), i = DiffGeoJl.closed_interval(-1, 1)
        s = DiffGeoJl.surface([u, v, v^2 - u^2], :u => i, :v => i); c = DiffGeoJl.curve([t, t^3], :t => DiffGeoJl.open_interval(-1, 1))
        g = DiffGeoJl.sample_grid(s, :K => DiffGeoJl.gaussian_curvature(s), :N => DiffGeoJl.unit_normal(s); nodes=(5, 5)); h = DiffGeoJl.sample_grid(c, DiffGeoJl.frenet_frame(c); nodes=8)
        a = DiffGeoJl.space_figure(DiffGeoJl.patch_layer(g; color=:K), DiffGeoJl.arrow_layer(g, :N), DiffGeoJl.path_layer(h), DiffGeoJl.point_layer(h; at=[0 + h.nodes[1][1]], names=["`P`"]); title="A")
        b = DiffGeoJl.plane_figure(DiffGeoJl.path_layer(h; label="curve"), DiffGeoJl.frame_layers(h, (:T, :N)))
        for f in (a, b, DiffGeoJl.side_by_side(a, b)); DiffGeoJl.render(f); end
        DiffGeoJl.render(b; moving=true)
    end
end

end
