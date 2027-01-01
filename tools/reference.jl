# The entries of the API reference. The help texts in the source files are the only original. Each region
# between `<!-- doc: name -->` and `<!-- end -->` in a page of `reference/` repeats one of them, and the
# region after `<!-- index -->` in `reference/README.md` lists all public names.
#
#   julia --startup-file=no --project=. tools/reference.jl            compare the pages with the help texts
#   julia --startup-file=no --project=. tools/reference.jl --write    bring the pages up to date
#
# Everything outside these regions is written by hand. `test/reference.jl` uses this file, too.
module Reference

import DiffGeoJl
const M0 = DiffGeoJl.M0Trial
const FOLDER = joinpath(@__DIR__, "..", "reference")
const PAGES = ["expressions", "results", "curves", "surfaces", "equations", "trajectories", "figures"]
const REGION = r"<!-- (doc: (\w+)|index) -->\n(.*?)<!-- end -->"s

public_names() = setdiff(names(DiffGeoJl), (:DiffGeoJl,))
load(page) = replace(read(joinpath(FOLDER, page * ".md"), String), "\r\n" => "\n")

"The help texts of a public name as written. Where this package and its prototype both have some, those of this package count."
function help_texts(name::Symbol)
    b = Base.Docs.aliasof(Base.Docs.Binding(DiffGeoJl, name))
    for m in (DiffGeoJl, M0)
        d = get(Base.Docs.meta(m), b, nothing)
        d === nothing || return [String(strip(join(d.docs[s].text), '\n')) for s in d.order]
    end
    String[]
end

# ---- headings and links ----
kind(name) = (x = getfield(DiffGeoJl, name); x isa Type ? " (type)" : x isa Function ? "" : " (constant)")
heading(name) = "`$name`$(kind(name))"
"The anchor that a heading gets on GitHub."
anchor(h) = replace(filter(c -> isletter(c) || isdigit(c) || c in " -_", lowercase(h)), ' ' => '-')
"The page on which each name has its entry, from the markers in the pages."
function places()
    out = Dict{Symbol,String}()
    for page in PAGES, r in eachmatch(REGION, load(page))
        r[2] === nothing && continue
        name = Symbol(r[2]); haskey(out, name) && error("`$name` has two entries, in $(out[name]).md and $page.md")
        out[name] = page
    end
    out
end
link(name, at, from) = haskey(at, name) ? "[`$name`]($(at[name] == from ? "" : at[name] * ".md")#$(anchor(heading(name))))" : "`$name`"

# ---- from a help text to a page ----
"A star outside of code would start an emphasis."
plain(line) = join((isodd(i) ? replace(s, '*' => "\\*") : "`$s`" for (i, s) in enumerate(split(line, '`'))))
"Signatures and formulas are indented by four spaces. They become blocks of code, and references become links."
function markdown(text, at, from)
    out = String[]; lines = split(text, '\n'); i = 1
    while i <= length(lines)
        if startswith(lines[i], "    ")
            j = i
            while j < length(lines) && (startswith(lines[j+1], "    ") || isempty(lines[j+1]) && j + 2 <= length(lines) && startswith(lines[j+2], "    ")); j += 1; end
            append!(out, ["```" * (i == 1 ? "julia" : "text"); [chopprefix(l, "    ") for l in lines[i:j]]; "```"])
            i = j + 1
        else
            push!(out, plain(lines[i])); i += 1
        end
    end
    replace(join(out, '\n'), r"\[`(\w+)`\]\(@ref\)" => s -> link(Symbol(match(r"\w+", s).match), at, from))
end
"The fields of a type. An `Ex` and the internal statement of a curve or a patch are no data to work with."
function fields(name)
    x = getfield(DiffGeoJl, name)
    x isa Type && x !== M0.Ex && !(x <: Exception) || return Symbol[]
    T = Base.unwrap_unionall(x)
    [f for f in fieldnames(T) if fieldtype(T, f) !== M0.Problem]
end
function entry(name, at, from)
    parts = ["### " * heading(name); [markdown(t, at, from) for t in help_texts(name)]]
    isempty(fields(name)) || push!(parts, "Fields: " * join(("`$f`" for f in fields(name)), ", "))
    join(parts, "\n\n") * "\n"
end

# ---- the index ----
"The first sentence of a help text after the signature, without the location in the book."
function summary(name)
    parts = split(first(help_texts(name)), r"\n\n+")
    body = replace(replace(parts[startswith(parts[1], "    ") ? 2 : 1], r"\s+" => " "), r" \(do Carmo(?:[^()]|\([^()]*\))*\)" => "")
    String(rstrip(first(split(body, r"(?<=\S)\.(?= [A-Z`\[]|$)")), (',', ':')))
end
"A bar inside of a table would start a new cell."
function index(at)
    rows = ("| $(link(n, at, "README"))$(kind(n)) | $(replace(markdown(summary(n), at, "README"), '|' => "\\|")) |\n"
        for n in sort(collect(keys(at)); by=n -> (lowercase(string(n)), string(n))))
    "| Name | Content |\n|---|---|\n" * join(rows)
end

"The text of a page with every region as it should be."
function renewed(page, at)
    replace(load(page), REGION => s -> begin
        r = match(REGION, s)
        r[2] === nothing ? "<!-- index -->\n" * index(at) * "<!-- end -->" : "<!-- doc: $(r[2]) -->\n" * entry(Symbol(r[2]), at, page) * "<!-- end -->"
    end)
end

"Names without an entry, entries without a public name, and pages that differ from the help texts."
function problems()
    at = places(); public = public_names()
    (missing=setdiff(public, keys(at)), unknown=setdiff(keys(at), public),
        outdated=isempty(setdiff(keys(at), public)) ? [p for p in [PAGES; "README"] if renewed(p, at) != load(p)] : String[])
end

function main(args)
    args in (String[], ["--write"]) || (println(stderr, "the only option is --write"); return 2)
    found = problems()
    for n in found.missing; println("no entry for `$n`"); end
    for n in found.unknown; println("`$n` has an entry, but is not a public name"); end
    if args == ["--write"] && isempty(found.unknown)
        at = places()
        for p in found.outdated; write(joinpath(FOLDER, p * ".md"), renewed(p, at)); println("reference/$p.md written"); end
    else
        for p in found.outdated; println("reference/$p.md differs from the help texts"); end
    end
    bad = !isempty(found.missing) || !isempty(found.unknown) || args == String[] && !isempty(found.outdated)
    bad || println("The reference covers all $(length(public_names())) public names and agrees with their help texts.")
    bad ? 1 : 0
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(Reference.main(ARGS))
end
