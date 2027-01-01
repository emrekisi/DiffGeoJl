include("client.jl")

# The limits of the service: time, memory, expiry, a process that ends or does not start, and the end of the service
# itself. Every case has a service of its own, and all of them run side by side. Some expect a result within a few
# seconds. They can fail if the computer is busy with something else.
pid(s) = getpid(s.workers[1].process)
status(p, id) = ask(p, "GET", "api/jobs/$id").status
"Call `f` with a service that has one process."
function serving(f; wait=true, settings...)
    s = W.start(; port=0, workers=1, settings...)
    try !wait || ready(s) || error("there is no calculation process"); f(s) finally close(s) end
end
const VARIABLES = merge(ENV, Dict("JULIA_LOAD_PATH" => "@$(Sys.iswindows() ? ";" : ":")@stdlib", "JULIA_PKG_OFFLINE" => "true"))
program(args) = Cmd(`$(Base.julia_cmd()) --startup-file=no --project=$WEB $args`; env=VARIABLES, ignorestatus=true)
"Run `serve.jl` with options that it refuses. Returns the exit code and what it wrote."
function refused(options...)
    out, err = IOBuffer(), IOBuffer(); p = run(pipeline(program([joinpath(WEB, "serve.jl"), options...]); stdout=out, stderr=err)); p.exitcode, replace(String(take!(err)), "\r\n" => "\n")
end

const CASES = Dict{String,Task}(
    "time" => Threads.@spawn(serving(; time_limit=8) do s
        p = Page(s); first_ = pid(s); x, record = calculated(p, heavy()); archive = ask(p, "GET", "api/jobs/$(x["id"])/archive")
        told = archive.status == 200 && occursin("The calculation was stopped", String(W.read_zip(archive.body; most=10^8)["README.md"]))
        y, _ = calculated(p, preset("inflection")); (; x, record, archive=archive.status, told, y, replaced=pid(s) != first_ && !exists(first_))
    end),
    # What an empty process needs depends on the computer. The limit is 90 MB above it, and the calculation needs more.
    "memory" => Threads.@spawn(serving(; workers=0, wait=false) do s
        w = open(W.worker_command(s), "r+"); base = W.read_message(w.out; most=0)[1]["memory"]; close(w.in); wait(w)
        serving(; memory_limit=base ÷ 1_000_000 + 90) do s
            p = Page(s); x, record = calculated(p, heavy()); (; x, record, again=ready(s))
        end
    end),
    "expiry" => Threads.@spawn(serving(; expiry=3) do s
        p, q = Page(s), Page(s); id = calculated(p, preset("inflection"))[1]["id"]; before = status(p, id); sleep(1.5); late = status(p, id); sleep(1.8); W.tidy!(s); results = status(p, id); sleep(0.5); W.tidy!(s); (; before, late, results, clients=(haskey(s.clients, p.key), haskey(s.clients, q.key)))
    end),
    "crash" => Threads.@spawn(serving() do s
        p = Page(s); id = new_job(p, heavy()); follow(p, id; until=x -> x["next"] >= 5); kill(s.workers[1].process, Base.SIGKILL); x, record = follow(p, id); y, _ = calculated(p, preset("inflection"))
        # The second time it has nothing to do. The new process comes by itself, and the next request does not notice.
        w = s.workers[1].process; idle = eventually(() -> s.workers[1].state === :idle); kill(w, Base.SIGKILL); wait(w); z, _ = calculated(p, preset("inflection")); w = s.workers[1].process; kill(w, Base.SIGKILL); wait(w); alone = eventually(() -> s.workers[1].process !== w && s.workers[1].state === :idle)
        (; x, record, y, z, idle, alone)
    end),
    # A process that is too large from the beginning is not started again and again.
    "too small" => Threads.@spawn(serving(; memory_limit=100, wait=false) do s; x, _ = calculated(Page(s), preset("inflection")); (; x, ended=eventually(() -> s.workers[1].state === :unavailable, 60)); end),
    "many" => Threads.@spawn(begin
        s = W.start(; port=0, workers=0); pages = [Page(s) for _ in 1:W.BOUNDS.clients+6]; n = length(s.clients); known = [ask(p, "GET", "api/jobs/$("0"^32)").status for p in pages]; close(s); (; n, known)
    end),
    "port" => Threads.@spawn(begin
        s = W.start(; port=0, workers=0); port = s.settings.port; taken = refused("--port=$port"); close(s); again = W.start(; port, workers=0); address = again.address; close(again); (; port, taken, address)
    end),
    "options" => Threads.@spawn([refused("--port=x"), refused("--workers=9"), refused("--public")]),
    # The service is ended from outside, without any chance to clean up. Its process notices that and ends itself.
    "killed" => Threads.@spawn(begin
        out = Pipe(); p = run(pipeline(program(["-e", "using DiffGeoJlWeb; s = DiffGeoJlWeb.start(; port=0, workers=1); while s.workers[1].state !== :idle; sleep(0.05); end; println(getpid(s.workers[1].process)); println(s.folder); wait()"]); stdout=out, stderr=devnull); wait=false)
        worker = parse(Int, readline(out)); folder = strip(readline(out)); alive = exists(worker); kill(p, Base.SIGKILL); wait(p); ended = eventually(() -> !exists(worker), 10); isdir(folder) && isempty(readdir(folder)) && rm(folder); (; alive, ended)
    end))
outcome(name) = fetch(CASES[name])
"A service whose processes cannot load the engine, because they look for the packages in an empty folder."
function without_engine()
    mktempdir() do empty
        withenv("JULIA_DEPOT_PATH" => empty) do
            serving(; wait=false) do s
                p = Page(s); x, _ = calculated(p, preset("inflection")); eventually(() -> s.workers[1].state === :unavailable); (; x, state=data(ask(s, "GET", "api/info"))["state"], refused=submit(p, preset("inflection")), page=ask(s, "GET", "").status)
            end
        end
    end
end

# Each condition is a test of its own, so that a failure names it and shows the values. Of the archive only the status of
# the answer and the result of the search are kept, because a failure would print its contents.
@testset "time" begin
    r = outcome("time")
    @test r.x["status"] == "time_limit"
    @test 7.5 < r.x["seconds"] < 11
    @test occursin("--time-limit", r.x["message"])
    @test r.record["outcome"] == Data("status" => "stopped", "reason" => r.x["message"])
    @test !isempty(r.record["results"]["quantities"])
    @test r.archive == 200
    @test r.told                                                    # the archive says that the calculation was stopped
    @test r.y["status"] == "finished"                               # the next calculation, with the same limit in a new process
    @test r.replaced
end
@testset "memory" begin
    r = outcome("memory")
    @test r.x["status"] == "memory_limit"
    @test occursin("--memory-limit", r.x["message"])
    @test r.record["outcome"]["status"] == "stopped"
    @test r.again
end
@testset "expiry" begin
    r = outcome("expiry")
    @test r.before == r.late == 200
    @test r.results == 404
    @test r.clients == (true, false)                                # the page that was used is still known
end
@testset "a process that ends" begin
    r = outcome("crash")
    @test r.x["status"] == "failed"
    @test r.x["message"] == "The calculation process ended unexpectedly."
    @test r.record["outcome"]["status"] == "stopped"
    @test r.y["status"] == "finished"
    @test r.idle
    @test r.z["status"] == "finished"
    @test r.alone
end
@testset "a process that is too large" begin
    r = outcome("too small")
    @test r.x["status"] == "memory_limit"
    @test r.ended
end
@testset "a process that does not start" begin
    # This case changes a variable of the environment, so it waits for the others. If one of them broke off, its own tests say so.
    foreach(t -> wait(t; throw=false), values(CASES)); r = redirect_stderr(without_engine, devnull)
    @test r.x["status"] == "failed"
    @test r.x["message"] == W.NO_PROCESS
    @test r.state == "unavailable"
    @test r.refused.status == 503
    @test r.page == 200
end
@testset "many pages" begin
    r = outcome("many")
    @test r.n == W.BOUNDS.clients
    @test count(==(404), r.known) == W.BOUNDS.clients
    @test count(==(401), r.known) == 6
    @test all(==(404), r.known[end-20:end])                         # some of the oldest ones were forgotten
end
@testset "a port in use" begin
    r = outcome("port")
    @test r.taken[1] == 2
    @test occursin("Port $(r.port) cannot be used.", r.taken[2])
    @test r.address == "http://127.0.0.1:$(r.port)/"
end
@testset "wrong options" begin
    a, b, c = outcome("options")
    @test a[1] == b[1] == c[1] == 2
    @test occursin("--port takes a whole number from 0 to 65535", a[2])
    @test occursin("from 1 to 8", b[2])
    @test occursin("--public is not known", c[2])
end
@testset "a service that is killed" begin
    r = outcome("killed")
    @test r.alive
    @test r.ended
end
