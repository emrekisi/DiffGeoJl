# Shared by the tests of the calculation engine.
using Test
using DiffGeoJl, DiffGeoJlEngine
const E, M0 = DiffGeoJlEngine, DiffGeoJlEngine.M0
const Data = E.Data
const WEB = normpath(joinpath(@__DIR__, ".."))

"A preset as data."
preset(name) = E.read_json(read(joinpath(WEB, "presets", "$name.json")); most=E.LIMITS.request_bytes)
const PRESETS = [x["name"] for x in E.read_json(read(joinpath(WEB, "presets", "index.json")); most=E.LIMITS.request_bytes)]
"A copy with other values at places such as `domain.0.upper`. The value nothing removes a field."
function changed(d, changes...)
    d = deepcopy(d); down(at, k) = at isa AbstractVector ? at[parse(Int, k)+1] : at[k]
    for (place, x) in changes
        path = split(place, '.'); at = foldl(down, path[1:end-1]; init=d); k = path[end]
        at isa AbstractVector ? (at[parse(Int, k)+1] = x) : x === nothing ? delete!(at, k) : (at[k] = x)
    end
    d
end
"The record of a preset, or of the preset with changes."
calculated(name, changes...) = E.calculate(changed(preset(name), changes...))
"The problems of a request as pairs of a field and a message."
problems(d) = try E.read_request(d); Pair{String,String}[] catch e; e isa E.InvalidRequest || rethrow(); [x.field => x.message for x in e.issues] end

"""
A request whose eight constants are named like keys of the display data (`scene`, `math`, `parts`, `svg`), like keys
beside them (`text`, `latex`) and like members of every object in JavaScript (`constructor`, `valueOf`). All are legal
names, so a reader may use them. It was derived from a request with other values for all of them.
"""
unusual_names() = E.read_json(read(joinpath(@__DIR__, "names.json")); most=E.LIMITS.request_bytes)

# ---- reading a record ----
quantity(r, id) = only(q for q in r["results"]["quantities"] if q["id"] == id)
entries(q) = [x["value"] for x in q["entries"]]
the_table(r, id) = only(t for t in r["tables"] if t["id"] == id)
column(t, id) = (j = only(findall(c -> c["id"] == id, t["columns"])); [row[j] for row in t["rows"]])
"The value of the quantity `id` at the point `P…`."
at_point(r, label, id) = only(v for p in r["results"]["points"] if p["label"] == label for v in p["values"] if v["id"] == id)

# ---- numbers that do not come from the package ----
"The number behind a text of the grammar, with 256 bits. Only the evaluation of the written formula is used, no algebra."
at(s::AbstractString; names...) = setprecision(() -> M0.evaluate_float(M0.parse_expression(s), Dict{Symbol,BigFloat}(k => BigFloat(x) for (k, x) in names), BigFloat), BigFloat, 256)
"Does the text `s` agree with the function `f`, written by hand, at all `places`?"
agrees(s::AbstractString, f, places; tolerance=1e-60) = all(places) do x
    setprecision(BigFloat, 256) do
        y = f(; (k => BigFloat(v) for (k, v) in pairs(x))...); abs(at(s; x...) - y) <= tolerance * max(1, abs(y))
    end
end
