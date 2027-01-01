# The calculation processes. Each one loads the engine once, then answers one job after the other. The
# service reads its messages without looking into the results. A process that takes too long, needs
# too much memory or was told to stop is ended, and a new one takes its place.

const WEB = dirname(@__DIR__)
"Variables of the environment that a process needs. All others, which may hold credentials, stay here."
const KEPT_VARIABLES = ["PATH", "SystemRoot", "SystemDrive", "windir", "USERPROFILE", "HOMEDRIVE", "HOMEPATH", "HOME", "LOCALAPPDATA", "LANG", "LC_ALL", "JULIA_DEPOT_PATH", "JULIA_CPU_TARGET"]
function worker_command(s::Service)
    values_ = Dict(k => ENV[k] for k in KEPT_VARIABLES if haskey(ENV, k)); list = Sys.iswindows() ? ";" : ":"
    merge!(values_, Dict("JULIA_LOAD_PATH" => "@$(list)@stdlib", "JULIA_PKG_OFFLINE" => "true", "TEMP" => s.folder, "TMP" => s.folder, "TMPDIR" => s.folder))
    code = "using DiffGeoJlEngine; DiffGeoJlEngine.serve(stdin, stdout; parent=$(getpid()), memory=$(s.settings.memory_limit * 1_000_000))"
    Cmd(`$(Base.julia_cmd()) --startup-file=no --history-file=no --project=$WEB --threads=1,1 --gcthreads=1 --heap-size-hint=1G -e $code`; env=values_, dir=s.folder, windows_hide=true)
end
const MEMORY_EXIT = 43                           # the exit code of a process that has ended itself because of its memory
const NO_PROCESS = "The calculation process does not start. The window of the service shows why."
"End a process. One that is just ending by itself needs nothing more."
function end_process(w::Worker)
    p = w.process; (p === nothing || process_exited(p)) && return
    try kill(p, Base.SIGKILL) catch e; e isa Base.IOError || rethrow() end
    nothing
end

"Add the content of a message to its job. Returns true at the end of the job. A job that was cancelled takes nothing more."
function receive!(s::Service, j::Job, head::AbstractDict, body::Vector{UInt8})
    lock(s.lock) do
        active = j.status === :running; last_ = haskey(head, "end")
        if !active
        elseif haskey(head, "progress")
            j.progress = head["progress"]
        elseif haskey(head, "part")
            push!(j.parts, head["part"] => body); j.bytes += length(body)
            j.bytes <= 2LIMITS.output_bytes || throw(FormatError("The results are too long."))
        elseif last_
            j.issues = get(head, "issues", Any[]); status = Symbol(head["end"] == "done" ? "finished" : head["end"]); settle!(j, status, get(head, "message", ""))
        end
        last_
    end
end
"Give a job to a process and collect its answer. Returns false if the process has ended or needs to be replaced."
function run_job!(s::Service, w::Worker, p::Base.Process, j::Job)::Bool
    timer = Timer(j.task == "review" ? s.settings.review_limit : s.settings.time_limit) do _
        waits_or_runs(j) ? stop!(s, j, :time_limit) : w.job === j && end_process(w)
    end
    try
        write_message(p.in, Data("id" => j.number, "task" => j.task), j.body)
        while true
            message = read_message(p.out; most=LIMITS.output_bytes)
            message === nothing && break
            head, body = message; get(head, "id", 0) == j.number || break
            receive!(s, j, head, body) && return get(head, "memory", 0) < s.settings.memory_limit * 500_000       # at half of the limit a new process starts empty
        end
    catch e
        e isa Union{Base.IOError,EOFError,FormatError,ArgumentError} || rethrow()
    finally
        close(timer)
    end
    end_process(w); wait(p)
    lock(s.lock) do; j.status === :running && settle!(j, p.exitcode == MEMORY_EXIT ? :memory_limit : :failed); end
    false
end
"""
Keep one process alive and give it jobs until the service closes. A process that ends while it waits is
replaced at once. If three processes in a row end before or right after their start, there will be no other.
"""
function tend(s::Service, w::Worker, ready::Base.Event)
    failures = 0
    while s.open && failures < 3
        w.state, w.job = :starting, nothing; p = w.process = open(worker_command(s), "r+"); useful = false
        message = try read_message(p.out; most=0) catch e; e isa Union{Base.IOError,FormatError} || rethrow(); nothing end
        if message !== nothing
            w.state = :idle; notify(ready); started = time(); errormonitor(@async (wait(p); lock(() -> notify(s.changed), s.lock)))
            while (j = next_job!(s, w)) !== nothing
                useful = true; again = run_job!(s, w, p, j); w.job = nothing
                again || break
                w.state = :idle
            end
            useful |= time() - started > 10
        end
        end_process(w); wait(p); close(p); failures = useful ? 0 : failures + 1
        (useful || !s.open) && continue
        p.exitcode == MEMORY_EXIT && println(stderr, "A calculation process needs more than $(s.settings.memory_limit) MB before it has calculated anything. Start the service with a larger --memory-limit.")
        sleep(1)
    end
    w.state = :unavailable; notify(ready)
    lock(s.lock) do
        all(x -> x.state === :unavailable, s.workers) || return
        for j in s.queue; settle!(j, :failed, NO_PROCESS); end
        empty!(s.queue)
    end
end
"Start the processes one after the other. The first one compiles the engine if necessary."
function start_workers(s::Service)
    for w in s.workers
        ready = Base.Event(); errormonitor(@async tend(s, w, ready)); wait(ready)
    end
end
