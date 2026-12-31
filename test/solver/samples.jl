include("setup.jl")
using TOML

# Trajectories as checked samples and as layers of a figure. No graphics package takes part.
largest(f, xs) = maximum(f, skipmissing(xs))
developed() = surface([2u, v, 0], :u => open_interval(-PI / 4, 7PI / 4), :v => line)
kinds(l) = [m.kind for m in l.marks]

@testset "a geodesic of the cylinder and the developed line" begin
    s = seam(); times = [k_ * PI / 32 for k_ in 0:32]
    r = numerical_solution(geodesic_problem(s, (1, 1), :u => 0, :v => 0), PI; method=Tsit5(), at=times, abstol=1e-10)
    g, h = sample_grid(r, s), sample_grid(r, (2u, v)); ts = g.numbers[1]
    @test length(ts) == 33 && all(((x, y),) -> DG.constant_sign(x - y) == DG.ZERO, zip(g.nodes[1], times))
    @test isometric(s, developed()) && g.numbers == h.numbers && all(q_ -> all(==(:connected), q_.links), [g.quantities; h.quantities])
    # The exact path is (2cos t, 2sin t, t), and the developed one is (2t, t).
    @test largest(x -> abs(x[1]^2 + x[2]^2 - 4), g[:X].values) <= 1e-14
    @test all(((t_, x, w),) -> maximum(abs, x .- (2cos(t_), 2sin(t_), t_)) <= 1e-12 && maximum(abs, w .- (-2sin(t_), 2cos(t_), 1)) <= 1e-12, zip(ts, g[:X].values, g[:V].values))
    @test all(((t_, x, w),) -> maximum(abs, x .- (2t_, t_, 0)) <= 1e-12 && w == (2.0, 1.0, 0.0), zip(ts, h[:X].values, h[:V].values))
    @test g[:V].values[1] == (0.0, 2.0, 1.0) && maximum(abs, g[:X].values[end] .- (-2, 0, pi)) <= 1e-12
    # The development keeps the length of the velocity.
    @test all(((a_, b_),) -> abs(sum(abs2, a_) - 5) <= 1e-12 && abs(sum(abs2, b_) - 5) <= 1e-12, zip(g[:V].values, h[:V].values))
end

@testset "the exit from a chart" begin
    s = seam(); r = numerical_solution(geodesic_problem(s, (1, 1), :u => 0, :v => 0), 2PI; method=Tsit5(), at=[k_ * PI / 4 for k_ in 0:8], abstol=1e-10)
    g = sample_grid(r, s, :K => gaussian_curvature(s), :N => unit_normal(s)); X = g[:X]
    @test X.status[end-1:end] == [:at_exit, :not_reached] && all(==(:valid), X.status[1:end-2]) && X.links[end] === :excluded && all(==(:connected), X.links[1:end-1])
    @test ismissing(X.values[end]) && occursin("u < 7*pi/4", X.reasons[end-1]) && occursin("leaves the declared domain", X.link_reasons[end])
    @test maximum(abs, X.values[end-1] .- (sqrt(2), -sqrt(2), 7pi / 4)) <= 1e-8 && g[:K].constant == "0" && all(w -> abs(hypot(w...) - 1) <= 1e-15, skipmissing(g[:N].values))
    l = path_layer(g; label="geodesic")
    @test kinds(l) == [:exit] && only(l.runs) == 1:length(X.status)-1 && DG.plain(DG.mark_text(l.marks[1].kind, l.marks[1].text)) == "exit from the chart, requires u < 7*pi/4"
    # The event is a state of its own if no time was requested there.
    g = sample_grid(numerical_solution(r.problem, 2PI; method=Tsit5(), at=(1, 2PI)), s)
    @test count(==(:at_exit), g[:X].status) == 1 && g[:X].status[end-1:end] == [:at_exit, :not_reached]
    f = space_figure(patch_layer(sample_grid(s, :v => closed_interval(0, 6); nodes=(9, 3))), l)
    @test occursin("computed by Tsit5 with the tolerances `10^(-10)` (absolute)", DG.caption(f)[2]) && occursin("[chart exit]", DG.caption(f)[2]) && occursin("after the exit", DG.caption(f)[2])
    d = (io = IOBuffer(); TOML.print(io, figure_record(f); sorted=true); TOML.parse(String(take!(io))))["grids"][2]
    @test d["trajectory"]["status"] == "chart_exit" && d["trajectory"]["requested"]["status"] == "vvvvvvve-" && length(d["trajectory"]["states"]) == length(X.status) - 1
    @test d["trajectory"]["solver"]["accepted"] == r.diagnostics.accepted && d["trajectory"]["initial_state"] == ["0", "0", "1", "1"] && d["place"]["components"] == ["2*cos(u)", "2*sin(u)", "v"]
end

@testset "ends without a decision" begin
    s = unit_sphere(); r = numerical_solution(geodesic_problem(s, (-1, 0), :u => 1, :v => PI), 2; method=Tsit5(), at=[1 // 2, 2])
    g = sample_grid(r, s); k_ = findlast(==(:valid), g[:X].status)
    @test r.status === :unresolved_exit && g[:X].status[k_+1:end] == [:unresolved, :not_reached] && g[:X].links[k_:end] == [:unresolved, :unresolved] && all(ismissing, g[:X].values[k_+1:end])
    @test kinds(path_layer(g)) == [:unresolved] && last(path_layer(g).points)[3] < 1
    # A run that stops for another reason leaves the later times open.
    r = numerical_solution(oscillator(), 100; method=Tsit5(), max_steps=20, at=[1, 100]); g = sample_grid(r, (p, q))
    @test r.status === :step_budget && g[:X].status[end] === :not_reached && g[:X].links[end] === :unresolved && occursin("budget", g[:X].link_reasons[end])
end

@testset "what lies between two states is not known" begin
    # 1/p exists at every state, but p changes its sign from one to the next.
    r = numerical_solution(oscillator(), 3; method=Tsit5()); g = sample_grid(r, (q, 1 / p)); signs = [x.state[1] > 0 for x in r.steps]
    @test all(==(:valid), g[:X].status) && [s_ === :unresolved for s_ in g[:X].links] == [a_ != b_ for (a_, b_) in zip(signs, signs[2:end])] && count(==(:unresolved), g[:X].links) == 1
    # A patch that is smaller than the domain of the system.
    half = surface([2cos(u), 2sin(u), v], :u => open_interval(0, PI / 2), :v => line); s = seam()
    r = numerical_solution(geodesic_problem(s, (1, 1), :u => PI / 8, :v => 0), PI; method=Tsit5(), at=[k_ * PI / 8 for k_ in 0:8]); g = sample_grid(r, half)
    @test all(x -> (x[2] === :valid) == (x[1].state[1] < pi / 2), zip(r.steps, g[:X].status)) && :outside_domain in g[:X].status && any(==(:unresolved), g[:X].links) == false
    # The caption says how far the solver came, whatever part of the path the patch can show.
    away = surface([u, v, 0], :u => open_interval(-10, -5), :v => line); base = patch_layer(sample_grid(s, :v => closed_interval(0, 3); nodes=(5, 5)))
    for place in (half, away); @test occursin("up to `t = pi` [completed]", DG.caption(space_figure(base, path_layer(sample_grid(r, place))))[2]); end
end

@testset "quantities and requests" begin
    r = numerical_solution(oscillator(), 2PI; method=Vern9(), at=[k_ * PI / 20 for k_ in 0:40], abstol=1e-12)
    g = sample_grid(r, (p, q), :norm => p^2 + q^2, :phase => t); @test all(w -> abs(w - 1) <= 1e-11, g[:norm].values) && g[:phase].values == g.numbers[1]
    @test all(((t_, x),) -> maximum(abs, x .- (cos(t_), -sin(t_), 0)) <= 1e-11, zip(g.numbers[1], g[:X].values)) && g[:V].formula == "(q, -p)"
    f = plane_figure(path_layer(g), arrow_layer(g, :V; at=[0, PI], scale=1 // 2), point_layer(g; at=[0], names=["`t = 0`"]))
    @test [DG.plain(x) for x in only(f.panels).labels[1:2]] == ["p", "q"] && all(((a_, b_),) -> maximum(abs, a_ .- b_) <= 1e-11, zip(only(f.panels).layers[2].vectors, [(0, -1, 0), (0, 1, 0)]))
    for (wrong, words) in ((() -> sample_grid(r, (p,)), "two or three coordinates"), (() -> sample_grid(r, seam()), "not unknowns"), (() -> sample_grid(r, (p, v)), "v"), (() -> sample_grid(r, (p, q), :V => p), "velocity of a trajectory"),
        (() -> sample_grid(r, (p, q), :t => closed_interval(0, 1)), "at its own steps"), (() -> sample_grid(r, (p, q), :K => gaussian_curvature(seam())), "another curve or patch"))
        @test occursin(words, message(wrong))
    end
    # Back in time, the times of a graph decrease. Only equal ones cannot be drawn.
    r = numerical_solution(oscillator(), -PI; method=Tsit5(), at=[-k_ * PI / 4 for k_ in 0:4]); l = path_layer(sample_grid(r, (p, q), :p => p), :p)
    @test only(l.runs) == eachindex(l.points) && issorted(first.(l.points); rev=true) && all(x -> abs(x[2] - cos(x[1])) <= 1e-6, l.points)
    steady = initial_value_problem(first_order_system([num(1)], :t => line, :y => line), :t => num(10)^17, :y => 0)
    r = numerical_solution(steady, num(10)^17 + 2; method=Vern9(), T=BigFloat, at=[num(10)^17 + k_ for k_ in 0:2]); g = sample_grid(r, (var(:y), 0), :y => var(:y))
    @test all(==(:connected), g[:X].links) && path_layer(g).points[end][1] == 2 && occursin("Use a parameter that starts near zero", message(() -> path_layer(g, :y)))
    # More digits than those of Float64 stay in the record as text.
    r = numerical_solution(oscillator(), 1; method=Vern9(), T=BigFloat, abstol=1e-25); g = sample_grid(r, (p, q))
    @test all(q_ -> all(==(:connected), q_.links), g.quantities) && abs(g[:X].values[end][1] - cos(1)) <= 1e-15
    @test length(DG.run_data(r)["states"][end][2]) > 30
end
