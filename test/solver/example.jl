using Test, DiffGeoJl, OrdinaryDiffEqTsit5, OrdinaryDiffEqVerner
include("../script_setup.jl")

# Statements that do not depend on the last digits, in the order of the script.
@testset "trajectories.jl" begin
    check_script("trajectories.jl", (
        "1. y' = a*y + b against its exact solution", "completed", "completed", "completed", "completed", "a = 0, b = 1, y0 = 2", "completed",
        "2. The oscillator: phase and norm", "completed", "p 2.0,", "3. A tilted great circle", "completed", "start on the latitude u = pi/3", "u 0.064",
        "[chart_exit]", "the trajectory leaves the declared domain, which requires u < 7*pi/4", "exit between t = 5.4977871437",
        "valid states at 7 of 9 requested times", "boundaries: u > -pi/4 (regular), u < 7*pi/4 (regular)", "t = 6*pi/4   valid", "t = 7*pi/4   at_exit", "t = 8*pi/4   not_reached",
        "[unresolved_exit]", "would reach the boundary of u > 0 at its present rate", "whether the solution reaches it is not decided",
        "boundaries: u > 0 (protected), u < pi (protected), v > 0 (regular), v < 2*pi (regular)", "event: nothing",
        "[unresolved_exit]", "would reach the boundary of y > 0 at its present rate", "valid states at 2 of 3 requested times", "Deviation at 2 common times",
        "failed: the step size fell below the minimum at t = 1.0", "no boundary is near. The solution may end there", "last valid time 0.99999", "step_budget: the budget of 20 trial steps is used up",
        "interrupted: the function given as stop ended the integration", "no solver is loaded for a method of the type Symbol",
        "completed with 128 bits and the tolerance 1e-25"))
end
