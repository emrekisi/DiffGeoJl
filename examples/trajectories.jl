# Milestone M3: numerical trajectories with OrdinaryDiffEq.jl.
#
# This script needs the environment in `solver/`. Run from the directory that
# contains Project.toml:
#
#     julia --project=solver examples/trajectories.jl
#
# The last digits of the printed numbers can depend on the computer.

using DiffGeoJl
using OrdinaryDiffEqTsit5: Tsit5            # order 5(4)
using OrdinaryDiffEqVerner: Vern9           # order 9(8)

title(s) = println("\n", "="^72, "\n", s, "\n", "="^72)
"Two significant digits."
short(x) = sprint(show, round(x; sigdigits=2); context=:compact => true)
"One line for each tolerance with the largest deviation of every quantity."
function deviations(problem, to, references...; tolerances=(1e-6, 1e-8, 1e-10, 1e-12), options...)
    for tolerance in tolerances
        r = numerical_solution(problem, to; abstol=tolerance, options...)
        k = compare_along(r, references...)
        println("  ", rpad(tolerance, 9), r.status, ", ", lpad(r.diagnostics.accepted, 4), " steps:  ",
            join((n * " " * short(e) for (n, e) in zip(k.names, k.largest)), ",  "))
    end
end

t, y, a, b, y0, p, q, u, v = var.((:t, :y, :a, :b, :y0, :p, :q, :u, :v))
line = real_line()

title("1. y' = a*y + b against its exact solution")
linear = initial_value_problem(first_order_system([a*y + b], :t => line, :y => line; constants=[:a, :b, :y0]), :t => 0, :y => y0)
println("a = -2, b = 1, y0 = 2 on [0, 3], tolerance and largest error at five times")
deviations(linear, 3, :y => num(1//2) + num(3//2)*exp(-2t); method=Tsit5(), at=[0, 1//2, 1, 2, 3], constants=(:a => -2, :b => 1, :y0 => 2))
println("a = 0, b = 1, y0 = 2")
deviations(linear, 3, :y => 2 + t; method=Tsit5(), at=[0, 1//2, 1, 2, 3], constants=(:a => 0, :b => 1, :y0 => 2), tolerances=(1e-6,))

title("2. The oscillator: phase and norm")
swing = initial_value_problem(first_order_system([q, -p], :t => line, :p => line, :q => line), :t => 0, :p => 1, :q => 0)
quarter_turns = [k*PI/2 for k in 0:4]
deviations(swing, 2PI, :p => cos(t), :q => -sin(t), p^2 + q^2 => 1; method=Tsit5(), at=quarter_turns)
# Twice the frequency keeps the norm as well, but the phase is wrong.
fast = initial_value_problem(first_order_system([2q, -2p], :t => line, :p => line, :q => line), :t => 0, :p => 1, :q => 0)
deviations(fast, 2PI, :p => cos(t), p^2 + q^2 => 1; method=Tsit5(), at=quarter_turns, tolerances=(1e-10,))

title("3. A tilted great circle")
sphere = surface([sin(u)*cos(v), sin(u)*sin(v), cos(u)], :u => open_interval(0, PI), :v => open_interval(0, 2PI))
geodesics = geodesic_equations(sphere); X = coordinates(sphere); w = sqrt(num(2)); quarter = PI/(4w)
tilted = geodesic_problem(geodesics, (1, 1), :u => PI/2, :v => PI)
eighths = [k*quarter/8 for k in 0:8]
deviations(tilted, quarter, X[1] => -cos(w*t), X[2] => -sin(w*t)/w, X[3] => -sin(w*t)/w, squared_speed(geodesics) => 2; method=Tsit5(), at=eighths)
# A circle of latitude has constant speed and is no geodesic. The geodesic with
# the same start and velocity moves away from it.
println("start on the latitude u = pi/3, tangent to it")
latitude = geodesic_problem(geodesics, (0, 1), :u => PI/3, :v => PI)
deviations(latitude, quarter, :u => PI/3, squared_speed(geodesics) => num(3)/4; method=Tsit5(), at=eighths, tolerances=(1e-10,))

title("4. A regular exit: the seam of a cylinder")
seam = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI/4, 7PI/4), :v => line)
around = geodesic_problem(seam, (1, 1), :u => 0, :v => 0)
r = numerical_solution(around, 2PI; method=Tsit5(), at=[k*PI/4 for k in 0:8], abstol=1e-10)
println(r)
println("7*pi/4 = ", 7pi/4)
for s in r.samples; println("  t = ", rpad(s.time, 9), s.status); end

title("5. A singular boundary: a meridian into the pole")
r = numerical_solution(geodesic_problem(geodesics, (-1, 0), :u => 1, :v => PI), 2; method=Tsit5(), at=[1//2, 2])
println(r)
println("event: ", r.event)

title("6. A right side that ends: y' = -1/(2y), y = sqrt(1 - t)")
ending = initial_value_problem(first_order_system([-1/(2y)], :t => line, :y => open_interval(0, Inf)), :t => 0, :y => 1)
r = numerical_solution(ending, 2; method=Tsit5(), at=[1//2, 3//4, 2])
println(r)
println(compare_along(r, :y => sqrt(1 - t)))

title("7. Runs that do not finish")
blow_up = initial_value_problem(first_order_system([y^2], :t => line, :y => line), :t => 0, :y => 1)
for (label, r) in (("the solution 1/(1 - t) grows beyond every bound", numerical_solution(blow_up, 2; method=Tsit5())),
                   ("a budget of 20 steps", numerical_solution(swing, 100; method=Tsit5(), max_steps=20)),
                   ("a condition given by the user", numerical_solution(swing, 100; method=Tsit5(), stop=(t, state) -> state[1] < 0)))
    println(label, "\n  ", r.status, ": ", r.reason, "\n  last valid time ", r.last.t, ", ", length(r.steps), " states")
end
try numerical_solution(swing, 1; method=:Euler) catch e; println(sprint(showerror, e)) end

title("8. More digits")
setprecision(BigFloat, 128) do
    r = numerical_solution(swing, PI; method=Vern9(), T=BigFloat, abstol=1e-25)
    k = compare_along(r, :p => cos(t), :q => -sin(t))
    println(r.status, " with ", r.diagnostics.precision, " bits and the tolerance 1e-25, deviations ", join(short.(k.largest), " and "))
end
