# Milestone M1: curves in the plane and in three-space.
#
# Run from the directory that contains Project.toml:
#
#     julia --project=. examples/curves.jl
#
# Every number below is exact. Decimal numbers appear only in the last two
# sections, where they are asked for and come with certified bounds.

using DiffGeoJl

title(s) = println("\n", "="^72, "\n", s, "\n", "="^72)
"Show the expression and then its value."
macro display_line(e)
    :(println($(replace(string(e), "\n" => " ")), "\n  -> ", replace(string($(esc(e))), "\n" => "\n     ")))
end

t, u, s, R, a, b = var.((:t, :u, :s, :R, :a, :b))

title("1. A circle with the nonlinear parameter u + u^3")
circle = curve([R*cos(u + u^3), R*sin(u + u^3)], :u => real_line();
    constants=[:R], assumptions=[Relation(R, :>, 0)])
println(circle)
@display_line speed(circle)
@display_line curvature(circle)
arc = arc_coordinate(circle, 1)
@display_line arc
# The increment is signed. The length does not depend on the order of the end points.
@display_line evaluate_at(arc, :u => -1, :R => 2)
@display_line arc_length(circle, 1, -1)
@display_line arc_length(circle, -1, 1)
# The parameter u has no simple formula in terms of s, but the curve has one.
unit = arc_length_parametrization(circle, 1)
@display_line unit
@display_line speed(unit.curve)

title("2. Every step for a helix, without an assumption on b")
helix = curve([a*cos(t), a*sin(t), b*t], :t => real_line();
    constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
println(curve_report(helix))
println("\nExact check of the frame:")
foreach(p -> println("  ", rpad(p.first, 32), p.second), frame_identities(frenet_frame(helix)))
# The same frame, read with dB/ds = -tau N.
@display_line torsion(helix; convention=:C3)

title("3. Reversing the parameter is not a reflection")
# The point x(0) belongs to u = 0 in all three cases.
back = reverse_orientation(helix; parameter=:u).curve
mirror = reflect(helix, 3)
for (name, c) in (("helix", helix), ("reversed", back), ("reflected", mirror))
    f = evaluate_at(frenet_frame(c), parameter(c) => 0, :a => 3, :b => 4)
    println(rpad(name, 10), " T = ", f.tangent.value, "\n", " "^11, "N = ", f.normal.value, "\n",
        " "^11, "B = ", f.binormal.value, "\n", " "^11, "curvature ", f.curvature.value, ", torsion ", f.torsion.value)
end

title("4. Curvature and torsion that change along the curve")
cubic = curve([3t - t^3, 3t^2, 4*(t + t^3/3)], :t => real_line())
@display_line curvature(cubic)
@display_line torsion(cubic)
@display_line arc_length(cubic, 2, -1)

title("5. An inflection keeps the tangent and loses the normal")
inflection = curve([t, t^3], :t => real_line())
f = evaluate_at(frenet_frame(inflection), :t => 0)
for part in keys(f); println(rpad(part, 10), f[part]); end

title("6. A stationary point has a length on both sides, but no frame")
cusp = curve([t^2, t^3], :t => real_line())
@display_line tangent(cusp)
@display_line arc_length(cusp, -1, 1)
refused = arc_length_parametrization(cusp, 1)
println("arc length as a parameter: ", refused.status, "\n  ", refused.reason)
right = arc_length_parametrization(restrict(cusp, open_interval(0, Inf)), 1)
println("on (0, inf): ", right.status, ", ", right.dt_ds)

title("7. A hole on the path is not skipped")
hole = curve([t, (3t - 1)/(3t - 1)], :t => real_line())
@display_line arc_length(hole, 0, 1)
@display_line arc_length(hole, 0, 1//4)
@display_line arc_coordinate(hole, 0)

title("8. No primitive: the integral stays, and bounds can be asked for")
length_ = arc_length(inflection, 0, 1)
@display_line length_
@display_line length_bounds(length_; tolerance=1//10^12)

title("9. No formula for the inverse: values are still certified")
q = arc_length_parametrization(cubic, -1)
@display_line q
@display_line parameter_at(q, 30)
@display_line parameter_at(q, 10; tolerance=1//10^6)
@display_line evaluate_at(q, :s => 30)
