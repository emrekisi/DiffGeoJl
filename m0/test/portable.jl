include("setup.jl")
const REQUESTS = joinpath(@__DIR__, "..", "requests")
const NATIVE = Dict(
    "c2_circle.toml" => () -> M0Trial.Request("C2 reparametrized circle", circle(),
        ["speed", "curvature", "torsion"]; constants=(:R => 2,), points=[(z,) for z in (-1, -1 // 2, 0, 1 // 2, 1)]),
    "b2_sphere.toml" => () -> M0Trial.Request("B2 sphere in colatitude and longitude", sphere(),
        ["metric", "area_density", "gaussian_curvature"]; constants=(:R => 2,),
        points=[(0, 1), (PI / 2, π), (1 // 2, 1), (PI, 1), (PI / 2, 2PI)]),
    "hole.toml" => () -> M0Trial.Request("Removable hole t/t", hole(), ["speed", "curvature", "torsion"];
        points=[(z,) for z in (-3 // 4, -1 // 4, 0, 1 // 4, 3 // 4, 1)]))

@testset "native and saved input agree: $f" for f in sort!(collect(keys(NATIVE)))
    native = NATIVE[f](); saved = load_request(joinpath(REQUESTS, f))
    @test native.problem == saved.problem                     # same ordered trees and domains
    @test native.points == saved.points
    x, y = respond(native), respond(saved)
    @test isempty(compare_responses(x, y))                    # conditions, statuses, formulas, masks
    @test !isempty(x["quantities"][2]["conditions"]) || f == "b2_sphere.toml"
end
@testset "expected masks" begin
    r = respond(load_request(joinpath(REQUESTS, "hole.toml")))
    s = r["samples"][2]
    @test s["name"] == "curvature"
    @test s["mask"] == ["valid", "valid", "undefined", "valid", "valid", "outside_domain"]
    @test s["float64"][3] == "" && s["float64"][1] == "0.0"
    @test s["connected"] == [true, false, false, true, false]
    @test r["interpretation"]["input_conditions"] == ["t != 0"]
    r = respond(load_request(joinpath(REQUESTS, "b2_sphere.toml")))
    s = only(filter(z -> z["name"] == "gaussian_curvature", r["samples"]))
    @test s["mask"] == ["outside_domain", "valid", "valid", "outside_domain", "outside_domain"]
    @test s["exact"][2:3] == ["1/4", "1/4"]
end

changed(f, archive) = (d = deepcopy(archive); f(d); d)
@testset "replay detects a changed archive" begin
    mktempdir() do dir
        file = joinpath(dir, "a.toml")
        check(d) = replay(save_archive(file, d))
        hole_file = run_request(joinpath(REQUESTS, "hole.toml"))
        sphere_file = run_request(joinpath(REQUESTS, "b2_sphere.toml"))
        for d in (hole_file, sphere_file)
            r = check(d)
            @test isempty(r.discrepancies) && isempty(r.rewritten) && isempty(r.environment_changes)
        end
        paths(d) = [z.path for z in check(d).discrepancies]
        q = hole_file["response"]["quantities"][2]
        @test q["value"] == "0"
        # The displayed curvature stays "0" in each of these.
        status(d) = d["response"]["quantities"][2]["conditions"][1]["status"] = "proved"
        @test paths(changed(status, hole_file)) == ["quantities[2].conditions[1].status"]
        removed(d) = popfirst!(d["response"]["quantities"][2]["conditions"])
        @test "quantities[2].conditions.length" in paths(changed(removed, hole_file))
        input(d) = d["request"]["components"][2] = "1"
        z = check(changed(input, hole_file))
        @test any(w -> w.path == "interpretation.input_conditions.length", z.discrepancies)
        @test z.response["quantities"][2]["value"] == "0"
        mask(d) = d["response"]["samples"][2]["mask"][3] = "valid"
        @test paths(changed(mask, hole_file)) == ["samples[2].mask[3]"]
        # A closed or wider colatitude interval leaves K = 1/R^2 but not its status.
        closed(d) = d["request"]["domain"][1]["lower_open"] = false
        z = check(changed(closed, sphere_file))
        @test any(w -> endswith(w.path, "lower_open"), z.discrepancies)
        @test any(w -> endswith(w.path, "status"), z.discrepancies)
        @test z.response["quantities"][end]["value"] == "1/R^2"
        dropped(d) = empty!(d["request"]["assumptions"])
        @test any(contains("assumptions"), paths(changed(dropped, sphere_file)))
        conv(d) = d["request"]["torsion"] = "C3"
        @test any(contains("convention"), paths(changed(conv, hole_file)))
        # Rounded end point: only the exact text carries pi.
        rounded(d) = d["request"]["domain"][1]["upper"] = "3.141592653589793"
        @test any(endswith("upper"), paths(changed(rounded, sphere_file)))
        # An equal formula in another form is listed separately. A wrong one is not.
        other(d) = d["response"]["quantities"][end]["value"] = "(1/R)^2"
        z = check(changed(other, sphere_file))
        @test isempty(z.discrepancies) && length(z.rewritten) == 1
        wrong(d) = d["response"]["quantities"][end]["value"] = "2/R^2"
        @test paths(changed(wrong, sphere_file)) == ["quantities[6].value"]
        # Saved answers are never needed: the result comes from the request.
        z = check(changed(d -> delete!(d, "response"), sphere_file))
        @test z.response["quantities"][end]["value"] == "1/R^2" && !isempty(z.discrepancies)
        env(d) = d["environment"]["julia"] = "1.0.0"
        z = check(changed(env, hole_file))
        @test isempty(z.discrepancies) && only(z.environment_changes).path == "julia"
    end
end

@testset "stored archives replay in a new process: $f" for f in ("c2_circle", "b2_sphere", "hole")
    r = replay(joinpath(@__DIR__, "..", "results", f * ".archive.toml"))
    @test isempty(r.discrepancies) && isempty(r.rewritten)
end
@testset "stored archive with one changed condition" begin
    r = replay(joinpath(@__DIR__, "..", "results", "hole_changed.archive.toml"))
    @test [d.path for d in r.discrepancies] == ["quantities[2].conditions[1].status"]
end
