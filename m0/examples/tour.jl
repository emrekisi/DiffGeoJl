# Run: julia --startup-file=no --project=. examples/tour.jl
using M0Trial
u, v, t, x, y = var.((:u, :v, :t, :x, :y)); R, a, b = var.((:R, :a, :b))
zero_, line = num(0), real_line()
positive(c) = Relation(c, :>, 0)
heading(s) = println("\n== ", s)

heading("C2. Circle with a non-unit-speed parameter")
w = u + u^3
println(curvature(curve([R * cos(w), R * sin(w), zero_], :u => line; constants=[:R], assumptions=[positive(R)])))

heading("C3. Helix, two torsion conventions")
for convention in (:DoCarmo2016, :C3)
    println(torsion(curve([a * cos(t), a * sin(t), b * t], :t => line; constants=[:a, :b],
        assumptions=[positive(a)], torsion=convention)))
end

heading("B1. A straight trace with a stationary parameter")
k = curvature(curve([t^3, zero_, zero_], :t => line))
println(k, "\n  at t = 0: ", evaluate_at(k, :t => 0), "\n  at t = 1: ", evaluate_at(k, :t => 1))

heading("A hole in the input, t/t on (-1, 1)")
k = curvature(curve([t, t / t, zero_], :t => open_interval(-1, 1)))
s = sample(k, [-3 // 4, -1 // 4, 1 // 4, 3 // 4])
println(k, "\n  drawable edges: ", connected_edges(k, s))

sphere(colatitude) = surface([R * sin(u) * cos(v), R * sin(u) * sin(v), R * cos(u)],
    :u => colatitude, :v => open_interval(0, 2PI); constants=[:R], assumptions=[positive(R)])
heading("S2. Sphere with 0 < u < pi")
foreach(println, compute(sphere(open_interval(0, π)), "area_density", "gaussian_curvature"))
heading("S2. Same sphere, interval for u removed")
p = sphere(line)
foreach(println, compute(p, "area_density", "gaussian_curvature"))
heading("B2. The pole, polar chart and graph chart")
println(rank_at(p, :u => 0, :v => 1))
g = surface([x, y, sqrt(R^2 - x^2 - y^2)], :x => line, :y => line; constants=[:R],
    assumptions=[positive(R)], joint=[Relation(x^2 + y^2, :<, R^2)])
println(rank_at(g, :x => 0, :y => 0), "\nK at the pole: ", evaluate_at(gaussian_curvature(g), :x => 0, :y => 0))

heading("S9. Saddle")
K = gaussian_curvature(surface([u, v, v^2 - u^2], :u => line, :v => line))
println(K, "\n  at the origin: ", evaluate_at(K, :u => 0, :v => 0))

heading("G2. Nonzero connection on a flat plane")
foreach(q -> println(q.name, " = ", q.value), christoffel(surface([u, v + a * u^2, zero_], :u => line, :v => line;
    constants=[:a], assumptions=[Relation(a, :!=, 0)])))

heading("B3. Exact rank and floating-point resolution")
e = var(:e)
p = surface([u + v, e * v, zero_], :u => line, :v => line; constants=[:e])
for (label, value, T) in (("0", 0, Float64), ("1e-10", 1 // big(10)^10, Float64),
                          ("1e-20", 1 // big(10)^20, Float64), ("1e-20", 1 // big(10)^20, BigFloat))
    println(rpad("e = $label in $T", 22), rank_at(p, :u => 0, :v => 0, :e => value; T))
end

heading("A saved request, then an archive with one altered condition")
request = load_request(joinpath(@__DIR__, "..", "requests", "hole.toml"))
mktempdir() do dir
    file = save_archive(joinpath(dir, "hole.toml"), request)
    println("replay: ", length(replay(file).discrepancies), " discrepancies")
    text = read(file, String)
    write(file, replace(text, "status = \"contradicted\"" => "status = \"proved\""; count=1))
    foreach(println, replay(file).discrepancies)
end
