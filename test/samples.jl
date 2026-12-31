include("surface_setup.jl")
using Random: Xoshiro

# Checked samples without a graphics package: nodes, statuses, links, values and bounds.
message(f) = try f(); "no error" catch e; e isa Union{ProblemError,LimitError} ? sprint(showerror, e) : rethrow() end
part(a, b) = closed_interval(a, b)
punctured() = curve([t, t / t, 0], :t => open_interval(-1, 1))
cubic() = curve([t, t^3], :t => line)
statuses(q) = Set(q.status)
"The edges that are not connected, as pairs of numbers."
broken(g, name=:X) = [(g.numbers[1][k], g.numbers[1][k+1]) for (k, s) in enumerate(g[name].links) if s !== :connected]
"A sample agrees with a 512-bit number to about 15 digits."
same(x, z) = abs(x - z) <= 2e-15 * max(1, abs(z))

@testset "no graphics package" begin
    @test all(k -> Base.get_extension(DiffGeoJl, k) === nothing, (:DiffGeoJlMakieExt, :DiffGeoJlGLMakieExt, :DiffGeoJlCairoMakieExt))
    @test !any(id -> id.name in ("Makie", "GLMakie", "CairoMakie"), keys(Base.loaded_modules))
end

@testset "nodes and ends" begin
    g = sample_grid(sphere(); nodes=(3, 5), constants=(:R => 1,))
    @test text.(g.nodes[1]) == ["1/200*pi", "1/2*pi", "199/200*pi"] && g.ends == ((:open, :open), (:open, :open))
    @test g.numbers[2] ≈ 2pi .* [1/200, 101/400, 1/2, 299/400, 199/200]
    g = sample_grid(curve([t, 0], :t => part(0, 1)); nodes=5)
    @test g.nodes[1] == num.([0, 1//4, 1//2, 3//4, 1]) && g.ends == ((:closed, :closed),)
    @test sample_grid(curve([t, 0], :t => part(0, 1)), :t => part(0, 1//2); nodes=2).ends == ((:closed, :cut),)
    @test sample_grid(curve([t, 0], :t => open_interval(0, 1)); nodes=3, inset=1//4).nodes[1] == num.([1//4, 1//2, 3//4])
    @test sample_grid(cubic(), :t => open_interval(0, 1); nodes=2).ends == ((:open, :open),)
    # A list of exact nodes. Two of them lie outside the declared interval, which is a status and no error.
    g = sample_grid(curve([t, 0], :t => part(0, 1)); nodes=[-1, 0, 1//3, 1, PI])
    @test g[:X].status == [:outside_domain, :valid, :valid, :valid, :outside_domain] && g[:X].links == [:excluded, :connected, :connected, :excluded]
    @test ismissing(g[:X].values[1]) && g[:X].reasons[[1, 5]] == ["requires t >= 0", "requires t <= 1"]
    for (wrong, words) in ((() -> sample_grid(cubic()), "unbounded"), (() -> sample_grid(punctured(), :t => part(-2, 1)), "not"),
        (() -> sample_grid(cubic(); nodes=[1, 0]), "must increase"), (() -> sample_grid(cubic(); nodes=[0, 1 / num(0)]), "not defined"),
        (() -> sample_grid(cubic(); nodes=[0]), "two nodes"), (() -> sample_grid(cubic(), :t => part(0, 1); nodes=1), "two nodes"),
        (() -> sample_grid(cubic(), :t => part(0, 1); nodes=[0, 1]), "either a range or a list"), (() -> sample_grid(cubic(), :s => part(0, 1)), "not a parameter"),
        (() -> sample_grid(cubic(), :t => part(0, 1), :t => part(0, 2)), "given twice"), (() -> sample_grid(punctured(); inset=0.1), "fraction"),
        (() -> sample_grid(punctured(); inset=1//2), "fraction"), (() -> sample_grid(saddle(), :u => part(0, 1), :v => part(0, 1); nodes=5), "each of the 2"),
        (() -> sample_grid(saddle(), :u => part(0, 1), :v => part(0, 1); nodes=(300, 300)), "more than"), (() -> sample_grid(cubic(), :t => part(0, 1); nodes=10^15), "more than"), (() -> sample_grid(cubic(), :t => part(1, 1); nodes=3), "positive length"), (() -> sample_grid(cubic(); nodes=[s, 1]), "s"))
        @test occursin(words, message(wrong))
    end
end

@testset "constants" begin
    @test occursin("samples need a value for R", message(() -> sample_grid(sphere())))
    @test occursin("violate the assumption R > 0", message(() -> sample_grid(sphere(); constants=(:R => -1,))))
    p = sphere(); g = sample_grid(p, :K => gaussian_curvature(p); nodes=(3, 3), constants=(:R => 2,))
    @test g.source === p && g.constants == Dict(:R => num(2)) && g[:K].formula == "1/R^2" && g[:K].constant == "1/4"
end

@testset "a hole breaks the line on every grid" begin
    # The edges that contain t = 0 are known exactly from the nodes.
    for n in 2:23
        g = sample_grid(punctured(); nodes=n); zero_ = num(0) in g.nodes[1]
        @test broken(g) == [(a, b) for (a, b) in zip(g.numbers[1], g.numbers[1][2:end]) if a <= 0 <= b] && length(broken(g)) == 1 + zero_
        @test all(==(:excluded), filter(!=(:connected), g[:X].links)) && all(w -> isempty(w) || w == "requires t != 0", g[:X].link_reasons)
        @test all(x -> ismissing(x[2]) ? x[1] == 0 : x[2] == (x[1], 1.0, 0.0), zip(g.numbers[1], g[:X].values))
    end
    # The same after a shift, where no node lies at the hole and the hole is no rational number.
    g = sample_grid(curve([t, 1 / (t^2 - 2)], :t => part(0, 2)); nodes=12)
    @test only(broken(g))[1] < sqrt(2) < only(broken(g))[2] && Set(g[:X].status) == Set([:valid])
end

@testset "holes without an exact value" begin
    # cos(t) = t has a solution near 0.739 that is no exact number. Rule B3 finds it by its two signs,
    # also under a square, since the factors are examined.
    for f in (cos(t) - t, (cos(t) - t)^2)
        g = sample_grid(curve([t, 1 / f], :t => part(0, 1)); nodes=9)
        @test only(broken(g))[1] < 0.7390851332151607 < only(broken(g))[2] && :excluded in g[:X].links
    end
    # exp(x) - 1 - x vanishes at x = 0 without a change of sign. If no node lies there, nothing is
    # proved in either direction, and the edge is not drawn. At a node the zero is found.
    z = t - num(3//7); f = exp(z) - 1 - z
    g = sample_grid(curve([t, 1 / f], :t => part(-1, 2)); nodes=8)
    @test only(broken(g)) == (2/7, 5/7) && g[:X].links[4] === :unresolved && startswith(g[:X].link_reasons[4], "not proved between the nodes")
    g = sample_grid(curve([t, 1 / f], :t => part(-1, 2)); nodes=[-1, 0, 3//7, 1, 2])
    @test g[:X].status[3] === :undefined && broken(g) == [(0.0, 3/7), (3/7, 1.0)] && g[:X].links[2:3] == [:excluded, :excluded]
end

@testset "each vector of a frame has its own mask" begin
    c = cubic(); g = sample_grid(c, frenet_frame(c), :t => part(-1, 1); nodes=21)
    @test keys(g) == [:X, :T, :N, :B, :speed, :curvature, :torsion]
    @test all(n -> all(==(:connected), g[n].links) && statuses(g[n]) == Set([:valid]), (:X, :T, :speed, :curvature))
    @test all(n -> broken(g, n) == [(-0.1, 0.0), (0.0, 0.1)] && g[n].status[11] === :undefined && ismissing(g[n].values[11]), (:N, :B, :torsion))
    # A zero that is proved is a value. It is not the same as a value that does not exist.
    @test g[:curvature].values[11] === 0.0 && g[:curvature].status[11] === :valid && g[:torsion].values[10] === 0.0
    @test g[:N].values[10][2] < 0 < g[:N].values[12][2]
    cusp = curve([t^2, t^3], :t => line); g = sample_grid(cusp, frenet_frame(cusp), :t => part(-1, 1); nodes=10)
    @test isempty(broken(g)) && all(n -> broken(g, n) == [(-1/9, 1/9)], (:T, :N, :curvature))
    straight = curve([t, 2t, 0], :t => line); g = sample_grid(straight, frenet_frame(straight), :t => part(0, 1); nodes=3)
    @test statuses(g[:T]) == Set([:valid]) && statuses(g[:N]) == Set([:undefined]) && g[:N].links == [:excluded, :excluded] && bounds(g, :N) === nothing
end

@testset "values against an independent route" begin
    helix = curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b], assumptions=[Relation(a, :>, 0), Relation(b, :>, 0)])
    for (c, constants) in ((helix, (:a => 2, :b => 1)), (curve([t, t^2, t^3], :t => line), ()))
        g = sample_grid(c, frenet_frame(c), :t => part(1//3, 2); nodes=4, constants)
        for (k, z) in enumerate(g.nodes[1])
            n = numeric_frame(c, z, constants)
            @test all(p -> all(same.(g[p[1]].values[k], getfield(n, p[2]))), ((:T, :tangent), (:N, :normal), (:B, :binormal), (:speed, :speed), (:curvature, :curvature), (:torsion, :torsion)))
        end
    end
    for s_ in (saddle(), reverse_normal(saddle()), torus(), specialize(sphere(), :R => 2))
        g = sample_grid(s_, :K => gaussian_curvature(s_), :H => mean_curvature(s_), :N => unit_normal(s_), :u => part(1//5, 1), :v => part(1//7, 2); nodes=(3, 3))
        for I in CartesianIndices((3, 3))
            n = setprecision(() -> numeric_patch(s_, g.nodes[1][I[1]], g.nodes[2][I[2]]), BigFloat, 512)
            @test same(g[:K].values[I], n.gaussian_curvature) && same(g[:H].values[I], n.mean_curvature) && all(same.(g[:N].values[I], n.unit_normal))
        end
    end
end

@testset "constant and varying scalars" begin
    for (s_, H) in ((sphere(), "-1/2"), (reverse_normal(sphere()), "1/2"))
        g = sample_grid(s_, :K => gaussian_curvature(s_), :H => mean_curvature(s_), :N => unit_normal(s_); constants=(:R => 2,))
        @test g[:K].constant == "1/4" && g[:H].constant == H && bounds(g, :K) == (0.25, 0.25) && all(==(:connected), g[:N].links) && length(g[:X].links) == 1600
        @test maximum(x -> abs(sum(abs2, x) - 4), g[:X].values) < 4e-15
        @test all(((x, n),) -> all(isapprox.(n, (s_.normal === :ordered ? 1 : -1) .* x ./ 2; atol=1e-15)), zip(g[:X].values, g[:N].values))
    end
    g = sample_grid(saddle(), :K => gaussian_curvature(saddle()), :u => part(-1, 1), :v => part(-1, 1))
    @test g[:K].constant === nothing && bounds(g, :K) == (-4.0, -4/81) && g[:K].values[21, 21] == -4.0
    g = sample_grid(torus(), :K => gaussian_curvature(torus()); nodes=([0, 1], [0, PI/2, PI]))
    @test collect(g[:K].values[1, :]) == [1/3, 0.0, -1.0]
    @test bounds(g) isa NTuple{3,Tuple{Float64,Float64}}
end

@testset "no number is invented" begin
    # exp(exp(t)) exceeds the largest Float64 from t = 6.57 on, and 1/exp(exp(t)) falls below the least one from 6.62 on.
    for f in (exp(exp(t)), exp(-exp(t)))
        g = sample_grid(curve([t, 0], :t => part(0, 8)), :f => f; nodes=9)
        @test g[:f].status[8:9] == [:numerically_unresolved, :numerically_unresolved] && ismissing(g[:f].values[9]) && !ismissing(g[:f].values[7])
        @test g[:f].links[7:8] == [:unresolved, :unresolved] && g[:f].links[6] === :connected && all(==(:connected), g[:X].links)
    end
    # The difference of two nearly equal numbers keeps its digits.
    g = sample_grid(curve([t, 0], :t => part(0, 1)), :f => sqrt(1 + t / big(10)^30) - 1; nodes=3)
    @test g[:f].values[1] === 0.0 && isapprox(g[:f].values[3], 5e-31; rtol=1e-12)
    @test all(q -> all(x -> ismissing(x[1]) == !DG.drawable(x[2]), zip(q.values, q.status)), g.quantities)
end

@testset "cells" begin
    # A disc is convex, so a cell lies in it exactly if its four corners do.
    g = sample_grid(cap(), :K => gaussian_curvature(cap()), :x => part(-2, 2), :y => part(-2, 2); nodes=(18, 21), constants=(:R => 2,))
    inside(I) = DG.rational_value(g.nodes[1][I[1]])^2 + DG.rational_value(g.nodes[2][I[2]])^2 < 4
    @test all(I -> (g[:X].status[I] === :valid) == inside(I), CartesianIndices((18, 21)))
    @test all(I -> g[:X].links[I] === (all(inside, DG.corners_of(I)) ? :connected : :excluded), CartesianIndices((17, 20)))
    @test g[:K].links == g[:X].links && bounds(g, :K) == (0.25, 0.25)
    # The line u = 0 is missing, with nodes on it and without.
    hole = surface([u, v * (u / u), 0], :u => line, :v => line)
    for n in (6, 7)
        g = sample_grid(hole, :u => part(-1, 1), :v => part(-1, 1); nodes=(n, 3))
        @test [all(==(:excluded), g[:X].links[k, :]) for k in 1:n-1] == [x <= 0 <= y for (x, y) in zip(g.numbers[1], g.numbers[1][2:end])]
    end
    # An excluded disc of radius 1/10 inside a single cell. All nodes are valid.
    island = surface([x, y, 0], :x => line, :y => line; joint=[Relation((x - 1//7)^2 + (y - 1//9)^2, :>, 1//100)])
    g = sample_grid(island, :x => part(-1, 1), :y => part(-1, 1); nodes=(5, 5))
    @test statuses(g[:X]) == Set([:valid]) && findall(!=(:connected), g[:X].links) == [CartesianIndex(3, 3)] && g[:X].links[3, 3] === :excluded
    # The cone has no normal at its tip. The surface is drawn there, and the normal is not.
    cone = surface([u * cos(v), u * sin(v), u], :u => line, :v => line)
    g = sample_grid(cone, :N => unit_normal(cone), :u => part(-1, 1), :v => part(0, 1); nodes=(4, 3))
    @test all(==(:connected), g[:X].links) && [all(==(:excluded), g[:N].links[k, :]) for k in 1:3] == [false, true, false]
end

"The least and the greatest value of a polynomial of degree 2 on a rectangle, in rational arithmetic. They lie at corners or where derivatives vanish."
function extremes((uu, uv, vv, u1, v1, c1), (u_lo, u_hi), (v_lo, v_hi))
    f(x_, y_) = uu * x_^2 + uv * x_ * y_ + vv * y_^2 + u1 * x_ + v1 * y_ + c1; found = [f(x_, y_) for x_ in (u_lo, u_hi) for y_ in (v_lo, v_hi)]
    take(x_, y_) = u_lo <= x_ <= u_hi && v_lo <= y_ <= v_hi && push!(found, f(x_, y_))
    iszero(uu) || foreach(y_ -> take(-(uv * y_ + u1) / 2uu, y_), (v_lo, v_hi)); iszero(vv) || foreach(x_ -> take(x_, -(uv * x_ + v1) / 2vv), (u_lo, u_hi))
    d = 4uu * vv - uv^2; iszero(d) || take((uv * v1 - 2vv * u1) / d, (uv * u1 - 2uu * v1) / d)
    extrema(found)
end
@testset "random edges and cells against rational arithmetic" begin
    # Here the truth is known for every edge and cell. None of them may be called connected or excluded wrongly.
    rng = Xoshiro(2016); seen = Dict((truth, s_) => 0 for truth in (true, false) for s_ in (:connected, :excluded, :unresolved))
    function compare(q, node_fails, link_fails)
        @test (q.status .=== :valid) == .!node_fails
        for (s_, fails) in zip(q.links, link_fails); seen[(!fails, s_)] += 1; end
    end
    for _ in 1:40                       # polynomials with known zeros, some of them double
        zeros_ = [rand(rng, -9:9) // rand(rng, 1:7) for _ in 1:rand(rng, 1:3)]; powers = rand(rng, 1:2, length(zeros_)); sign_ = rand(rng, (-1, 1))
        f(x_) = sign_ * (x_^2 + 1//9) * prod((x_ - z)^k for (z, k) in zip(zeros_, powers)); vanishes(lo, hi) = any(z -> lo <= z <= hi, zeros_)
        negative(lo, hi) = (cuts = sort([lo; filter(z -> lo < z < hi, zeros_); hi]); any(<(0), f.([cuts; (cuts[1:end-1] .+ cuts[2:end]) .// 2])))
        g = sample_grid(curve([t, 0], :t => line), :inverse => 1 / f(t), :root => sqrt(f(t)), :t => part(-2, 2); nodes=rand(rng, 4:12)); xs = DG.rational_value.(g.nodes[1])
        for (name, fails) in ((:inverse, vanishes), (:root, negative)); compare(g[name], fails.(xs, xs), fails.(xs[1:end-1], xs[2:end])); end
    end
    for _ in 1:40                       # the inverse of a quadratic function on a patch
        q = [rand(rng, -3:3, 5); rand(rng, (-2, -1, 1, 2))] .// rand(rng, 1:4, 6); f = num(q[1]) * u^2 + num(q[2]) * u * v + num(q[3]) * v^2 + num(q[4]) * u + num(q[5]) * v + num(q[6])
        g = sample_grid(surface([u, v, 0], :u => part(-2, 2), :v => part(-2, 2)), :inverse => 1 / f; nodes=(rand(rng, 4:8), rand(rng, 4:8))); xs, ys = map(n -> DG.rational_value.(n), g.nodes)
        fails(x_, y_) = (b_ = extremes(q, x_, y_); b_[1] <= 0 <= b_[2])
        compare(g[:inverse], [fails((x_, x_), (y_, y_)) for x_ in xs, y_ in ys], [fails((xs[i], xs[i+1]), (ys[j], ys[j+1])) for i in 1:length(xs)-1, j in 1:length(ys)-1])
    end
    @test seen[(false, :connected)] == seen[(true, :excluded)] == 0 && seen[(true, :connected)] > 1000 && seen[(false, :excluded)] > 300
    @test seen[(true, :unresolved)] + seen[(false, :unresolved)] < 0.05 * sum(values(seen))
end

@testset "quantities that can be sampled" begin
    p = saddle(); range_ = (:u => part(0, 1), :v => part(0, 1)); grid(what...) = sample_grid(p, what..., range_...; nodes=(2, 2))
    g = grid(:f => u + v, :W => [u, v], :Z => (1, 0, u))
    @test g[:f].values == [0.0 1.0; 1.0 2.0] && g[:W].values[2, 2] == (1.0, 1.0, 0.0) && g[:Z].values[2, 1] == (1.0, 0.0, 1.0)
    @test haskey(g, :f) && !haskey(g, :K) && occursin("There are :X, :f, :W, :Z", message(() -> g[:K]))
    for (what, words) in ((:K => gaussian_curvature(sphere()), "another curve or patch"), (:H => mean_curvature(reverse_normal(p)), "opposite normal"), (:N => unit_normal(reverse_normal(p)), "opposite normal"),
        (:X => u, "stand for the position"), (:f => t, "t"), (:f => "u", "must be a scalar or vector"), (u + v, "given with a name"), (:f => [u, v, u, v], "must be a scalar or vector"), (:f => 1 / (u - u), "defined nowhere"))
        @test occursin(words, message(() -> grid(what)))
    end
    @test occursin("used twice", message(() -> grid(:f => u, :f => v)))
    # The Gaussian curvature does not depend on the normal, but a reversed patch is another statement.
    @test grid(:K => gaussian_curvature(p; method=:metric))[:K].values == grid(:K => gaussian_curvature(p))[:K].values
    # Both signs of the torsion can be sampled on the same curve.
    helix(torsion) = curve([2cos(t), 2sin(t), t], :t => line; torsion)
    c = helix(:DoCarmo2016); g = sample_grid(c, :a => torsion(c), :b => torsion(helix(:C3)), :t => part(0, 1); nodes=2)
    @test (g[:a].constant, g[:b].constant) == ("-1/5", "1/5") && g[:a].convention != g[:b].convention
end

@testset "patches with the same metric" begin
    i = open_interval(0, 2PI); s2 = surface([2cos(u), 2sin(u), v], :u => i, :v => line)
    @test isometric(s2, surface([2u, v, 0], :u => i, :v => line)) && isometric(s2, reverse_normal(s2))
    @test !isometric(s2, surface([u, v, 0], :u => i, :v => line)) && !isometric(s2, surface([2x, y, 0], :x => i, :y => line)) && !isometric(saddle(), graph(num(0)))
end

@testset "reading a grid" begin
    @test DG.chains([true, true, false, true, true, true], [true, false, false, true, false]) == [1:2, 4:5, 6:6]
    @test DG.chains(Bool[], Bool[]) == UnitRange{Int}[]
    g = sample_grid(punctured(); nodes=9); b = only(DG.breaks(g[:X]))
    @test (b.from, b.to, b.state, b.reason) == (4, 6, :excluded, "requires t != 0")
    @test occursin("8 of 9 nodes valid, 6 of 8 edges connected", string(g)) && occursin("both ends are open", string(g))
    @test startswith(string(g[:X]), "Samples of X: 8 of 9 nodes valid, 6 of 8 edges connected, within [-0.99, 0.99]")
end
