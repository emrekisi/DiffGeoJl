# Milestone M2: surface patches in three-space.
#
# Run from the directory that contains Project.toml:
#
#     julia --project=. examples/surfaces.jl
#
# Sections 1 to 6 work through the sphere. Every number is exact except the
# floating-point samples in section 4 and the rank diagnostic in section 10.

using DiffGeoJl

title(s) = println("\n", "="^72, "\n", s, "\n", "="^72)
"Show the expression and then its value."
macro display_line(e)
    :(println($(replace(string(e), "\n" => " ")), "\n  -> ", replace(string($(esc(e))), "\n" => "\n     ")))
end

u, v, s, t, x, y, R, a = var.((:u, :v, :s, :t, :x, :y, :R, :a))
positive_radius = (; constants=[:R], assumptions=[Relation(R, :>, 0)])

title("1. The sphere of radius R in polar coordinates")
sphere = surface([R*sin(u)*cos(v), R*sin(u)*sin(v), R*cos(u)],
    :u => open_interval(0, PI), :v => open_interval(0, 2PI); positive_radius...)
println(surface_report(sphere))
println("\nExact checks of the calculation:")
foreach(p -> println("  ", rpad(p.first, 34), p.second), surface_identities(sphere))
# The ordered normal happens to point away from the centre: N = X/R.
println("\nN = X/R: ", equivalent(unit_normal(sphere), [c/R for c in coordinates(sphere)]))

title("2. What changes when the normal is reversed")
inward = reverse_normal(sphere)
formula(q) = first(split(string(q), "   ["))
for f in (second_form, shape_operator, mean_curvature, gaussian_curvature, mean_curvature_vector)
    println(string(f), "\n  ordered    ", formula(f(sphere)), "\n  reversed   ", formula(f(inward)))
end

title("3. Without the bounds 0 < u < pi")
free = surface(coordinates(sphere), :u => real_line(), :v => real_line(); positive_radius...)
# The absolute value stays, and the rank condition cannot be removed.
@display_line area_density(free)
@display_line unit_normal(free)
@display_line gaussian_curvature(free)
@display_line mean_curvature(free)
# A smaller domain is a new calculation with its own justification.
again = restrict(free, :u => open_interval(0, PI))
@display_line area_density(again)

title("4. Numbers for a sphere of radius 2")
K = gaussian_curvature(sphere)
@display_line evaluate_at(K, :u => PI/3, :v => 1, :R => 2)
@display_line gaussian_curvature(specialize(sphere, :R => 2))
# The path u = 1 + t, v = 2t has velocity X_u + 2 X_v. Its squared speed at u = pi/6:
@display_line evaluate_at(metric(sphere, (1, 2)), :u => PI/6, :v => 1, :R => 2)
@display_line evaluate_at(shape_operator(sphere, (1, 2)), :u => PI/6, :v => 1, :R => 2)
# Floating-point values for a plot. A gap keeps its reason.
for z in sample(area_density(sphere), [(k*PI/3, 1) for k in 0:3]; constants=(:R => 2,))
    println("  u = ", z.point.u, ":  ", z.status, ", ", z.value)
end

title("5. The pole and the seam need different answers")
# At the pole X_v vanishes. The formula 1/R^2 does not admit the point.
@display_line rank_at(sphere, :u => 0, :v => 1, :R => 2)
@display_line evaluate_at(K, :u => 0, :v => 1, :R => 2)
# At v = 2 pi the derivatives are independent, but the declared chart ends there.
@display_line rank_at(sphere, :u => PI/2, :v => 2PI, :R => 2)
# A second chart covers the pole.
cap = surface([x, y, sqrt(R^2 - x^2 - y^2)], :x => real_line(), :y => real_line();
    positive_radius..., joint=[Relation(x^2 + y^2, :<, R^2)])
@display_line gaussian_curvature(cap)
@display_line unit_normal(cap)
for point in ((0, 0), (R, 0), (3R/4, 3R/4))
    println("  K at (x, y) = (", point[1], ", ", point[2], "):  ",
        evaluate_at(gaussian_curvature(cap), :x => point[1], :y => point[2]))
end

title("6. The curvature from the metric alone")
# No normal and no second form is used here.
@display_line christoffel(sphere)
@display_line gaussian_curvature(sphere; method=:metric)

title("7. A cylinder in oblique coordinates")
cylinder = surface([R*cos(u), R*sin(u), v], :u => real_line(), :v => real_line(); positive_radius...)
change = reparametrize(cylinder, (s + t, t), :s => real_line(), :t => real_line())
println(change)
oblique = change.surface
# In this basis the matrix is not symmetric. Its columns act on coordinate velocities.
@display_line shape_operator(oblique)
@display_line shape_operator(oblique, (-1, 1))
@display_line shape_operator(oblique, (1/R, 0))
@display_line principal_curvatures(oblique)

title("8. A saddle: curvature that changes from point to point")
saddle = surface([u, v, v^2 - u^2], :u => real_line(), :v => real_line())
@display_line gaussian_curvature(saddle)
# H vanishes at the origin and on two lines, but not everywhere. The saddle is not minimal.
@display_line mean_curvature(saddle)
@display_line equivalent(mean_curvature(saddle), 0)
@display_line evaluate_at(principal_curvatures(saddle), :u => 0, :v => 0)
@display_line evaluate_at(principal_curvatures(saddle), :u => 1, :v => 2)
@display_line evaluate_at(normal_curvature(saddle, (1, 1)), :u => 0, :v => 0)

title("9. Principal directions that disappear at one point")
bowl = surface([u, v, (u^2 + v^2)/2], :u => real_line(), :v => real_line())
@display_line principal_curvatures(bowl)
@display_line evaluate_at(principal_curvatures(bowl), :u => 0, :v => 0)
@display_line evaluate_at(principal_curvatures(bowl), :u => 1, :v => 0)

title("10. Lost precision is not lost rank")
for e in (num(0), num(1//10^9), num(1//10^18))
    println("e = ", e, "\n  ", replace(string(rank_at(surface([u + v, e*v, 0], :u => real_line(), :v => real_line()),
        :u => 0, :v => 0; T=Float64)), "\n" => "\n  "))
end

title("11. A flat plane can have a nonzero connection, and a hole stays a hole")
bent = surface([u, v + a*u^2, 0], :u => real_line(), :v => real_line(); constants=[:a])
@display_line christoffel(bent)
@display_line gaussian_curvature(bent)
hole = surface([u, v*(u/u), 0], :u => real_line(), :v => real_line())
@display_line metric(hole)
@display_line evaluate_at(metric(hole), :u => 0, :v => 1)
