# Shared by the test files that need a solver.
include("../surface_setup.jl")
using OrdinaryDiffEqTsit5: Tsit5, AutoTsit5
using OrdinaryDiffEqVerner: Vern7, Vern9

const p, q, k, u0, v0 = var.((:p, :q, :k, :u0, :v0))
const positive = open_interval(0, Inf)
problem(f, when, value; time=line, on=line, kw...) = initial_value_problem(first_order_system([f], :t => time, :y => on; kw...), :t => when, :y => value)
oscillator(; p_=line) = initial_value_problem(first_order_system([q, -p], :t => line, :p => p_, :q => line), :t => 0, :p => 1, :q => 0)
unit_sphere() = specialize(sphere(), :R => 1)
"The cylinder of radius two whose chart ends at u = 7 pi/4."
seam() = surface([2cos(u), 2sin(u), v], :u => open_interval(-PI / 4, 7PI / 4), :v => line)
message(f) = try f(); "no error" catch e; e isa ProblemError ? e.msg : rethrow() end
statuses(r) = [w.status for w in r.samples]
"Largest deviations for a sequence of tolerances. Every run is kept, also a worse one."
history(z, to, pairs...; tolerances=(1e-6, 1e-8, 1e-10, 1e-12), kw...) = map(tolerances) do e
    r = numerical_solution(z, to; abstol=e, kw...)
    r.status === :completed || error("the run with the tolerance $e ended with $(r.status)")
    compare_along(r, pairs...).largest
end
