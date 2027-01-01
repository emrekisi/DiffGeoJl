# The tests of the web calculator:
#
#     julia --startup-file=no --project=web web/test/runtests.jl [NAME…]
#
# Names select files, for example `... runtests.jl requests replay`. Each file also runs alone.
# `service`, `limits` and `browser` start the real service with its calculation processes on a free port
# of this computer. `browser` needs Node 22 and an installed Chrome, Edge or Chromium. Without them it
# reports its checks as skipped.
using Test
const FILES = ["formats", "typeset", "requests", "worksheets", "runs", "exports", "replay", "guide", "page", "service", "limits", "browser"]
chosen = isempty(ARGS) ? FILES : ARGS
issubset(chosen, FILES) || error("unknown test file. Choose from: $(join(FILES, ", "))")
@testset "web calculator" begin
    @testset "$f" for f in chosen
        m = Module(Symbol(f))
        Core.eval(m, :(include(path) = Base.include($m, path)))
        Base.include(m, joinpath(@__DIR__, f * ".jl"))
    end
end
