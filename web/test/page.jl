include("client.jl")

# The files of the page as the service gives them, without a calculation.
const s = W.start(; port=0, workers=0)
text_of(path) = String(ask(s, "GET", path).body)
const FILES = [splitext(f)[2] => f for f in readdir(joinpath(WEB, "app"))]

@testset "files and headers" begin
    for (path, (file, type)) in s.files
        r = ask(s, "GET", path[2:end]); @test r.status == 200 && r.body == read(file) && HTTP.header(r, "Content-Type") == type != "application/octet-stream" && all(((k, v),) -> HTTP.header(r, k) == v, W.HEADERS)
    end
    @test all(f -> haskey(s.files, "/$f"), last.(FILES)) && count(startswith("/fonts/"), keys(s.files)) == 3 && HTTP.header(ask(s, "GET", ""), "Content-Type") == "text/html; charset=utf-8"
    policy = Dict(W.HEADERS)["Content-Security-Policy"]; @test startswith(policy, "default-src 'none'; script-src 'self'; style-src 'self';") && !occursin("unsafe", policy) && occursin("frame-ancestors 'none'", policy)
    # No other file can be read, however its name is written.
    for path in ("serve.jl", "app/main.js", "presets/sphere.json", "Project.toml", "../Project.toml", "%2e%2e/Project.toml", "..%2fProject.toml", "fonts/../main.js", "fonts/", "main.js/", "MAIN.JS", "main.js%00", "api", "api/", "api/unknown", "api/info/x"); @test ask(s, "GET", path).status == 404; end
    @test by_hand(s, "GET /../Project.toml HTTP/1.1", "Host: 127.0.0.1:$(s.settings.port)")[1] == 404 && by_hand(s, "GET http://example.org/ HTTP/1.1", "Host: 127.0.0.1:$(s.settings.port)")[1] in (200, 400, 404)
    @test ask(s, "POST", "", "x").status == 405 && ask(s, "DELETE", "main.js").status == 405 && ask(s, "PUT", "api/info", "x").status == 405
end

@testset "the page needs no other place and runs no text" begin
    page = join((text_of(f) for (kind, f) in FILES if kind in (".html", ".js", ".css")), "\n")
    @test issubset(unique(m.match for m in eachmatch(r"\bhttps?://[^\s\"'`)<]+", page)), ["http://www.w3.org/2000/svg", "http://www.w3.org/1998/Math/MathML"])           # names of formats and no addresses
    @test !occursin(r"\beval\s*\(|new Function|innerHTML|outerHTML|insertAdjacentHTML|document\.write|srcdoc|importScripts|sendBeacon|localStorage|sessionStorage|document\.cookie", page)
    html = text_of("index.html"); @test !occursin(r"<script(?![^>]*src=)|<style|\sstyle=|\son[a-z]+=|javascript:"i, html) && occursin("<html lang=\"en\">", html)
    ids = [m[1] for m in eachmatch(r"\sid=\"([^\"]+)\"", html)]; used = [m[1] for f in ("main.js", "results.js", "form.js", "viewer.js") for m in eachmatch(r"\$\('#([a-z-]+)'\)", text_of(f))]
    @test allunique(ids) && issubset(used, ids) && issubset([m[1] for m in eachmatch(r"\s(?:for|aria-controls|aria-labelledby)=\"([^\"]+)\"", html)], ids)
    icons = [m[1] for m in eachmatch(r"icon\('([a-z-]+)'\)", page)]; @test !isempty(icons) && issubset(icons, ids)
end

@testset "examples" begin
    list = data(ask(s, "GET", "api/presets")); @test length(list) == 17 && allunique(x["name"] for x in list) && all(x -> !isempty(x["title"]) && !isempty(x["note"]) && x["request"] == preset(x["name"]), list)
    @test Set(x["name"] for x in list) == Set(splitext(f)[1] for f in readdir(joinpath(WEB, "presets")) if f != "index.json") && Set(x["request"]["kind"] for x in list) == Set(["curve", "surface", "equations"])
end
close(s)
