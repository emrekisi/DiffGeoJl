# Type the sessions of a tutorial into Julia, show them, and compare what Julia prints with the page.
#
#   julia --startup-file=no --project=MY_PROJECT path/to/tutorials/run.jl helix isometry
#
# MY_PROJECT is any project that contains DiffGeoJl. The tutorial `geodesic` also needs the packages it
# names, and it writes the files `geodesics.png` and `geodesics.png.toml` into the present folder. The exit
# code is 1 if an answer differs from the page and 2 if the tutorial cannot start.
using DiffGeoJl, Test
include(joinpath(@__DIR__, "..", "test", "guide_setup.jl"))

const TUTORIALS = ["helix", "isometry", "geodesic"]
chosen = isempty(ARGS) ? TUTORIALS[1:2] : ARGS
issubset(chosen, TUTORIALS) || (println(stderr, "unknown tutorial. Choose from: ", join(TUTORIALS, ", ")); exit(2))
missing_ = "geodesic" in chosen ? filter(p -> Base.find_package(p) === nothing, ["OrdinaryDiffEqTsit5", "GLMakie"]) : String[]
isempty(missing_) || (println(stderr, "this project lacks ", join(missing_, " and "), ", which the tutorial geodesic needs"); exit(2))

"The number of answers that differ from those in the page."
function run_tutorial(name)
    m = Module(:Tutorial); different = 0
    typed = sessions(page(joinpath("tutorials", name * ".md")))
    for (input, printed) in typed
        println("julia> ", input); shown = answer(m, input)
        isempty(shown) || println(shown)
        nearly(shown, printed) || (different += 1; printstyled("The page shows\n"; color=:yellow); println(printed))
        println()
    end
    println(name, ": ", length(typed), " inputs, ", different == 0 ? "every answer as in the page" : "$different answers differ from the page", "\n")
    different
end
exit(sum(run_tutorial, chosen) == 0 ? 0 : 1)
