# Tutorial 1: A helix in a project of your own

You make a project, calculate the curvature and the torsion of a helix, and see how a missing hypothesis changes the answer. At the end you have a script whose result can be repeated.

## 1. A project

Julia keeps the packages of each piece of work in a folder of its own. Make a folder, for example `helix_project`, and add DiffGeoJl to it as [Installation](../INSTALL.md#add-it-to-your-project) describes. Then start Julia in this folder.

```sh
julia --project=.
```

## 2. The curve

A curve consists of its coordinates and the interval of its parameter. The letters $a$ and $b$ are constants and have to be declared. The radius $a$ is positive, which the program cannot know unless you say so.

```julia-repl
julia> using DiffGeoJl

julia> t, a, b = var(:t), var(:a), var(:b);

julia> helix = curve([a*cos(t), a*sin(t), b*t], :t => real_line();
                     constants=[:a, :b], assumptions=[Relation(a, :>, 0)])
Space curve (a*cos(t), a*sin(t), b*t), t in (-inf, inf), assuming a > 0
```

All input is exact. Write `1//2` for a half and `PI` for $\pi$. The number `0.5` would be refused.

## 3. Two formulas and their conditions

```julia-repl
julia> curvature(helix)
curvature = a/(a^2 + b^2)   [valid_on_domain]
    convention: unsigned
    a^2 + b^2 != 0 [proved, operation]

julia> torsion(helix)
torsion = -b/(a^2 + b^2)   [valid_on_domain]
    convention: DoCarmo2016: B = T x N, dB/ds = tau N
    a^2 + b^2 != 0 [proved, operation]
    a*(a^2 + b^2) != 0 [proved, operation]
```

The status in brackets says how far the formula holds. Here it is `valid_on_domain`, which means for every $t$ and for all constants that you admitted. The lines below list what the formula needs and how the program decided it. Curvature divides by the speed, and torsion also needs a curvature that is not zero.

Values at a point are exact as well.

```julia-repl
julia> evaluate_at(curvature(helix), :t => 0, :a => 2, :b => 1)
valid, 2/5

julia> evaluate_at(torsion(helix), :t => 0, :a => 2, :b => 1)
valid, -1/5
```

## 4. The sign of the torsion

For $b>0$ the helix is right-handed, and still its torsion is negative. This is a matter of definition. The package follows do Carmo with $dB/ds=\tau N$, where $B=T\times N$. Other books write $dB/ds=-\tau N$. If yours does, ask for the other convention.

```julia-repl
julia> torsion(helix; convention=:C3)
torsion = b/(a^2 + b^2)   [valid_on_domain]
    convention: C3: B = T x N, dB/ds = -tau N
    a^2 + b^2 != 0 [proved, operation]
    a*(a^2 + b^2) != 0 [proved, operation]
```

Every printed torsion names its convention. Copy that line into your notes together with the value.

## 5. Leave out a hypothesis

What happens if nothing is said about $a$?

```julia-repl
julia> loose = curve([a*cos(t), a*sin(t), b*t], :t => real_line(); constants=[:a, :b]);

julia> curvature(loose)
curvature = abs(a)/(a^2 + b^2)   [conditional]
    convention: unsigned
    a^2 + b^2 != 0 [contradicted, operation] fails at a = 0, b = 0

julia> torsion(loose)
torsion = -b/(a^2 + b^2)   [conditional]
    convention: DoCarmo2016: B = T x N, dB/ds = tau N
    a^2 + b^2 != 0 [contradicted, operation] fails at a = 0, b = 0
    a*(a^2 + b^2) != 0 [contradicted, operation] fails at a = 0, b = 0
```

The curvature now contains $\lvert a\rvert$, and both results are `conditional`. They hold wherever the listed conditions hold, and every condition in the lists fails for some constants. For $a=b=0$ the curve is a single point. For $a=0$ and $b=1$ it is a straight line, which has a curvature but no torsion.

```julia-repl
julia> evaluate_at(curvature(loose), :t => 0, :a => 0, :b => 1)
valid, 0

julia> evaluate_at(torsion(loose), :t => 0, :a => 0, :b => 1)
undefined (requires a*(a^2 + b^2) != 0, squared norm of x' x x'' (nonzero curvature))
```

The formula $-b/(a^2+b^2)$ alone would have given $-1$ there. The condition that was cancelled in it tells the truth.

## 6. One turn

```julia-repl
julia> arc_length(helix, 0, 2PI)
arc length from t = 0 to 2*pi: 2*pi*sqrt(a^2 + b^2)   [valid]
```

A length is `valid` only if the curve is proved to be continuously differentiable on the whole way between the two parameter values.

## 7. A script

Save these lines as `helix.jl` in your project.

```julia
using DiffGeoJl

t, a, b = var(:t), var(:a), var(:b)
helix = curve([a*cos(t), a*sin(t), b*t], :t => real_line();
              constants=[:a, :b], assumptions=[Relation(a, :>, 0)])

for q in (curvature(helix), torsion(helix))
    q.status === :valid_on_domain || error("a condition is open:\n$q")
    at = evaluate_at(q, :t => 0, :a => 2, :b => 1)
    println(q.name, " = ", q.value, ", ", at.value, " for a = 2 and b = 1")
end
println("convention: ", torsion(helix).convention)
println("DiffGeoJl ", pkgversion(DiffGeoJl))
```

Run it with `julia --project=. helix.jl`. It prints

```text
curvature = a/(a^2 + b^2), 2/5 for a = 2 and b = 1
torsion = -b/(a^2 + b^2), -1/5 for a = 2 and b = 1
convention: DoCarmo2016: B = T x N, dB/ds = tau N
DiffGeoJl 0.1.0-DEV
```

The line with `error` stops the script if a change of the curve leaves a condition open. Without it a later reader would see the formula but not its gap.

## 8. What to keep

Keep four things together: the script, `Project.toml`, `Manifest.toml`, and the printed result. The manifest holds the commit of DiffGeoJl and the exact version of every other package, so that [the same environment](../INSTALL.md#repeat-a-calculation-elsewhere) can be made again.

Go on with [two surfaces that have the same metric](isometry.md), or look up a function in the [reference](../reference/README.md).
