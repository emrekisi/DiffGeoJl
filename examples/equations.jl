# Milestone M3: differential equations without a numerical solver.
#
# Run from the directory that contains Project.toml:
#
#     julia --project=. examples/equations.jl
#
# Every result is exact except the floating-point values in section 2. The script
# examples/trajectories.jl integrates some of these equations numerically.

using DiffGeoJl

title(s) = println("\n", "="^72, "\n", s, "\n", "="^72)
"Show the expression and then its value."
macro display_line(e)
    :(println($(replace(string(e), "\n" => " ")), "\n  -> ", replace(string($(esc(e))), "\n" => "\n     ")))
end

t, y, a, b, y0, p, q, u, v, R, c, d, u0, v0 = var.((:t, :y, :a, :b, :y0, :p, :q, :u, :v, :R, :c, :d, :u0, :v0))
line = real_line()

title("1. The scalar equation y' = a*y + b")
linear = first_order_system([a*y + b], :t => line, :y => line; constants=[:a, :b, :y0])
start = initial_value_problem(linear, :t => 0, :y => y0)
# Nothing says whether a vanishes, so there are two formulas. Each one is
# substituted into the equation and into the initial condition.
solution = exact_solution(start)
println(solution)
@display_line exact_solution(specialize(start, :a => -2, :b => 1, :y0 => 2))
@display_line exact_solution(specialize(start, :a => 0, :b => 1, :y0 => 2))
@display_line evaluate_at(solution, :t => 1, :a => 0, :b => 3, :y0 => 2)
# Without a value for a the case is open.
@display_line evaluate_at(solution, :t => 1, :b => 3, :y0 => 2)

title("2. Accurate numbers for a coefficient near zero")
println("(exp(a) - 1)/a in Float64 for a = 1e-18:  ", (exp(1e-18) - 1)/1e-18)
for e in (1//10^18, 0, -1//10^18)
    z = only(sample(solution, [1]; constants=(:a => e, :b => 1, :y0 => 0)))
    println("  a = ", rpad(num(e), 24), " y(1) = ", z.value, "   ", z.status)
end

title("3. Equations that this formula does not cover")
square = initial_value_problem(first_order_system([y^2], :t => line, :y => line), :t => 0, :y => 1)
@display_line exact_solution(square)
# A proposed solution can still be checked. It ends at t = 1.
@display_line check_solution(square, :y => 1/(1 - t))
@display_line check_solution(square, :y => 1/(1 - t); on=open_interval(-Inf, 1))

title("4. A system without any geometry: the oscillator")
oscillator = first_order_system([q, -p], :t => line, :p => line, :q => line)
swing = initial_value_problem(oscillator, :t => 0, :p => 1, :q => 0)
@display_line check_solution(swing, :p => cos(t), :q => -sin(t))
@display_line derivative_along(oscillator, p^2 + q^2)
# This motion runs in the wrong direction. It keeps p^2 + q^2 as well.
@display_line check_solution(swing, :p => cos(t), :q => sin(t))

title("5. Geodesics of the unit sphere")
sphere = surface([sin(u)*cos(v), sin(u)*sin(v), cos(u)], :u => open_interval(0, PI), :v => open_interval(0, 2PI))
geodesics = geodesic_equations(sphere)
println(geodesics)
# The squared speed and the angular momentum are constant along every geodesic.
@display_line derivative_along(geodesics.system, squared_speed(geodesics))
@display_line derivative_along(geodesics.system, sin(u)^2*var(:dv))
# The equator is a geodesic. A smaller circle of latitude is not, although its
# speed is constant.
half_turn = closed_interval(0, PI/2)
@display_line check_solution(geodesic_problem(geodesics, (0, 1), :u => PI/2, :v => PI), :u => PI/2, :v => PI + t; on=half_turn)
@display_line check_solution(geodesics.system, :u => PI/3, :v => PI + t; on=half_turn)

title("6. The cylinder: straight lines in the unrolled chart")
cylinder = surface([R*cos(u), R*sin(u), v], :u => line, :v => line; constants=[:R], assumptions=[Relation(R, :>, 0)])
helix = geodesic_problem(cylinder, (c/R, d), :u => u0, :v => v0; constants=[:c, :d, :u0, :v0])
println(helix)
@display_line check_solution(helix, :u => u0 + c/R*t, :v => v0 + d*t)
# A velocity of zero gives a point. The program solves the equation and says so.
println(specialize(helix, :c => 0, :d => 0))

title("7. A plane whose Christoffel symbols are not zero")
bent = surface([u, v + a*u^2, 0], :u => line, :v => line; constants=[:a], assumptions=[Relation(a, :!=, 0)])
through = geodesic_problem(bent, (b, d), :u => 0, :v => 0; constants=[:b, :d], assumptions=[Relation(b, :!=, 0)])
@display_line check_solution(through, :u => b*t, :v => d*t - a*b^2*t^2)
# The straight line in the coordinates (u, v) is a parabola in the plane.
@display_line check_solution(through, :u => b*t, :v => d*t)

title("8. A chart that ends")
seam = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI/4, 7PI/4), :v => line)
around = geodesic_problem(seam, (1, 1), :u => 0, :v => 0)
@display_line check_solution(around, :u => t, :v => t; on=closed_interval(0, PI))
@display_line check_solution(around, :u => t, :v => t; on=closed_interval(0, 2PI))
# A start at a pole or on the seam does not belong to the polar chart.
for (at_u, at_v) in ((0, 1), (PI/2, 2PI))
    try geodesic_problem(sphere, (1, 1), :u => at_u, :v => at_v) catch e; println(sprint(showerror, e)) end
end
