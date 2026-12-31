include("surface_setup.jl")
using TOML

# Figures as data, without a graphics package: colours, layers, limits, legends, captions and records.
message(f) = try f(); "no error" catch e; e isa ProblemError ? e.msg : rethrow() end
part(a, b) = closed_interval(a, b)
const SQUARE = (:u => part(-1, 1), :v => part(-1, 1))
ball(normal=:ordered; nodes=(9, 13)) = (p = sphere(; normal); sample_grid(p, :K => gaussian_curvature(p), :H => mean_curvature(p), :N => unit_normal(p); nodes, constants=(:R => 2,)))
saddle_grid(nodes=(21, 21)) = (p = saddle(); sample_grid(p, :K => gaussian_curvature(p), :H => mean_curvature(p), :N => unit_normal(p), SQUARE...; nodes))
cubic_grid(nodes=20) = (p = curve([t, t^3], :t => line); sample_grid(p, frenet_frame(p), :t => part(-1, 1); nodes))
punctured_grid(nodes=8) = sample_grid(curve([t, t / t, 0], :t => open_interval(-1, 1)); nodes)
texts(f) = [DG.plain(e.text) for e in DG.legend_entries(f)]
"Relative luminance of a colour, after the definition of WCAG 2."
luminance(c) = sum(w * (x = k / 255; x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055)^2.4) for (w, k) in zip((0.2126, 0.7152, 0.0722), DG.rgb(c)))
blue(c) = (x = DG.rgb(c); x[3] > x[1]); red(c) = (x = DG.rgb(c); x[1] > x[3])

@testset "colour scales" begin
    s = ColorScale(ball()[:K])
    @test (s.kind, s.constant, s.samples, length(s.colors)) == (:constant, "1/4", (0.25, 0.25), 1) && string(s) == "Gaussian curvature K = 1/4 (constant)"
    @test red(color_at(s, 0.25)) && blue(only(ColorScale(ball()[:H]).colors)) && only(ColorScale(ball(:reversed)[:H]).colors) == only(s.colors)
    # The sign decides about the hue, and the colour gets darker away from zero.
    s = ColorScale(saddle_grid()[:H])
    @test s.kind === :diverging && s.range == s.samples && s.range[1] ≈ -s.range[2] && DG.rgb(color_at(s, 0.0)) == (239, 239, 239)
    for sign_ in (-1, 1)
        shades = [color_at(s, sign_ * x) for x in range(0.02, s.range[2]; length=30)]
        @test all(sign_ < 0 ? blue : red, shades) && issorted(luminance.(shades); rev=true)
    end
    s = ColorScale(saddle_grid()[:K]); shades = [color_at(s, x) for x in range(-4, -4/81; length=30)]
    @test s.kind === :sequential && s.range == (-4.0, -4/81) && all(blue, shades) && issorted(luminance.(shades))
    # Equal amounts of both signs get the same lightness, so the two arms can be compared.
    @test all(((a_, b_),) -> abs(luminance(a_) - luminance(b_)) < 0.05, zip(DG.NEGATIVE, DG.POSITIVE))
    # A range of one's own. Samples beyond it are counted.
    q = saddle_grid()[:K]; s = ColorScale(q, (-3, -1))
    @test s.range == (-3.0, -1.0) && s.clipped == (count(<(-3), q.values), count(>(-1), q.values)) && all(>(0), s.clipped) && s.samples == (-4.0, -4/81)
    @test color_at(s, -4) == color_at(s, -3) == s.colors[1] && occursin("samples below and", string(s))
    s = ColorScale(ball()[:K], (0, 1)); @test s.kind === :sequential && length(s.colors) == 65 && ColorScale(q, (-2.5, 1//2)).range == (-2.5, 0.5)
    # The samples of a varying formula can agree to all shown digits. The legend does not call it constant.
    g = sample_grid(curve([t, 0], :t => part(0, 1)), :f => 1 + t / 10^9); s = ColorScale(g[:f])
    @test s.kind === :uniform && s.constant == "" && occursin("equal to 6 digits at all samples", texts(plane_figure(path_layer(g; color=:f)))[1])
    @test s.quantity === :f && DG.rgb(only(ColorScale(sample_grid(curve([t, 0], :t => part(0, 1)), :f => num(0))[:f]).colors)) == (239, 239, 239)
    @test occursin("is a vector", message(() -> ColorScale(ball()[:N]))) && all(x -> occursin("two increasing numbers", message(() -> ColorScale(ball()[:K], x))), ((1, 0), (0, NaN), (0,)))
    straight = curve([t, 0], :t => part(0, 1)); g = sample_grid(straight, :n => torsion(straight))
    @test occursin("no valid sample", message(() -> ColorScale(g[:n])))
end

@testset "patches" begin
    for normal in (:ordered, :reversed)
        g = ball(normal); l = patch_layer(g; color=:K)
        @test length(l.cells) == count(==(:connected), g[:X].links) == 96 && isempty(l.bare) && l.points == vec(g[:X].values)
        # The corners of a cell run counterclockwise around the sampled normal.
        for c in l.cells
            p1, p2, p3, p4 = (l.points[k] for k in c); w = cross3(p3 .- p1, p4 .- p2)
            @test dot3(w, g[:N].values[l.nodes[c[1]]]) > 0
        end
    end
    # A cell is drawn if the position exists on it. Without the scalar it gets no colour of the scale.
    cone = surface([u * cos(v), u * sin(v), u], :u => line, :v => line)
    g = sample_grid(cone, :H => mean_curvature(cone), :u => part(-1, 1), :v => part(0, 1); nodes=(4, 3)); l = patch_layer(g; color=:H)
    @test (length(l.cells), length(l.bare)) == (4, 2) && texts(space_figure(l))[end] == "H is not known here"
    hole = surface([u, v * (u / u), 0], :u => line, :v => line); g = sample_grid(hole, SQUARE...; nodes=(6, 3))
    l = patch_layer(g; lines=(1, 1)); lies(a, b) = a[1] <= 0 <= b[1]
    @test length(l.cells) == 8 && !any(c -> lies(l.points[c[1]], l.points[c[3]]), l.cells) && !any(r -> any(k -> lies(l.points[r[k]], l.points[r[k+1]]), 1:length(r)-1), l.lines)
    @test length(l.lines) == 6 + 2 * 3 && isempty(patch_layer(g; lines=false).lines)
    # A map of the parameters has the same cells at other places.
    g = saddle_grid(); a_, b_ = patch_layer(g; color=:K), patch_layer(g; color=:K, over=:parameters)
    @test a_.cells == b_.cells && a_.values == b_.values && all(((x, y),) -> x[1:2] == y[1:2] && y[3] == 0, zip(a_.points, b_.points))
    for (wrong, words) in ((() -> patch_layer(g; over=:x), ":position or :parameters"), (() -> patch_layer(g; color=:N), "is a vector"), (() -> patch_layer(g; color=:Q), "no quantity :Q"),
        (() -> patch_layer(g; color="blue"), "a colour has the form"), (() -> patch_layer(g; lines=(0, 1)), "positive steps"))
        @test occursin(words, message(wrong))
    end
end

@testset "paths" begin
    kinds(l) = [m.kind for m in l.marks]
    for n in (8, 9)
        g = punctured_grid(n); l = path_layer(g)
        @test length(l.runs) == 2 && l.points[last(l.runs[1])][1] < 0 < l.points[first(l.runs[2])][1] && all(r -> last(l.points[r])[1] * first(l.points[r])[1] > 0, l.runs)
        @test kinds(l) == [:open_end, :open_end, :excluded, :excluded] && only(l.gaps)[1] < 0 < only(l.gaps)[2] && isempty(path_layer(g; marks=false).marks)
    end
    @test texts(plane_figure(path_layer(punctured_grid()))) == ["open end, not sampled", "gap, requires t != 0"]
    @test kinds(path_layer(sample_grid(curve([t, 0], :t => part(0, 1)); nodes=3))) == [:closed_end, :closed_end] && isempty(path_layer(cubic_grid()).marks)
    # A graph over the parameter, and a coloured curve with a part that has no value.
    g = cubic_grid(); l = path_layer(g, :torsion)
    @test l.points[1] == (-1.0, 0.0, 0.0) && length(l.points) == 20 && length(l.runs) == 2 && l.quantity === :torsion
    l = path_layer(g; color=:torsion); @test length(l.runs) == 2 && only(l.bare) == 10:11
    # A valid sample between two gaps stands alone.
    c = curve([t, 1 / (t * (t - 1))], :t => line); l = path_layer(sample_grid(c; nodes=[-1, 1//2, 2]))
    @test l.runs == [1:1, 2:2, 3:3] && count(==(:isolated), kinds(l)) == 3
    @test occursin("is a vector", message(() -> path_layer(g, :T))) && all(w -> occursin("must be positive", message(() -> path_layer(g; width=w))), (0, NaN))
end

@testset "arrows and points" begin
    g = cubic_grid(21); l = arrow_layer(g, :N; at=[-1, 0, 1], scale=1//4)
    @test length(l.tails) == 2 && l.omitted == 1 && l.factor_text == "1/4" && occursin("no value at 1 chosen node", only(DG.entries(l)).text)
    @test all(((x, y, n),) -> all(isapprox.(y .- x, 0.25 .* n; atol=1e-15)), zip(l.tails, DG.arrow_tips(l), l.vectors)) && all(v_ -> hypot(v_...) ≈ 1, l.vectors)
    # The automatic scale is a round number, and the longest arrow has about a sixth of the size of the object.
    for f in (0.0013, 0.4, 1.0, 7.0, 260.0)
        k = DG.round_factor(f); @test f / 2.5 <= k <= f && k in [m * big(10)^4 // big(10)^e for m in (1, 2, 5) for e in 0:8]
    end
    frame = frame_layers(g; every=5)
    @test [f.quantity for f in frame] == [:T, :N, :B] && allequal(f.factor for f in frame) && allunique(f.color for f in frame) && [f.omitted for f in frame] == [0, 1, 1]
    @test [f.quantity for f in frame_layers(sample_grid(curve([t, 0], :t => part(0, 1)), frenet_frame(curve([t, 0], :t => part(0, 1)))))] == [:T]
    s_ = ball(); l = arrow_layer(s_, :N; every=(4, 4)); @test length(l.tails) == 2 * 3 && l.factor == 0.5 && occursin("drawn at 1/2 of the true length", texts(space_figure(l))[1])
    @test occursin("unit normal N along X_u x X_v", texts(space_figure(l))[1]) && occursin("X_v x X_u (reversed)", texts(space_figure(arrow_layer(ball(:reversed), :N)))[1])
    @test length(arrow_layer(s_, :N; at=[(PI/2, PI)]).tails) == 1 && length(arrow_layer(s_, :N; every=4).tails) == 6
    # A vector that is zero is a value. It has no arrow, and the text says so.
    g0 = sample_grid(curve([t, 0], :t => part(0, 1)), :W => [t, 0]; nodes=2); l = arrow_layer(g0, :W; every=1, scale=1)
    @test length(l.vectors) == 2 && length(DG.drawn_arrows(l)[1]) == 1 && occursin("1 arrow", DG.describe(l)) && occursin("1 zero vector", DG.describe(l)) && l.omitted == 0
    l = point_layer(g; at=[-1, 1], names=["`A`", "`B`"], offset=[(1, 2), (3, 4)])
    @test l.points == [(-1.0, -1.0, 0.0), (1.0, 1.0, 0.0)] && l.offsets == [(1.0, 2.0), (3.0, 4.0)] && point_layer(g; at=[0]).names == [""] && point_layer(g; at=[0], names=[:P]).names == ["P"]
    for (wrong, words) in ((() -> arrow_layer(g, :speed), "is a scalar"), (() -> arrow_layer(g, :N; at=[0]), "exists at none"), (() -> arrow_layer(g, :T; at=[1//3]), "is not a node"), (() -> arrow_layer(g, :T; at=[0], every=2), "either at or every"),
        (() -> arrow_layer(g, :T; scale=0), "must be positive"), (() -> arrow_layer(g, :T; scale=NaN), "must be positive"), (() -> arrow_layer(g, :T; every=0), "positive step"), (() -> arrow_layer(s_, :N; at=[PI/2]), "needs 2 values"), (() -> frame_layers(g, (:T, :N, :B, :T)), "at most three"),
        (() -> point_layer(g; at=[0], names=["a", "b"]), "one name for each"), (() -> point_layer(g; at=[0], offset=[(1, 2), (3, 4)]), "one pair for each"))
        @test occursin(words, message(wrong))
    end
end

@testset "panels and limits" begin
    g = saddle_grid(); f = space_figure(patch_layer(g; color=:K), arrow_layer(g, :N; every=5))
    p = only(f.panels); inside(x) = all(d -> p.limits[d][1] <= x[d] <= p.limits[d][2], 1:3)
    @test p.equal && all(inside, reduce(vcat, DG.outline.(p.layers))) && p.camera == (-60.0, 25.0)
    # A flat or a straight object gets a box that can still be seen.
    p = only(space_figure(path_layer(sample_grid(curve([t, 0, 0], :t => part(0, 1))))).panels); sides = [b_ - a_ for (a_, b_) in p.limits]
    @test sides ≈ [1.08, 0.3, 0.3]
    p = only(plane_figure(path_layer(cubic_grid(), :torsion)).panels); @test !p.equal && p.limits[2] == (-1.0, 1.0) && DG.plain(p.labels[1]) == "t" && startswith(p.labels[2], "torsion")
    @test [DG.plain(x) for x in only(plane_figure(patch_layer(sample_grid(surface([2u, v, 0], :u => line, :v => line), SQUARE...; nodes=(3, 3)))).panels).labels[1:2]] == ["2*u", "v"]
    two = side_by_side(space_figure(patch_layer(ball()); title="a"), space_figure(patch_layer(g); title="b"); same_limits=true)
    @test two.panels[1].limits == two.panels[2].limits && [p.title for p in two.panels] == ["a", "b"] && two.size == (1040, 640)
    line_ = path_layer(cubic_grid()); graph_ = path_layer(cubic_grid(), :speed); map_ = patch_layer(g; over=:parameters)
    for (wrong, words) in ((() -> space_figure(graph_), "plane figure"), (() -> space_figure(map_), "plane figure"), (() -> plane_figure(patch_layer(g)), "third coordinate is 0"), (() -> plane_figure(line_, graph_), "cannot show"),
        (() -> plane_figure(line_, map_), "cannot show"), (() -> space_figure(), "nothing to draw"), (() -> space_figure(line_; camera=(0, 91)), "camera"), (() -> space_figure(line_; perspective=2), "between 0 and 1"),
        (() -> space_figure(line_; camera=(1, 2, 3)), "camera"), (() -> space_figure(line_; labels=("a", "b")), "each of the 3 axes"), (() -> plane_figure(line_; labels=("a", "b", "c")), "each of the 2 axes"),
        (() -> space_figure(g), "consists of layers"), (() -> plane_figure([line_, 5]), "consists of layers"), (() -> space_figure(line_; size=(10, 10)), "between 200 and 10000"),
        (() -> side_by_side(plane_figure(line_), space_figure(line_); same_limits=true), "same limits"), (() -> side_by_side(fill(plane_figure(line_), 5)...), "up to four"))
        @test occursin(words, message(wrong))
    end
    @test [DG.plain(x) for x in only(plane_figure(line_; labels=["a", "`b`"]).panels).labels] == ["a", "b", ""] && length(only(plane_figure([line_, [line_]...], line_).panels).layers) == 3
    @test string(line_) == "Layer, path: 19 of 19 edges drawn" && startswith(string(patch_layer(g; color=:K)), "Layer, patch: 400 of 400 cells drawn, Gaussian curvature K, sequential")
end

"Ten to the power `k` as an exact number. A single power is limited to the exponent 32."
ten(k) = k < 0 ? 1 / ten(-k) : k <= 30 ? num(10)^k : num(10)^30 * ten(k - 30)
"The limits of a figure with one panel in the numbers that its axes show, and the names of the axes."
shown(f) = (p = only(f.panels); (map((b_, z) -> (b_ .- z.origin) ./ z.unit, p.limits, DG.axis_frames(p)), DG.plain.(DG.axis_names(p))))
moved(k; nodes=5) = sample_grid(curve([ten(k) + t, ten(k) * (k > 0), 0], :t => part(1, 2)); nodes)
@testset "objects far from zero" begin
    # Near 10^17 numbers of type Float64 are 16 apart. The samples exist, and no picture can show them.
    for f in (() -> path_layer(moved(17)), () -> patch_layer(sample_grid(surface([ten(17) + u, v, 0], :u => part(1, 2), :v => part(1, 2)); nodes=(3, 3))))
        @test all(==(:valid), f().grid[:X].status) && all(m -> occursin("cannot resolve x between 1.0e17 and 1.0e17", m) && occursin("Subtract a constant from x", m), message.((() -> space_figure(f()), () -> plane_figure(f()))))
    end
    # In every picture that is accepted the axes show the samples to less than 1/10000 of their length.
    for k in 0:17
        g = moved(k); f = try space_figure(path_layer(g)) catch e; e isa ProblemError ? nothing : rethrow() end
        @test (f === nothing) == (k >= 12); f === nothing && continue
        p = only(f.panels); (x, _), names_ = shown(f); z = DG.axis_frames(p)[1]
        @test all(((e, y),) -> abs((y[1] - z.origin) / z.unit - Float64(DG.rational_value(ten(k) + e - num(Rational{BigInt}(z.origin))))) < 1e-4 * (x[2] - x[1]), zip(g.nodes[1], g[:X].values))
        @test maximum(abs, x) <= 1100 && isapprox(x[2] - x[1], 1.08; atol=1e-4)
        @test names_[1] == (k <= 3 ? "x" : k == 4 ? "x - 10^4" : "x - 10^$k")
    end
    # Size alone is no obstacle, whether an object is tiny or huge.
    for k in (-300, -45, -12, -3, 0, 4, 12, 45, 300)
        f = space_figure(path_layer(sample_grid(curve([ten(k) * t, ten(k) * t^2], :t => part(-1, 1)); nodes=9))); x, names_ = shown(f)
        @test all(b_ -> 3e-4 < b_[2] - b_[1] < 1e5, x) && names_[1] == (k in (-3, 0, 4) ? "x" : k > 0 ? "x / 10^$k" : "x / 10^($k)") && x[1][2] / x[1][1] ≈ -1
    end
    huge = sample_grid(curve([ten(308) * t, 0], :t => part(-1, 1)); nodes=3); @test occursin("too large", message(() -> plane_figure(path_layer(huge))))
    # A constant path, a closed one and one that returns to the same point at every node.
    still = path_layer(sample_grid(curve([num(3), num(4), num(5)], :t => part(0, 1)); nodes=4)); @test only(space_figure(still).panels).limits == ((2.0, 4.0), (3.0, 5.0), (4.0, 6.0))
    @test only(space_figure(path_layer(sample_grid(curve([cos(t), sin(t), 0], :t => line); nodes=[0, 2PI, 4PI]))).panels).limits[1] == (0.0, 2.0)
    @test shown(plane_figure(path_layer(sample_grid(curve([ten(6), 0], :t => part(0, 1)); nodes=4))))[1][1] == (-1.0, 1.0)
end

@testset "parameters far from zero" begin
    # The curve lies near zero, and only its parameter does not. The position can be drawn. A graph over t cannot.
    o = ten(17); c = curve([t - o, (t - o)^2], :t => part(o + 1, o + 2)); g = sample_grid(c, :h => t - o; nodes=3)
    @test first.(g[:X].values) == g[:h].values == [1.0, 1.5, 2.0] && allequal(g.numbers[1]) && all(==(:connected), g[:h].links)
    @test only(plane_figure(path_layer(g; color=:h)).panels).limits[1] == (0.88, 2.12)
    words = message(() -> path_layer(g, :h)); @test occursin("t = 100000000000000001 and t = 200000000000000003/2 are the same number of type Float64", words) && occursin("for example s with t = 100000000000000001 + s", words)
    near = reparametrize(c, o + s, :s => part(1, 2)).curve; @test only(plane_figure(path_layer(sample_grid(near, :h => s; nodes=3), :h)).panels).limits[1] == (0.96, 2.04)
    for (p_, on, name) in ((surface([u - o, v, 0], :u => part(o + 1, o + 2), :v => part(1, 2)), (), "u"), (surface([u, v - o, 0], :u => part(1, 2), :v => part(o + 1, o + 2)), (), "v"))
        g = sample_grid(p_; nodes=(3, 3)); @test length(plane_figure(patch_layer(g)).panels) == 1 && occursin("no axis for $name", message(() -> patch_layer(g; over=:parameters)))
    end
    # Values of a parameter that differ stay apart on the axis, also if they agree to more than six digits.
    g = sample_grid(curve([t - ten(6), 0], :t => part(ten(6), ten(6) + 1)), :h => t - ten(6); nodes=5); f = plane_figure(path_layer(g, :h)); x, names_ = shown(f)
    @test x[1][1] ≈ -0.04 && x[1][2] ≈ 1.04 && names_[1] == "t - 10^6" && occursin("[999999.96, 1.00000104e6]", string(f))
    d = figure_record(f)["panels"][1]; @test d["axes"][1] == "t - 10^6" && d["origins"] == [1.0e6, 0.0] && d["units"] == [1.0, 1.0] && d["limits"][1][1] ≈ 999999.96
    @test !haskey(figure_record(f)["panels"][1], "camera")
end

@testset "names and numbers of an axis" begin
    @test DG.axis_frame((-4.0, -0.05)) == (origin=0.0, unit=1.0) && DG.axis_frame((1.0e7, 1.0e7 + 20)) == (origin=1.0e7, unit=1.0) && DG.axis_frame((-2.0e-9, 1.0e-9)) == (origin=0.0, unit=1.0e-9)
    @test DG.axis_frame((12345678.0, 12345679.0)) == (origin=1.234568e7, unit=1.0) && DG.axis_frame((-5.0e6 - 1, -5.0e6)) == (origin=-5.0e6, unit=1.0) && DG.axis_frame((3 - 1e-6, 3 + 1e-6)) == (origin=3.0, unit=1.0e-6)
    name(label, origin, unit=1.0) = DG.plain(DG.axis_name(label, (; origin, unit)))
    @test name("`x`", 0.0) == "x" && name("`x`", 1.0e10) == "x - 10^10" && name("`x`", -1234.5) == "x + 1234.5" && name("`x`", 0.0, 1.0e-12) == "x / 10^(-12)" && name("", 1.0e6) == "value - 10^6"
    @test name("mean curvature `H`, `N` along `X_u x X_v`", 2000.0, 1.0e5) == "(mean curvature H - 2000) / 10^5, N along X_u x X_v" && name("`f(x, y)`", 0.0, 1.0e7) == "f(x, y) / 10^7"
    @test DG.typeset(DG.axis_name("`x`", (; origin=0.0, unit=1.0e-12))) == [("x", :symbol), (" / 10", :text), ("−12", :upper)]
    @test DG.typeset("`from -1e-12 to 2.5e10`") == [("from −10", :text), ("−12", :upper), (" to 2.5×10", :text), ("10", :upper)]
    # Numbers far from zero get as many digits as it takes to tell them apart.
    @test DG.range_text((1.0e10, 1.0e10 + 1)) == "[1e10, 1.0000000001e10]" && DG.range_text((-4.0, -4/81)) == "[-4, -0.0493827]" && DG.range_text((1.0, 1.0)) == "[1, 1]"
    g = sample_grid(curve([ten(7) + t, 0], :t => part(0, 1)); nodes=3); @test DG.value_text(g[:X], 2) == "(1.00000005e7, 0, 0)" && occursin("within [1e7, 1.0000001e7]", string(g))
    @test occursin("no scale is known", message(() -> arrow_layer(sample_grid(curve([t / ten(200), 0], :t => part(0, 1)), :W => [ten(200), 0]; nodes=3), :W)))
    @test only(DG.entries(arrow_layer(sample_grid(curve([ten(-9) * t, 0], :t => part(0, 1)), :W => [1, 0]; nodes=3), :W))).text == "`W`, drawn at `2e-10` of the true length"
    @test occursin("finite difference", message(() -> ColorScale(sample_grid(curve([t, 0], :t => part(-1, 1)), :f => ten(308) * t; nodes=3)[:f])))
end

@testset "legend and caption" begin
    f = space_figure(patch_layer(ball(); color=:K), arrow_layer(ball(), :N))
    @test texts(f)[1] == "Gaussian curvature K = 1/4 (constant)" && isempty(DG.color_bars(DG.layers_of(f)))
    f = space_figure(patch_layer(ball(:reversed); color=:H)); @test texts(f) == ["mean curvature H = 1/2 (constant), N along X_v x X_u (reversed)"]
    f = space_figure(patch_layer(saddle_grid(); color=:K)); @test isempty(texts(f)) && only(DG.color_bars(DG.layers_of(f))).label == "Gaussian curvature `K`"
    @test only(DG.caption(f)) == "`X(u, v) = (u, v, v^2 - u^2)`. `u`: 21 nodes from `-1` to `1`, a part of `(-inf, inf)`. `v`: 21 nodes from `-1` to `1`, a part of `(-inf, inf)`. " *
        "All 400 cells are drawn. Gaussian curvature `K` lies between `-4` and `-0.0493827` at the nodes."
    f = plane_figure(path_layer(punctured_grid()); note="A note."); @test DG.caption(f) == ["A note.", "`alpha(t) = (t, t/t)`. `t in (-1, 1)`: 8 nodes from `-99/100` to `99/100`. 6 of 7 edges are drawn, 1 is excluded because `t != 0` is required."]
    # One graph is named by its axis. Two of them need a legend, and equal lines appear once.
    g = cubic_grid(); a_, b_ = path_layer(g, :speed), path_layer(g, :curvature; color="#f47230")
    @test isempty(texts(plane_figure(a_))) && texts(plane_figure(a_, b_, a_)) == ["speed", "curvature kappa"]
    c(sign_) = curve([2cos(t), 2sin(t), t], :t => line; torsion=sign_)
    helix(sign_) = sample_grid(c(sign_), :torsion => torsion(c(sign_)), :t => part(0, 1); nodes=3)
    @test [DG.quantity_label(helix(k)[:torsion]) for k in (:DoCarmo2016, :C3)] == ["torsion `tau`, `dB/ds = tau N`", "torsion `tau`, `dB/ds = -tau N`"]
end

@testset "typesetting" begin
    whole(s_) = join(first.(DG.typeset(s_)))
    @test DG.typeset("area `X_u x X_v`") == [("area ", :text), ("X", :symbol), ("u", :lower), (" × ", :text), ("X", :symbol), ("v", :lower)]
    @test DG.typeset("`R^2*sin(u)`") == [("R", :symbol), ("2", :upper), (" sin(", :text), ("u", :symbol), (")", :text)]
    @test whole("`3/4*pi`") == "3π/4" && whole("`1/2*pi`") == "π/2" && whole("`t in (-inf, 7*pi/4)`") == "t ∈ (−∞, 7π/4)" && whole("`2*cos(u)`") == "2cos(u)" && whole("`-1/4*sin(t)`") == "−1/4·sin(t)" && whole("`3*10^5 - 2*u`") == "3·105 − 2u" && whole("`1/10^9*u`") == "1/109·u"
    @test whole("no formula - here") == "no formula - here" && DG.plain("`K` = `1/4`") == "K = 1/4" && isempty(DG.typeset(""))
    @test DG.wrapped("one two `a + b + c` three", 9) == ["one two", "`a + b + c`", "three"] && DG.wrapped("", 9) == [""]
end

"The source, the nodes and the constants of a grid, read back from the record of a figure."
function again(d)
    s_ = d["statement"]; bound(e, inf) = e == inf ? nothing : parse_expression(e)
    on = [Symbol(i["parameter"]) => Interval(bound(i["lower"], "-inf"), bound(i["upper"], "inf"), i["lower_open"], i["upper_open"]) for i in s_["domain"]]
    kw = (; constants=Symbol.(s_["constants"]), assumptions=parse_relation.(s_["assumptions"])); xs = parse_expression.(s_["components"])
    source = s_["kind"] == "surface" ? surface(xs, on...; kw..., joint=parse_relation.(s_["joint"]), normal=Symbol(s_["normal"])) : curve(xs[1:s_["dimension"]], only(on); kw..., torsion=Symbol(s_["torsion"]))
    nodes = [parse_expression.(x) for x in d["nodes"]]
    source, length(nodes) == 1 ? nodes[1] : Tuple(nodes), [Symbol(k) => parse_expression(e) for (k, e) in d["constants"]]
end
@testset "the record repeats the figure" begin
    read_back(f) = (io = IOBuffer(); TOML.print(io, figure_record(f); sorted=true); TOML.parse(String(take!(io))))
    f = space_figure(patch_layer(ball(:reversed); color=:K), arrow_layer(ball(:reversed), :N; every=4); title="`K`", camera=(-35, 25)); d = read_back(f)
    @test d["schema"] == "DiffGeoJl.figure.1" && d["title"] == "K" && d["size"] == [900, 680] && d["panels"][1]["camera"] == Dict("azimuth_degrees" => -35.0, "elevation_degrees" => 25.0, "perspective" => 0.0)
    @test d["panels"][1]["layers"][1]["scale"]["constant"] == "1/4" && d["panels"][1]["layers"][2]["drawn_length_exact"] == "1/2" && d["panels"][1]["equal_units"] && haskey(d["environment"], "julia")
    source, nodes, constants = again(d["grids"][1]); g = sample_grid(source, :K => gaussian_curvature(source); nodes, constants)
    old = ball(:reversed)
    @test g[:X].values == old[:X].values && g[:K].values == old[:K].values && g[:X].links == old[:X].links && source.normal === :reversed
    # Letters stand for the statuses, and a key and the reasons come with them.
    f = plane_figure(path_layer(punctured_grid(9))); d = read_back(f); q = d["grids"][1]["quantities"][1]
    @test q["status"] == ["vvvvuvvvv"] && q["links"] == ["+++xx+++"] && d["key"]["status"]["u"] == "undefined" && d["key"]["links"]["x"] == "excluded"
    @test q["link_reasons"] == [Dict("state" => "excluded", "reason" => "requires t != 0", "count" => 2)] && d["panels"][1]["layers"][1]["gaps"][1]["state"] == "excluded"
    source, nodes, constants = again(d["grids"][1]); g, old = sample_grid(source; nodes, constants), punctured_grid(9)
    @test g[:X].status == old[:X].status && g[:X].links == old[:X].links && isequal(g[:X].values, old[:X].values)
end

@testset "no graphics package without a request" begin
    f, p = space_figure(path_layer(cubic_grid())), plane_figure(path_layer(cubic_grid())); folder = mktempdir()
    @test occursin("needs GLMakie or CairoMakie", message(() -> draw_figure(f))) && occursin("needs GLMakie. Load it first with `import GLMakie`", message(() -> show_figure(f)))
    @test occursin("needs GLMakie", message(() -> save_figure(joinpath(folder, "a.png"), f))) && all(x -> occursin("needs CairoMakie", message(() -> save_figure(joinpath(folder, x), p))), ("a.png", "a.svg", "a.pdf"))
    for ending in (".svg", ".pdf"); @test occursin("no depth test", message(() -> save_figure(joinpath(folder, "a" * ending), f))); end
    @test occursin("must end in", message(() -> save_figure(joinpath(folder, "a.jpg"), p))) && occursin("folder of the file", message(() -> save_figure(joinpath(folder, "x", "a.png"), p)))
    @test occursin("scale lies between", message(() -> save_figure(joinpath(folder, "a.png"), p; scale=0))) && isempty(readdir(folder))
end
