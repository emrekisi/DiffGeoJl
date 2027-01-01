# Results of the package as plain data. Every quantity keeps its status, conditions, convention and
# rules. Nothing is simplified or decided here.

"A name for a derivative such as X_uv."
partial(p::Problem, idx; apart=false) = (xs = [math(p.parameters[k]) for k in idx]; Any["msub", Any["mi", "X"], length(xs) == 1 ? xs[1] : apart ? row(xs[1], mo(","), xs[2]) : row(xs...)])
letter(s) = Any["mi", s]
raised(x, s) = Any["msup", x, mo(s)]
gamma(p::Problem, k, i, j) = Any["msubsup", letter("Γ"), row(math(p.parameters[i]), math(p.parameters[j])), math(p.parameters[k])]

witness(k::Condition) = Any["$v = $(text(x))" for (v, x) in k.witness]
"""
A condition as data. `assume` holds the hypothesis that would settle an open condition, as a relation
in the grammar of a request and the field it belongs to. The reader decides whether to add it.
"""
function condition_data(k::Condition, params)
    r = k.requirement; op = Dict(:nonzero => :!=, :positive => :>, :nonnegative => :>=)[r.relation]; relation = Relation(k.reduced, op, 0)
    out = merge(shown(relation), Data("status" => string(k.status), "origin" => string(r.origin), "necessary" => r.necessary, "everywhere" => k.everywhere, "constant" => isempty(variables(k.reduced)),
        "detail" => r.detail, "written" => brief(M0.relation_text(r.relation, r.expr), 400), "witness" => witness(k), "rules" => Any[k.rules...]))
    if !holds(k) && !k.everywhere && !isempty(variables(k.reduced)) && fits_input(out["text"])
        out["assume"] = Data("field" => isdisjoint(variables(k.reduced), params) ? "assumptions" : "joint", "relation" => out["text"])
    end
    out
end
fits_input(s) = try (parse_relation(s); true) catch e; e isa PACKAGE_ERRORS || rethrow(); false end
conditions_data(ks, params) = Any[condition_data(k, params) for k in ks]

"A line `name = value` of a result."
line(name::Tree, name_text, x) = (v = shown(x); out = Data("text" => "$name_text = $(v["text"])"); haskey(v, "math") && (t = equals(name, v["math"]); out["math"] = t; out["latex"] = String(strip(latex(t)))); out)
line(words::AbstractString) = Data("text" => words)
entry(name, x) = Data("name" => name, "value" => x === nothing ? nothing : text(x))
titled(id, title) = Data("id" => id, "title" => DiffGeoJl.plain(title), "parts" => styled(title))
common(id, title, q; lines, entries, params=q.problem.parameters) = merge(titled(id, title), Data("status" => string(q.status), "lines" => Any[lines...], "entries" => Any[entries...],
    "conditions" => conditions_data(q.conditions, params), "convention" => q.convention, "rules" => Any[q.rules...], "reason" => q.reason))

quantity_data(id, title, symbol, name, q::Quantity) = common(id, title, q; lines=q.value === nothing ? () : (line(symbol, name, q.value),), entries=(entry(name, q.value),))
quantity_data(id, title, symbol, name, q::VectorQuantity) = common(id, title, q; lines=q.value === nothing ? () : (line(symbol, name, q.value),),
    entries=(entry("$name[$k]", q.value === nothing ? nothing : q.value[k]) for k in 1:q.dimension))
quantity_data(id, title, symbol, name, q::ArrayQuantity{2}) = common(id, title, q; lines=q.value === nothing ? () : (line(symbol, name, q.value),),
    entries=(entry("$name[$i,$j]", q.value === nothing ? nothing : q.value[i, j]) for i in 1:2 for j in 1:2))
function quantity_data(id, title, _, name, q::ArrayQuantity{3})
    p = q.problem; label(k, i, j) = DiffGeoJl.entry_name(q, k, i, j)
    kept = q.value === nothing ? [] : [(k, i, j) for k in 1:2 for i in 1:2 for j in i:2 if q.value[k, i, j] != num(0)]
    lines = Any[line(i == j ? gamma(p, k, i, j) : equals(gamma(p, k, i, j), gamma(p, k, j, i)), i == j ? label(k, i, j) : "$(label(k, i, j)) = $(label(k, j, i))", q.value[k, i, j]) for (k, i, j) in kept]
    q.value === nothing || length(kept) == 6 || push!(lines, line(isempty(kept) ? "All symbols are zero." : "The other symbols are zero."))
    common(id, title, q; lines, entries=(entry(label(k, i, j), q.value === nothing ? nothing : q.value[k, i, j]) for k in 1:2 for i in 1:2 for j in 1:2))
end

"Principal curvatures with their eigenspaces. If the roots agree, no pair of directions is given."
function principal_data(k::PrincipalCurvatures)
    p = k.surface.problem; root(n) = Any["msub", letter("k"), mn(n)]; repeated = k.multiplicity === :repeated
    lines, entries = Any[], Any[entry("k1", k.k1.value), entry("k2", k.k2.value), entry("H^2 - K", k.discriminant.value)]
    if k.k1.value !== nothing
        append!(lines, repeated ? [line(equals(root(1), root(2)), "k1 = k2", k.k1.value)] : [line(root(1), "k1", k.k1.value), line(root(2), "k2", k.k2.value)])
    end
    if repeated
        push!(lines, line("The eigenspace is the whole tangent plane. Every tangent direction is principal."))
    else
        for (n, s) in enumerate(k.spaces)
            w = s.basis[1]; w.value === nothing && continue
            push!(lines, line(Any["msub", letter("w"), mn(n)], "w$n", w.value)); append!(entries, [entry("w$n[$j]", w.value[j]) for j in 1:2])
        end
        push!(lines, line(k.multiplicity === :distinct ? "The curvatures are distinct." : isempty(k.spaces) ? "It is not decided whether the curvatures are distinct." :
            "It is not decided whether the curvatures are distinct everywhere. The directions hold where k1 != k2."))
        isempty(k.spaces) || push!(lines, line("The directions w1 and w2 have components in the basis $(DiffGeoJl.partial_name(p, 1)), $(DiffGeoJl.partial_name(p, 2))."))
    end
    out = common("principal_curvatures", "Principal curvatures", k.k1; lines, entries)
    out["multiplicity"] = string(k.multiplicity); out["eigenspaces"] = Any[length(s.basis) for s in k.spaces]
    out["direction_conditions"] = conditions_data(DiffGeoJl.direction_conditions(k), p.parameters)
    isempty(out["reason"]) && (out["reason"] = k.reason)
    out
end

# ---- numbers and points ----
"A number for JSON. Numbers that are not finite become a text."
plain(x::AbstractFloat) = isfinite(x) ? Float64(x) : string(x)
plain(x::Union{Bool,Integer,AbstractString,Nothing}) = x
plain(::Missing) = nothing
plain(x) = string(x)
"The number of type Float64 nearest to an exact constant, or nothing."
function nearest(e::Ex)
    isempty(variables(e)) || return nothing
    x = try DiffGeoJl.rounded(Float64, e) catch err; err isa PACKAGE_ERRORS || rethrow(); NaN end
    isfinite(x) ? x : nothing
end
"""
The value of a quantity at an exact point. `text` keeps the constants as symbols. `special` is the
value for the numbers that the reader gave for them, and `numbers` is `special` in Float64.
"""
function value_data(id, title, q, at, values)
    r = evaluate_at(q, at...); out = merge(titled(id, title), Data("status" => string(r.status), "reason" => r.reason))
    if r.value !== nothing
        merge!(out, shown(r.value isa Ex ? r.value : r.value isa AbstractArray{Ex,1} ? Tuple(r.value) : r.value))
        s = isempty(values) ? r : evaluate_at(q, at..., values...)
        if s.value !== nothing
            isempty(values) || s.value == r.value || (out["special"] = DiffGeoJl.show_value(s.value))
            out["numbers"] = Any[nearest(x) for x in (s.value isa Ex ? (s.value,) : s.value isa AbstractMatrix ? permutedims(s.value) : s.value)][:]
        end
    end
    out
end
point_data(params, values_) = Any[Data("name" => string(v), shown(x)..., "number" => nearest(x)) for (v, x) in zip(params, values_)]

# ---- tables ----
column(id, kind, title=id) = Data("id" => id, "kind" => kind, "title" => title)
"Names of columns must differ. A later one gets a number."
function distinct(columns)
    seen = Set{String}()
    for c in columns
        id = c["id"]; k = 1; while id in seen; k += 1; id = "$(c["id"])_$k"; end
        push!(seen, id); c["id"] = id
    end
    columns
end
"A table with exact values as texts, numbers, and the status of every value."
table(id, title, columns, rows) = Data("id" => id, "title" => title, "columns" => Any[columns...], "rows" => Any[rows...])
parts_of(q::DiffGeoJl.SampledQuantity) = eltype(q.values) === Union{Missing,Float64} ? 0 : fieldcount(nonmissingtype(eltype(q.values)))
"The samples of a grid as a table with one row for each node."
function grid_table(id, title, g::SampleGrid)
    names_ = string.(g.parameters); coordinates_ = ("x", "y", "z")
    columns = Any[[column(v, "exact") for v in names_]; [column("$(v)_float64", "number", v) for v in names_]]
    for q in g.quantities
        n = parts_of(q); base = q.name === :X ? "position" : string(q.name); heading(k) = q.name === :X ? coordinates_[k] : "$(base)_$(coordinates_[k])"
        append!(columns, n == 0 ? [column(base, "number")] : [column("$(base)_$(coordinates_[k])", "number", heading(k)) for k in 1:n])
        push!(columns, column("$(base)_status", "status"))
    end
    push!(columns, column("reason", "text"))
    rows = map(vec(collect(CartesianIndices(g.quantities[1].status)))) do I
        r = Any[[text(g.nodes[d][I[d]]) for d in eachindex(names_)]; [g.numbers[d][I[d]] for d in eachindex(names_)]]
        for q in g.quantities
            x, n = q.values[I], parts_of(q)
            append!(r, n == 0 ? (plain(x),) : ismissing(x) ? fill(nothing, n) : x); push!(r, string(q.status[I]))
        end
        push!(r, join(unique(filter(!isempty, [q.reasons[I] for q in g.quantities])), "; "))
    end
    table(id, title, distinct(columns), rows)
end
