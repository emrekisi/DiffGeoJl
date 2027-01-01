# M0 feasibility trial

M0Trial computes exact local quantities for curves and surfaces in Julia. Each formula retains its restrictions. It covers milestone M0 only. Names, file formats and behaviour may change. The prototype runs locally on trusted input.

[DiffGeoJl](../README.md) includes the source files of this directory as its module `DiffGeoJl.M0Trial`. The directory is also a package of its own, with its own environment, tests and file format. Both use the same files, so there is only one version of them.

## Run it

Use Julia 1.12. Run these commands from the m0 directory.

```
julia --startup-file=no --project=. -e "using Pkg; Pkg.instantiate()"
julia --startup-file=no --project=. examples/tour.jl
julia --startup-file=no --project=. test/runtests.jl
```

`Project.toml` and `Manifest.toml` fix the environment. Nothing is added to the global one. Each test file also runs alone, for example `test/curves.jl`, so the six files can run at the same time.

```
julia --startup-file=no --project=. scripts/archive.jl run requests/hole.toml out.toml
julia --startup-file=no --project=. scripts/archive.jl replay out.toml
julia --startup-file=no --project=. scripts/timing.jl results/timing.toml
julia --startup-file=no --project=. scripts/backend_probe.jl
```

## Use it

```julia
using M0Trial
t, a, b = var(:t), var(:a), var(:b)
p = curve([a*cos(t), a*sin(t), b*t], :t => real_line();
          constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
torsion(p)                               # -b/(a^2 + b^2), do Carmo's sign
evaluate_at(torsion(p), :t => 0, :a => 2, :b => 1)     # valid, -1/5
```

Pass `torsion=:C3` for the opposite sign. Write numbers as integers or rationals. A floating-point constant or a Symbolics term is refused, because its exact value or its lost restrictions cannot be recovered.

| Function | Result |
|---|---|
| `speed`, `curvature`, `torsion` | Curve quantities for any regular parameter |
| `metric`, `area_density`, `gaussian_curvature`, `christoffel` | Surface quantities for an ordered patch |
| `evaluate_at` | Exact value at an exact point, or the reason there is none |
| `sample`, `connected_edges` | Floating-point values, validity flags and the edges that may be drawn |
| `rank_at` | Exact rank decision with a separate floating-point diagnostic. Every parameter needs a value. |
| `load_request`, `run_request`, `save_archive`, `replay` | Portable input and strict replay |

## How restrictions are kept

1. `var` and `num` build a tree that never cancels. `t/t` remains a quotient. Two literal foldings are applied, `-(2)` to `-2` and `1/2` to a rational.
2. Restrictions of the input are read from this tree. Only then are the terms passed to Symbolics.jl, which supplies derivatives and vector products.
3. Each operation records its own requirement, such as nonzero squared speed, before it forms a quotient.
4. A small exact normal form simplifies the result (rules N1–N4 in `src/normal.jl`). Sign rules S1–S8 in `src/signs.jl` decide the requirements.

Each condition has one status.

| Status | Meaning |
|---|---|
| `proved` | Follows from the declared domain and assumptions. The rules used are listed. |
| `assumed` | Restates an assumption supplied by the user. |
| `contradicted` | Does not hold on the whole declared domain. An exact counterexample is given, or it fails everywhere. |
| `unresolved` | The rules could not decide. |

A quantity is `valid_on_domain`, `conditional` (use it only where its conditions hold), `undefined` or `not_established`. The last one means that the differentiation method does not apply, for example to $|t|$ at zero. It makes no claim that the derivative is missing.

**Points.** Supplied coordinates and constants are checked before substitution. A value that is itself undefined, such as `1/0`, `0*(1/0)` or `sqrt(-1)`, gives the status `invalid_point` even if the result is constant. In a saved request it is masked and the other points are still computed. A repeated, unknown or missing name raises `ProblemError`. If the rules cannot tell whether a value is defined, the status is `undecided`.

**Fixed problems.** Expressions, problems and results are held in tuples of immutable values and copied on construction, so a cached derivative always belongs to the visible statement. To change a problem, build a new one. The fields `ctx` and `cache` are internal.

**Replay.** A saved formula written differently is listed under `rewritten` only if two things are proved. It must equal the recomputed formula, and it must be defined wherever the original conditions hold. `(1/R)^2` passes for the sphere. `0/(t - 1/4)` does not replace `0`, because it adds an exclusion. Anything less certain is a discrepancy with a note.

## M0 checks

Expected values are derived independently in the test files.

| Case | Outcome in this trial | Test |
|---|---|---|
| C2, circle with $t=u+u^3$ | $1/R$ for $R>0$. Without that assumption, $1/\lvert R\rvert$ with $R\ne0$. | `test/curves.jl` |
| C3, helix | $-b/(a^2+b^2)$ for DoCarmo2016 and $b/(a^2+b^2)$ for C3. Reflection reverses both. | `test/curves.jl` |
| C1 and B1 | Zero curvature on a regular line, no torsion. For $(t^3,0,0)$ the value $0$ keeps $t\ne0$. | `test/curves.jl` |
| $t/t$ on $(-1,1)$ | Undefined at zero. The plotted line breaks there even if no sample is at zero. | `test/curves.jl` |
| S2, B2 | $K=1/R^2$. Area density $R^2\sin u$ on $(0,\pi)$ and $R^2\lvert\sin u\rvert$ if the interval is omitted. The pole is rejected in the polar chart and accepted in the graph chart. | `test/surfaces.jl` |
| S9 | $K=-4$ at the origin | `test/surfaces.jl` |
| G2 | $\Gamma^2_{11}=2a$, all other coefficients zero | `test/surfaces.jl` |
| B3 | Exact rank loss only at $\varepsilon=0$. At $\varepsilon=10^{-20}$ the exact rank is two and Float64 reports `unresolved`. | `test/surfaces.jl` |
| Two input paths | Hand-written TOML requests and Julia constructors give the same trees, conditions, formulas and masks for C2, B2 and the hole. | `test/portable.jl` |
| Changed archive | An altered condition status is reported although the displayed formula is unchanged. | `test/portable.jl` |

The sphere curvature is also recovered from the metric alone through the Gauss formula.

## What the backend does by itself

Run `scripts/backend_probe.jl` in the pinned environment to inspect these results.

- Symbolics.jl replaces `t/t` by `1` when the term is built. The exclusion at zero cannot be recovered afterwards. This is why restrictions are collected first.
- Its `simplify` does not reduce the squared curvature in C2 or the metric determinant of the sphere. Rules N1–N4 were needed.
- Version 7.0.2 keeps `sqrt(2)` and `sin(1)` symbolic. As a precaution, constant calls are passed as opaque symbols and the bridge raises an error if an inexact constant returns.

## Limitations

- **Incomplete algebra.** A zero normal form proves an identity. A nonzero one proves nothing. The rules do not prove $\sin 2t=2\sin t\cos t$, $e^{2t}=(e^t)^2$ or $\sqrt a\sqrt b=\sqrt{ab}$. These three appear in the tests as known failures.
- **Roots with squares.** Where neither $r\ge0$ nor $q\ne0$ is proved, $\sqrt{q^2r}$ stays as written and is not matched with $|q|\sqrt r$.
- **Strict replay** can flag a formula that is in fact harmless, if the rules cannot prove where it is defined.
- **Incomplete sign rules.** For a torus with $a>r>0$ the factor $a+r\cos u$ stays inside an absolute value and the rank condition stays unresolved.
- **Counterexamples** come from a short list of exact points. `unresolved` does not mean that the condition holds.
- **Contradictory hypotheses** are detected in simple cases only.
- **Roots and absolute values** are differentiated only where the argument is positive or nonzero. This can exclude points where the derivative exists.
- **Closed end points** are treated as points of a curve that extends smoothly past them.
- **Unsimplified formulas** can be long, and their written order comes from the backend. The replay of such a formula has not been tested across versions.
- **Limits.** Input depth 24, 300 nodes, exponent 32, 2000 characters per expression, 400 samples. There is no time limit or process isolation, and polynomial gcds have no separate bound. Do not expose this trial to untrusted users.
- **Portable format.** The [explorer requests](../docs/requests) cover C2, B2, the helix under both conventions and the punctured line. The rank diagnostic of B3 is available from Julia only.
- **Scope.** Three coordinates, one or two parameters, local formulas. Rank two at a point does not show that a chart is injective. There is no normal vector, mean curvature, shape operator or Frenet frame yet.
- Tested on one Windows computer with the versions in `Manifest.toml`.

## Sources

Formulas and conventions follow Manfredo P. do Carmo, *Differential Geometry of Curves and Surfaces*, revised and updated second edition, Dover, 2016, ISBN 978-0-486-80699-0.

| Operation | Location |
|---|---|
| Curvature and torsion for an arbitrary parameter | §1-5, Exercise 12(b) and (c), pp. 26–27. The book states these as exercises. |
| Curvature and torsion by arc length, sign $dB/ds=\tau N$ | §1-5, pp. 17 and 19 |
| Rank of a parametrization | §2-2, pp. 54–56, and §2-3, p. 80 |
| Area factor | pp. 89–90 |
| Metric coefficients | §2-5, pp. 95–97 |
| Gaussian curvature | §3-2, pp. 143 and 148. Chart method on pp. 156–158. |
| Christoffel symbols | §4-3, pp. 235–236 |
| Gauss formula, used as a check | §4-3, Eq. (5), pp. 237–238 |

The form $K=(A_{uu}A_{vv}-A_{uv}^2)/(\det g)^2$ with $A_{ij}=(X_u\times X_v)\cdot X_{ij}$ follows from $K=\det h/\det g$ and $h_{ij}=A_{ij}/\sqrt{\det g}$. It avoids the unit normal and its sign.

The derivatives come from [Symbolics.jl](https://docs.sciml.ai/Symbolics/stable/).
