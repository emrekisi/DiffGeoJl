# Contributing

Mathematical examples, corrections and reports of errors are welcome. No licence has been chosen yet, so the terms for contributed code are [open](RELEASE.md#open-decisions). Please ask before you write code for this repository.

## Report an error or propose an example

A useful report contains

- the curve, surface or equation with its domain and all hypotheses, written so that it can be typed in,
- the convention for the torsion or the unit normal, if one of them matters,
- the result that you expect, with a reference to a book or article that names the section or equation, or with your own derivation,
- what the program prints, including the conditions and statuses,
- the version and the commit ([where to find them](CITING.md#what-to-name)).

For the calculator, attach the archive of the calculation. It contains all of this and no name, folder or address of your computer. Places where a formula breaks down are as valuable as new formulas.

## Set up the repository

Use Julia 1.12 and Git. Each part has an environment of its own with a manifest, so that the exact part never loads a solver or a graphics package.

| Environment | Content | Tests |
|---|---|---|
| `.` | The package | `test/runtests.jl` |
| `m0` | The [prototype](m0/README.md), which the package contains as `DiffGeoJl.M0Trial` | `m0/test/runtests.jl` |
| `solver` | The package with two solver packages | `test/solver/runtests.jl` |
| `graphics` | The package with GLMakie, CairoMakie and a solver | `test/graphics/runtests.jl` |
| `web` | The [calculator](M5.md) with its service | `web/test/runtests.jl` |

```sh
julia --startup-file=no --project=solver -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=solver test/solver/runtests.jl accuracy guide
```

The names at the end select test files. Without them all files run.

| Folder | Content |
|---|---|
| [src](src), [ext](ext) | The package and its connections to solvers and graphics packages |
| [m0](m0) | Expressions, conditions, signs and algebra, with the file format of the explorer |
| [web](web) | The calculator: the page in `app`, the service in `src`, the calculation in `engine` |
| [reference](reference), [tutorials](tutorials) | Documentation that the tests type in |
| [examples](examples), [test](test) | Scripts and tests |
| [tools](tools) | Programs for the work on the package |
| [docs](docs) | The published explorer. Its samples come from `tools/build_plates.py`. |

## Check your changes

One command checks the package as somebody else would receive it. It changes no file of the package. It downloads nothing and reports packages that are missing, unless you add `--online`.

```sh
julia --startup-file=no tools/check.jl
```

| Part | What it does | Time |
|---|---|---|
| `files` | Looks through every file that Git would take into a revision: size, text, private folders, addresses | 1 second |
| `projects` | Compares the manifests with the project files | 1 second |
| `reference` | Compares the [API reference](reference/README.md) with the help texts | 5 seconds |
| `core` | Runs the tests of the package and of the prototype. They type in every session of the guides M1 to M4, of the reference and of the first two tutorials, run the examples and follow all links. | 2 minutes |
| `install` | Puts the present files into a temporary repository, adds them by revision to a new project in a folder with a space and an umlaut, and runs all tests there with `Pkg.test` | 5 minutes |
| `solver` | Runs the tests with a solver | 2 minutes |
| `graphics` | Runs the tests that draw, and the third tutorial. They need OpenGL 3.3. | 3 minutes |
| `web` | Runs the tests of the calculator, in one process after all other tests. Some need Node 22 with an installed browser, or `pdflatex`. Otherwise they say that they were skipped. | 4 minutes |
| `explorer` | Computes the samples of the published explorer again. It needs Python 3.11 or later. | 1 minute |

Without a name the first five parts run, and `all` runs every part. The times are from a computer with 8 cores after all packages had been compiled. `all` took 16 minutes there. In a new clone Julia compiles the packages of all environments first, which took five more minutes. The options are described at the top of [tools/check.jl](tools/check.jl). The output ends with the number of failures, and the exit code is 0 only if there is none. Tests that depend on other programs of your computer print a note when they are left out.

The checks show that the program does what the tests expect. They do not replace a reading of the mathematics by a second person.

### Why the calculator is tested alone

`--jobs=N` sets how many processes test at the same time. The test files of `install`, `core`, `solver` and `graphics` are divided among them. Those of `web` always run in one process, after all others. These tests start many calculation processes of their own, and some expect a result within seconds. In `web/test/limits.jl` a service stops every calculation after 8 seconds. By then a long one must have delivered its first results, and a short one must be finished.

An earlier version of this command divided the files of `web` too. While other tests were running on the same computer, `limits` failed in two runs. In one of them a calculation had delivered nothing after 8 seconds. The logs did not name the other conditions that failed, so each condition is a test of its own now. Without other work on the computer, one run in the old order passed. No time limit was changed, and no condition was dropped.

The new order keeps the other tests of this command away, but not other programs. On the test computer `limits` passed with 4 of the 16 processor threads and failed with 2. A failure names the condition with its values, and the status of an unexpected HTTP answer. Close other programs then and repeat the file alone:

```sh
julia --startup-file=no --project=web web/test/runtests.jl limits
```

## Rules for the code

1. **Exact input stays exact.** A floating-point number is refused where a formula is expected. Approximations appear only on request and are labelled.
2. **Collect conditions before you simplify.** Cancelling $t/t$ must not lose $t\ne0$.
3. **Never raise a status.** An open condition stays open until a rule proves it. A numerical agreement is no proof, and `false` from `equivalent` means that no proof was found.
4. **Name the convention** wherever a sign depends on one.
5. **Name the source.** A formula from a book needs the section, the number and the page. A rule of the package itself is called so.
6. **Test against something independent:** a closed form derived by hand, a numerical derivative of the written formula, or a second method. A test that repeats the code proves nothing. Cases in which a formula must fail belong to every new function.
7. **Write in English** and in your own words. Do not add pages, figures or longer passages of books and articles.

## Change a public name

The package exports 138 names. A new or changed one needs four things.

1. A help text whose first line is the signature, indented by four spaces. It names the conditions and the statuses.
2. An entry in the reference. Add the two lines `<!-- doc: NAME -->` and `<!-- end -->` to a page of [reference](reference), then run

   ```sh
   julia --startup-file=no --project=. tools/reference.jl --write
   ```

   The command copies the help texts into the pages and renews the index. Everything else on the pages is written by hand.
3. A place in one of the guides, with the rules and the limitations.
4. Tests, and the new number of names in [test/reference.jl](test/reference.jl) and in the reference.

What a page shows after `julia>` is compared with the output of the program. Type the input and copy the real output.

## Change a version

The manifests fix all versions, and every environment has the same ones. After a change of a `Project.toml` run `Pkg.resolve()` in each environment. A new version of Symbolics.jl or SymbolicUtils.jl can change the form of a formula. Run `all` then, repeat saved archives with [web/replay.jl](M5.md#calculate-a-saved-file-again), and say in the description of the change what differs.

Do not change the files under `docs` by hand, except for the page of the explorer itself.
