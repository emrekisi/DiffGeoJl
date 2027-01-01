# What a result was computed with. The record names versions and digests of files, but no path, no
# computer and no user.

"The environment of this process. It is taken once, at the start, because the program that was loaded does not follow later changes of the files."
const LOADED = Ref{Union{Nothing,Data}}(nothing)
function environment()::Data
    LOADED[] === nothing && (LOADED[] = read_environment())
    deepcopy(LOADED[])
end

"The files that a result depends on, relative to the folder of the package."
function source_files(root)
    folder(name) = isdir(joinpath(root, name)) ? ["$name/$f" for f in readdir(joinpath(root, name)) if endswith(f, ".jl")] : String[]
    ["Project.toml"; folder("src"); folder("ext"); "m0/Project.toml"; folder("m0/src"); "web/engine/Project.toml"; folder("web/engine/src")]
end
"SHA-256 of a text file with Unix line ends, so that every checkout of a revision gives the same value."
file_digest(path) = bytes2hex(SHA.sha256(replace(read(path, String), "\r\n" => "\n")))
"""
The commit that is checked out in the folder `root`, read from the files of Git, or an empty text.
It says nothing about later changes of the files. The digest of the source files shows those.
"""
function revision_of(root)::String
    folder = joinpath(root, ".git"); isfile(folder) && (folder = abspath(root, strip(replace(read(folder, String), "gitdir:" => ""))))
    head = joinpath(folder, "HEAD"); isfile(head) || return ""
    s = strip(read(head, String)); startswith(s, "ref:") || return is_commit(s) ? s : ""
    name = strip(s[5:end]); shared = joinpath(folder, "commondir"); common = isfile(shared) ? abspath(folder, strip(read(shared, String))) : folder
    for place in (folder, common); f = joinpath(place, split(name, '/')...); isfile(f) && (c = strip(read(f, String)); return is_commit(c) ? c : ""); end
    packed = joinpath(common, "packed-refs"); isfile(packed) || return ""
    for l in eachline(packed); endswith(l, " " * name) && is_commit(first(split(l))) && return first(split(l)); end
    ""
end
is_commit(s) = occursin(r"^[0-9a-f]{40,64}$", s)
"""
Versions of Julia, of the packages and of the rules, digests of the source files and of the manifest,
and the revision. Two results with equal digests and versions come from the same program.
"""
function read_environment()::Data
    root = pkgdir(DiffGeoJl); files = filter(f -> isfile(joinpath(root, f)), source_files(root)); versions = Data(k => M0.environment()[k] for k in ("julia", "Symbolics", "SymbolicUtils"))
    list = join(("$f $(file_digest(joinpath(root, f)))\n" for f in files)); manifest = joinpath(root, "web", "Manifest.toml")
    versions["M0Trial"] = string(M0.PROTOTYPE_VERSION)          # its sources are a part of DiffGeoJl
    for (name, m) in ("DiffGeoJl" => DiffGeoJl, "DiffGeoJlEngine" => @__MODULE__, "OrdinaryDiffEqTsit5" => parentmodule(Tsit5), "OrdinaryDiffEqVerner" => parentmodule(Vern9), "JSON" => JSON)
        versions[name] = string(pkgversion(m))
    end
    Data("versions" => versions, "platform" => "$(Sys.iswindows() ? "Windows" : Sys.isapple() ? "macOS" : string(Sys.KERNEL)) $(Sys.ARCH)", "rules" => M0.RULES_VERSION, "revision" => revision_of(root), "source" => "sha256:" * bytes2hex(SHA.sha256(list)),
        "manifest" => isfile(manifest) ? "sha256:" * file_digest(manifest) : "", "precision" => "Float64 for samples and numerical solutions, exact otherwise")
end
