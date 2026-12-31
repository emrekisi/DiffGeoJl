"""
Connects `numerical_solution` with the adaptive explicit Runge-Kutta methods of
OrdinaryDiffEq.jl. Julia loads this extension when OrdinaryDiffEqCore is loaded, which
OrdinaryDiffEqTsit5, OrdinaryDiffEqVerner and OrdinaryDiffEq do.

Requested times are stop times, so every reported state is one the method has computed, and the
interpolation of the solver is not used. A refused trial step is reported through the option
`isoutofdomain`, which makes the solver reject the step and try a smaller one. Everything here
belongs to the documented integrator interface except for the flag `accept_step`.
"""
module DiffGeoJlOrdinaryDiffEqCoreExt

import DiffGeoJl
import DiffGeoJl: solver_name, start_solver, solver_step!, solver_point, solver_counts, refuse!
import OrdinaryDiffEqCore as Solver
import SciMLBase

const Method = Solver.OrdinaryDiffEqAlgorithm

"Methods of one step with an error estimate and explicit stages. The protection of the stages relies on all three."
supported(m::Method) = m isa Solver.OrdinaryDiffEqAdaptiveAlgorithm && !(m isa Solver.OrdinaryDiffEqCompositeAlgorithm) &&
    Solver.isadaptive(m) && !Solver.isimplicit(m) && !Solver.ismultistep(m)

function solver_name(m::Method)
    name = nameof(typeof(m)); home = parentmodule(typeof(m))
    supported(m) || throw(DiffGeoJl.ProblemError(
        "$name is not supported. Use an explicit one-step method with step size control, such as Tsit5() or Vern9()"))
    "$name ($(nameof(home)) $(pkgversion(home)), OrdinaryDiffEqCore $(pkgversion(Solver)))"
end

"An integrator with the times it has to reach, the place of the next one among them and the smallest step."
mutable struct Run{I,T}
    const integrator::I
    const times::Vector{T}
    const minimum_step::T
    next::Int
end
function start_solver(m::Method, guard, t0::T, y0, t1, stops; abstol, reltol, max_steps, minimum_step) where {T}
    right_side(dy, y, _, t) = guard(dy, y, t)
    refused(y, _, t) = refuse!(guard, y, t)
    x = SciMLBase.init(SciMLBase.ODEProblem{true}(right_side, y0, (t0, t1)), m; tstops=stops, abstol, reltol,
        maxiters=max_steps, dtmin=minimum_step, isoutofdomain=refused, verbose=false,
        save_everystep=false, save_start=false, save_end=false, dense=false, calck=false)
    # No trial step has failed yet. The solver would else give up if the first requested time is a neighbour of the start.
    hasproperty(x, :accept_step) && (x.accept_step = true)
    Run{typeof(x),T}(x, T[stops; t1], minimum_step, 1)
end
"""
One accepted step. Only the step that ends at the next requested time may be shorter than the
smallest one. It says nothing about the step that the method can take after it, so the size
that was proposed before remains.
"""
function solver_step!(r::Run)
    x = r.integrator; accepted = x.stats.naccept; proposed = SciMLBase.get_proposed_dt(x)
    next = r.times[r.next]; left = abs(next - x.t); short = left <= r.minimum_step
    x.opts.dtmin = short ? prevfloat(left) : r.minimum_step
    SciMLBase.step!(x)
    x.stats.naccept > accepted || return Symbol(x.sol.retcode)
    short && SciMLBase.set_proposed_dt!(x, proposed)
    x.t == next && (r.next += 1)
    :accepted
end
solver_point(r::Run) = (r.integrator.t, copy(r.integrator.u))
solver_counts(r::Run) = (Int(r.integrator.stats.naccept), Int(r.integrator.stats.nreject))

end
