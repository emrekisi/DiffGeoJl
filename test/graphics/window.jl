include("setup.jl")

# The window for the desktop, kept invisible.
blocks(T) = filter(x -> x isa T, Makie.current_figure().content)
picture(w) = copy(Makie.colorbuffer(w))

@testset "slider and rotation" begin
    c_ = curve([2cos(t), 2sin(t), t], :t => line); g = sample_grid(c_, frenet_frame(c_), :t => part(0, 4PI); nodes=81)
    w = show_figure(space_figure(path_layer(g), frame_layers(g; at=[PI])); visible=false)
    @test isopen(w) && !w.config.visible && Makie.current_backend() === GLMakie
    s_ = only(blocks(Makie.Slider)); @test s_.value[] == 21 && length(s_.range[]) == 81            # the frame starts at t = pi
    before = picture(w); Makie.set_close_to!(s_, 61); after = picture(w); @test s_.value[] == 61 && count(before .!= after) > 200
    only(blocks(Makie.Axis3)).azimuth[] += 1; @test count(picture(w) .!= after) > 2000
    Timer(_ -> close(w), 0.2); wait(w); @test timedwait(() -> !isopen(w), 10) === :ok
end

@testset "symbols follow the viewer" begin
    # A dot on a tube disappears when the view is turned to the other side, and returns.
    tube = patch_layer(sample_grid(surface([2cos(u), 2sin(u), v], :u => part(0, 2PI), :v => part(-2, 2)); nodes=(41, 5)))
    dot = point_layer(sample_grid(curve([2cos(t), 2sin(t), 0], :t => part(0, 1)); nodes=3); at=[0], color=RED)
    w = show_figure(space_figure(tube, dot; camera=(0, 10), size=(400, 400)); visible=false); axis = only(blocks(Makie.Axis3))
    amount() = count(x -> x.r > 0.6 && x.g < 0.3 && x.b < 0.3, picture(w)); front = amount()
    axis.azimuth[] += pi; behind = amount(); axis.azimuth[] -= pi
    @test front > 25 && behind == 0 && abs(amount() - front) <= 5; close(w)
end

@testset "the slider visits valid samples only" begin
    c_ = curve([t, 1 / t], :t => line); g = sample_grid(c_, frenet_frame(c_), :t => part(-2, 2); nodes=9)
    w = show_figure(plane_figure(path_layer(g), arrow_layer(g, :T)); visible=false); s_ = only(blocks(Makie.Slider))
    @test length(s_.range[]) == 8 && (picture(w); true); close(w)
    # A vector can be missing where another one exists. Its arrow disappears there, and the others stay.
    c_ = curve([t, t^3], :t => line); g = sample_grid(c_, frenet_frame(c_), :t => part(-1, 1); nodes=9)
    w = show_figure(plane_figure(path_layer(g), frame_layers(g, (:T, :N))); visible=false); s_ = only(blocks(Makie.Slider)); orange = Makie.to_color(DG.SERIES[2])
    amount() = count(x -> abs(x.r - orange.r) + abs(x.g - orange.g) + abs(x.b - orange.b) < 0.02, picture(w))
    Makie.set_close_to!(s_, 4); there = amount(); Makie.set_close_to!(s_, 5); gone = amount(); Makie.set_close_to!(s_, 6)
    @test length(s_.range[]) == 9 && there > gone + 50 && amount() > gone + 50; close(w)
end

@testset "pointing at a sample" begin
    p = saddle(); g = sample_grid(p, :K => gaussian_curvature(p), :u => part(-1, 1), :v => part(-1, 1); nodes=(5, 5))
    w = show_figure(space_figure(patch_layer(g; color=:K); camera=(-90, 90), size=(500, 500)); visible=false); picture(w); figure = Makie.current_figure(); inspector = figure.scene.data_inspector
    box = only(blocks(Makie.Axis3)).scene.viewport[]; middle = Float64.(minimum(box) .+ Makie.widths(box) ./ 2)
    Makie.events(figure).mouseposition[] = Tuple(middle .+ (9, 14)); sleep(0.5)
    words = string(inspector.plot.text[]); x, y = parse.(Float64, match(r"u = (\S+), v = (\S+)", replace(words, r"(-?\d+)/(\d+)" => m -> string(parse(Int, split(m, '/')[1]) / parse(Int, split(m, '/')[2])))).captures)
    @test inspector.plot.visible[] && (x, y) in Iterators.product((0, 0.5), (0, 0.5)) && occursin("K = $(DG.short_number(-4 / (1 + 4x^2 + 4y^2)^2))", words)
    close(w)
end
