# State of the release

DiffGeoJl 0.1.0-DEV is a local release candidate (milestone M6). It can be installed, tested and used from a clone. Nothing has been registered, tagged or announced, and the decisions [below](#open-decisions) are open.

## What it contains

| Part | Documentation | State |
|---|---|---|
| Curves, surface patches, differential equations, samples and figure descriptions | [Reference](reference/README.md), guides [M1](M1.md) to [M4](M4.md), [tutorials](tutorials/README.md) | 138 exported names. They can still change before a release. |
| Numerical solutions and drawing | The same | On request, with [optional packages](INSTALL.md#optional-packages) |
| Calculator in the browser | [Guide](M5.md), [local service](DEPLOY.md) | For one computer. It is not made for a network. |
| Prototype M0 | [Its page](m0/README.md) | Contained as the module `DiffGeoJl.M0Trial`, and a package of its own in `m0`. Its file format is kept for the explorer. |
| GitHub Pages | [Worked examples](https://emrekisi.github.io/DiffGeoJl/) and [original explorer](https://emrekisi.github.io/DiffGeoJl/explorer.html) | The 17 examples show saved calculator results. The explorer uses the M0 samples. New calculations require the local service. |

### New since milestone M5

- The package can be added to another project at a fixed commit. Before, this failed because the prototype was a separate package without a registration. Its source files are now a module of DiffGeoJl.
- A reference for all exported names, three tutorials, and pages on installation, the local service, contributions and citation.
- `Pkg.test("DiffGeoJl")` works in another project. One file of the tests needed the package `Random` without declaring it.
- The prototype is no longer a dependency. Code that loaded `M0Trial` beside DiffGeoJl now uses `DiffGeoJl.M0Trial`. A project that follows a clone with `Pkg.develop` has to run `Pkg.resolve()` once.
- With Makie 0.24.17 the symbols and names in figures in space had disappeared. The package now names the space in which it places them, and they are drawn with this version too.
- `domain(c)` shows an interval as `[0, 1]`.
- If a calculation was stopped before its first result, the service refuses its archive with the status 409 and says why. Before, it answered with an unexpected error, 500.
- One [command](CONTRIBUTING.md#check-your-changes) runs all checks.

No formula, status, convention or file format was changed. Records of milestone M5 are read and calculated again with equal results. The report names the new digests of the source files and of the manifest.

## Tested configurations

All tests ran on one computer with Windows 11 and 16 threads, and with Julia 1.12.1 unless the table names another version.

| Configuration | Symbolics.jl | Tests |
|---|---|---|
| The package with `Manifest.toml` | 7.0.2 | 7759 passed |
| The prototype with `m0/Manifest.toml` | 7.0.2 | 498 passed. 3 identities are recorded as not proved by its algebra. |
| Solver with `solver/Manifest.toml` | 7.0.2 | 674 passed |
| Graphics with `graphics/Manifest.toml` | 7.0.2 | 227 passed |
| Calculator with `web/Manifest.toml`, Node 22, Chrome 159 and `pdflatex` | 7.0.2 | 2665 passed |
| The published explorer with `m0/Manifest.toml` and Python 3.12 | 7.0.2 | 227 samples computed again, equal to the published ones |
| New project that adds one commit, with the newest versions on this computer | 7.56.5 | 7758 passed |
| New project that adds one commit, with an empty depot and the newest versions in the registry on 1 January 2027 | 7.56.11 | 7758 passed |
| The same with a solver, OrdinaryDiffEqCore 3.33.1 | 7.56.11 | 674 passed |
| The same with graphics, GLMakie 0.13.17 and CairoMakie 0.15.17 | 7.56.11 | 227 passed |
| The package alone in a new project with Julia 1.13.6 | 7.56.11 | 7758 passed |

In the last four rows the packages came from the internet. In the other rows they were on the computer already, and nothing was downloaded. All of these checks were made during the development. Before a release, somebody else should repeat an installation with an empty depot.

An earlier state of this candidate passed 225 of 226 graphics tests with GLMakie 0.13.17. The one that failed compared the text `GLMakie 0.13.6` in the guide to figures with the record of an image, which correctly named the newer version. The guide now compares the record with the version that is loaded.

Tests of the time limits of the calculator failed in two runs of an earlier state, while other tests were running on the same computer. The command that runs all checks now tests the calculator alone. `CONTRIBUTING.md` gives the reason and says what remains.

**Not tested:**

- other operating systems, and processors other than x86-64,
- a solver, the graphics or the calculator with Julia 1.13, and later series of Julia,
- Firefox, Safari and screen readers,
- a graphics driver other than the one of the test computer.

## Known limitations

Each guide has a section on limitations for [curves](M1.md#limitations), [surfaces](M2.md#limitations), [differential equations](M3.md#limitations), [figures](M4.md#limitations) and the [calculator](M5.md#limitations). These matter most.

- **Incomplete proofs.** The algebra does not prove every true identity. An open condition or `false` from `equivalent` is no statement that something is wrong.
- **One chart.** All statements about a surface refer to one parametrized patch. Nothing is said about whole surfaces, shortest paths or the continuation in another chart.
- **No error bounds** for numerical solutions. A run can keep every conserved quantity and still be wrong, as the [third tutorial](tutorials/geodesic.md#5-check-the-numbers) shows.
- **No limit of time or memory** in the package itself. Only the calculator ends long calculations. Use trusted input.
- **Form of the results.** Another version of Symbolics.jl can order the terms of a formula differently. The tests passed with the versions in the table.

## Open decisions

These belong to the authors. The repository contains no placeholder for them.

| Decision | What depends on it |
|---|---|
| **Licence** | There is no licence file, so nobody has the permission to reuse the code. The fonts in `docs/fonts` have their own licences, which are beside them. |
| **Authors** | `Project.toml` has no `authors`, and there is no citation file. [How to cite](CITING.md) works without them. |
| **Name** | The module, the schema names in saved files and all pages use DiffGeoJl. The [rules for automatic registration](https://juliaregistries.github.io/RegistryCI.jl/stable/guidelines/) in Julia's General registry refuse a name that ends with `jl`, in small or capital letters. This name would not pass without an exception. |
| **Version and tag** | The version is `0.1.0-DEV`. The same rules refuse a version with such an ending. |
| **Registration** | Until then the package is added [by its address and commit](INSTALL.md#add-it-to-your-project). The rules also ask for a licence file, for bounds of all dependencies, which exist, and for a repository address that ends with the name and `.jl.git`. |
| **Hosting of the calculator** | The [local service](DEPLOY.md#before-a-public-trial) lists what a trial on a server needs. |
| **Automatic checks on a server** | None are set up. The command for the local checks can be used there. |

## Before a release

1. Take the decisions above and add the licence, the authors and the version.
2. Run `julia --startup-file=no tools/check.jl all` in a fresh clone, and with `--online` on a computer with an empty depot.
3. Let a second person review the mathematics, the documents and the list of files.
4. Repeat the [three worked examples](M5.md#three-worked-examples) of the calculator and an old archive.
5. Put the results into the table above.
