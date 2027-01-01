# What an installation in another project relies on, and what the guides say about versions. Nothing here
# needs Pkg, which is not available in the environment that `Pkg.test` builds.
using Test, TOML
import DiffGeoJl
include("guide_setup.jl")

table(path...) = TOML.parsefile(joinpath(ROOT, path...))
const PROJECT, PROTOTYPE = table("Project.toml"), table("m0", "Project.toml")
const MANIFESTS = Dict(f => table(f, "Manifest.toml") for f in ("", "m0", "solver", "graphics", "web"))

@testset "an installation by revision" begin
    # Pkg ignores the section [sources] of a dependency, so every dependency has to be registered.
    @test !haskey(PROJECT, "sources") && !haskey(PROJECT["deps"], "M0Trial")
    @test issubset(union(keys.((PROJECT["deps"], PROJECT["weakdeps"], PROJECT["extras"]))...), keys(PROJECT["compat"])) && haskey(PROJECT["compat"], "julia")
    # The prototype is a part of the package and a package of its own, with the same requirements.
    @test parentmodule(DiffGeoJl.M0Trial) === DiffGeoJl
    @test issubset(PROTOTYPE["deps"], PROJECT["deps"]) && issubset(PROTOTYPE["compat"], PROJECT["compat"])
    @test string(pkgversion(DiffGeoJl)) == PROJECT["version"] && string(DiffGeoJl.M0Trial.PROTOTYPE_VERSION) == PROTOTYPE["version"]
end

"The packages that a file loads."
function loaded(path)
    lists = (split(first(split(m[1], ':')), ',') for m in eachmatch(r"^\s*(?:using|import)\s+([^\n#;]+)"m, read(path, String)))
    Set(String(match(r"^\w+", strip(x)).match) for l in lists for x in l if !startswith(strip(x), '.'))
end
@testset "packages of the tests" begin
    # `Pkg.test` offers the direct dependencies and the target `test`, and nothing else.
    files = [joinpath(@__DIR__, f) for f in readdir(@__DIR__) if endswith(f, ".jl")]
    append!(files, joinpath.(ROOT, ["tools/reference.jl", "tutorials/run.jl", "examples/curves.jl", "examples/surfaces.jl"]))
    offered = union(keys(PROJECT["deps"]), PROJECT["targets"]["test"], ["DiffGeoJl"])
    @test "Random" in union(loaded.(files)...)      # so the pattern finds them
    for f in files; @test issubset(loaded(f), offered); end
end

@testset "manifests" begin
    ours = ["DiffGeoJl", "M0Trial", "DiffGeoJlEngine", "DiffGeoJlWeb"]; core = MANIFESTS[""]["deps"]
    version(e) = get(e, "version", "")
    for (_, m) in MANIFESTS
        @test m["julia_version"] == MANIFESTS[""]["julia_version"]
        entries = Dict(name => only(e) for (name, e) in m["deps"])
        # Only the packages of this repository are found by a path, and the path is a relative one.
        @test isempty([name for (name, e) in entries if haskey(e, "path") != (name in ours) || isabspath(get(e, "path", ""))])
        # Every environment has the versions of the core.
        @test isempty([name for (name, e) in entries if haskey(core, name) && version(e) != version(only(core[name]))])
        @test !haskey(entries, "M0Trial") || !haskey(entries, "DiffGeoJl")
    end
end

@testset "versions in the guides" begin
    for (f, name) in ("" => "M1.md", "solver" => "M3.md", "graphics" => "M4.md", "web" => "M5.md")
        @test occursin("$(length(MANIFESTS[f]["deps"])) packages", page(name))
    end
    rows = collect(eachmatch(r"^\| `(\w+)` \| (\d[\d.]*) \| `(solver|graphics|web|\.)` \|$"m, page("INSTALL.md")))
    @test length(rows) >= 6
    for r in rows; @test only(MANIFESTS[r[3] == "." ? "" : r[3]]["deps"][r[1]])["version"] == r[2]; end
end
