# Files made from a record: LaTeX, CSV and the archive. Both packages include this file. Every file
# is a function of the record alone, so a replay can check that it still belongs to it.

"Greek letters that a name can spell out."
const GREEK = Dict("alpha" => "α", "beta" => "β", "gamma" => "γ", "delta" => "δ", "epsilon" => "ε", "zeta" => "ζ", "eta" => "η", "theta" => "θ", "kappa" => "κ", "lambda" => "λ", "mu" => "μ", "nu" => "ν",
    "xi" => "ξ", "rho" => "ρ", "sigma" => "σ", "tau" => "τ", "phi" => "φ", "chi" => "χ", "psi" => "ψ", "omega" => "ω", "pi" => "π", "Gamma" => "Γ", "Delta" => "Δ", "Theta" => "Θ", "Lambda" => "Λ", "Xi" => "Ξ",
    "Sigma" => "Σ", "Phi" => "Φ", "Psi" => "Ψ", "Omega" => "Ω")
const TEX_SYMBOLS = merge(Dict(letter => "\\$name " for (name, letter) in GREEK), Dict("−" => "-", "⋅" => "\\cdot ", "≤" => "\\le ", "≥" => "\\ge ", "≠" => "\\ne ", "∈" => "\\in ", "\u2061" => "", "\u2062" => " ",
    "ℝ" => "\\mathbb{R}", "×" => "\\times ", "′" => "'", "ε" => "\\varepsilon ", "φ" => "\\varphi ", "∫" => "\\int ", "→" => "\\to ", "·" => "\\cdot "))
const TEX_TEXT = Dict('\\' => "\\textbackslash{}", '{' => "\\{", '}' => "\\}", '\$' => "\\\$", '&' => "\\&", '#' => "\\#", '%' => "\\%", '_' => "\\_", '^' => "\\textasciicircum{}", '~' => "\\textasciitilde{}",
    '<' => "\$<\$", '>' => "\$>\$", '|' => "\$|\$", '"' => "''", '–' => "--", '§' => "\\S{}", '’' => "'")
"Plain text for LaTeX. A letter that the usual fonts do not have becomes a space."
tex_text(s::AbstractString) = join(haskey(TEX_TEXT, c) ? TEX_TEXT[c] : haskey(TEX_SYMBOLS, string(c)) ? "\$$(strip(TEX_SYMBOLS[string(c)]))\$" :
    isascii(c) && !iscntrl(c) || isletter(c) && c <= 'ÿ' ? string(c) : " " for c in s)
"Did the calculation of this record run to its end?"
is_complete(r::AbstractDict) = get(get(r, "outcome", Data()), "status", "stopped") == "finished"
upper_first(s) = uppercasefirst(replace(string(s), "_" => " "))

# ---- CSV ----
csv_cell(::Nothing) = ""
csv_cell(x) = (s = string(x); any(c -> c in ('"', ',', '\n', '\r'), s) ? "\"" * replace(s, '"' => "\"\"") * "\"" : s)
"A table of the record as CSV: exact values as text, numbers with all digits, and a status beside every value. A cell without a value is empty."
table_csv(t::AbstractDict) = join((join(csv_cell.(r), ",") * "\n" for r in Iterators.flatten(((Any[c["id"] for c in t["columns"]],), t["rows"]))))

# ---- LaTeX ----
const TEX_HEAD = raw"""
\documentclass[11pt]{article}
\usepackage[T1]{fontenc}
\usepackage[utf8]{inputenc}
\usepackage{amsmath,amssymb,graphicx}
\usepackage[margin=25mm]{geometry}
\setlength{\parindent}{0pt}\setlength{\parskip}{4pt plus 2pt}
% A displayed formula that is wider than the page is made smaller.
\newsavebox{\formulabox}
\newcommand{\formula}[1]{\par\smallskip\sbox{\formulabox}{$\displaystyle #1$}%
  \ifdim\wd\formulabox>\linewidth\resizebox{\linewidth}{!}{\usebox{\formulabox}}\else\centerline{\usebox{\formulabox}}\fi\par\smallskip}
\newcommand{\condition}[2]{\par\hspace*{1.5em}$#1$\quad #2\par}
"""
const STATUS_WORDS = Dict("valid_on_domain" => "holds on the whole declared domain", "conditional" => "holds where the listed conditions hold", "undefined" => "is not defined", "not_established" => "was not established",
    "proved" => "proved", "unresolved" => "unresolved", "verified" => "verified", "refuted" => "refuted", "valid" => "valid", "unsupported" => "is not supported")
status_words(s) = get(STATUS_WORDS, s, replace(string(s), "_" => " "))
"A formula of the record. One without a typeset form is written as text."
tex_formula(x) = haskey(x, "latex") ? "\\formula{$(x["latex"])}\n" : "\\begin{quote}\\sloppy\\small $(tex_text(x["text"]))\\end{quote}\n"
tex_inline(x) = haskey(x, "latex") ? "\$$(x["latex"])\$" : tex_text(x["text"])
"The restrictions of a result. What is only a statement about numbers, such as 5 != 0, is left out if it is proved."
function tex_conditions(ks)
    out = IOBuffer(); seen = Set{String}()
    for k in ks
        (k["text"] in seen || get(k, "constant", false) && k["status"] == "proved") && continue
        push!(seen, k["text"]); at = isempty(k["witness"]) ? "" : ", for example at " * join(k["witness"], ", ")
        words = k["status"] == "proved" ? "proved on the declared domain" : k["status"] == "assumed" ? "assumed" : k["status"] == "contradicted" ? "fails at some points of the declared domain$at" : "not decided"
        print(out, "\\condition{", get(k, "latex", tex_text(k["text"])), "}{", tex_text(words), "}\n")
    end
    String(take!(out))
end
function tex_result(q)
    out = IOBuffer(); print(out, "\\subsection*{", tex_text(q["title"]), "}\n")
    for l in q["lines"]; print(out, haskey(l, "status") ? "$(tex_text(l["text"])): $(tex_text(l["status"])).\\par\n" : haskey(l, "latex") ? tex_formula(l) : tex_text(l["text"]) * "\\par\n"); end
    print(out, "Status: ", tex_text(status_words(q["status"])), ".", isempty(q["convention"]) ? "" : " Convention: $(tex_text(q["convention"])).", isempty(q["reason"]) ? "" : " " * tex_text(upper_first(q["reason"])) * ".", "\\par\n")
    restrictions = tex_conditions(q["conditions"]); isempty(restrictions) || print(out, "Restrictions:\n", restrictions)
    haskey(q, "direction_conditions") && (s = tex_conditions(q["direction_conditions"]); isempty(s) || print(out, "Restrictions of the directions:\n", s))
    String(take!(out))
end
function tex_check(c)
    out = IOBuffer(); print(out, "\\subsection*{", tex_text(c["title"]), "}\n")
    for f in c["functions"]; print(out, tex_formula(f)); end
    print(out, "Status: ", tex_text(status_words(c["status"])), " for ", tex_inline(c["interval"]), ".", isempty(c["reason"]) ? "" : " " * tex_text(upper_first(c["reason"])) * ".", "\\par\n")
    for e in [c["equations"]; c["initial"]]; e["status"] == "zero" || print(out, "Residual of ", tex_text(e["equation"]), ": ", tex_inline(e), " (", tex_text(e["status"]), ")\\par\n"); end
    s = tex_conditions(c["conditions"]); isempty(s) || print(out, "Restrictions:\n", s)
    String(take!(out))
end
"""
    record_tex(record)

The statement, its hypotheses and all exact results of a record as a LaTeX document. Every formula
stands with its restrictions. Tables and figures are files of their own.
"""
function record_tex(r::AbstractDict)::String
    out = IOBuffer(); i = get(r, "interpretation", Data()); res = get(r, "results", Data()); q = r["request"]; title = isempty(q["title"]) ? "Calculation" : q["title"]; list(x, k) = get(x, k, Any[])
    print(out, "% Written by the calculator of DiffGeoJl. Request ", r["digest"], "\n", TEX_HEAD, "\\begin{document}\n\\section*{", tex_text(title), "}\n")
    for l in list(i, "statement"); print(out, tex_formula(l)); end
    given = [list(i, "domain"); list(i, "hypotheses")]; isempty(given) || print(out, "Declared: ", join(tex_inline.(given), ", "), ".\\par\n")
    s = tex_conditions(list(i, "inferred")); isempty(s) || print(out, "Restrictions of the entered formulas:\n", s)
    for c in list(i, "conventions"); print(out, tex_text(c), "\\par\n"); end
    is_complete(r) || print(out, "\\textbf{The calculation was stopped. This document holds what was finished.}\\par\n")
    quantities = list(res, "quantities"); isempty(quantities) || print(out, "\\section*{Exact results}\n", tex_result.(quantities)...)
    if haskey(res, "geodesic")
        g = res["geodesic"]; print(out, "\\section*{Geodesic equations}\n", tex_formula.(g["equations"])..., "First-order system with the initial data:\n", tex_formula.(g["system"])..., "Squared speed, an exact first integral (", tex_text(g["squared_speed"]["conserved"]), "):\n",
            tex_formula(g["squared_speed"]["line"]), "Its value at the start is ", tex_inline(g["squared_speed"]["initial"]), ".\\par\n"); s = tex_conditions(g["conditions"]); isempty(s) || print(out, "Restrictions:\n", s)
    end
    haskey(res, "development") && print(out, "\\subsection*{Development}\n", tex_formula(res["development"]["line"]), tex_text(res["development"]["reason"]), "\\par\n")
    if haskey(res, "exact_solution")
        e = res["exact_solution"]; print(out, "\\section*{Exact solution}\nStatus: ", tex_text(status_words(e["status"])), ".", isempty(e["reason"]) ? "" : " " * tex_text(upper_first(e["reason"])) * ".", "\\par\n")
        for b in e["branches"]; print(out, isempty(b["case"]) ? "" : "Case $(tex_text(b["case"])):\n", tex_formula(b["line"])); s = tex_conditions(b["check"]["conditions"]); isempty(s) || print(out, "Restrictions:\n", s); end
    end
    checks = list(res, "checks"); isempty(checks) || print(out, "\\section*{Checked functions}\n", tex_check.(checks)...)
    points = list(res, "points"); isempty(points) || print(out, "\\section*{Values at exact points}\n")
    for p in points
        print(out, "\\subsection*{", tex_text(p["label"]), ": ", join(("\$$(get(x, "latex", tex_text(x["text"])))\$" for x in p["at"]), ", "), "}\n")
        for v in p["values"]
            haskey(v, "text") ? print(out, tex_text(v["title"]), ": ", tex_inline(v), haskey(v, "special") ? ", with the values of the constants " * tex_text(v["special"]) : "", "\\par\n") :
                v["id"] == "position" && print(out, tex_text(v["title"]), ": ", tex_text(status_words(v["status"])), isempty(v["reason"]) ? "" : ", " * tex_text(v["reason"]), "\\par\n")
        end
    end
    if haskey(res, "run")
        u = res["run"]; d = u["diagnostics"]; print(out, "\\section*{Numerical solution}\n", tex_text(d["solver"]), ", absolute tolerance ", tex_text(string(d["abstol"])), ", relative tolerance ", tex_text(string(d["reltol"])), ", ", tex_text(d["type"]), ".\\par\nStatus: ", tex_text(status_words(u["status"])), ".",
            isempty(u["reason"]) ? "" : " " * tex_text(upper_first(u["reason"])) * ".", "\\par\nThe tolerances control single steps and are no bound for the error of the solution.\\par\n")
    end
    for f in list(r, "figures"); print(out, "\\subsection*{Figure: ", tex_text(f["title"]), "}\n", join(tex_text.(f["caption"]), " "), "\\par\n"); end
    e = get(r, "environment", nothing); e === nothing || print(out, "\\section*{Program}\n", tex_text(join(("$k $v" for (k, v) in sort!(collect(e["versions"]); by=first)), ", ")), ". Rules ", tex_text(e["rules"]), ".",
        isempty(e["revision"]) ? "" : " Revision \\texttt{$(e["revision"])}.", "\\par\n")
    print(out, "\\end{document}\n"); String(take!(out))
end

# ---- the archive ----
const ARCHIVE_TEXT = """
# Calculation of DiffGeoJl

This archive holds one calculation of the local web calculator of DiffGeoJl (milestone M5).

| File | Contents |
|---|---|
| `record.json` | everything: request, interpretation, exact results with their conditions, tables, settings and record of every figure, program versions |
| `request.json` | the request alone. The calculator opens it again |
| `previous-request.json` | the request that this one was derived from, if there was one |
| `results.tex` | the exact results with their restrictions as a LaTeX document |
| `tables/*.csv` | samples and solutions, with a status beside every value. A cell without a value is empty |
| `figures/*.svg` | the plane figures |
| `figures/view.png`, `figures/view.json` | the view in the browser and its settings, if they were added |
| `environment/*.toml` | the Julia environment with the exact versions of all packages |

## Repeat the calculation

Check out DiffGeoJl at the revision below, open a terminal in its folder and run

    julia --project=web -e "using Pkg; Pkg.instantiate()"
    julia --startup-file=no --project=web web/replay.jl path/to/this-archive.zip

The command reads data only. It calculates the request again and compares every status, condition,
convention, formula and number with `record.json`. It ends with the code 0 if the results are
reproduced, 1 if anything differs, 2 if the file cannot be read and 3 if it holds no results to compare.

Numbers that are rounded exact values may differ by a relative 1e-12. Numbers of a solver may differ
by 1000 times the tolerances of the run, because other processors round differently. Both limits
are far below what a changed problem causes. The report says whether the program versions agree.

The revision is the commit that was checked out. It does not show files that were changed afterwards. The
digest of the source files does, and the report compares it.

The formulas are exact under the listed conditions. The tolerances of the solver control single steps.
They are no bound for the error of the solution.
"""
"""
    archive_files(record; more=())

The files of the archive of a complete record as pairs of a name and its contents. `record` still
holds the plane figures. `more` adds files of the environment and of the view.
"""
function archive_files(r::AbstractDict; more=())
    saved = without_display(r); e = get(r, "environment", Data()); revision_ = get(e, "revision", "")
    about = ARCHIVE_TEXT * "\n## This calculation\n\n- Title: $(isempty(r["request"]["title"]) ? "none" : r["request"]["title"])\n- Request: `$(r["digest"])`\n- Revision: $(isempty(revision_) ? "unknown" : "`$revision_`")\n" *
        "- Source files: `$(get(e, "source", ""))`\n- Julia: $(get(get(e, "versions", Data()), "julia", "unknown")) on $(get(e, "platform", "unknown"))\n" * (is_complete(r) ? "" : "- The calculation was stopped. The archive holds what was finished.\n")
    out = Pair{String,Any}["README.md" => about, "record.json" => pretty(saved), "request.json" => pretty(saved["request"])]
    haskey(saved, "previous_request") && push!(out, "previous-request.json" => pretty(saved["previous_request"]))
    append!(out, derived_files(saved))
    for f in get(r, "figures", Any[]); haskey(f, "svg") && push!(out, "figures/$(f["id"]).svg" => f["svg"]); end
    append!(out, more)
end
"The files that follow from the saved record alone."
derived_files(saved::AbstractDict) = Pair{String,Any}["results.tex" => record_tex(saved); ["tables/$(t["id"]).csv" => table_csv(t) for t in get(saved, "tables", Any[])]]
"JSON with sorted names and one line for each short part, which is easy to read and to compare."
function pretty(x, indent::Int=0)::String
    s = canonical(x); pad = " "^(2indent + 2); isempty(x) || length(s) + 2indent <= 110 && return indent == 0 ? s * "\n" : s
    body = x isa AbstractDict ? join((pad * JSON.json(k) * ": " * pretty_part(x[k], indent + 1) for k in sort!(collect(keys(x)))), ",\n") : x isa AbstractVector ? join((pad * pretty_part(y, indent + 1) for y in x), ",\n") : return s
    open, close = x isa AbstractDict ? ("{", "}") : ("[", "]")
    open * "\n" * body * "\n" * " "^(2indent) * close * (indent == 0 ? "\n" : "")
end
pretty_part(x, indent) = x isa Union{AbstractDict,AbstractVector} && !isempty(x) ? pretty(x, indent) : JSON.json(x)
