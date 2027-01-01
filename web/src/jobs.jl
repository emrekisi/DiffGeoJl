# Clients, jobs and the queue. A client is one page in a browser or one program. It gets a random
# key, and only this key opens its jobs. Everything stays in memory and expires.

"The settings of a service. The times are in seconds and the memory limit in megabytes."
Base.@kwdef struct Settings
    port::Int = 8722
    workers::Int = 2
    time_limit::Float64 = 60
    review_limit::Float64 = 15
    memory_limit::Int = 3000
    expiry::Float64 = 3600
end
const BOUNDS = (; clients=64, waiting=16, waiting_each=4, results_each=12, stored_bytes=400_000_000, connections=128, poll=20)

"""
One task for a calculation process and what came back from it. `task` is `review`, `calculate` or
`replay`. The status is `queued`, `running`, or how the job ended: `finished`, `invalid`, `failed`,
`cancelled`, `time_limit` or `memory_limit`. `parts` holds the results as JSON texts in the order
in which they were calculated, also those of a job that was stopped.
"""
mutable struct Job
    const id::String
    const number::Int
    const client::String
    const task::String
    body::Vector{UInt8}
    status::Symbol
    progress::String
    message::String
    issues::Vector{Any}
    const parts::Vector{Pair{String,Vector{UInt8}}}
    bytes::Int
    started::Float64
    ended::Float64
end
waits_or_runs(j::Job) = j.status in (:queued, :running)

mutable struct Client
    used::Float64
    const jobs::Vector{Job}
end
"A calculation process. `state` is `starting`, `idle`, `busy` or `unavailable`."
mutable struct Worker
    process::Union{Nothing,Base.Process}
    state::Symbol
    job::Union{Nothing,Job}
end
mutable struct Service
    const settings::Settings
    const folder::String                         # the working directory of the processes, empty and private
    const lock::ReentrantLock
    const changed::Threads.Condition             # the queue has a new job, a process has ended, or the service closes
    const clients::Dict{String,Client}
    const queue::Vector{Job}
    const workers::Vector{Worker}
    const files::Dict{String,Tuple{String,String}}
    const presets::Vector{UInt8}
    number::Int
    open::Bool
    address::String
    server::Any
    timer::Any                                   # forgets what has expired
end
random_key() = bytes2hex(rand(RandomDevice(), UInt8, 16))

"A request that the service does not carry out, with the status of the HTTP answer and the problems by field."
struct Refusal <: Exception
    status::Int
    message::String
    issues::Vector{Any}
end
refuse(status, message, issues=Any[]) = throw(Refusal(status, message, issues))

# ---- the life of a job ----
const ENDINGS = Dict(:cancelled => "The calculation was cancelled.", :time_limit => "The time limit was reached. Request fewer quantities, nodes or output times, or start the service with a longer --time-limit.",
    :memory_limit => "The memory limit was reached. Request fewer quantities, or start the service with a larger --memory-limit.", :failed => "The calculation process ended unexpectedly.")
"End a job with a status. What a calculation had finished stays, and its record says that it was stopped."
function settle!(j::Job, status::Symbol, message::AbstractString=get(ENDINGS, status, ""))
    j.status, j.message, j.ended, j.progress, j.body = status, message, time(), "", UInt8[]
    status === :finished || j.task != "calculate" || isempty(j.parts) || push!(j.parts, "outcome" => Vector{UInt8}(write_json(Data("status" => "stopped", "reason" => message))))
    nothing
end
"""
Stop a job. A waiting one leaves the queue. A running calculation cannot be interrupted, so its process
is ended and replaced. A review takes a moment only. If it is cancelled its answer is ignored.
"""
function stop!(s::Service, j::Job, status::Symbol)
    lock(s.lock) do
        waits_or_runs(j) || return
        k = findfirst(w -> w.job === j, s.workers); filter!(x -> x !== j, s.queue); settle!(j, status)
        k === nothing || status === :cancelled && j.task == "review" || end_process(s.workers[k])
        nothing
    end
end
"Put a new job into the queue."
function submit!(s::Service, key::String, task::String, body::Vector{UInt8})::Job
    lock(s.lock) do
        all(w -> w.state === :unavailable, s.workers) && refuse(503, NO_PROCESS)
        c = s.clients[key]; waiting = count(waits_or_runs, c.jobs)
        waiting < BOUNDS.waiting_each || refuse(429, "This page already has $waiting jobs that are not finished.")
        length(s.queue) < BOUNDS.waiting || refuse(429, "The queue is full. Try again in a moment.")
        tidy!(s); s.number += 1; j = Job(random_key(), s.number, key, task, body, :queued, "", "", Any[], [], 0, 0.0, 0.0)
        push!(c.jobs, j); push!(s.queue, j); notify(s.changed); j
    end
end
"The place in the queue of the job that comes next: reviews first, then the client with the fewest running jobs, then the oldest job."
function next_place(s::Service)
    running(j) = haskey(s.clients, j.client) ? count(x -> x.status === :running, s.clients[j.client].jobs) : 0
    argmin(k -> (s.queue[k].task != "review", running(s.queue[k]), s.queue[k].number), eachindex(s.queue))
end
"Wait for the next job and mark it as running, or return nothing if the service closes or the process has ended by itself."
function next_job!(s::Service, w::Worker)
    lock(s.lock) do
        while s.open && isempty(s.queue) && !process_exited(w.process); wait(s.changed); end
        s.open && !process_exited(w.process) || return nothing
        j = popat!(s.queue, next_place(s)); j.status, j.started, w.job, w.state = :running, time(), j, :busy; j
    end
end

# ---- keeping and forgetting ----
"Forget clients and results that were not used for the time of expiry, and the oldest results if there are too many."
function tidy!(s::Service)
    lock(s.lock) do
        now = time(); done(j) = !waits_or_runs(j)
        filter!(((_, c),) -> any(waits_or_runs, c.jobs) || now - c.used <= s.settings.expiry, s.clients)
        for c in values(s.clients)
            filter!(j -> !done(j) || now - j.ended <= (j.task == "review" ? 60 : s.settings.expiry), c.jobs)
            results = filter(j -> done(j) && j.task != "review", c.jobs); surplus = results[1:max(0, end - BOUNDS.results_each)]; filter!(j -> !(j in surplus), c.jobs)
        end
        stored = sort!([(j.ended, c, j) for c in values(s.clients) for j in c.jobs if done(j)]; by=first); total = sum(x -> x[3].bytes, stored; init=0)
        for (_, c, j) in stored; total <= BOUNDS.stored_bytes && break; total -= j.bytes; filter!(x -> x !== j, c.jobs); end
    end
end
function new_client!(s::Service)::String
    lock(s.lock) do
        tidy!(s)
        if length(s.clients) >= BOUNDS.clients
            free = [(c.used, key) for (key, c) in s.clients if !any(waits_or_runs, c.jobs)]
            isempty(free) && refuse(503, "Too many pages are open."); delete!(s.clients, minimum(free)[2])
        end
        key = random_key(); s.clients[key] = Client(time(), Job[]); key
    end
end
"Cancel the jobs of a client and forget everything about it."
forget!(s::Service, key::String) = lock(s.lock) do
    foreach(j -> stop!(s, j, :cancelled), copy(s.clients[key].jobs)); delete!(s.clients, key); nothing
end

# ---- the files of a result ----
"The record of a finished or stopped calculation, put together from its parts."
function record_of(j::Job)::Data
    record = Data()
    for (name, bytes) in copy(j.parts); assemble!(record, name, read_json(bytes; most=LIMITS.output_bytes, depth=64)); end
    record
end
const ENVIRONMENT_FILES = ("Project.toml", "Manifest.toml")
"All files of a calculation, as they stand in its archive."
function files_of(j::Job; more=())
    record = record_of(j); all(k -> haskey(record, k), ("request", "digest", "environment", "schema")) || refuse(409, "Nothing was calculated yet.")
    archive_files(record; more=[["environment/$f" => read(joinpath(WEB, f)) for f in ENVIRONMENT_FILES if isfile(joinpath(WEB, f))]; collect(more)])
end
