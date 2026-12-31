# Shared by the tests of the example scripts, with and without a solver.
"Printed output of a script, run in a module of its own."
function printed(path)
    mktemp() do file, io
        redirect_stdout(() -> Base.include(Module(:Example), path), io)
        flush(io)
        read(file, String)
    end
end
"The script `name` in `examples/` prints the statements `lines` in this order."
function check_script(name, lines)
    out = printed(joinpath(@__DIR__, "..", "examples", name)); place = 1
    for line in lines
        r = findnext(line, out, place)
        @test r !== nothing
        r === nothing ? println("missing: ", line) : (place = last(r) + 1)
    end
end
