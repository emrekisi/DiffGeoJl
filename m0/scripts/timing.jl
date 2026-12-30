# First and repeated runs, allocations and peak memory, in one fresh process.
# Run: julia --startup-file=no --project=. scripts/timing.jl [output.toml]
# Every repetition builds a new problem, so no symbolic result is reused.
const T0 = time_ns()
using M0Trial
const LOAD_SECONDS = (time_ns() - T0) / 1e9
import TOML
const REQ = joinpath(@__DIR__, "..", "requests")
const u, v, t, x, y, a, b, R = var.((:u, :v, :t, :x, :y, :a, :b, :R))
const Z, L = num(0), real_line()
nested(n) = foldl((s, _) -> sin(s), 1:n; init=t)
const CASES = [
    "C2 request" => () -> respond(load_request(joinpath(REQ, "c2_circle.toml"))),
    "B2 request" => () -> respond(load_request(joinpath(REQ, "b2_sphere.toml"))),
    "hole request" => () -> respond(load_request(joinpath(REQ, "hole.toml"))),
    "C3 curvature and torsion" => () -> compute(curve([a * cos(t), a * sin(t), b * t], :t => L;
        constants=[:a, :b], assumptions=[Relation(a, :>, 0)]), "curvature", "torsion"),
    "S2 graph curvature" => () -> gaussian_curvature(surface([x, y, sqrt(R^2 - x^2 - y^2)], :x => L, :y => L;
        constants=[:R], assumptions=[Relation(R, :>, 0)], joint=[Relation(x^2 + y^2, :<, R^2)])),
    "S9 curvature" => () -> gaussian_curvature(surface([u, v, v^2 - u^2], :u => L, :v => L)),
    "G2 connection" => () -> christoffel(surface([u, v + a * u^2, Z], :u => L, :v => L; constants=[:a])),
    "speed, depth 24 (deepest input)" => () -> speed(curve([t, nested(23), Z], :t => L)),
    "curvature, nested sine depth 4" => () -> curvature(curve([t, nested(3), Z], :t => L))]
function measure(f; repeats=5)
    first_run = @timed f()
    runs = [@timed f() for _ in 1:repeats]
    ts = sort([r.time for r in runs])
    (first_run.time, ts[(repeats+1)÷2], ts[end], minimum(r.bytes for r in runs))
end
rows = Dict{String,Any}[]
println(rpad("case", 34), "first (s)   median (s)  slowest (s)  allocated (MB)")
for (name, f) in CASES
    a1, med, worst, bytes = measure(f)
    push!(rows, Dict("case" => name, "first_seconds" => a1, "repeat_median_seconds" => med,
        "repeat_slowest_seconds" => worst, "repeat_allocated_bytes" => bytes))
    println(rpad(name, 34), rpad(round(a1; digits=3), 12), rpad(round(med; digits=4), 12),
        rpad(round(worst; digits=4), 13), round(bytes / 2^20; digits=1))
end
total = (time_ns() - T0) / 1e9
println("\npackage load ", round(LOAD_SECONDS; digits=2), " s, whole process after start ", round(total; digits=1),
    " s, peak resident memory ", round(Sys.maxrss() / 2^20; digits=0), " MB")
if !isempty(ARGS)
    open(ARGS[1], "w") do io
        TOML.print(io, Dict("environment" => M0Trial.environment(), "cpu" => Sys.cpu_info()[1].model,
            "threads" => Threads.nthreads(), "load_seconds" => LOAD_SECONDS, "total_seconds" => total,
            "peak_rss_bytes" => Int(Sys.maxrss()), "repeats" => 5, "cases" => rows); sorted=true)
    end
end
