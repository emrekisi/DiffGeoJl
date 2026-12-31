# Milestone M4: figures with GLMakie and CairoMakie.
#
# This script needs the environment in `graphics/`. Run from the directory that
# contains Project.toml:
#
#     julia --project=graphics examples/figures.jl
#     julia --project=graphics examples/figures.jl my_folder
#     julia --project=graphics examples/figures.jl my_folder window
#
# The files go to the given folder, or to a new temporary one. Beside each image lies
# its record, a TOML file. No window opens unless the word `window` is added. The script
# then shows the last figure and waits until its window is closed.

using DiffGeoJl
import GLMakie, CairoMakie                  # `import`, because both packages export a name `surface`
using OrdinaryDiffEqTsit5: Tsit5

const FOLDER = isempty(ARGS) ? mktempdir(; cleanup=false) : mkpath(abspath(ARGS[1]))
title(s) = println("\n", "="^72, "\n", s, "\n", "="^72)
function save(name, f; options...)
    save_figure(joinpath(FOLDER, name), f; options...)
    println("saved ", name, " and ", name, ".toml")
end

t, u, v, R = var.((:t, :u, :v, :R))
line = real_line()

title("1. Both unit normals of a sphere of radius 2")
sphere = surface([R*sin(u)*cos(v), R*sin(u)*sin(v), R*cos(u)], :u => open_interval(0, PI), :v => open_interval(0, 2PI);
    constants=[:R], assumptions=[Relation(R, :>, 0)])
# A quarter is left out, so that the inner side can be seen.
views = map((sphere, reverse_normal(sphere)), ("`N` along `X_u x X_v`", "reversed")) do s, name
    g = sample_grid(s, :K => gaussian_curvature(s), :H => mean_curvature(s), :N => unit_normal(s), :v => closed_interval(PI/100, 3PI/2);
        nodes=(41, 61), constants=(:R => 2,))
    println(g[:N].convention, ":  K = ", g[:K].constant, ",  H = ", g[:H].constant)
    space_figure(patch_layer(g; color=:K), arrow_layer(g, :N; every=(8, 10)); title=name, camera=(-35, 25))
end
save("sphere.png", side_by_side(views...; title="Both unit normals of a sphere of radius 2", same_limits=true))

title("2. A saddle: the surface, and a map without light and shade")
saddle = surface([u, v, v^2 - u^2], :u => line, :v => line)
g = sample_grid(saddle, :K => gaussian_curvature(saddle), :H => mean_curvature(saddle), :u => closed_interval(-1, 1), :v => closed_interval(-1, 1))
save("saddle.png", space_figure(patch_layer(g; color=:K); title="Hyperbolic paraboloid `z = v^2 - u^2`", camera=(-60, 30)))
maps = side_by_side(plane_figure(patch_layer(g; color=:K, over=:parameters); title="Gaussian curvature"),
    plane_figure(patch_layer(g; color=:H, over=:parameters); title="Mean curvature"); title="Curvatures of `z = v^2 - u^2`", size=(1040, 560))
println(maps)
save("saddle_maps.svg", maps)
save("saddle_maps.pdf", maps)

title("3. A geodesic of the cylinder with its initial velocity, and the developed strip")
interval = open_interval(-PI/4, 7PI/4)
cylinder = surface([2cos(u), 2sin(u), v], :u => interval, :v => line)
strip = surface([2u, v, 0], :u => interval, :v => line)
println("isometric(cylinder, strip): ", isometric(cylinder, strip))
start = geodesic_problem(cylinder, (1, 1), :u => 0, :v => 0)
trajectory = numerical_solution(start, 3PI/4; method=Tsit5(), at=[k*PI/32 for k in 0:24])
part = :v => closed_interval(-1//2, 3)
"The same layers for a place: the patch, the path, its velocity at t = 0 and three corresponding points."
function layers(patch, place, name; offset)
    g = sample_grid(trajectory, place)
    (patch_layer(sample_grid(patch, part; nodes=(81, 21)); label=name), path_layer(g; label="geodesic `u = v = t`"),
        arrow_layer(g, :V; at=[0], scale=1, color="#f47230", label="initial velocity"),
        point_layer(g; at=[0, PI/2, 3PI/4], names=["`0`", "`pi/2`", "`3*pi/4`"], offset, label="position at the time beside it"))
end
rolled = space_figure(layers(cylinder, cylinder, "cylinder of radius 2"; offset=[(-9, 8), (-9, 8), (10, 4)])...; title="On the cylinder", camera=(52, 30))
flat = plane_figure(layers(strip, (2u, v), "developed cylinder, isometric to it"; offset=(-9, 8))...; title="Developed strip", size=(760, 480))
save("cylinder.png", side_by_side(rolled, flat; title="A geodesic of the cylinder and its development", size=(1100, 640)))
save("strip.svg", flat)
save("strip.pdf", flat)
g = sample_grid(trajectory, cylinder); X = g[:X].values
println("distance from x^2 + y^2 = 4 below 1e-14 at all ", length(X), " states: ", maximum(p -> abs(p[1]^2 + p[2]^2 - 4), X) < 1e-14)
exact = (2cos(3pi/4), 2sin(3pi/4), 3pi/4)
println("distance of the last state from the exact end point below 1e-7: ", hypot((X[end] .- exact)...) < 1e-7)

title("4. The same geodesic up to the end of the chart")
around = numerical_solution(start, 2PI; method=Tsit5(), at=[k*PI/32 for k in 0:64])
g = sample_grid(around, cylinder)
println(g)
patch = patch_layer(sample_grid(cylinder, :v => closed_interval(0, 6); nodes=(81, 21)))
save("exit.png", space_figure(patch, path_layer(g; label="geodesic"); title="Exit from the chart", camera=(-20, 25), size=(700, 700)))

title("5. A curve with an inflection: one vector of the frame has a gap")
cubic = curve([t, t^3], :t => line)
g = sample_grid(cubic, frenet_frame(cubic), :t => closed_interval(-1, 1); nodes=201)
arrows = frame_layers(g, (:T, :N); at=[-1, -1//2, 0, 1//2, 1], scale=1//4)
save("cubic.svg", plane_figure(path_layer(g; color="#7a828b", label="`y = x^3`"), arrows; title="Tangent and normal of a cubic"))
save("curvature.svg", plane_figure(path_layer(g, :curvature); title="Curvature of `y = x^3`"))
punctured = curve([t, t/t, 0], :t => open_interval(-1, 1))
save("gap.svg", plane_figure(path_layer(sample_grid(punctured; nodes=40)); title="A hole between two nodes", size=(760, 400)))

title("6. A moving frame")
helix = curve([2cos(t), 2sin(t), t], :t => line)
g = sample_grid(helix, frenet_frame(helix), :t => closed_interval(0, 4PI); nodes=241)
frame(; choice...) = space_figure(path_layer(g; color="#7a828b", label="helix"), frame_layers(g; choice...); title="Frenet frame of a helix", size=(700, 800))
println(frame(every=30))
save("helix.png", frame(every=30))
println("\nThe files are in ", FOLDER)

# In the window a slider moves the frame, and the mouse turns the view.
"window" in ARGS && wait(show_figure(frame(at=[0])))
