# Installation

DiffGeoJl is not in Julia's package registry. You add it from a Git repository, at one commit that you choose. All packages that it needs are registered, so Julia finds them by itself.

| You want to | Read |
|---|---|
| calculate in a project of your own | [Add it to your project](#add-it-to-your-project) |
| have exactly the versions that were tested | [Begin with the tested versions](#begin-with-the-tested-versions) |
| give a calculation to somebody else | [Repeat a calculation elsewhere](#repeat-a-calculation-elsewhere) |
| solve equations numerically or draw figures | [Optional packages](#optional-packages) |
| use the calculator in your browser | [Guide to the calculator](M5.md#run-it) and [Local service](DEPLOY.md) |
| change the package | [Work on the package](#work-on-the-package) |

## Requirements

- **Julia 1.12.** The tests ran with 1.12.1. With [juliaup](https://github.com/JuliaLang/juliaup) the command `juliaup add 1.12` installs this series beside other ones, and `julia +1.12` starts it. Write `julia +1.12` in all commands of these pages if your `julia` is another series. In a new project the tests of the package also passed with Julia 1.13.6. A solver, the graphics and the calculator were not tried with it, and the manifests of the repository were made with 1.12.
- **Windows 11** was the only system in the tests. DiffGeoJl itself is written in Julia alone, so other systems should work. This is an expectation and no test result.
- **An internet connection** for the first installation. Later calculations need none.
- **Git is not required** to add the package. You need it to clone the repository and to read the number of a commit.

| Part | Disk space with compiled files | First compilation |
|---|---|---|
| DiffGeoJl alone | about 0.3 GB | about 5 minutes |
| with a solver | about 0.4 GB | about 6 minutes |
| with a solver and GLMakie | about 1.5 GB | about 11 minutes |

The times are from a computer with 8 cores and do not include the download. A later start takes a few seconds.

## Add it to your project

1. Find out the address and the commit. The address is that of the repository on the web, or the folder of a clone on your computer. In a clone, this command prints the commit that is checked out.

   ```sh
   git -C path/to/DiffGeoJl rev-parse HEAD
   ```

2. Make a folder for your work and start Julia in it.

   ```sh
   julia --project=.
   ```

3. Add the package. Put your address and the full number of the commit into the second line.

   ```julia
   using Pkg
   Pkg.add(url="C:/path/to/DiffGeoJl", rev="0123456789abcdef0123456789abcdef01234567")
   ```

Then try it. All input is exact, and each result comes with its conditions.

```julia-repl
julia> using DiffGeoJl

julia> t = var(:t);

julia> curvature(curve([2cos(t), 2sin(t), t], :t => real_line()))
curvature = 2/5   [valid_on_domain]
    convention: unsigned
    5 != 0 [proved, operation]
```

Your `Project.toml` now has one dependency, DiffGeoJl. `Manifest.toml` holds the address, the commit, a digest of the files (`git-tree-sha1`) and the exact version of every other package. Julia works with its own copy of the files. Changes in the clone do not reach it, and changes that are not committed are never part of it.

Take the number of a commit, not the name of a branch. A branch moves on, and the same command then installs something else.

## Begin with the tested versions

`Pkg.add` chooses the newest versions that `Project.toml` allows. They can be newer than the ones with which the package was tested. To begin with the tested versions, copy the manifest of the clone into your folder *before* step 3. The folder must not contain a manifest of its own yet.

```julia
cp("C:/path/to/DiffGeoJl/Manifest.toml", "Manifest.toml")
```

Julia keeps the versions that it finds in this file. For a project with a solver take `solver/Manifest.toml`, and with graphics `graphics/Manifest.toml`. Then add everything in one call, because Julia removes packages from the manifest that the project does not use.

```julia
using Pkg
Pkg.add([PackageSpec(url="C:/path/to/DiffGeoJl", rev="0123456789abcdef0123456789abcdef01234567"),
         PackageSpec(name="OrdinaryDiffEqTsit5"), PackageSpec(name="GLMakie")])
```

`Pkg.status()` shows the versions of the direct dependencies, and `Pkg.status(mode=PKGMODE_MANIFEST)` shows all of them.

| Package | Tested version | Manifest |
|---|---|---|
| `Symbolics` | 7.0.2 | `.` |
| `SymbolicUtils` | 4.5.1 | `.` |
| `MultivariatePolynomials` | 0.5.13 | `.` |
| `DynamicPolynomials` | 0.6.4 | `.` |
| `OrdinaryDiffEqTsit5` | 1.12.0 | `solver` |
| `OrdinaryDiffEqVerner` | 1.14.0 | `solver` |
| `GLMakie` | 0.13.6 | `graphics` |
| `CairoMakie` | 0.15.6 | `graphics` |
| `HTTP` | 1.10.19 | `web` |

The tests also passed with the newest versions that Julia chose in a new project on 1 January 2027, among them Symbolics.jl 7.56.11, SymbolicUtils.jl 4.61.5 and GLMakie.jl 0.13.17. Later versions can order the terms of a formula differently. The [state of the release](RELEASE.md#tested-configurations) lists all tested combinations.

## Repeat a calculation elsewhere

Keep `Project.toml` and `Manifest.toml` with your script. In a copy of the folder, also on another computer, this restores the same versions.

```sh
julia --project=. -e "using Pkg; Pkg.instantiate()"
```

Pkg reads DiffGeoJl from the address in the manifest. If this is a folder of your computer, nobody else can reach it. Either use an address on the web that has the commit, or hand over a clone and let the other person add the package from there, with the same commit. The digest `git-tree-sha1` in both manifests then shows that the files are the same.

To name the source in `Project.toml` itself, add it to the section `[sources]`. The project can then be set up without a manifest, in the newest versions that are allowed.

```toml
[deps]
DiffGeoJl = "4726a1e7-2312-4db4-a76d-c5aa2eefb409"

[sources]
DiffGeoJl = {url = "C:/path/to/DiffGeoJl", rev = "0123456789abcdef0123456789abcdef01234567"}
```

## Optional packages

The exact part works without the following packages. DiffGeoJl connects itself to them as soon as they are loaded too.

| For | Add | Load |
|---|---|---|
| [`numerical_solution`](reference/trajectories.md) | `Pkg.add("OrdinaryDiffEqTsit5")` or `"OrdinaryDiffEqVerner"` | `using OrdinaryDiffEqTsit5` |
| [Figures in space](reference/figures.md#drawing) as PNG files, and windows | `Pkg.add("GLMakie")` | `import GLMakie` |
| Plane figures as PNG, SVG or PDF files | `Pkg.add("CairoMakie")` | `import CairoMakie` |

GLMakie needs a graphics driver with OpenGL 3.3 or later, also for files without a window. Descriptions of figures and their samples need no graphics package. The bounds in [Project.toml](Project.toml) exclude series of these packages that were not tried.

The calculator is not part of an installation with `Pkg.add`. It runs from a [clone of the repository](M5.md#run-it).

## Test the installation

```julia
using Pkg
Pkg.test("DiffGeoJl")
```

This runs the tests of the installed commit in your project, with the versions that your project uses. It needs no clone. The first time takes about 11 minutes, because Julia checks all array bounds in a test and compiles the packages once more for this. Later it takes about 6 minutes. To run some of the tests, name their [files](test).

```julia
Pkg.test("DiffGeoJl"; test_args=["project", "tutorials"])
```

The tests of the solver, the graphics and the calculator have [environments of their own](CONTRIBUTING.md#set-up-the-repository) in the clone.

## Work without the internet

Once everything is installed, no calculation opens a connection. Pkg itself can be told to choose only versions that are on the computer.

```julia
using Pkg
Pkg.offline()
```

This holds for one session. The environment variable `JULIA_PKG_OFFLINE=true` does the same for all sessions that are started with it. You can still add DiffGeoJl from a folder to new projects, if the packages it needs are installed already. Only `Pkg.instantiate()` uses the internet in this mode too, if a package of the manifest is missing.

## Change the version

- **Update.** Repeat step 3 with the new commit.
- **Go back.** Repeat step 3 with the old commit, or restore both files of the project.
- **Remove.** `Pkg.rm("DiffGeoJl")`. The next `Pkg.gc()` deletes files that no project has used for some time.

`Pkg.update()` renews the other packages and leaves DiffGeoJl at its commit. Repeat the test afterwards.

## Work on the package

To change DiffGeoJl and see the effect in your project, take the folder itself in place of a commit.

```julia
Pkg.develop(path="C:/path/to/DiffGeoJl")
```

The manifest then holds a path and no commit, so it no longer tells which state of the files you used. Return to a commit before you keep results. If the folder moves on to another commit, run `Pkg.resolve()` in your project, because the package may need other packages than before.

In the clone itself the package has environments of its own, which the [guide to curves](M1.md#run-it) and the [contribution guide](CONTRIBUTING.md) describe.

## If something fails

| Message | Cause and remedy |
|---|---|
| `Package DiffGeoJl not found in current path` | Julia was started without your project. Use `julia --project=.` in its folder, or `Pkg.activate("FOLDER")`. |
| `Did not find rev … in repository` | The commit is not in the repository at this address. Check the number. If the address is a clone, it may have to fetch the commit first. |
| `Path … does not exist`, or `Did not find path … for DiffGeoJl` | The address in the command or in the manifest is a folder that this computer does not have. Add the same commit from an address that it can reach. All other versions in the manifest stay. |
| `Unsatisfiable requirements detected for package M0Trial` | The commit is older than milestone M6. Such a commit can be used with `Pkg.develop` only, or choose a newer one. |
| `Unsatisfiable requirements … has no known versions!` for another package | Pkg works offline and this package is not on the computer. Unset `JULIA_PKG_OFFLINE` and try again. |
| `Package DiffGeoJl does not have … in its dependencies` | Your project uses a folder whose files have changed. Run `Pkg.resolve()`. |
| `no solver is loaded for a method of the type …` | Load the solver, for example with `using OrdinaryDiffEqTsit5`. |
| `… needs GLMakie. Load it first with import GLMakie` | Load the graphics package. Use `import`, because GLMakie exports names such as `surface` that DiffGeoJl has too. |
| `floating-point constant 0.5 in exact input` | Write a fraction, `1//2`. |

Any other error in a calculation is worth a [report](CONTRIBUTING.md#report-an-error-or-propose-an-example).
