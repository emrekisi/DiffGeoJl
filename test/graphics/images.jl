include("setup.jl")

# Images of figures in space. The checks use colours and extents of the pixels.

@testset "size and record" begin
    f = space_figure(segment([t, 0, 0]; color=RED); size=(300, 240)); path = joinpath(FOLDER, "size.png")
    for scale in (1, 2.5)
        @test save_figure(path, f; scale) == path && png_size(path) == round.(Int, (300, 240) .* scale)
    end
    d = TOML.parsefile(path * ".toml")
    @test d["image"]["pixels_per_unit"] == 2.5 && d["image"]["depth_test"] && startswith(d["image"]["backend"], "GLMakie") && d["image"]["file"] == "size.png" && d["schema"] == "DiffGeoJl.figure.1"
    rm(path * ".toml"); save_figure(path, f; record=false); @test !isfile(path * ".toml")
    @test occursin("no depth test", message(() -> save_figure(joinpath(FOLDER, "a.svg"), f))) && !isfile(joinpath(FOLDER, "a.svg"))
    @test all(s_ -> !s_.config.visible, GLMakie.ALL_SCREENS)
end

@testset "the front hides the back" begin
    # A green wall in the plane x = 0, a red line in front of it and a blue one behind it. From the
    # other side it is the other way round. Without the wall both lines are seen from both sides.
    wall = patch_layer(sample_grid(surface([0, u, v], :u => part(-1, 1), :v => part(-1, 1)); nodes=(5, 5)); color=GREEN, lines=false)
    lines_ = (segment([1, t - num(1//2), 0]; color=RED), segment([-1, t - num(1//2), 0]; color=BLUE)); amount(k, a_) = count(strong(k), a_)
    for (azimuth, seen, hidden) in ((20, 1, 3), (200, 3, 1))
        whole, bare = with_and_without_surface(space_figure(wall, lines_...; camera=(azimuth, 10), size=(400, 400)))
        @test amount(seen, whole) > 500 && amount(hidden, whole) == 0 && amount(2, whole) > 20_000 && amount(hidden, bare) > 500 && amount(2, bare) == 0
    end
    # The order of the layers does not matter.
    a_ = inside(space_figure(lines_..., wall; camera=(20, 10), size=(400, 400))); @test amount(1, a_) > 500 && amount(3, a_) == 0
end

@testset "lines and arrows on a surface" begin
    # On the side of the viewer the whole path is seen, as if the surface were not there. From behind
    # nothing of it is. The tube is so high that nobody can look over its edge at the inner side.
    s_ = surface([2cos(u), 2sin(u), v], :u => part(0, 2PI), :v => part(-2, 2)); tube = patch_layer(sample_grid(s_; nodes=(81, 5)); color=GREEN, lines=false)
    path = path_layer(sample_grid(curve([2cos(t), 2sin(t), t], :t => part(-num(1//2), num(1//2))); nodes=60); color=RED, marks=false)
    columns(mask) = findall(vec(any(mask; dims=1)))
    for (azimuth, seen) in ((0, true), (180, false))
        whole, bare = (strong(1).(a_) for a_ in with_and_without_surface(space_figure(tube, path; camera=(azimuth, 10), size=(400, 400))))
        @test length(columns(bare)) > 150 && all(==(1), diff(columns(bare)))
        # Only the soft edge of the line depends on the colour behind it.
        @test seen ? columns(whole) == columns(bare) && maximum(abs, extent(whole) .- extent(bare)) <= 1 && all(==(1), diff(columns(whole))) : !any(whole)
    end
    # The normal at (2, 0, 0) points to the viewer or, reversed, into the tube.
    for (side, seen) in ((s_, true), (reverse_normal(s_), false))
        g = sample_grid(side, :N => unit_normal(side); nodes=([0, PI/2, PI, 3PI/2, 2PI], [-2, 0, 2]))
        whole, bare = (strong(3).(a_) for a_ in with_and_without_surface(space_figure(tube, arrow_layer(g, :N; at=[(0, 0)], scale=1, color=BLUE); camera=(30, 20), size=(400, 400))))
        @test count(bare) > 100 && (seen ? maximum(abs, extent(whole) .- extent(bare)) <= 3 : !any(whole))
    end
end

@testset "symbols and names are whole or absent" begin
    # The point (2, 0, 0) of a tube with a dot and a name. Near the outline a depth test would cut both in two.
    s_ = surface([2cos(u), 2sin(u), v], :u => part(0, 2PI), :v => part(-2, 2)); tube = patch_layer(sample_grid(s_; nodes=(81, 5)); color=GREEN, lines=false)
    around(upto) = sample_grid(curve([2cos(t), 2sin(t), 0], :t => part(0, upto)); nodes=3); point = point_layer(around(1); at=[0], names=["P"], color=RED)
    view_(azimuth, layers...) = space_figure(layers...; camera=(azimuth, 10), size=(400, 400), labels=("", "", ""))
    amounts(a_) = (count(strong(1), a_), count(c_ -> all(<(50), c_), a_)); usual = amounts(inside(view_(0, tube, point))); @test all(>(100), usual)
    for azimuth in (0, 70, 86), a_ in with_and_without_surface(view_(azimuth, tube, point)); @test all(abs.(amounts(a_) .- usual) .< usual ./ 4); end
    for azimuth in (100, 180, -100); @test amounts(inside(view_(azimuth, tube, point))) == (0, 0); end
    @test all(>(100), amounts(inside(view_(180, point))))                                   # without the tube nothing hides them
    # Their places are pixels. Some versions of Makie give the scene that holds them the camera of the axes.
    front = filter(x -> Makie.translation(x)[][3] > 9000, axes3(draw_figure(view_(0, tube, point))).blockscene.plots); @test length(front) == 2 && all(x -> x.space[] === :pixel, front)
    # Nothing crosses a dot. From above, two lines of the grid meet behind this one.
    solid(f) = (a_ = strong(1).(inside(f)); count(a_) > 100 && all(r -> all(==(1), diff(findall(r))), [eachrow(a_); eachcol(a_)])); @test solid(space_figure(point; camera=(-90, 90), size=(400, 400)))
    # It covers the tail of an arrow that starts there, at every height of the box.
    for z in (-5, 0, 5)
        h = sample_grid(curve([t, 0, z], :t => part(0, 1)), :W => [0, 1, 0]; nodes=3); @test solid(space_figure(point_layer(h; at=[0], color=RED), arrow_layer(h, :W; at=[0], scale=1, color=BLUE); camera=(20, 10), size=(400, 400)))
    end
    # Very many symbols on a fine grid are tested pixel by pixel.
    fine = patch_layer(sample_grid(s_; nodes=(401, 60)); color=GREEN, lines=false); crowd = point_layer(sample_grid(s_, :u => part(0, 2), :v => part(-num(3//2), 1); nodes=(25, 20)); every=1, color=RED)
    @test amounts(inside(view_(57, fine, crowd)))[1] > 5000 && amounts(inside(view_(237, fine, crowd)))[1] == 0
    # The symbol at the end of a line follows the same rule.
    @test amounts(inside(view_(0, tube, path_layer(around(1); color=RED))))[2] > 100 && amounts(inside(view_(180, tube, path_layer(around(1); color=RED)))) == (0, 0)
end

@testset "an axis seen from its end has no name" begin
    ball = patch_layer(sample_grid(specialize(sphere(), :R => 2); nodes=(9, 9)))
    for (camera, end_) in (((-90, 90), :z), ((0, 0), :x), ((90, 5), :y), ((30, 20), nothing))
        ax = axes3(draw_figure(space_figure(ball; camera, size=(400, 400))))
        for d in (:x, :y, :z), part_ in (:labelvisible, :ticksvisible, :ticklabelsvisible); @test getproperty(ax, Symbol(d, part_))[] == (d !== end_); end
    end
end

@testset "equal units and arrow lengths" begin
    ball = specialize(sphere(), :R => 2)
    for camera in ((-60, 25), (10, 60), (130, -35))
        rows, columns = extent(strong(1).(inside(space_figure(patch_layer(sample_grid(ball; nodes=(61, 121)); color=RED, lines=false); camera, size=(500, 420)))))
        @test abs(rows - columns) <= 4 && rows > 300
    end
    # An arrow of the vector (0, 0, 2) in its true length is as high as a line of the length 2, and
    # half as high at the scale 1/2. Two equal lengths at different distances look equal.
    g = sample_grid(curve([0, t, 0], :t => part(0, 1)), :W => [0, 0, 2]; nodes=3)
    heights = map((1, 1//2)) do scale
        a_ = inside(space_figure(segment([0, 0, 2t]; color=RED), segment([-3, -1, 2t]; color=GREEN), arrow_layer(g, :W; at=[1], scale, color=BLUE); camera=(0, 0), size=(400, 400)); scale=3)
        Tuple(extent(strong(k).(a_))[1] for k in 1:3)
    end
    (line_, far, whole), (_, _, half) = heights
    @test abs(line_ - far) <= 0.01 * line_ && abs(whole - line_) <= 10 && abs(2half - whole) <= 12 && line_ > 300
end

@testset "far from zero, tiny and huge" begin
    # The axes show differences to a round number or multiples of a power of ten. So the same object
    # gives the same picture at every place and in every size, although the graphics card has 32 bits.
    function picture(o, f)
        s_ = surface([o + f * u, f * v - o, f * (v^2 - u^2)], :u => line, :v => line); g = sample_grid(s_, :N => unit_normal(s_), :u => part(-1, 1), :v => part(-1, 1); nodes=(9, 9))
        h = sample_grid(curve([o + f * t, f * t / 2 - o, -3f * t^2 / 4], :t => part(-1, 1)); nodes=21)
        inside(space_figure(patch_layer(g; color=GREEN, lines=false), path_layer(h; color=RED, marks=false), arrow_layer(g, :N; every=4, scale=f / 2, color=BLUE); camera=(-60, 30), size=(1200, 500)))
    end
    near = picture(num(0), num(1)); @test all(k -> count(strong(k), near) > 300, 1:3)
    for (o, f) in ((num(10)^6, num(1)), (num(10)^11, num(1)), (num(0), 1 / num(10)^25), (num(0), num(10)^25))
        a_ = picture(o, f); @test size(a_) == size(near) && all(k -> count(strong(k).(a_) .!= strong(k).(near)) <= 5, 1:3)
    end
end

@testset "a hole stays empty" begin
    # Seen from above, the strip around u = 0 shows the background. The same patch without a hole does not.
    for (f, open_) in ((u / u, true), (num(1), false))
        a_ = inside(space_figure(patch_layer(sample_grid(surface([u, v * f, 0], :u => line, :v => line), :u => part(-1, 1), :v => part(-1, 1); nodes=(12, 5)); color=RED, lines=false); camera=(-90, 90), size=(400, 400)))
        rows = [k for k in axes(a_, 1) if count(strong(1), a_[k, :]) > 100]; middle = a_[rows[length(rows)÷2], :]; k = findall(strong(1), middle)
        @test length(rows) > 200 && (maximum(diff(k)) > 0.8 * length(k) / 10) == open_
    end
end

@testset "colours of the legend" begin
    p = sphere(); g = sample_grid(p, :K => gaussian_curvature(p), :N => unit_normal(p); nodes=(21, 31), constants=(:R => 2,)); l = patch_layer(g; color=:K)
    a_ = drawn(space_figure(l, arrow_layer(g, :N); size=(500, 500)); scale=2)
    @test count(==(DG.rgb(l.scale.colors[1])), a_) > 1000              # the field in the legend has the exact colour
    q = saddle(); g = sample_grid(q, :K => gaussian_curvature(q), :u => part(-1, 1), :v => part(-1, 1)); l = patch_layer(g; color=:K)
    a_ = drawn(space_figure(l; size=(500, 500)); scale=2)
    @test all(x -> any(c_ -> maximum(abs, c_ .- DG.rgb(color_at(l.scale, x))) <= 2, a_), (-3.9, -3, -2, -1, -0.1))  # so has the bar
end
