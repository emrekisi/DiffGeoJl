# Tutorials

Each tutorial starts from nothing and ends with a result that you can check. Type the lines after `julia>` yourself. Everything else is the answer of the program.

| Tutorial | You learn | Packages |
|---|---|---|
| [1. A helix in a project of your own](helix.md) | To install the package, to read a result with its conditions, to state a sign convention, and to keep a calculation | DiffGeoJl |
| [2. Two surfaces with the same metric](isometry.md) | To compare two patches exactly, and to tell what the metric decides and what it does not | DiffGeoJl |
| [3. From geodesic equations to a figure](geodesic.md) | To set up a geodesic, to integrate it, to check the numbers, and to draw the same path on two surfaces | also OrdinaryDiffEqTsit5 and GLMakie |

If you would rather not write Julia, begin with the [three worked examples](../M5.md#three-worked-examples) of the calculator in your browser.

## Let Julia type

[run.jl](run.jl) types the lines of a tutorial, shows the answers and compares them with the page. Take any project that contains DiffGeoJl, for example the one of the [first tutorial](helix.md#1-a-project).

```sh
julia --startup-file=no --project=MY_PROJECT path/to/DiffGeoJl/tutorials/run.jl helix isometry
```

In a clone of the repository its own environments work too.

```sh
julia --startup-file=no --project=. tutorials/run.jl helix isometry
julia --startup-file=no --project=graphics tutorials/run.jl geodesic
```

The last command writes the image of the third tutorial into the present folder. Numbers with a decimal point are compared with a tolerance, because their last digits can depend on the computer and on the version of the solver.

If you added the package by revision, Julia finds the file with `joinpath(pkgdir(DiffGeoJl), "tutorials", "run.jl")`.

## Further reading

The scripts in [examples](../examples) print more results on the same topics. The [reference](../reference/README.md) lists every function with its conditions, and the guides to [curves](../M1.md), [surfaces](../M2.md), [differential equations](../M3.md) and [figures](../M4.md) explain the rules and the limitations.
