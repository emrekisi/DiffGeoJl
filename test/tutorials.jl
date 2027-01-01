using Test, DiffGeoJl
include("guide_setup.jl")
include("script_setup.jl")

# The tutorials that need no other package. `test/graphics/guide.jl` has the third one.
@testset "sessions of $name.md" for name in ("helix", "isometry")
    typed = sessions(page("tutorials/$name.md"))
    @test length(typed) >= 14
    check_sessions(typed)
end

@testset "the script of the first tutorial" begin
    script, result = match(r"```julia\n(using DiffGeoJl\n.*?)```.*?```text\n(.*?)```"s, page("tutorials/helix.md"))
    path = joinpath(mktempdir(), "helix.jl"); write(path, script)
    @test printed(path) == result
end

@testset "tutorials/run.jl" begin
    command(names...) = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) $(joinpath(ROOT, "tutorials", "run.jl")) $(names...)`
    out = IOBuffer(); p = run(pipeline(ignorestatus(command("helix")); stdout=out))
    shown = String(take!(out)); n = length(sessions(page("tutorials/helix.md")))
    @test p.exitcode == 0 && endswith(strip(shown), "helix: $n inputs, every answer as in the page")
    @test run(pipeline(ignorestatus(command("sphere")); stderr=devnull)).exitcode == 2
end

# What the checks of all guides rest on: an error counts, and so does a different answer.
@testset "the comparison can fail" begin
    m = Module(:Guide)
    @test answer(m, "x = 1 + 1") == "2" && answer(m, "y = x;") == "" && answer(m, "error(\"first\\nsecond\")") == "ERROR: first"
    @test fails("ERROR: a", "") && fails("ERROR: a", "2") && !fails("ERROR: a", "ERROR: b") && !fails("2", "3")
    @test nearly("a 1.0000001", "a 1.0") && !nearly("a 1.001", "a 1.0") && !nearly("a 1.0", "b 1.0") && !nearly("1 of 2", "1 of 3")
end
