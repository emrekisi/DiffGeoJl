# How to cite

DiffGeoJl has no authors, no DOI and no version number for citation yet. These are [open decisions](RELEASE.md#open-decisions), so this page gives no reference that you could copy. Until then name what identifies the program exactly.

## What to name

| Item | Where you find it |
|---|---|
| Name and version | `DiffGeoJl 0.1.0-DEV`, printed by `pkgversion(DiffGeoJl)` |
| Commit | `repo-rev` in your `Manifest.toml`, or `git rev-parse HEAD` in a clone |
| Digest of the files | `git-tree-sha1` in the same entry. It is the same wherever the commit is stored. |
| Address | The address from which another person can get this commit |
| Julia and Symbolics.jl | `VERSION`, and `Pkg.status(mode=PKGMODE_MANIFEST)` |
| Conventions | The line `convention:` of each result that you quote, mainly for the torsion and the unit normal |

A sentence in a paper can look like this. Replace the capital letters.

> The formulas were computed with DiffGeoJl 0.1.0-DEV (commit COMMIT, ADDRESS) in Julia 1.12.1 with Symbolics.jl 7.0.2. The torsion follows the convention $dB/ds=\tau N$.

For a result of the calculator give the digest of its request as well. It stands at the end of the results and in `record.json`. Put the archive into the supplement, because it holds the request, the results with their conditions and the versions of all packages.

## What to say about a result

- **Repeat the conditions.** A formula with the status `conditional` holds only where its conditions hold.
- **Do not call a numerical solution a proof.** State the method and the tolerances, and how you checked the numbers. The [third tutorial](tutorials/geodesic.md#5-check-the-numbers) shows a case in which a good check is not enough.
- **Do not call an exact result verified by a proof assistant.** `proved` means that the program derived the statement by its rules. They are described in the guides and tested, and no formal verification exists.

## Name the sources of the mathematics

The formulas and conventions follow

> Manfredo P. do Carmo, *Differential Geometry of Curves and Surfaces*, revised and updated second edition, Mineola, NY, Dover Publications, 2016, ISBN 978-0-486-80699-0.

The guides list the location of each formula for [curves](M1.md#sources), [surfaces](M2.md#sources) and [differential equations](M3.md#sources). Cite the book for a definition or a theorem, and the program for a calculation.

## Name the packages that did the work

| If you used | Cite |
|---|---|
| Any result | Julia and Symbolics.jl, see below |
| A numerical solution | OrdinaryDiffEq.jl and the method, such as Tsitouras 2011 for `Tsit5()`. The [guide to differential equations](M3.md#sources) has the references. |
| A figure | Makie.jl. The [guide to figures](M4.md#sources) has the reference. |

- J. Bezanson, A. Edelman, S. Karpinski and V. B. Shah, Julia: A fresh approach to numerical computing, *SIAM Review* 59 (2017), no. 1, 65–98, [doi:10.1137/141000671](https://doi.org/10.1137/141000671).
- S. Gowda, Y. Ma, A. Cheli, M. Gwóźdź, V. B. Shah, A. Edelman and C. Rackauckas, High-performance symbolic-numerics via multiple dispatch, *ACM Communications in Computer Algebra* 55 (2021), no. 3, 92–96, [doi:10.1145/3511528.3511535](https://doi.org/10.1145/3511528.3511535), for Symbolics.jl.
