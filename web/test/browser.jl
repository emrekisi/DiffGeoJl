include("client.jl")

# The page in a real browser. `browser.mjs` acts as a reader would, and this file starts the service for it.
node = Sys.which("node"); version = node === nothing ? 0 : parse(Int, match(r"^v(\d+)", read(`$node --version`, String))[1])
found = version >= 22 && !isempty(readchomp(`$node --input-type=module -e "import { findBrowser } from $(repr("file:///" * lstrip(replace(joinpath(@__DIR__, "chrome.mjs"), '\\' => '/'), '/'))); console.log(findBrowser() ?? '')"`))
if !found
    @info "Node 22 or a browser was not found, so the page was not tried. CALCULATOR_BROWSER can name the program of a browser."; @test_skip found
else
    s = W.start(; port=0); @assert ready(s); folder = mktempdir(); out = IOBuffer()
    p = run(pipeline(ignorestatus(`$node $(joinpath(@__DIR__, "browser.mjs")) $(s.address) $folder`); stdout=out)); close(s); lines = split(strip(String(take!(out))), '\n'); results = startswith(lines[end], "{") ? JSON.parse(lines[end]) : nothing
    results === nothing && println(join(lines, '\n')); @test results !== nothing && p.exitcode == 0 && results["checks"] > 200 && length(results["results"]) == 17
    @testset "$(x["name"])" for x in something(results, Data("results" => []))["results"]; isempty(x["problem"]) || println(x["name"], ": ", x["problem"]); @test isempty(x["problem"]); end
end
