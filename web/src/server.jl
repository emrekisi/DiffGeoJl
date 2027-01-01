# The HTTP service. It listens on 127.0.0.1 and accepts requests of its own page and of local programs.
#
#   GET    /                              the page. Its files are listed in `page_files`, and no other file is served
#   GET    /api/info                      the state of the service and its limits
#   GET    /api/presets                   the examples: a list of {name, group, title, note, request}
#   POST   /api/session                   a key for a new client. All other requests send it in the header X-DiffGeoJl-Key
#   DELETE /api/session                   cancel all jobs of the client and forget its results
#   POST   /api/jobs?task=review          body: a request. Read it and show how it was understood
#   POST   /api/jobs?task=calculate       body: a request. Calculate it
#   POST   /api/jobs?task=replay          body: a saved archive, record or request. Calculate it again and compare
#   GET    /api/jobs/ID?since=N&wait=S    the state of a job with its parts from the N-th on. Waits up to S seconds for news
#   DELETE /api/jobs/ID                   cancel a job, or forget its results
#   GET    /api/jobs/ID/files/NAME        a file of the result: record.json, request.json, results.tex, tables/samples.csv, …
#   POST   /api/jobs/ID/archive           all files as a ZIP archive. The body can add {view, image} of the browser
#
# An answer is JSON. A refused request gives {"error": message, "issues": [{field, message}]}.

struct Answer
    status::Int
    type::String
    body::Vector{UInt8}
    more::Vector{Pair{String,String}}
end
Answer(status, type, body::AbstractString, more=Pair{String,String}[]) = Answer(status, type, Vector{UInt8}(body), more)
json(x; status=200) = Answer(status, "application/json", write_json(x))
download(name, type, bytes) = Answer(200, type, bytes, ["Content-Disposition" => "attachment; filename=\"$name\""])

"The page may load its own files only, and no other page may show it in a frame or read its answers."
const HEADERS = ["Content-Security-Policy" => "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self' data: blob:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    "X-Content-Type-Options" => "nosniff", "Referrer-Policy" => "no-referrer", "Cross-Origin-Opener-Policy" => "same-origin", "Cross-Origin-Resource-Policy" => "same-origin", "Cache-Control" => "no-store"]
const TYPES = Dict(".html" => "text/html; charset=utf-8", ".js" => "text/javascript; charset=utf-8", ".css" => "text/css; charset=utf-8", ".svg" => "image/svg+xml", ".woff2" => "font/woff2",
    ".json" => "application/json", ".csv" => "text/csv; charset=utf-8", ".tex" => "application/x-tex; charset=utf-8", ".md" => "text/markdown; charset=utf-8", ".toml" => "text/plain; charset=utf-8")
type_of(name) = get(TYPES, splitext(name)[2], "application/octet-stream")

"The files of the page by their address: the folder `app`, and the fonts and the sign of the project page."
function page_files()
    app, docs = joinpath(WEB, "app"), joinpath(dirname(WEB), "docs"); files = Dict{String,Tuple{String,String}}()
    for f in readdir(app); haskey(TYPES, splitext(f)[2]) && (files["/$f"] = (joinpath(app, f), type_of(f))); end
    for f in ("ibm-plex-sans.woff2", "newsreader.woff2", "newsreader-italic.woff2"); files["/fonts/$f"] = (joinpath(docs, "fonts", f), type_of(f)); end
    files["/mark.svg"] = (joinpath(docs, "assets", "mark.svg"), type_of("mark.svg")); files["/"] = files["/index.html"]
    files
end
"The examples as one JSON text. They are data like every other request."
function presets()::Vector{UInt8}
    folder = joinpath(WEB, "presets"); load(name) = read_json(read(joinpath(folder, "$name.json")); most=LIMITS.request_bytes)
    Vector{UInt8}(write_json([merge(x, Data("request" => load(x["name"]))) for x in load("index")]))
end

# ---- requests ----
"""
Refuse requests that do not come from this computer and this page. A foreign page could reach the
service through the browser of the reader. It would send its own name as `Host` or `Origin`. A link on
another page may open the calculator, because the browser then shows the answer and passes on nothing.
"""
function check_source(s::Service, r::HTTP.Request)
    port = s.settings.port; hosts = ("127.0.0.1:$port", "localhost:$port"); origin = HTTP.header(r, "Origin", "")
    HTTP.header(r, "Host", "") in hosts || refuse(403, "The service answers to 127.0.0.1 and localhost only.")
    isempty(origin) || origin in ("http://$h" for h in hosts) || refuse(403, "Requests of other pages are refused.")
    link = r.method == "GET" && HTTP.header(r, "Sec-Fetch-Mode", "") == "navigate" && HTTP.header(r, "Sec-Fetch-Dest", "") == "document"
    link || HTTP.header(r, "Sec-Fetch-Site", "none") in ("none", "same-origin") || refuse(403, "Requests of other pages are refused.")
end
"The body of a request, or a refusal if it has more than `most` bytes."
function read_body(http::HTTP.Stream, most::Int)::Vector{UInt8}
    out = UInt8[]; while !eof(http); append!(out, readavailable(http)); length(out) <= most || refuse(413, "The data are longer than $most bytes."); end
    out
end
"Read what is left of the body without keeping it. A sender that is still busy with a refused body would not see the answer otherwise."
function skip_body(http::HTTP.Stream)
    total = 0; while total <= 4LIMITS.record_bytes && !eof(http); total += length(readavailable(http)); end
end
function client_of(s::Service, r::HTTP.Request)
    key = String(HTTP.header(r, "X-DiffGeoJl-Key", "")); c = lock(() -> get(s.clients, key, nothing), s.lock)
    c === nothing && refuse(401, "This page has no key, or it has expired. Load the page again.")
    c.used = time(); key, c
end
function job_of(s::Service, c::Client, id)
    found = lock(() -> filter(j -> j.id == id, c.jobs), s.lock)
    isempty(found) ? refuse(404, "This calculation is not known, or it has expired.") : only(found)
end
number_in(q, key, range, default) = (x = tryparse(Int, get(q, key, "")); x === nothing ? default : clamp(x, range...))

"The state of a job as JSON. The parts are passed on as they came from the calculation process."
function state_of(s::Service, j::Job, since::Int)::Vector{UInt8}
    lock(s.lock) do
        n = length(j.parts); before = count(x -> x.task == "review" || j.task != "review", filter(x -> x.number < j.number, s.queue))
        head = write_json(Data("id" => j.id, "task" => j.task, "status" => string(j.status), "progress" => j.progress, "message" => j.message, "issues" => j.issues, "next" => n, "ahead" => j.status === :queued ? before : 0,
            "seconds" => j.started == 0 ? 0 : round((j.ended == 0 ? time() : j.ended) - j.started; digits=2)))
        out = IOBuffer(); write(out, head[1:end-1], ",\"parts\":[")
        for k in since+1:n; k > since + 1 && write(out, ','); write(out, '[', write_json(j.parts[k].first), ',', j.parts[k].second, ']'); end
        write(out, "]}"); take!(out)
    end
end
function info(s::Service)
    states = [w.state for w in s.workers]
    Data("state" => any(in((:idle, :busy)), states) ? "ready" : all(==(:unavailable), states) ? "unavailable" : "starting", "processes" => length(states), "busy" => count(==(:busy), states), "waiting" => length(s.queue),
        "limits" => Data("time" => s.settings.time_limit, "memory" => s.settings.memory_limit, "expiry" => s.settings.expiry, "request_bytes" => LIMITS.request_bytes, "file_bytes" => LIMITS.record_bytes, "points" => LIMITS.points, "follow" => LIMITS.follow,
            "unknowns" => LIMITS.unknowns, "curve_nodes" => LIMITS.curve_nodes, "surface_nodes" => LIMITS.surface_nodes, "steps" => LIMITS.steps, "trial_steps" => LIMITS.trial_steps, "title" => LIMITS.title))
end

"The view of the browser for the archive: its settings and a PNG picture."
function view_files(bytes)
    isempty(bytes) && return Pair{String,Any}[]
    x = read_json(bytes; most=2LIMITS.image_bytes); x isa AbstractDict || refuse(400, "The view must be an object.")
    out = Pair{String,Any}[]; view = get(x, "view", nothing); image = get(x, "image", nothing)
    view === nothing || (view isa AbstractDict && length(write_json(view)) <= 4000 || refuse(400, "The settings of the view are not valid."); push!(out, "figures/view.json" => pretty(view)))
    image === nothing && return out
    head = "data:image/png;base64,"; image isa String && startswith(image, head) || refuse(400, "The picture must be a PNG file.")
    png = try base64decode(SubString(image, length(head) + 1)) catch e; e isa ArgumentError || rethrow(); UInt8[] end
    length(png) <= LIMITS.image_bytes && length(png) > 8 && png[1:8] == UInt8[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a] || refuse(400, "The picture must be a PNG file.")
    push!(out, "figures/view.png" => png)
end
file_stem(j::Job) = (r = record_of(j); "diffgeojl-$(r["request"]["kind"])-$(r["digest"][8:15])")
"Work that takes a moment runs in another thread, so that the service goes on answering."
aside(f) = try fetch(Threads.@spawn f()) catch e; throw(e isa TaskFailedException ? e.task.exception : e) end

function answer(s::Service, http::HTTP.Stream)::Answer
    r = http.message; check_source(s, r); uri = HTTP.URI(r.target); path, method = uri.path, r.method
    q = try HTTP.queryparams(uri) catch e; e isa ArgumentError || rethrow(); refuse(400, "The address cannot be read.") end
    allow(methods...) = method in methods || refuse(405, "This address takes $(join(methods, " and ")) only.")
    if haskey(s.files, path)
        allow("GET"); (file, type) = s.files[path]; return Answer(200, type, read(file), Pair{String,String}[])
    end
    path == "/api/info" && (allow("GET"); return json(info(s)))
    path == "/api/presets" && (allow("GET"); return Answer(200, "application/json", s.presets, Pair{String,String}[]))
    path == "/api/session" && method != "DELETE" && (allow("POST", "DELETE"); read_body(http, 1000); return json(Data("key" => new_client!(s)); status=201))
    path == "/api/session" || startswith(path, "/api/jobs") || refuse(404, "There is nothing at this address.")
    key, c = client_of(s, r)
    path == "/api/session" && (forget!(s, key); return json(Data("status" => "forgotten")))
    if path == "/api/jobs"
        allow("POST"); task = get(q, "task", ""); task in ("review", "calculate", "replay") || refuse(400, "The task must be review, calculate or replay.")
        body = read_body(http, task == "replay" ? LIMITS.record_bytes : LIMITS.request_bytes)
        task == "replay" || read_json(body; most=LIMITS.request_bytes) isa AbstractDict || refuse(400, "A request is a JSON object.")
        return json(Data("id" => submit!(s, key, task, body).id); status=202)
    end
    m = match(r"^/api/jobs/([0-9a-f]{32})(?:/(archive)|/files/([A-Za-z0-9._/-]{1,100}))?$", path); m === nothing && refuse(404, "There is nothing at this address.")
    j = job_of(s, c, m[1])
    if m[2] === nothing && m[3] === nothing
        allow("GET", "DELETE")
        method == "DELETE" && (waits_or_runs(j) ? stop!(s, j, :cancelled) : lock(() -> filter!(x -> x !== j, c.jobs), s.lock); return json(Data("status" => string(j.status))))
        since = number_in(q, "since", (0, 10_000), 0); seen = (j.status, j.progress)
        timedwait(() -> length(j.parts) > since || (j.status, j.progress) != seen || !waits_or_runs(j) || !s.open, number_in(q, "wait", (0, BOUNDS.poll), 0); pollint=0.02)
        c.used = time(); return Answer(200, "application/json", state_of(s, j, since), Pair{String,String}[])
    end
    j.task == "review" && refuse(404, "A review has no files."); waits_or_runs(j) && refuse(409, "The calculation is not finished yet.")
    if m[2] !== nothing
        allow("GET", "POST"); more = view_files(method == "POST" ? read_body(http, 2LIMITS.image_bytes) : UInt8[])
        return aside() do
            files = files_of(j; more); download(file_stem(j) * ".zip", "application/zip", write_zip(files))      # refuses before the name is needed
        end
    end
    allow("GET"); files = Dict(aside(() -> files_of(j))); haskey(files, m[3]) || refuse(404, "The result has no file with this name.")
    contents = files[m[3]]; download("$(file_stem(j))-$(replace(m[3], '/' => '-'))", type_of(m[3]), contents isa AbstractString ? Vector{UInt8}(contents) : contents)
end
"Answer one request. An unexpected error is reported by its type. Nothing about a request is logged."
function respond(s::Service, http::HTTP.Stream)
    a = try answer(s, http) catch e
        e isa Refusal ? json(Data("error" => e.message, "issues" => e.issues); status=e.status) : e isa FormatError ? json(Data("error" => e.msg, "issues" => Any[]); status=400) :
            e isa Union{Base.IOError,EOFError} ? rethrow() : json(Data("error" => "The service met an unexpected error of the type $(nameof(typeof(e))).", "issues" => Any[]); status=500)
    end
    skip_body(http); HTTP.setstatus(http, a.status)
    for h in [HEADERS; a.more; "Content-Type" => a.type; "Content-Length" => string(length(a.body))]; HTTP.setheader(http, h); end
    HTTP.startwrite(http); write(http, a.body); nothing
end

# ---- start and end ----
"""
    start(; port=8722, workers=2, time_limit=60, memory_limit=3000, expiry=3600)

Start the service and return at once. Port 0 takes any free port. The page can be opened immediately, and
the calculation processes follow within seconds. `close` ends everything.
"""
function start(; settings...)::Service
    o = Settings(; settings...); tcp = Sockets.listen(Sockets.localhost, o.port); port = Int(Sockets.getsockname(tcp)[2])
    o = Settings(; settings..., port); folder = mktempdir(; prefix="diffgeojl-"); l = ReentrantLock()
    s = Service(o, folder, l, Threads.Condition(l), Dict{String,Client}(), Job[], [Worker(nothing, :starting, nothing) for _ in 1:o.workers], page_files(), presets(), 0, true, "http://127.0.0.1:$port/", nothing, nothing)
    # A message of the HTTP package would show a request with its key. Nothing of it is written.
    s.server = with_logger(() -> HTTP.listen!(http -> respond(s, http), Sockets.localhost, port; server=tcp, max_connections=BOUNDS.connections, verbose=-1), NullLogger())
    errormonitor(@async start_workers(s)); s.timer = Timer(_ -> tidy!(s), 10; interval=10); atexit(() -> close(s))
    s
end
function Base.close(s::Service)
    s.open || return
    lock(() -> (s.open = false; notify(s.changed)), s.lock); foreach(end_process, s.workers); close(s.timer); HTTP.forceclose(s.server); empty!(s.clients)
    timedwait(() -> all(w -> w.process === nothing || process_exited(w.process), s.workers), 5; pollint=0.02); rm(s.folder; force=true, recursive=true); nothing
end
Base.show(io::IO, s::Service) = print(io, "calculator of DiffGeoJl at ", s.address, s.open ? "" : " (closed)")

const OPTIONS = Dict("--port" => (:port, 0:65535), "--workers" => (:workers, 1:8), "--time-limit" => (:time_limit, 1:3600), "--memory-limit" => (:memory_limit, 1000:64_000))
"Start the service with the options of the command line and keep it running until the program is ended."
function main(args::Vector{String})
    settings = Dict{Symbol,Int}(); shown = false; wrong(text) = (println(stderr, text, "\nThe options are described at the top of web/serve.jl."); exit(2))
    for a in args
        a == "--open" && (shown = true; continue)
        name, value = [split(a, '='; limit=2); ""][1:2]; haskey(OPTIONS, name) || wrong("The option $name is not known."); (key, range) = OPTIONS[name]
        n = tryparse(Int, value); n !== nothing && n in range ? (settings[key] = n) : wrong("$name takes a whole number from $(first(range)) to $(last(range)).")
    end
    s = try start(; settings...) catch e
        e isa Base.IOError || rethrow()
        wrong("Port $(get(settings, :port, Settings().port)) cannot be used. Another program may use it already. Choose another one, for example --port=8723.")
    end
    println("The calculator runs at ", s.address, "\nOnly this computer can open it. Press Ctrl+C to stop."); flush(stdout)
    shown && open_page(s.address)
    @async begin
        while all(w -> w.state === :starting, s.workers); sleep(0.2); end
        println(any(w -> w.state !== :unavailable, s.workers) ? "Ready to calculate." : NO_PROCESS); flush(stdout)
    end
    wait(s.server)
end
open_page(address) = run(Sys.iswindows() ? `rundll32 url.dll,FileProtocolHandler $address` : Sys.isapple() ? `open $address` : `xdg-open $address`; wait=false)
