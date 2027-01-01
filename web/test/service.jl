include("client.jl")

# The service with its calculation processes: requests, edits, wrong input, several pages, waiting and cancelling.
const LOG = Test.TestLogger(); const s = Base.CoreLogging.with_logger(() -> W.start(; port=0), LOG); @assert ready(s)
const HOST = "Host: 127.0.0.1:$(s.settings.port)"
const p, q = Page(s), Page(s)
value(record, id) = only(x for x in record["results"]["quantities"] if x["id"] == id)["entries"][1]["value"]

@testset "a calculation from the request to the files" begin
    id = new_job(p, preset("linear")); seen = String[]; x, record = follow(p, id; until=x -> (append!(seen, first.(x["parts"])); !going(x)))
    @test x["status"] == "finished" && x["seconds"] > 0 && seen[1:4] == ["schema", "request", "digest", "environment"] && seen[end] == "outcome" && "results.run" in seen && record["results"]["exact_solution"]["branches"][2]["value"] == "y0 + b*t"
    @test isempty(state(p, id; since=x["next"])["parts"]) && length(state(p, id; since=x["next"] - 1)["parts"]) == 1 && length(state(p, id)["parts"]) == x["next"]
    get_(name) = ask(p, "GET", "api/jobs/$id/files/$name"); r = get_("record.json"); stem = "diffgeojl-equations-$(record["digest"][8:15])"
    @test r.status == 200 && W.read_json(r.body; most=10^8, depth=64) == W.without_display(record) && HTTP.header(r, "Content-Disposition") == "attachment; filename=\"$stem-record.json\""
    @test W.digest(data(get_("request.json"))) == record["digest"] && startswith(String(get_("results.tex").body), "% Written by") && startswith(String(get_("tables/trajectory.csv").body), "t,t_float64,status,y") && HTTP.header(get_("tables/trajectory.csv"), "Content-Disposition") == "attachment; filename=\"$stem-tables-trajectory.csv\""
    @test startswith(String(get_("figures/solution.svg").body), "<svg ") && all(n -> get_(n).status == 404, ("figures/none.svg", "none", "..%2f..%2fserve.jl", "environment"))
    # The archive, also with the view of the browser. Its files are the ones that can be loaded one by one.
    r = ask(p, "GET", "api/jobs/$id/archive"); files = W.read_zip(r.body; most=10^8); @test r.status == 200 && HTTP.header(r, "Content-Type") == "application/zip" && files["record.json"] == get_("record.json").body && files["environment/Manifest.toml"] == read(joinpath(WEB, "Manifest.toml")) && ask(p, "GET", "api/jobs/$id/archive").body == r.body
    png = UInt8[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2]; view_(x) = ask(p, "POST", "api/jobs/$id/archive", W.write_json(x)); image = "data:image/png;base64," * W.HTTP.Base64.base64encode(png)
    files = W.read_zip(view_(Data("view" => Data("scale" => 1.5), "image" => image)).body; most=10^8); @test files["figures/view.png"] == png && data((; body=files["figures/view.json"])) == Data("scale" => 1.5)
    @test all(x -> view_(x).status == 400, (Data("image" => "data:image/svg+xml;base64,AAAA"), Data("image" => "data:image/png;base64,AAAA"), Data("image" => "data:image/png;base64,***"), Data("view" => 1), Data("view" => Data("x" => "y"^5000)), [1]))
    # What was saved is calculated again and compared.
    y, again = calculated(p, r.body, "replay"); @test y["status"] == "finished" && again["replay"]["status"] == "reproduced" && again["replay"]["environment"] == "same" && again["digest"] == record["digest"]
    changed = replace(String(copy(get_("record.json").body)), "\"y0 + b*t\"" => "\"y0 - b*t\""); y, again = calculated(p, changed, "replay"); @test again["replay"]["status"] == "drift" && only(again["replay"]["differences"])["place"] == "results.exact_solution.branches.1.value"
end

@testset "constants with the names of display data" begin
    d = W.read_json(read(joinpath(@__DIR__, "names.json")); most=100_000); old = d["based_on"]; x, record = calculated(p, d); get_(name) = ask(p, "GET", "api/jobs/$(x["id"])/files/$name").body; archive = ask(p, "GET", "api/jobs/$(x["id"])/archive").body; packed = W.read_zip(archive; most=10^8)
    used = record["results"]["run"]["constants"]; @test x["status"] == "finished" && record["request"]["values"] == d["values"] && record["previous_request"]["values"] == old["values"] && Set(keys(used)) == Set(d["constants"]) && used["scene"] == "1" && used["text"] == "1/10"
    for file in (get_, name -> packed[name])                                       # one by one and in the archive
        here(name) = data((; body=file(name))); saved = here("record.json")
        @test here("request.json")["values"] == saved["request"]["values"] == d["values"] && here("previous-request.json")["values"] == saved["previous_request"]["values"] == old["values"]
        @test saved["results"]["run"]["constants"] == used && all(f -> !haskey(f, "svg") && !haskey(f, "scene") && all(g -> g["constants"] == used, f["record"]["grids"]), saved["figures"]) && length(saved["figures"]) == 3
    end
    for body in (archive, get_("record.json")); y, again = calculated(p, body, "replay"); @test again["replay"]["status"] == "reproduced" && isempty(again["replay"]["differences"]) && again["request"]["values"] == d["values"] && again["previous_request"]["values"] == old["values"]; end
    y, again = calculated(p, get_("request.json"), "replay"); @test again["replay"]["status"] == "recomputed" && again["request"]["values"] == d["values"] && again["digest"] == record["digest"] && calculated(p, data((; body=get_("previous-request.json"))))[2]["request"]["values"] == old["values"]
end

@testset "an edited request" begin
    old = preset("sphere"); new = merge(old, Data("components" => ["R*sin(u)*cos(v)", "R*sin(u)*sin(v)", "2*R*cos(u)"])); a, first_ = calculated(p, old); x, read_ = calculated(p, new, "review"); b, second_ = calculated(p, new)
    @test x["status"] == "finished" && collect(keys(read_)) == ["review"] && read_["review"]["digest"] == second_["digest"] != first_["digest"] && read_["review"]["interpretation"] == second_["interpretation"] && value(first_, "gaussian_curvature") == "1/R^2" != value(second_, "gaussian_curvature")
    y, third = calculated(p, merge(new, Data("based_on" => old))); @test third["revision"]["digest"] == first_["digest"] && [c["field"] for c in third["revision"]["changes"]] == ["components.2"] && third["digest"] == second_["digest"]
end

@testset "wrong input" begin
    bad = merge(preset("helix"), Data("components" => ["2t", "exit()", "t"])); for task in ("review", "calculate"); x, record = calculated(p, bad, task); @test x["status"] == "invalid" && [i["field"] for i in x["issues"]] == ["components.0", "components.1"] && isempty(record); end
    @test submit(p, "").status == submit(p, "{").status == submit(p, "[1]").status == submit(p, "{\"a\": 1, \"a\": 2}").status == 400 && ask(p, "POST", "api/jobs?task=run", "{}").status == ask(p, "POST", "api/jobs", "{}").status == 400
    x, _ = calculated(p, "no file", "replay"); @test x["status"] == "invalid" && !isempty(x["issues"][1]["message"]) && calculated(p, "PK" * "x"^100, "replay")[1]["status"] == "invalid"
    # Bodies that are too long are refused, whether or not they tell their length.
    limit = W.LIMITS.request_bytes; pad(n) = "{\"title\": \"" * "y"^(n - 13) * "\"}"; @test ncodeunits(pad(limit)) == limit && submit(p, pad(limit)).status == 202 && submit(p, pad(limit + 1)).status == 413
    status, _ = by_hand(s, "POST /api/jobs?task=review HTTP/1.1", HOST, "X-DiffGeoJl-Key: $(p.key)", "Transfer-Encoding: chunked"; body=("ffff\r\n" * "z"^0xffff * "\r\n")^2 * "0\r\n\r\n"); @test status == 413
    @test ask(s, "POST", "api/jobs?task=replay", zeros(UInt8, W.LIMITS.record_bytes + 1), ["X-DiffGeoJl-Key" => p.key]).status == 413 && ask(s, "GET", "").status == 200
    @test ask(p, "GET", "api/jobs/$("0"^32)").status == ask(p, "GET", "api/jobs/x").status == ask(p, "DELETE", "api/jobs/$("0"^32)").status == 404 && ask(p, "PUT", "api/jobs", "x").status == 405 && ask(p, "GET", "api/info?x=%zz").status == 400
end

@testset "only this computer and its own page" begin
    get_(more...; path="/") = by_hand(s, "GET $path HTTP/1.1", more...)[1]; here = "http://127.0.0.1:$(s.settings.port)"
    @test get_(HOST) == get_("Host: localhost:$(s.settings.port)") == get_(HOST, "Origin: $here") == get_(HOST, "Sec-Fetch-Site: same-origin") == 200
    @test get_("Host: example.org") == get_("Host: example.org:$(s.settings.port)") == get_("Host: 127.0.0.1") == get_("Host: 127.0.0.1:1") == get_("Host: 192.168.1.1:$(s.settings.port)") == 403                  # a foreign name that leads to this computer
    @test get_(HOST, "Origin: http://example.org") == get_(HOST, "Origin: null") == get_(HOST, "Origin: http://127.0.0.1:1") == get_(HOST, "Sec-Fetch-Site: cross-site") == get_(HOST, "Sec-Fetch-Site: same-site") == 403
    # A link on another page may open the calculator. Its scripts, pictures and frames may load nothing.
    from(mode, dest, method="GET", path="/") = by_hand(s, "$method $path HTTP/1.1", HOST, "Sec-Fetch-Site: cross-site", "Sec-Fetch-Mode: $mode", "Sec-Fetch-Dest: $dest", "Content-Length: 0")[1]
    @test from("navigate", "document") == 200 && from("navigate", "iframe") == from("no-cors", "script") == from("no-cors", "image") == from("cors", "empty") == from("navigate", "document", "POST", "/api/session") == 403
    @test !occursin("Access-Control", by_hand(s, "OPTIONS /api/jobs HTTP/1.1", HOST, "Origin: http://example.org", "Access-Control-Request-Method: POST")[2])
    others = filter(a -> a isa Sockets.IPv4 && a != Sockets.localhost, Sockets.getipaddrs()); for a in others; @test (try close(Sockets.connect(a, s.settings.port)); false catch e; e isa Base.IOError || rethrow(); true end); end
    isempty(others) && @info "This computer has no other address, so nothing was tried there."
end

@testset "two pages" begin
    (x, a), (y, b) = fetch.([Threads.@spawn(calculated(p, preset("helix"))), Threads.@spawn(calculated(q, preset("oscillator")))]); @test x["status"] == y["status"] == "finished" && a["request"]["title"] == "Helix" && b["request"]["title"] == "Harmonic oscillator"
    # The key decides. Without it, or with the key of another page, a result does not exist.
    id = x["id"]; @test ask(p, "GET", "api/jobs/$id").status == 200 && all(path -> ask(q, "GET", path).status == 404, ("api/jobs/$id", "api/jobs/$id/archive", "api/jobs/$id/files/record.json")) && ask(q, "DELETE", "api/jobs/$id").status == 404 && ask(p, "GET", "api/jobs/$id").status == 200
    @test ask(s, "GET", "api/jobs/$id").status == ask(s, "POST", "api/jobs?task=review", "{}").status == ask(s, "GET", "api/jobs/$id", "", ["X-DiffGeoJl-Key" => "0"^32]).status == 401 && p.key != q.key && length(p.key) == 32
    # Results can be forgotten one by one, or all of them when the page is closed.
    r = Page(s); one, two = calculated(r, preset("inflection"))[1]["id"], new_job(r, heavy()); @test ask(r, "DELETE", "api/jobs/$one").status == 200 && ask(r, "GET", "api/jobs/$one").status == 404 && state(r, two)["status"] in ("queued", "running")
    @test ask(r, "DELETE", "api/session").status == 200 && ask(r, "GET", "api/jobs/$two").status == 401 && !haskey(s.clients, r.key) && eventually(() -> all(w -> w.state === :idle, s.workers)) && isempty(s.queue)
end

@testset "waiting and cancelling" begin
    pids() = [w.process === nothing ? 0 : getpid(w.process) for w in s.workers]; before = pids(); jobs = [new_job(p, heavy()) for _ in 1:4]; @test eventually(() -> count(id -> state(p, id)["status"] == "running", jobs) == 2)
    @test submit(p, heavy()).status == 429 && data(submit(p, heavy()))["error"] == "This page already has 4 jobs that are not finished." && data(ask(s, "GET", "api/info"))["waiting"] == 2 && [state(p, id)["ahead"] for id in jobs[3:4]] == [0, 1]
    t = time(); foreach(_ -> ask(s, "GET", "api/info"), 1:20); @test time() - t < 2                                                       # the service answers while both processes calculate
    @test ask(p, "GET", "api/jobs/$(jobs[1])/archive").status == 409 && ask(p, "GET", "api/jobs/$(jobs[4])/files/record.json").status == 409
    other = new_job(q, preset("inflection")); last_ = new_job(q, preset("inflection"), "review"); follow(p, jobs[1]; until=x -> x["next"] >= 6)
    # A waiting job leaves the queue at once. For a running one the process is ended and replaced, and what it had finished stays.
    @test ask(p, "DELETE", "api/jobs/$(jobs[4])").status == 200 && state(p, jobs[4])["status"] == "cancelled" && isempty(state(p, jobs[4])["parts"])
    for path in ("archive", "files/record.json"); r = ask(p, "GET", "api/jobs/$(jobs[4])/$path"); @test (r.status, data(r)["error"]) == (409, "Nothing was calculated yet."); end
    t = time(); ask(p, "DELETE", "api/jobs/$(jobs[1])"); x, record = follow(p, jobs[1])
    @test x["status"] == "cancelled" && time() - t < 2 && record["outcome"]["status"] == "stopped" && haskey(record, "interpretation") && W.read_zip(ask(p, "GET", "api/jobs/$(jobs[1])/archive").body; most=10^8)["README.md"] |> String |> contains("The calculation was stopped")
    # The freed process takes the review first, then the page that has nothing running, then the older job.
    @test follow(q, last_)[1]["status"] == "finished" && follow(q, other)[1]["status"] == "finished" && state(p, jobs[2])["status"] == "running"
    ask.(Ref(p), "DELETE", "api/jobs/" .* jobs[2:3]); @test all(id -> state(p, id)["status"] == "cancelled", jobs) && eventually(() -> all(w -> w.state === :idle, s.workers)) && isdisjoint(before, pids()) && !any(exists, before)
    x, record = calculated(p, preset("saddle")); @test x["status"] == "finished" && value(record, "gaussian_curvature") == "-4/(1 + 4*u^2 + 4*v^2)^2"
end

@testset "the queue is bounded for all pages together" begin
    pages = [Page(s) for _ in 1:5]; ids = [(r, new_job(r, heavy())) for r in pages[1:4] for _ in 1:4]; push!(ids, (pages[5], new_job(pages[5], heavy())), (pages[5], new_job(pages[5], heavy()))); eventually(() -> length(s.queue) == 16, 5)
    @test length(s.queue) == 16 && (r = submit(pages[5], heavy()); r.status == 429 && occursin("queue is full", data(r)["error"])); foreach(r -> ask(r, "DELETE", "api/session"), pages); @test isempty(s.queue) && length(s.clients) == 2
end
const workers_ = [getpid(w.process) for w in s.workers]; const folder = s.folder; close(s)
@testset "the end" begin
    @test !any(exists, workers_) && !isdir(folder) && (try ask(s, "GET", ""); false catch; true end) && isempty(LOG.logs)          # nothing about a request was written
end
