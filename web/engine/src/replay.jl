# Replay of a saved calculation. The request is calculated again and every part of the saved record is
# compared with the new one. The saved results are only read for the comparison.

"""
One difference between a saved record and its repetition. `kind` is

- `:drift` for a changed status, condition, convention, formula, number or file
- `:rewritten` for a formula that is written differently but proved equal, and proved to be defined
  wherever the conditions of the result hold
- `:solver` for a detail of the solver, such as the number of its steps, that may depend on the
  versions or the processor. It counts as drift if the program is the same.
"""
struct Difference
    place::String
    saved::String
    recomputed::String
    kind::Symbol
end
"""
Result of [`replay`](@ref). `status` is `:reproduced`, `:drift`, or `:recomputed` if there were no
results to compare with. `numbers` counts the compared numbers, `identical` those with the same
digits. `environment` is `:same`, `:different` or `:unknown`, with the changes in
`environment_changes`. `record` is the new record.
"""
struct ReplayReport
    status::Symbol
    differences::Vector{Difference}
    numbers::Int
    identical::Int
    environment::Symbol
    environment_changes::Vector{Difference}
    record::Data
end
drift(r::ReplayReport) = filter(d -> d.kind === :drift, r.differences)

"The state of a comparison. `solver` is the absolute tolerance for numbers of a solver, for each unit of their size, and `same` says that the program did not change."
mutable struct Comparison
    differences::Vector{Difference}
    numbers::Int
    identical::Int
    const abstol::Float64
    const reltol::Float64
    const same::Bool
end
const ROUNDING = 1e-12
brief_text(x) = x === nothing ? "(none)" : brief(x isa AbstractString ? String(x) : write_json(x), 300)
differs!(c::Comparison, place, a, b; kind=:drift) = push!(c.differences, Difference(place, brief_text(a), brief_text(b), kind === :solver && c.same ? :drift : kind))
is_number(x) = x isa Real && !(x isa Bool)
magnitude(xs) = maximum(x -> is_number(x) ? abs(Float64(x)) : 0.0, xs; init=0.0)
"Compare two numbers whose neighbours have the size `scale`. `solver` allows for the tolerances of the run."
function compare_number!(c::Comparison, place, a, b, scale; solver::Bool=false, kind=:drift)
    c.numbers += 1
    a === b || a == b ? (c.identical += 1) : abs(Float64(a) - Float64(b)) <= max(ROUNDING * scale, solver ? 1000 * (c.abstol + c.reltol * scale) : 0.0) || differs!(c, place, a, b; kind)
end
at(place, k) = isempty(place) ? string(k) : "$place.$k"
"Compare two pieces of data. Texts, truth values and missing values must agree exactly."
function compare!(c::Comparison, place, a, b; solver::Bool=false, kind=:drift, scale=max(magnitude((a,)), magnitude((b,))))
    if a isa AbstractDict && b isa AbstractDict
        for k in sort!(collect(union(keys(a), keys(b))))
            haskey(a, k) && haskey(b, k) ? compare!(c, at(place, k), a[k], b[k]; solver, kind) : differs!(c, at(place, k), get(a, k, nothing), get(b, k, nothing); kind)
        end
    elseif a isa AbstractVector && b isa AbstractVector
        length(a) == length(b) || return differs!(c, at(place, "length"), length(a), length(b); kind)
        size_ = max(magnitude(a), magnitude(b))
        for k in eachindex(a); compare!(c, at(place, k - 1), a[k], b[k]; solver, kind, scale=size_); end
    elseif is_number(a) && is_number(b)
        compare_number!(c, place, a, b, scale; solver, kind)
    else
        a == b && typeof(a) == typeof(b) || differs!(c, place, a, b; kind)
    end
    nothing
end
"Pair the items of two lists by their name. An item that only one list has is a difference."
function pairs_by(f, c::Comparison, place, a, b; key="id")
    names_(xs) = [x[key] for x in xs]; both = names_(a) == names_(b)
    both || differs!(c, place, join(names_(a), ", "), join(names_(b), ", "))
    for x in a, y in b; x[key] == y[key] && f("$place.$(x[key])", x, y); end
end

"The quantities behind the entries of a result, so that a formula written differently can be compared."
entries_of(q::Quantity) = [q]
entries_of(q::VectorQuantity) = [q[k] for k in 1:q.dimension]
entries_of(q::ArrayQuantity{2}) = [q[i, j] for i in 1:2 for j in 1:2]
entries_of(q::ArrayQuantity{3}) = [q[k, i, j] for k in 1:2 for i in 1:2 for j in 1:2]
entries_of(q::PrincipalCurvatures) = [q.k1, q.k2, q.discriminant]
entries_of(_) = Quantity[]
function compare_quantity!(c::Comparison, place, a, b, q)
    known = entries_of(q); rewritten = true
    if length(a["entries"]) == length(b["entries"])
        for (k, (x, y)) in enumerate(zip(a["entries"], b["entries"]))
            x == y && continue
            equal = k <= length(known) && x["name"] == y["name"] && x["value"] isa String && y["value"] isa String && M0.rewrite_problem(known[k], x["value"]) === nothing
            rewritten &= equal; differs!(c, "$place.$(y["name"])", x["value"], y["value"]; kind=equal ? :rewritten : :drift)
        end
    else
        rewritten = false; differs!(c, at(place, "entries"), a["entries"], b["entries"])
    end
    skip = a["entries"] != b["entries"] && rewritten ? ("id", "entries", "lines") : ("id", "entries")
    rest(x) = filter(p -> !(p.first in skip), x); compare!(c, place, rest(a), rest(b))
end
function compare_table!(c::Comparison, place, a, b; solver, kind)
    compare!(c, at(place, "columns"), a["columns"], b["columns"])
    a["columns"] == b["columns"] || return
    length(a["rows"]) == length(b["rows"]) || return differs!(c, at(place, "rows"), length(a["rows"]), length(b["rows"]); kind)
    largest = maximum(magnitude(r[j] for r in x["rows"]) for x in (a, b) for (j, column_) in enumerate(a["columns"]) if column_["kind"] == "number"; init=0.0)
    for (j, column_) in enumerate(a["columns"])
        xs, ys = ([r[j] for r in x["rows"]] for x in (a, b)); size_ = column_["kind"] == "difference" ? largest : max(magnitude(xs), magnitude(ys))
        for (k, (x, y)) in enumerate(zip(xs, ys)); compare!(c, "$place.$(column_["id"]).$(k - 1)", x, y; solver, kind, scale=size_); end
    end
end

"""
    compare_records(saved, fresh, memo; same)

All differences between two records of the same request. `memo` holds the quantities of the new
calculation, and `same` says that both come from the same program.
"""
function compare_records(saved::AbstractDict, fresh::AbstractDict, memo; same::Bool)
    run = saved["request"] isa AbstractDict ? something(get(saved["request"], "run", nothing), get(something(get(saved["request"], "geodesic", nothing), Data()), "run", nothing), Data()) : Data()
    setting(k) = (x = tryparse(Float64, string(get(run, k, "0"))); x === nothing || !isfinite(x) ? 0.0 : min(x, LIMITS.tolerance[2])); c = Comparison(Difference[], 0, 0, setting("abstol"), setting("reltol"), same)
    part(x, keys_...) = foldl((y, k) -> y isa AbstractDict ? get(y, k, nothing) : nothing, keys_; init=x); list(x, keys_...) = something(part(x, keys_...), Any[])
    for k in ("request", "digest", "previous_request", "revision", "interpretation", "outcome", "problems"); compare!(c, k, part(saved, k), part(fresh, k)); end
    pairs_by((place, a, b) -> compare_quantity!(c, place, a, b, get(memo, Symbol(a["id"]), nothing)), c, "results.quantities", list(saved, "results", "quantities"), list(fresh, "results", "quantities"))
    pairs_by((place, a, b) -> compare!(c, place, a, b), c, "results.points", list(saved, "results", "points"), list(fresh, "results", "points"); key="label")
    for k in ("geodesic", "development", "checks", "exact_solution", "comparisons"); compare!(c, "results.$k", part(saved, "results", k), part(fresh, "results", k); solver=k == "comparisons", scale=1.0); end
    a, b = part(saved, "results", "run"), part(fresh, "results", "run"); detail = ("diagnostics", "event", "last", "unresolved"); solved(x) = x isa AbstractDict ? filter(p -> !(p.first in detail), x) : x
    compare!(c, "results.run", solved(a), solved(b))
    a isa AbstractDict && b isa AbstractDict && for k in detail; compare!(c, "results.run.$k", get(a, k, nothing), get(b, k, nothing); solver=true, kind=k == "diagnostics" ? :solver : :drift); end
    pairs_by(c, "tables", list(saved, "tables"), list(fresh, "tables")) do place, x, y
        compare_table!(c, place, x, y; solver=x["id"] in ("trajectory", "steps"), kind=x["id"] == "steps" ? :solver : :drift)
    end
    pairs_by(c, "figures", list(saved, "figures"), list(fresh, "figures")) do place, x, y
        traced(f) = any(g -> g isa AbstractDict && haskey(g, "trajectory"), list(f, "record", "grids")); solver = traced(x) || traced(y)
        compare!(c, place, x, y; solver, kind=solver ? :solver : :drift)
    end
    c
end

"The parts of the file that a replay needs: the saved record, or only a request, and the other files of an archive."
function read_saved(bytes::AbstractVector{UInt8})
    files = length(bytes) >= 2 && bytes[1:2] == codeunits("PK") ? read_zip(bytes; most=2LIMITS.record_bytes) : Dict("record.json" => bytes)
    name = haskey(files, "record.json") ? "record.json" : haskey(files, "request.json") ? "request.json" : throw(FormatError("The archive holds neither record.json nor request.json."))
    x = read_json(files[name]; most=LIMITS.record_bytes, depth=64)
    x isa AbstractDict || throw(FormatError("The file holds no record and no request of the calculator."))
    schema = get(x, "schema", nothing); schema == REQUEST_SCHEMA && return (; saved=nothing, request=x, files)
    schema == RECORD_SCHEMA || throw(FormatError("The schema $(brief_text(schema)) is not known. This version reads $RECORD_SCHEMA and $REQUEST_SCHEMA."))
    get(x, "request", nothing) isa AbstractDict || throw(FormatError("The record holds no request."))
    (; saved=x, request=x["request"], files)
end
"Files of an archive that no longer belong to its record. They are derived again from the saved record and not from the new one."
function file_differences(saved, files)
    out = Difference[]; length(files) <= 1 && return out
    expected = [derived_files(saved); "request.json" => pretty(saved["request"]); haskey(saved, "previous_request") ? ["previous-request.json" => pretty(saved["previous_request"])] : []]
    for (name, contents) in expected
        haskey(files, name) ? String(copy(files[name])) == contents || push!(out, Difference(name, "changed", "as derived from record.json", :drift)) : push!(out, Difference(name, "(missing)", "as derived from record.json", :drift))
    end
    out
end

"""
    replay(bytes; emit)

Calculate the request of a saved record, an archive or a request again and compare the results. Raises
`FormatError` if the data cannot be read and [`InvalidRequest`](@ref) if the request is not valid.
`emit` can receive the parts of the new record while they are calculated.
"""
function replay(bytes::AbstractVector{UInt8}; emit=(name, value) -> nothing)::ReplayReport
    (; saved, request, files) = read_saved(bytes); r = read_request(with_previous(request, saved)); memo = Dict{Symbol,Any}(); record = Data()
    calculate(r, (name, value) -> (name == "progress" || assemble!(record, name, value); emit(name, value)); memo)
    saved === nothing && return ReplayReport(:recomputed, Difference[], 0, 0, :unknown, Difference[], record)
    fresh = read_json(write_json(without_display(record)); most=2LIMITS.record_bytes, depth=64); old = without_display(saved)
    e = Comparison(Difference[], 0, 0, 0.0, 0.0, true); compare!(e, "", get(old, "environment", nothing), fresh["environment"]); same = isempty(e.differences)
    c = try compare_records(old, fresh, memo; same) catch err
        err isa Union{KeyError,MethodError,TypeError,BoundsError,ArgumentError} || rethrow()
        throw(FormatError("The saved results do not have the form of a record."))
    end
    prepend!(c.differences, file_differences(old, files))
    digest(request) == get(old, "digest", nothing) || pushfirst!(c.differences, Difference("digest", brief_text(get(old, "digest", nothing)), digest(request), :drift))
    unique!(d -> (d.place, d.saved, d.recomputed), c.differences); places = Set(d.place for d in c.differences)
    twice(d) = endswith(d.place, ".latex") && !occursin(r"\.(values|constants)\.latex$", d.place) && chopsuffix(d.place, "latex") * "text" in places
    filter!(!twice, c.differences)                                                # the same change of a formula, written in LaTeX
    ReplayReport(any(d -> d.kind === :drift, c.differences) ? :drift : :reproduced, c.differences, c.numbers, c.identical, get(old, "environment", nothing) isa AbstractDict ? (same ? :same : :different) : :unknown, e.differences, record)
end
"The request together with the one that it was derived from, which a record stores beside it."
with_previous(request, saved) = saved === nothing || !haskey(saved, "previous_request") || haskey(request, "based_on") ? request : merge(Data(request), Data("based_on" => saved["previous_request"]))

"The report as data for the browser."
report_data(r::ReplayReport) = Data("status" => string(r.status), "numbers" => r.numbers, "identical" => r.identical, "environment" => string(r.environment),
    (k => Any[Data("place" => d.place, "saved" => d.saved, "recomputed" => d.recomputed, "kind" => string(d.kind)) for d in ds[1:min(end, 200)]] for (k, ds) in ("differences" => r.differences, "environment_changes" => r.environment_changes))...,
    "total" => length(r.differences), "limits" => Data("rounded values, relative" => ROUNDING, "solver, in units of its tolerances" => 1000))
function Base.show(io::IO, r::ReplayReport)
    line_(d) = print(io, "\n    ", d.place, d.kind === :drift ? "" : " ($(d.kind))", "\n        saved      ", d.saved, "\n        recomputed ", d.recomputed)
    print(io, r.status === :reproduced ? "REPRODUCED. Every status, condition, convention and formula agrees." : r.status === :drift ? "DRIFT. $(length(drift(r))) difference(s) between the saved and the new results." :
        "RECOMPUTED. The file holds a request without results, so there was nothing to compare.")
    r.status === :recomputed && return
    print(io, "\nNumbers: ", r.numbers, " compared, ", r.identical, " identical, the others within the tolerances unless listed below.")
    print(io, "\nProgram: ", r.environment === :same ? "the same versions and source files" : r.environment === :different ? "different from the one that saved the record" : "the file names none")
    foreach(line_, r.environment_changes)
    isempty(r.differences) || print(io, "\nDifferences:")
    foreach(line_, r.differences[1:min(end, 60)]); length(r.differences) > 60 && print(io, "\n    and ", length(r.differences) - 60, " more")
end

"""
    replay_command(args)

The command `web/replay.jl FILE [--write=NEW.json]`. Prints the report and returns the exit code: 0 if the
results are reproduced, 1 if anything differs, 2 if the file cannot be used and 3 if it holds a
request without results.
"""
function replay_command(args::Vector{String}; output::IO=stdout, errors::IO=stderr)::Int
    failed(words) = (println(errors, words); 2)
    files, options = filter(a -> !startswith(a, "--"), args), filter(a -> startswith(a, "--"), args)
    length(files) == 1 && all(a -> startswith(a, "--write=") && endswith(a, ".json"), options) && length(options) <= 1 || return failed("Usage: julia --startup-file=no --project=web web/replay.jl FILE [--write=NEW.json]")
    file, target = files[1], isempty(options) ? "" : options[1][9:end]
    isfile(file) || return failed("The file $file does not exist."); isempty(target) || !ispath(target) || return failed("$target exists already. Choose a new name.")
    filesize(file) <= LIMITS.record_bytes || return failed("The file is longer than $(LIMITS.record_bytes) bytes.")
    r = try replay(read(file)) catch e
        e isa FormatError && return failed(e.msg)
        e isa InvalidRequest && return failed("The request in this file is not valid.\n" * join(("    $(isempty(x.field) ? "request" : x.field): $(x.message)" for x in e.issues), "\n"))
        rethrow()
    end
    println(output, "Request ", r.record["digest"], isempty(r.record["request"]["title"]) ? "" : " ($(r.record["request"]["title"]))"); println(output, r)
    isempty(target) || (write(target, pretty(without_display(r.record))); println(output, "The new record is in $target."))
    r.status === :reproduced ? 0 : r.status === :drift ? 1 : 3
end
