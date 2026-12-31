# Milestone M4: checked samples and figures as data, without a graphics package.
#
# Run from the directory that contains Project.toml:
#
#     julia --project=. examples/samples.jl
#
# examples/figures.jl draws such figures. It needs the environment in `graphics/`.

using DiffGeoJl

title(s) = println("\n", "="^72, "\n", s, "\n", "="^72)
"The greatest absolute value of f at the valid positions of a grid."
largest(f, g) = maximum(x -> abs(f(x...)), skipmissing(g[:X].values))

t, u, v, x, y, R = var.((:t, :u, :v, :x, :y, :R))
line = real_line()
positive_radius = (; constants=[:R], assumptions=[Relation(R, :>, 0)])

title("1. A hole breaks the line, whether a node meets it or not")
# The second coordinate equals 1 wherever it is defined. At t = 0 it is not.
punctured = curve([t, t/t, 0], :t => open_interval(-1, 1))
for n in (8, 9)
    println(sample_grid(punctured; nodes=n), "\n")
end

title("2. Each vector of a frame has its own gaps")
cubic = curve([t, t^3], :t => line)
frame = frenet_frame(cubic)
g = sample_grid(cubic, frame, :t => closed_interval(-1, 1); nodes=81)
println(g)
# At t = 0 the curvature is a valid zero. The normal has no value there.
println("t = ", g.nodes[1][41], ":  curvature ", g[:curvature].values[41], " [", g[:curvature].status[41], "],  normal ",
    g[:N].values[41], " [", g[:N].status[41], ", ", g[:N].reasons[41], "]")

title("3. A sphere of radius 2 and its two normals")
sphere = surface([R*sin(u)*cos(v), R*sin(u)*sin(v), R*cos(u)],
    :u => open_interval(0, PI), :v => open_interval(0, 2PI); positive_radius...)
for s in (sphere, reverse_normal(sphere))
    q = sample_grid(s, :K => gaussian_curvature(s), :H => mean_curvature(s), :N => unit_normal(s); constants=(:R => 2,))
    println("  K = ", q[:K].constant, ",  H = ", rpad(q[:H].constant, 5), "  ", q[:N].convention)
    println("  colours: ", ColorScale(q[:K]))
    println("  largest deviation from |X|^2 = 4 at ", length(q[:X].values), " nodes below 1e-14: ", largest((x, y, z) -> x^2 + y^2 + z^2 - 4, q) < 1e-14)
end

title("4. A saddle: a scalar that varies")
saddle = surface([u, v, v^2 - u^2], :u => line, :v => line); square = (:u => closed_interval(-1, 1), :v => closed_interval(-1, 1))
g = sample_grid(saddle, :K => gaussian_curvature(saddle), :H => mean_curvature(saddle), square...)
println(g)
println("K: ", ColorScale(g[:K]))
println("H: ", ColorScale(g[:H]))

title("5. A domain that is not a rectangle")
cap = surface([x, y, sqrt(R^2 - x^2 - y^2)], :x => line, :y => line; positive_radius..., joint=[Relation(x^2 + y^2, :<, R^2)])
g = sample_grid(cap, :K => gaussian_curvature(cap), :x => closed_interval(-2, 2), :y => closed_interval(-2, 2); nodes=(9, 9), constants=(:R => 2,))
println(g)
println("\nCells, + connected and x excluded:")
foreach(row -> println("  ", join(s === :connected ? '+' : 'x' for s in row)), eachrow(g[:X].links))

title("6. A cylinder and its development")
interval = open_interval(-PI/4, 7PI/4)
cylinder = surface([2cos(u), 2sin(u), v], :u => interval, :v => line)
for strip in (surface([2u, v, 0], :u => interval, :v => line), surface([u, v, 0], :u => interval, :v => line))
    println("  same first fundamental form as ", strip, ": ", isometric(cylinder, strip))
end

title("7. A figure as data")
g = sample_grid(saddle, :K => gaussian_curvature(saddle), :N => unit_normal(saddle), square...; nodes=(21, 21))
f = space_figure(patch_layer(g; color=:K), arrow_layer(g, :N; every=5); title="Hyperbolic paraboloid `z = v^2 - u^2`", camera=(-60, 30))
println(f)
record = figure_record(f)
println("\nlegend:   ", only(record["legend"])["text"])
println("caption:  ", only(record["caption"]))
println("camera:   azimuth ", record["panels"][1]["camera"]["azimuth_degrees"], ", elevation ", record["panels"][1]["camera"]["elevation_degrees"])
println("statuses of the first line of nodes:  ", record["grids"][1]["quantities"][1]["status"][1])
# Drawing is the only part that needs a graphics package.
try
    save_figure(joinpath(tempdir(), "saddle.png"), f)
catch e
    println("\n", sprint(showerror, e))
end
