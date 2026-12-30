using Test, M0Trial
const u, v, t, x, y = var.((:u, :v, :t, :x, :y))
const R, a, b = var.((:R, :a, :b))
const Z = num(0)
line() = real_line()
one_quantity(qs, name) = only(filter(q -> q.name == name, qs))
statuses(q, origin) = [k.status for k in q.conditions if k.requirement.origin === origin]
has_condition(q, s) = any(k -> M0Trial.text(k) == s, q.conditions)
circle(; assumptions=[Relation(R, :>, 0)]) = (w = u + u^3;
    curve([R * cos(w), R * sin(w), Z], :u => line(); constants=[:R], assumptions))
helix(tau; sgn=1) = curve([a * cos(t), a * sin(t), sgn * b * t], :t => line();
    constants=[:a, :b], assumptions=[Relation(a, :>, 0)], torsion=tau)
sphere(du=open_interval(0, π), dv=open_interval(0, 2PI); assumptions=[Relation(R, :>, 0)]) =
    surface([R * sin(u) * cos(v), R * sin(u) * sin(v), R * cos(u)], :u => du, :v => dv; constants=[:R], assumptions)
graph() = surface([x, y, sqrt(R^2 - x^2 - y^2)], :x => line(), :y => line(); constants=[:R],
    assumptions=[Relation(R, :>, 0)], joint=[Relation(x^2 + y^2, :<, R^2)])
hole() = curve([t, t / t, Z], :t => open_interval(-1, 1))
sheared() = surface([u + v, var(:e) * v, Z], :u => line(), :v => line(); constants=[:e])
