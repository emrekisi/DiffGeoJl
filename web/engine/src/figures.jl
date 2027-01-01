# Figures for the browser. The samples, limits, colours, legends and captions come from DiffGeoJl
# (milestone M4). This file writes a figure in space as data for the viewer and a figure in the
# plane as an SVG file. It decides about layout only and computes no geometry.

"A label for the browser: its parts, each with one of the styles text, symbol, upper and lower."
styled(s::AbstractString) = Any[Any[x, string(style)] for (x, style) in DiffGeoJl.typeset(s)]
styled_lines(xs) = Any[styled(x) for x in xs]
legend_data(layers) = Any[Data("kind" => string(e.kind), "color" => e.color, "text" => styled(e.text)) for e in DiffGeoJl.legend_entries(layers)]

# ---- figures in space ----
"The points in the numbers that the axes show, in one list and with eight digits, since the picture has no more."
flat(p::Panel, xs) = (fs = DiffGeoJl.axis_frames(p); Float64[round((x[d] - fs[d].origin) / fs[d].unit; sigdigits=8) for x in xs for d in 1:3])
flat_vectors(p::Panel, vs) = (fs = DiffGeoJl.axis_frames(p); Float64[round(v[d] / fs[d].unit; sigdigits=8) for v in vs for d in 1:3])
marks_scene(p::Panel, l) = Any[Data("kind" => string(m.kind), "point" => flat(p, [m.point]), "text" => styled(DiffGeoJl.mark_text(m.kind, m.text))) for m in l.marks]
spans(rs) = Any[Int[first(r) - 1, last(r) - 1] for r in rs]
layer_scene(p::Panel, l::PatchLayer) = Data("type" => "patch", "points" => flat(p, l.points), "nodes" => Int[k - 1 for I in l.nodes for k in Tuple(I)], "cells" => Int[k - 1 for c in l.cells for k in c],
    "lines" => Any[r .- 1 for r in l.lines], "marks" => marks_scene(p, l), "color" => l.color)
layer_scene(p::Panel, l::PathLayer) = Data("type" => "path", "points" => flat(p, l.points), "nodes" => l.nodes .- 1, "runs" => spans(l.runs), "marks" => marks_scene(p, l), "color" => l.color, "width" => l.width)
layer_scene(p::Panel, l::ArrowLayer) = ((tails, vectors) = DiffGeoJl.drawn_arrows(l); Data("type" => "arrows", "tails" => flat(p, tails), "vectors" => flat_vectors(p, vectors), "color" => l.color))
layer_scene(p::Panel, l::PointLayer) = Data("type" => "points", "points" => flat(p, l.points), "names" => styled_lines(l.names), "offsets" => Any[collect(o) for o in l.offsets], "color" => l.color)
"The colours of one scalar on the patch or the curve `base`, taken from a layer with the same samples."
function coloring_scene(base, l)
    s = l.scale; out = Data("id" => string(s.quantity), "label" => styled(s.label), "kind" => string(s.kind), "range" => collect(s.range), "colors" => s.colors, "constant" => s.constant,
        "values" => Any[isnan(v) ? nothing : round(v; sigdigits=8) for v in l.values], "legend" => legend_data([l]))
    if l isa PatchLayer
        lost = Set(l.bare); out["bare"] = Int[k - 1 for (k, c) in enumerate(base.cells) if c in lost]
    else
        out["runs"], out["bare"] = spans(l.runs), spans(l.bare)
    end
    out
end
"""
A figure in space with one panel as data for the viewer. `ids` names its layers. `colored[id]`
holds copies of a layer with the colours of one scalar each, and `hidden` lists the layers that are
not shown at first. `table` is the table with the samples behind the points of the first layer.
"""
function space_scene(f::FigureDescription, ids; colored=Dict{String,Any}(), hidden=String[], table="", more...)
    p = only(f.panels); names_, frames = DiffGeoJl.axis_names(p), DiffGeoJl.axis_frames(p)
    layers = map(zip(ids, p.layers)) do (id, l)
        out = layer_scene(p, l); out["id"] = id; out["visible"] = !(id in hidden); out["legend"] = legend_data([l])
        haskey(colored, id) && (out["colorings"] = Any[coloring_scene(l, x) for x in colored[id]])
        out
    end
    Data("axes" => Any[Data("name" => styled(n), "limits" => Any[(x - a.origin) / a.unit for x in b], "origin" => a.origin, "unit" => a.unit) for (n, a, b) in zip(names_, frames, p.limits)],
        "camera" => Data("azimuth" => p.camera[1], "elevation" => p.camera[2]), "layers" => Any[layers...], "table" => table, "caption" => styled_lines(DiffGeoJl.caption(f)), (string(k) => v for (k, v) in more)...)
end

# ---- plane figures as SVG ----
const FONT = "'IBM Plex Sans','Segoe UI',Arial,sans-serif"
const FAINT, BORDER, TICK_INK = "#ececec", "#8b9299", "#444444"
# The sizes of a plane figure and of a graph. They are about as wide as a column of text, so the numbers stay readable in print and in a narrow window.
const PLANE, GRAPH = (520, 440), (520, 360)
"A number with two decimals for a place in the picture."
fix(x) = (s = string(round(x; digits=2)); endswith(s, ".0") ? s[1:end-2] : s)
xml(s) = replace(s, '&' => "&amp;", '<' => "&lt;", '>' => "&gt;", '"' => "&quot;")
"A label as text elements. Raised and lowered parts change the base line and come back. Letters of an index are in italics, as in the formulas."
function tspans(label)
    out = IOBuffer(); at = 0.0
    for (x, style) in DiffGeoJl.typeset(label)
        small = style in (:upper, :lower); to = style === :upper ? -0.42 : style === :lower ? 0.24 : 0.0; dy = (to - at) / (small ? 0.72 : 1); at = to
        attributes = (dy == 0 ? "" : " dy=\"$(fix(dy))em\"") * (small ? " font-size=\"72%\"" : "") * (style === :symbol || style === :lower && all(isletter, x) ? " font-style=\"italic\"" : "")
        isempty(attributes) ? print(out, xml(x)) : print(out, "<tspan", attributes, ">", xml(x), "</tspan>")
    end
    String(take!(out))
end
"About the width of a label in units of the picture."
label_width(label, size) = 0.53 * size * sum(p -> length(p[1]) * (p[2] in (:upper, :lower) ? 0.72 : 1), DiffGeoJl.typeset(label); init=0.0)

"The width of the longest of some numbers in the size of the axes."
numbers_width(texts) = 7.2 * maximum(length, texts; init=1)
"""
Round numbers between `lo` and `hi` with their texts, for an axis of `room` units. A number gets at
least `gap` units. Numbers `beside` each other also need the width of their texts.
"""
function ticks(lo, hi, room, gap; beside=true)
    for n in max(2, floor(Int, room / gap)):-1:1
        raw = (hi - lo) / n; p = DiffGeoJl.power_of_ten(floor(Int, log10(raw))); m = raw / p; step = (m <= 1.001 ? 1 : m <= 2.001 ? 2 : m <= 5.001 ? 5 : 10) * p
        xs = [round(k * step; sigdigits=12) for k in ceil(Int, lo / step - 1e-9):floor(Int, hi / step + 1e-9)]; texts = [replace(DiffGeoJl.short_number(x, 9), "-" => "−") for x in xs]
        (n == 1 || !beside || room * step / (hi - lo) >= numbers_width(texts) + 9) && return xs, texts
    end
end
"A pair of axes in the picture. `x` and `y` are the limits in the numbers that the axes show."
struct Plot
    io::IOBuffer
    panel::Panel
    left::Float64
    top::Float64
    width::Float64
    height::Float64
    x::NTuple{2,Float64}
    y::NTuple{2,Float64}
end
across(q::Plot, x) = q.left + q.width * (x - q.x[1]) / (q.x[2] - q.x[1])
down(q::Plot, y) = q.top + q.height * (q.y[2] - y) / (q.y[2] - q.y[1])
"The place of a sample in the picture."
place(q::Plot, pt) = ((a, b) = DiffGeoJl.axis_frames(q.panel)[1:2]; (across(q, (pt[1] - a.origin) / a.unit), down(q, (pt[2] - b.origin) / b.unit)))
corners(q::Plot, pts) = join((join(fix.(place(q, x)), ",") for x in pts), " ")
polyline!(q::Plot, pts, style) = print(q.io, "<polyline points=\"", corners(q, pts), "\" fill=\"none\" ", style, "/>\n")

"The shape of a mark around a place. The marks have the shapes of the figures of milestone M4."
function symbol(kind::Symbol, x, y, color)
    filled, open = "fill=\"$color\" stroke=\"#fff\" stroke-width=\"1.2\"", "fill=\"#fff\" stroke=\"$color\" stroke-width=\"2\""
    circle(r, style) = "<circle cx=\"$(fix(x))\" cy=\"$(fix(y))\" r=\"$r\" $style/>"; polygon(d, style) = "<path d=\"M$(fix(x)) $(fix(y))$d\" $style/>"
    kind === :open_end ? circle(5, open) : kind === :excluded ? polygon("m-4.5-4.5h9v9h-9z", open) : kind === :exit ? polygon("m0-7l6 7l-6 7l-6-7z", filled) : kind === :isolated ? circle(3.5, filled) :
        kind === :unresolved ? polygon("m-4-4l8 8m0-8l-8 8", "stroke=\"$color\" stroke-width=\"2.6\" fill=\"none\"") : circle(5, filled)
end

function draw!(q::Plot, l::PatchLayer)
    groups = Dict{String,Vector{NTuple{4,Int}}}(); s = l.scale
    for c in l.cells; push!(get!(Vector{NTuple{4,Int}}, groups, s === nothing ? l.color : DiffGeoJl.color_at(s, sum(l.values[k] for k in c) / 4)), c); end
    isempty(l.bare) || append!(get!(Vector{NTuple{4,Int}}, groups, DiffGeoJl.NO_VALUE), l.bare)
    for color in sort!(collect(keys(groups)))
        print(q.io, "<path fill=\"", color, "\" stroke=\"", color, "\" stroke-width=\"0.7\" stroke-linejoin=\"round\" d=\"")
        for c in groups[color]
            a, rest... = [place(q, l.points[k]) for k in c]; print(q.io, "M", fix(a[1]), " ", fix(a[2]), (string("L", fix(x), " ", fix(y)) for (x, y) in rest)..., "Z")
        end
        print(q.io, "\"/>\n")
    end
    for r in l.lines; polyline!(q, l.points[r], "stroke=\"$(DiffGeoJl.INK)\" stroke-opacity=\"0.3\" stroke-width=\"0.9\""); end
end
function draw!(q::Plot, l::PathLayer)
    style(color) = "stroke=\"$color\" stroke-width=\"$(fix(l.width))\" stroke-linecap=\"round\" stroke-linejoin=\"round\""
    for (a, b, _) in (l.quantity === :X ? () : l.gaps)
        x, y = minmax(place(q, (a, 0.0))[1], place(q, (b, 0.0))[1])
        print(q.io, "<rect x=\"$(fix(x))\" y=\"$(fix(q.top))\" width=\"$(fix(y - x))\" height=\"$(fix(q.height))\" fill=\"$(DiffGeoJl.NO_VALUE)\" fill-opacity=\"0.25\"/>\n")
    end
    for r in l.bare; polyline!(q, l.points[r], style(DiffGeoJl.NO_VALUE)); end
    for r in l.runs; length(r) > 1 && polyline!(q, l.points[r], style(l.scale === nothing ? l.color : l.scale.colors[cld(end, 2)])); end
end
"The outline of an arrow with a shaft and a tip of fixed thickness. An arrow shorter than its tip gets smaller parts."
function draw!(q::Plot, l::ArrowLayer)
    for (tail, v) in zip(DiffGeoJl.drawn_arrows(l)...)
        a, b = place(q, tail), place(q, tail .+ v); d = b .- a; len = hypot(d...); k = min(1, len / 13); e = d ./ len; n = (-e[2], e[1]); neck = b .- 13k .* e
        print(q.io, "<path fill=\"", l.color, "\" d=\"M", join((join(fix.(x), " ") for x in (a .+ 1.3k .* n, neck .+ 1.3k .* n, neck .+ 5k .* n, b, neck .- 5k .* n, neck .- 1.3k .* n, a .- 1.3k .* n)), "L"), "Z\"/>\n")
    end
end
"Dots with their names. A name moves to the corner of its dot where it stays inside of the axes and covers the least of the paths."
function draw!(q::Plot, l::PointLayer)
    paths = [place(q, a .+ s .* (b .- a)) for x in q.panel.layers if x isa PathLayer for r in x.runs for (a, b) in zip(x.points[r[1:end-1]], x.points[r[2:end]]) for s in 0:0.1:0.9]
    for (pt, name, (right, up)) in zip(l.points, l.names, l.offsets)
        x, y = place(q, pt); print(q.io, symbol(:point, x, y, l.color)); w = 1.1label_width(name, 13)
        function cost((r, u))
            left, base = r < 0 ? x + r - w : x + r, y - u; inside = left >= q.left && left + w <= q.left + q.width + 12 && base - 10 >= q.top && base + 3 <= q.top + q.height
            (!inside, count(((a, b),) -> left - 2 < a < left + w + 2 && base - 12 < b < base + 5, paths))
        end
        r, u = argmin(cost, ((right, up), (right, -up - 9), (-right, up), (-right, -up - 9)))
        isempty(name) || print(q.io, "<text x=\"$(fix(x + r))\" y=\"$(fix(y - u))\" font-weight=\"600\" text-anchor=\"$(r < 0 ? "end" : "start")\">", tspans(name), "</text>")
        print(q.io, "\n")
    end
end
side_ticks(y, height) = ticks(y..., height, 28; beside=false)
"The lines and numbers of both axes with their names."
function draw_axes!(q::Plot)
    names_ = DiffGeoJl.axis_names(q.panel); right, bottom = q.left + q.width, q.top + q.height
    text_(x, y, s, more="") = "<text x=\"$(fix(x))\" y=\"$(fix(y))\" font-size=\"12\" fill=\"$TICK_INK\" $more>$s</text>"
    for (x, s) in zip(ticks(q.x..., q.width, 45)...)
        at = fix(across(q, x)); print(q.io, "<path d=\"M$at $(fix(q.top))V$(fix(bottom))\" stroke=\"$FAINT\"/><path d=\"M$at $(fix(bottom))v5\" stroke=\"$BORDER\"/>", text_(across(q, x), bottom + 19, s, "text-anchor=\"middle\""), "\n")
    end
    for (y, s) in zip(side_ticks(q.y, q.height)...)
        at = fix(down(q, y)); print(q.io, "<path d=\"M$(fix(q.left)) $(at)H$(fix(right))\" stroke=\"$FAINT\"/><path d=\"M$(fix(q.left)) $(at)h-5\" stroke=\"$BORDER\"/>", text_(q.left - 9, down(q, y) + 4, s, "text-anchor=\"end\""), "\n")
    end
    print(q.io, "<text x=\"$(fix(q.left + q.width / 2))\" y=\"$(fix(bottom + 41))\" text-anchor=\"middle\">", tspans(names_[1]), "</text>\n")
    print(q.io, "<text transform=\"translate(16 $(fix(q.top + q.height / 2))) rotate(-90)\" text-anchor=\"middle\">", tspans(names_[2]), "</text>\n")
end
spines(q::Plot) = "<path d=\"M$(fix(q.left)) $(fix(q.top))V$(fix(q.top + q.height))H$(fix(q.left + q.width))\" fill=\"none\" stroke=\"$BORDER\"/>\n"
const SCALE = (width=300.0, height=66.0)
"The colours of a scale as a bar below the axes, with its name above and its numbers below."
function draw_scale!(q::Plot, s, y, id)
    x = q.left; print(q.io, "<text x=\"$(fix(x))\" y=\"$(fix(y + 16))\">", tspans(s.label), "</text><linearGradient id=\"$id\">",
        ("<stop offset=\"$(fix(100 * (k - 1) / 32))%\" stop-color=\"$(s.colors[2k-1])\"/>" for k in 1:33)..., "</linearGradient><rect x=\"$(fix(x))\" y=\"$(fix(y + 25))\" width=\"$(fix(SCALE.width))\" height=\"12\" fill=\"url(#$id)\" stroke=\"$BORDER\" stroke-width=\"0.6\"/>\n")
    for (v, t) in zip(ticks(s.range..., SCALE.width, 40)...)
        at = fix(x + SCALE.width * DiffGeoJl.on_scale(s, v)); print(q.io, "<path d=\"M$at $(fix(y + 37))v5\" stroke=\"$BORDER\"/><text x=\"$at\" y=\"$(fix(y + 56))\" font-size=\"12\" fill=\"$TICK_INK\" text-anchor=\"middle\">$t</text>\n")
    end
end
function legend_key(kind::Symbol, x, y, color)
    kind === :patch && return "<rect x=\"$(fix(x))\" y=\"$(fix(y - 6))\" width=\"22\" height=\"12\" fill=\"$color\" stroke=\"$BORDER\" stroke-width=\"0.8\"/>"
    kind === :line && return "<path d=\"M$(fix(x)) $(fix(y))h22\" stroke=\"$color\" stroke-width=\"3\"/>"
    kind === :arrow && return "<path d=\"M$(fix(x)) $(fix(y - 1.3))h13v-3.7l9 5l-9 5v-3.7h-13z\" fill=\"$color\"/>"
    symbol(kind, x + 11, y, color)
end

"""
    plane_svg(f::FigureDescription, id)

A plane figure with one panel as an SVG file. The size of the axes follows from the limits if both
have equal units. The picture gets wider than the axes if its title, a scale or the legend need it.
`id` distinguishes the names inside of the file from those of other figures.
"""
function plane_svg(f::FigureDescription, id::AbstractString)::String
    p = only(f.panels); x, y = map((b, a) -> Tuple((b .- a.origin) ./ a.unit), p.limits[1:2], DiffGeoJl.axis_frames(p)[1:2]); tall = f.size[2] - 150.0
    left, right = max(56.0, 36 + numbers_width(last(side_ticks(y, tall)))), 18.0; most = f.size[1] - left - right; k = min(most / (x[2] - x[1]), tall / (y[2] - y[1]))
    width, height = p.equal ? (k * (x[2] - x[1]), k * (y[2] - y[1])) : (most, tall); bars = DiffGeoJl.color_bars(p.layers); heading(s) = 1.12label_width(s, 16)
    lines = isempty(f.title) ? String[] : DiffGeoJl.wrapped(f.title, max(32, floor(Int, (width + right) / heading("n"))))
    whole = left + maximum([width + right; heading.(lines) .+ 8; isempty(bars) ? 0.0 : SCALE.width + 24; [label_width(s.label, 13) + 8 for s in bars]]); top = 26.0 + 20length(lines) - 10isempty(lines)
    q = Plot(IOBuffer(), p, left, top, width, height, x, y); draw_axes!(q)
    foreach(l -> draw!(q, l), p.layers); print(q.io, spines(q))
    for l in p.layers, m in DiffGeoJl.marks_of(l); print(q.io, symbol(m.kind, place(q, m.point)..., m.kind === :isolated ? l.color : DiffGeoJl.INK), "\n"); end
    for (j, s) in enumerate(bars); draw_scale!(q, s, top + height + 52 + SCALE.height * (j - 1), "$id-scale-$j"); end
    below = top + height + 52 + SCALE.height * length(bars); at_x, at_y = left, below + 18
    for e in DiffGeoJl.legend_entries(f)                                       # as many entries in a row as fit
        w = 30 + label_width(e.text, 13); at_x > left && at_x + w > whole && ((at_x, at_y) = (left, at_y + 21))
        print(q.io, legend_key(e.kind, at_x, at_y - 4, e.color), "<text x=\"$(fix(at_x + 29))\" y=\"$(fix(at_y))\">", tspans(e.text), "</text>\n"); at_x += w + 20
        whole = max(whole, left + w)
    end
    H = isempty(DiffGeoJl.legend_entries(f)) ? below : at_y + 16; title = DiffGeoJl.plain(f.title)
    string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 $(fix(whole)) $(fix(H))\" width=\"$(fix(whole))\" height=\"$(fix(H))\" role=\"img\" font-family=\"$FONT\" font-size=\"13\" fill=\"$(DiffGeoJl.INK)\">\n",
        "<title>", xml(isempty(title) ? "Figure" : title), "</title><desc>", xml(DiffGeoJl.plain(join(DiffGeoJl.caption(f), " "))), "</desc>\n<rect width=\"100%\" height=\"100%\" fill=\"#fff\"/>\n",
        ("<text class=\"title\" x=\"$(fix(left))\" y=\"$(6 + 20j)\" font-size=\"16\" font-weight=\"600\">$(tspans(s))</text>\n" for (j, s) in enumerate(lines))..., String(take!(q.io)), "</svg>\n")
end
