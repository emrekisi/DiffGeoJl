# Check the package on this computer. Nothing is downloaded unless you ask for it, and no file of the package is changed.
#
#   julia --startup-file=no tools/check.jl                 files, projects, reference, core and install
#   julia --startup-file=no tools/check.jl all             all parts
#   julia --startup-file=no tools/check.jl core solver     some parts
#
#   files       every file that belongs to a revision: its size, its text and no trace of a private folder
#   projects    the manifests fit the project files
#   reference   the API reference repeats the help texts
#   core        the tests of the package and of its prototype, with tutorials and examples
#   install     a new project adds the present files by revision from a local repository and runs all tests
#   solver      the tests with a numerical solver
#   graphics    the tests that draw
#   web         the tests of the calculator, in one process after all other tests
#   explorer    the samples of the published explorer, with Python 3.11 or later
#
#   --jobs=N      processes that test at the same time, except for `web`. Each one can need 2 GB
#   --online      let Julia download packages that are missing. Otherwise the check reports them
#   --logs=PATH   the folder for the logs. Without it a temporary one is made
#
# The part `install` uses a depot of its own in front of the normal one and removes it at the end. The exit
# code is 0 if everything passed, 1 if something failed and 2 if the command was wrong.
module Check

import Pkg, TOML

const ROOT = normpath(joinpath(@__DIR__, ".."))
const LIST = Sys.iswindows() ? ";" : ":"                           # between the entries of a path variable
const USUAL = ["files", "projects", "reference", "core", "install"]
const PARTS = [USUAL; "solver"; "graphics"; "web"; "explorer"]
"The environments of a part with the files that run their tests."
const SUITES = Dict("core" => ["" => "test/runtests.jl", "m0" => "m0/test/runtests.jl"], "solver" => ["solver" => "test/solver/runtests.jl"],
    "graphics" => ["graphics" => "test/graphics/runtests.jl"], "web" => ["web" => "web/test/runtests.jl"])
"""
Parts that run alone and in one process. The tests of the calculator start many processes of their own, and
some of them expect results within a few seconds. Other tests at the same time would slow them down.
"""
const ALONE = ["web"]

Base.@kwdef struct Settings
    parts::Vector{String}
    jobs::Int = clamp(min(Sys.CPU_THREADS ÷ 3, Int(Sys.total_memory() ÷ 4_000_000_000)), 1, 8)
    online::Bool = false
    logs::String = mktempdir(; prefix="diffgeojl-check-", cleanup=false)
end
"One command with the name of its log."
struct Step
    name::String
    command::Cmd
end
const FAILED, SKIPPED = String[], String[]
report(mark, name, text="") = (println(rpad(mark, 8), rpad(name, 24), text); flush(stdout))
function verdict(name, problems::Vector{String}, text="")
    isempty(problems) ? report("ok", name, text) : (push!(FAILED, name); report("FAILED", name, join(problems, "\n" * " "^32)))
    isempty(problems)
end
skip(name, why) = (push!(SKIPPED, name); report("skipped", name, why))

# ---- commands ----
"Julia in the environment `project`, with the packages of this environment and the standard library only."
function julia(s::Settings, project, args...; depot=nothing, more...)
    c = addenv(Cmd(`$(joinpath(Sys.BINDIR, Base.julia_exename())) --startup-file=no --history-file=no --project=$project $args`; dir=ROOT),
        "JULIA_LOAD_PATH" => "@$(LIST)@stdlib", "JULIA_PKG_OFFLINE" => string(!s.online))
    depot === nothing ? c : addenv(c, "JULIA_DEPOT_PATH" => join([depot; DEPOT_PATH], LIST))
end
"The counts in the first row of the table that the package Test prints."
function counts(text)
    m = match(r"Test Summary:[^|]*\|(.*)\R[^|]*\|(.*)", text); m === nothing && return ""
    join(("$n $(lowercase(name))" for (name, n) in zip(split(m[1]), split(m[2])) if name != "Time"), ", ")
end
"Run a command, keep its output in a log and report the result. Notes of the tests, for example about a missing program, are repeated."
function execute(s::Settings, step::Step)
    log = joinpath(s.logs, replace(step.name, r"[^A-Za-z0-9-]+" => "-") * ".log"); write(log, ""); start = time()
    # Both streams append to the log. Otherwise they would overwrite each other.
    good = success(pipeline(ignorestatus(step.command); stdout=log, stderr=log, append=true)); text = read(log, String)
    notes = [strip(m[1]) for m in eachmatch(r"^[\[┌] Info: (.*)$"m, text)]
    verdict(step.name, good ? String[] : ["see $log"], join(filter(!isempty, [counts(text), "$(round(Int, time() - start)) s"]), ", "))
    good || println(join(last(split(rstrip(text), '\n'), 30), "\n"))
    foreach(n -> println(" "^32, "note: ", n), unique(notes)); flush(stdout)
    good
end
together(s::Settings, steps) = all(asyncmap(x -> execute(s, x), steps; ntasks=s.jobs))
"The names of the test files that a `runtests.jl` lists."
function test_files(path)
    m = match(r"const FILES = \[(.*?)\]"s, read(joinpath(ROOT, path), String))
    m === nothing ? String[] : [String(x[1]) for x in eachmatch(r"\"(\w+)\"", m[1])]
end
"The files in `n` groups of similar size, or one group without a name if the tests cannot be selected."
groups(files, n) = isempty(files) ? [String[]] : [files[i:n:end] for i in 1:min(n, length(files))]

# ---- the files of a revision ----
git(folder, args...) = readchomp(`git -C $folder $args`)
"The files that Git would take into a revision. Without a repository these are all files."
function package_files()
    if Sys.which("git") !== nothing && success(pipeline(`git -C $ROOT rev-parse`; stderr=devnull))
        listed = split(read(`git -C $ROOT ls-files -z --cached --others --exclude-standard`, String), '\0'; keepempty=false)
        return sort!(unique!(filter(f -> isfile(joinpath(ROOT, f)), String.(listed))))
    end
    sort!([replace(relpath(joinpath(folder, f), ROOT), '\\' => '/') for (folder, _, names) in walkdir(ROOT) for f in names if !occursin(r"[\\/]\.git([\\/]|$)", folder)])
end
fingerprints() = Dict(f => hash(read(joinpath(ROOT, f))) for f in package_files())
const TEXT = (".jl", ".md", ".toml", ".json", ".js", ".mjs", ".html", ".css", ".svg", ".py", ".txt")
# The patterns are written such that this file does not contain what they describe.
const TRACES = ["a folder of a user" => r"[A-Za-z]:[\\/]+Users[\\/]+\w|(?<![\w.])/(?:home|Users)/\w", "an e-mail address" => r"[\w.+-]+@[\w-]+\.[A-Za-z]{2,}",
    "a link of a note program" => r"(?<!\[)\[\[[A-Z_][^\[\]\n]*\]\](?!\()", "a mark of a merge" => r"^(?:<{7}|>{7}) "m]
function check_files()
    problems = String[]; files = package_files()
    for f in files
        path = joinpath(ROOT, f); ending = lowercase(splitext(f)[2])
        ending in (".pdf", ".docx", ".zip", ".epub") && push!(problems, "$f: this kind of file is not published")
        filesize(path) > 1_000_000 && push!(problems, "$f: larger than 1 MB")
        ending in TEXT || continue
        text = read(path, String); isvalid(text) && !occursin('\0', text) || (push!(problems, "$f: no valid UTF-8"); continue)
        for (what, pattern) in TRACES
            (what == "a link of a note program" && ending != ".md") && continue
            m = match(pattern, text); m === nothing || push!(problems, "$f:$(count(==('\n'), text[1:prevind(text, m.offset)]) + 1): $what, $(repr(first(m.match, 40)))")
        end
    end
    verdict("files", problems, "$(length(files)) files, $(round(sum(filesize(joinpath(ROOT, f)) for f in files) / 1e6; digits=1)) MB")
end
function check_projects()
    folders = ["", "m0", "solver", "graphics", "web"]
    bad = [joinpath(f, "Manifest.toml") * " does not fit its Project.toml. Run Pkg.resolve() there" for f in folders if Pkg.is_manifest_current(joinpath(ROOT, f)) !== true]
    verdict("projects", bad, "$(length(folders)) manifests")
end

# ---- a new project elsewhere ----
"Put the present files into a repository of their own, as one revision."
function snapshot(folder)
    for f in package_files(); mkpath(dirname(joinpath(folder, f))); cp(joinpath(ROOT, f), joinpath(folder, f)); end
    git(folder, "init", "-q"); git(folder, "-c", "core.safecrlf=false", "add", "-A")
    git(folder, "-c", "user.name=check", "-c", "user.email=check@localhost", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "The present files")
    git(folder, "rev-parse", "HEAD"), git(folder, "rev-parse", "HEAD^{tree}")
end
"The script of the first tutorial and what it prints."
function tutorial_script()
    text = replace(read(joinpath(ROOT, "tutorials", "helix.md"), String), "\r\n" => "\n")
    match(r"```julia\n(using DiffGeoJl\n.*?)```.*?```text\n(.*?)```"s, text).captures
end
version_in(manifest, name) = (e = get(manifest["deps"], name, nothing); e === nothing ? "none" : get(only(e), "version", "none"))
function check_install(s::Settings, work)
    Sys.which("git") === nothing && return skip("install", "Git was not found")
    ready(s, "") || return
    clone, outside, tested, depot = joinpath.(work, ("clone", "new project ü", "tested versions", "depot")); mkpath.((clone, outside, tested, depot))
    revision, tree = snapshot(clone); add = "using Pkg; Pkg.add(url=$(repr(clone)), rev=$(repr(revision)))"
    execute(s, Step("install add", julia(s, outside, "-e", "$add; Pkg.precompile()"; depot))) || return
    manifest = TOML.parsefile(joinpath(outside, "Manifest.toml")); entry = only(manifest["deps"]["DiffGeoJl"]); problems = String[]
    collect(keys(TOML.parsefile(joinpath(outside, "Project.toml"))["deps"])) == ["DiffGeoJl"] || push!(problems, "the project has other direct dependencies")
    get(entry, "repo-rev", "") == revision && get(entry, "git-tree-sha1", "") == tree || push!(problems, "the manifest does not name the revision and its files")
    verdict("install manifest", problems, "one dependency, Symbolics $(version_in(manifest, "Symbolics"))")
    # The manifest of the package, copied first, keeps the tested versions.
    cp(joinpath(ROOT, "Manifest.toml"), joinpath(tested, "Manifest.toml"))
    if execute(s, Step("install tested versions", addenv(julia(s, tested, "-e", add; depot), "JULIA_PKG_PRECOMPILE_AUTO" => "0")))
        ours, theirs = TOML.parsefile.(joinpath.((ROOT, tested), "Manifest.toml")); other = [n for n in keys(ours["deps"]) if version_in(ours, n) != version_in(theirs, n)]
        verdict("install versions", ["$n has another version" for n in other], "Symbolics $(version_in(theirs, "Symbolics"))")
    end
    script, expected = tutorial_script(); path = joinpath(outside, "helix.jl"); write(path, script)
    printed = replace(read(ignorestatus(julia(s, outside, path; depot)), String), "\r\n" => "\n")
    verdict("install script", printed == expected ? String[] : ["helix.jl prints\n$printed"], "the script of the first tutorial")
    # Pkg.test checks array bounds everywhere by default, which would compile all packages once more.
    command(files) = julia(s, outside, "-e", "using Pkg; Pkg.test(\"DiffGeoJl\"; test_args=$(repr(files)), julia_args=[\"--check-bounds=auto\"])"; depot)
    first_, rest = Iterators.peel(groups(test_files("test/runtests.jl"), s.jobs + 1))
    execute(s, Step("install test 1", command(first_))) && together(s, [Step("install test $(i + 1)", command(g)) for (i, g) in enumerate(rest)])
end

# ---- the other parts ----
title(folder) = isempty(folder) ? "core" : folder
"The packages of a manifest that no depot holds. `Pkg.instantiate()` would download them, in the offline mode of Pkg too."
function absent(folder)
    held(name, e) = any(d -> isdir(joinpath(d, "packages", name, Base.version_slug(Base.UUID(e["uuid"]), Base.SHA1(e["git-tree-sha1"])))), DEPOT_PATH)
    sort!([name for (name, list) in TOML.parsefile(joinpath(ROOT, folder, "Manifest.toml"))["deps"] for e in list if haskey(e, "git-tree-sha1") && !held(name, e)])
end
const READY = Dict{String,Bool}()
"Compile the packages of an environment, once in each run. With `--online` they are installed before."
ready(s::Settings, folder) = get!(READY, folder) do
    name = "$(title(folder)) packages"; gone = s.online ? String[] : absent(folder)
    isempty(gone) || return verdict(name, ["$(length(gone)) not installed, such as $(first(gone)). Use --online, or run Pkg.instantiate() in this environment"])
    execute(s, Step(name, julia(s, joinpath(ROOT, folder), "-e", "using Pkg; Pkg.instantiate(); Pkg.precompile()")))
end
check_reference(s::Settings) = ready(s, "") && execute(s, Step("reference", julia(s, ROOT, joinpath(ROOT, "tools", "reference.jl"))))
"Run the tests of these parts side by side with their files in groups, and then the parts in `ALONE` one after the other."
function check_suites(s::Settings, parts)
    shared, alone = Step[], Step[]
    for part in parts, (folder, file) in SUITES[part]
        ready(s, folder) || continue
        found = groups(test_files(file), part in ALONE ? 1 : s.jobs)
        append!(part in ALONE ? alone : shared, [Step("$(title(folder)) tests" * (length(found) == 1 ? "" : " $i"), julia(s, joinpath(ROOT, folder), joinpath(ROOT, file), g...)) for (i, g) in enumerate(found)])
    end
    together(s, shared); foreach(step -> execute(s, step), alone)
end
"Whether a program can be started and ends without an error. `Sys.which` does not find the Python of the Microsoft Store."
works(command) = try success(pipeline(command; stdout=devnull, stderr=devnull)) catch; false end
function check_explorer(s::Settings)
    found = filter(p -> works(`$p -c "import sys; sys.exit(sys.version_info < (3, 11))"`), ["python3", "python"])
    isempty(found) && return skip("explorer", "Python 3.11 or later was not found")
    execute(s, Step("explorer", addenv(Cmd(`$(first(found)) -X utf8 tools/build_plates.py`; dir=ROOT), "PATH" => Sys.BINDIR * LIST * ENV["PATH"])))
end

function settings(args)
    wrong(text) = (println(stderr, text, "\nThe parts and options are described at the top of tools/check.jl."); nothing)
    names = filter(a -> !startswith(a, "--"), args); more = Dict{Symbol,Any}()
    issubset(names, [PARTS; "all"]) || return wrong("unknown part: " * join(setdiff(names, [PARTS; "all"]), ", "))
    for a in filter(startswith("--"), args)
        m = match(r"^--(?:(online)|jobs=([1-9]\d?)|logs=(.+))$", a); m === nothing && return wrong("unknown option: $a")
        m[1] === nothing ? m[2] === nothing ? (more[:logs] = mkpath(abspath(m[3]))) : (more[:jobs] = parse(Int, m[2])) : (more[:online] = true)
    end
    Settings(; parts=isempty(names) ? USUAL : "all" in names ? PARTS : filter(in(names), PARTS), more...)
end
function main(args)
    s = settings(args); s === nothing && return 2
    println("Julia $VERSION, $(s.jobs) processes at a time, logs in $(s.logs)"); start = time(); before = fingerprints()
    "files" in s.parts && check_files()
    "projects" in s.parts && check_projects()
    "reference" in s.parts && check_reference(s)
    "install" in s.parts && mktempdir(work -> check_install(s, work); prefix="diffgeojl-install-")
    check_suites(s, filter(p -> haskey(SUITES, p), s.parts))
    "explorer" in s.parts && check_explorer(s)
    after = fingerprints(); changed = [f for f in sort!(collect(union(keys(before), keys(after)))) if get(before, f, nothing) != get(after, f, nothing)]
    verdict("package unchanged", ["$f was changed or added" for f in changed], "no file of the package was changed")
    minutes = round((time() - start) / 60; digits=1); isempty(SKIPPED) || println("Skipped: ", join(SKIPPED, ", "))
    println(isempty(FAILED) ? "All checks passed" : "$(length(FAILED)) failed: " * join(FAILED, ", "), " after $minutes minutes.")
    isempty(FAILED) ? 0 : 1
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(Check.main(ARGS))
end
