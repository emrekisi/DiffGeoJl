# Records what Symbolics.jl does on its own, before any project rule is applied.
# Run: julia --startup-file=no --project=. scripts/backend_probe.jl
using Symbolics, SymbolicUtils, LinearAlgebra
@variables t u v R a b x y
show_probe(label, value) = println(rpad(label, 44), " => ", value)
D(e, w) = Symbolics.derivative(e, w)

println("Symbolics ", pkgversion(Symbolics), ", SymbolicUtils ", pkgversion(SymbolicUtils))
println("\n-- construction and automatic cancellation")
show_probe("t/t", t / t)
show_probe("(t^2)/t", t^2 / t)
show_probe("(t-1)/(t-1)", (t - 1) / (t - 1))
show_probe("0/t", 0 / t)
show_probe("sqrt(t^2)", sqrt(t^2))
show_probe("simplify(sqrt(t^2))", simplify(sqrt(t^2)))
show_probe("sqrt(t)^2", sqrt(t)^2)
show_probe("log(exp(t))", log(exp(t)))
show_probe("pi*t", pi * t)
show_probe("(1//3)*t", (1 // 3) * t)
show_probe("sqrt(2) and sin(1)", (sqrt(Num(2)), sin(Num(1))))
show_probe("big(1)//3*t", (big(1) // 3) * t)

println("\n-- derivatives")
show_probe("d sqrt(1-x^2-y^2)/dx", D(sqrt(1 - x^2 - y^2), x))
show_probe("d abs(t)/dt", D(abs(t), t))
show_probe("d log(t)/dt", D(log(t), t))
show_probe("d tan(t)/dt", D(tan(t), t))
show_probe("d (t^3/(1+t))/dt", D(t^3 / (1 + t), t))
show_probe("d2 cos(u+u^3)/du2", D(D(cos(u + u^3), u), u))

println("\n-- simplification alone on the trial cases")
w = u + u^3
g = [R * cos(w), R * sin(w), Num(0)]
g1 = D.(g, u); g2 = D.(g1, u); c = cross(g1, g2)
k2 = dot(c, c) / dot(g1, g1)^3
show_probe("C2 squared curvature, simplify", simplify(k2))
show_probe("C2 squared curvature, expand+fractions", simplify_fractions(simplify(expand(dot(c, c))) / simplify(expand(dot(g1, g1)))^3))
X = [R * sin(u) * cos(v), R * sin(u) * sin(v), R * cos(u)]
Xu = D.(X, u); Xv = D.(X, v)
G = dot(Xu, Xu) * dot(Xv, Xv) - dot(Xu, Xv)^2
show_probe("sphere det g, simplify", simplify(G))
show_probe("sphere det g, simplify(expand)", simplify(expand(G)))
