# Shared by the tests of the service: a client that talks to it over HTTP, as the page does.
using Test
import DiffGeoJlWeb, HTTP, JSON, Sockets
const W = DiffGeoJlWeb
const Data = W.Data
const WEB = normpath(joinpath(@__DIR__, ".."))

preset(name)::Data = W.read_json(read(joinpath(WEB, "presets", "$name.json")); most=100_000)
"A request whose samples take longer than a minute."
function heavy()
    f = "exp(sin(u*v)*cos(u + v))"; ends = Data("lower" => "0", "upper" => "1", "lower_open" => false, "upper_open" => false)
    Data("schema" => W.REQUEST_SCHEMA, "kind" => "surface", "title" => "Heavy", "parameters" => ["u", "v"], "domain" => [merge(ends, Data("parameter" => p)) for p in ("u", "v")],
        "components" => ["(u + 1)^7*$f", "(v + 1)^7*sin($f)", "cos($f)"], "quantities" => ["partial_derivatives", "gaussian_curvature"], "figure" => Data("nodes" => [81, 81]))
end
ask(s, method, path, body="", head=[]) = HTTP.request(method, s.address * path, head, body; status_exception=false, retry=false, redirect=false, connect_timeout=5, readtimeout=40)
data(r) = JSON.parse(String(copy(r.body)); dicttype=Data)

"One page: the service and the key that it gave."
struct Page
    service::W.Service
    key::String
end
Page(s::W.Service) = Page(s, data(ask(s, "POST", "api/session"))["key"])
ask(p::Page, method, path, body="", head=[]) = ask(p.service, method, path, body, ["X-DiffGeoJl-Key" => p.key; head])
submit(p::Page, x, task="calculate") = ask(p, "POST", "api/jobs?task=$task", x isa AbstractDict ? W.write_json(x) : x)
"The identifier of a new job."
new_job(p::Page, x, task="calculate") = (r = submit(p, x, task); r.status == 202 ? data(r)["id"] : error("the service answered $(r.status): $(String(r.body))"))
state(p::Page, id; since=0, wait=0) = data(ask(p, "GET", "api/jobs/$id?since=$since&wait=$wait"))
going(x) = x["status"] in ("queued", "running")
"Follow a job to its end and put its parts together."
function follow(p::Page, id; seconds=90, until=!going)
    record = Data(); since = 0; stop = time() + seconds
    while true
        x = state(p, id; since, wait=2); since = x["next"]
        for (name, value) in x["parts"]; W.assemble!(record, name, value); end
        until(x) && return x, record
        time() < stop || error("the job is still $(x["status"]) after $seconds s")
    end
end
calculated(p::Page, x, task="calculate") = follow(p, new_job(p, x, task))
"Wait until `f()` holds."
function eventually(f, seconds=30)
    stop = time() + seconds; while !f(); time() < stop || return false; sleep(0.05); end
    true
end
ready(s) = eventually(() -> any(w -> w.state === :idle, s.workers), 120)
exists(pid) = ccall(:uv_kill, Cint, (Cint, Cint), pid, 0) == 0
"The answer to a request that is written by hand, as its status and its text."
function by_hand(s, lines...; body="")
    io = Sockets.connect(Sockets.localhost, s.settings.port); write(io, join(lines, "\r\n"), "\r\nConnection: close\r\n\r\n", body); answer = String(read(io)); close(io)
    m = match(r"^HTTP/1\.1 (\d+)", answer); m === nothing ? (0, answer) : (parse(Int, m[1]), answer)
end
