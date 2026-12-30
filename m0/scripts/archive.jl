# Fixed entry point for saved calculations. Files are read as data.
#   julia --startup-file=no --project=. scripts/archive.jl run requests/hole.toml out.toml
#   julia --startup-file=no --project=. scripts/archive.jl replay out.toml
# `replay` exits with code 1 when anything differs from the saved response.
using M0Trial
if length(ARGS) == 3 && ARGS[1] == "run"
    save_archive(ARGS[3], run_request(ARGS[2]))
    println("saved ", ARGS[3])
elseif length(ARGS) == 2 && ARGS[1] == "replay"
    r = replay(ARGS[2])
    foreach(d -> println("DISCREPANCY  ", d), r.discrepancies)
    foreach(d -> println("equal, written differently  ", d), r.rewritten)
    foreach(d -> println("environment  ", d), r.environment_changes)
    isempty(r.discrepancies) && println("reproduced")
    exit(isempty(r.discrepancies) ? 0 : 1)
else
    println("usage: archive.jl run REQUEST OUTPUT | archive.jl replay ARCHIVE")
    exit(2)
end
