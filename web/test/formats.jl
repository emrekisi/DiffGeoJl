include("setup.jl")
import SHA
using Random: Xoshiro

# The data formats: strict JSON, digests, ZIP archives, records and the messages between processes.
refused(f) = try f(); "" catch e; e isa E.FormatError ? e.msg : rethrow() end
json(s; most=10_000, kw...) = E.read_json(s; most, kw...)

@testset "strict JSON" begin
    @test json("{\"a\": [1, -2.5, true, null, \"ä\\u00e4\\n\"]}") == Dict("a" => Any[1, -2.5, true, nothing, "ää\n"])
    @test json("{\"a\": {\"b\": 1}, \"c\": {\"b\": 2}}") == Dict("a" => Dict("b" => 1), "c" => Dict("b" => 2))
    @test occursin("'a' occurs twice", refused(() -> json("{\"a\": 1, \"b\": 2, \"a\": 3}")))
    @test occursin("escape", refused(() -> json("{\"\\u0061\": 1, \"a\": 3}")))                # the same name in another spelling
    @test occursin("nested", refused(() -> json("["^17 * "]"^17))) && json("["^16 * "]"^16) isa Vector
    @test occursin("longer than 5 bytes", refused(() -> json("[1, 2]"; most=5)))
    for s in ("", " ", "{", "[1,]", "{\"a\" 1}", "[1] [2]", "[1] x", "{a: 1}", "['a']", "nul", "[1 2]", "[\"a\nb\"]", "// c\n1", "[+1]", "[01]")
        @test !isempty(refused(() -> json(s)))
    end
    for s in ("[NaN]", "[Infinity]", "[1e400]", "[-1e400]", "[123456789012345678901234567890]", "[9223372036854775808]", "\"\\ud800\"")
        @test !isempty(refused(() -> json(s)))
    end
    @test occursin("UTF-8", refused(() -> json(UInt8[0x22, 0xff, 0x22])))
    # What was written is read again.
    x = Data("a" => Any[1, 0.1, "x\"\\\u2028\n", nothing, true], "b" => Data("c" => Any[]))
    @test json(E.write_json(x)) == x && json(E.canonical(x)) == x && json(E.pretty(x)) == x
end

@testset "digest" begin
    a = json("{\"kind\": \"curve\", \"schema\": \"x\", \"n\": [1, true, \"ä\"]}"); b = json("{ \"n\":[1,true,\"\\u00e4\"], \"schema\":\"x\",\n\"kind\":\"curve\"}")
    @test E.digest(a) == E.digest(b) == "sha256:" * bytes2hex(SHA.sha256("{\"kind\":\"curve\",\"n\":[1,true,\"ä\"],\"schema\":\"x\"}"))
    @test E.digest(merge(a, Data("based_on" => a))) == E.digest(a)
    @test E.digest(changed(a, "n.0" => 2)) != E.digest(a) != E.digest(changed(a, "n.0" => "1"))
    # The identifier of a calculation is part of saved files. This one was computed with json and hashlib of Python.
    @test E.read_request(preset("linear")).digest == "sha256:3c7a1752530d54cc6df54c1541838eb73c614bf28efda59e0b823a753692befe"
end

@testset "archives" begin
    @test E.crc32(codeunits("123456789")) == 0xcbf43926                                         # the check value of this checksum
    files = ["record.json" => "{}\n", "tables/a.csv" => "t,ä\n1,2\n"^400, "figures/view.png" => rand(Xoshiro(1), UInt8, 5000), "empty.txt" => ""]
    zip = E.write_zip(files); found = E.read_zip(zip; most=100_000)
    @test sort(collect(keys(found))) == sort(first.(files)) && all(((n, x),) -> found[n] == (x isa String ? codeunits(x) : x), files)
    @test zip == E.write_zip(files) && length(zip) < 7000                                        # equal files give equal archives
    @test occursin("longer than 5000 bytes", refused(() -> E.read_zip(zip; most=5000)))
    for name in ("../a", "/a", "a/../b", "a/b/c", "C:/a", "a\\b", "", ".hidden", "a b", "a/"); @test_throws ArgumentError E.write_zip([name => "x"]); end
    # The same names inside an archive from elsewhere. The name stands twice in the file, with the same length.
    renamed(new) = (b = copy(E.write_zip(["abcdef" => "x"])); for k in 1:length(b)-5; b[k:k+5] == codeunits("abcdef") && (b[k:k+5] = codeunits(new)); end; b)
    @test haskey(E.read_zip(renamed("abcxyz"); most=10), "abcxyz")
    for name in ("../abc", "/abcde", "C:/abc", "..\\abc", "a/b/cd", "ab\0def"); @test occursin("file name", refused(() -> E.read_zip(renamed(name); most=10))); end
    twice = E.write_zip(["abcdef" => "x", "abcxyz" => "y"]); for k in 1:length(twice)-5; twice[k:k+5] == codeunits("abcxyz") && (twice[k:k+5] = codeunits("abcdef")); end
    @test occursin("file name", refused(() -> E.read_zip(twice; most=10)))
    @test occursin("more than 64", refused(() -> E.read_zip(E.write_zip(["f$k" => "" for k in 1:65]); most=10))) && length(E.read_zip(E.write_zip(["f$k" => "" for k in 1:64]); most=10)) == 64
    # A file that claims to be shorter than it is. Not more than the claimed length is read.
    bomb = E.write_zip(["a" => zeros(UInt8, 1_000_000)]); k = findlast(j -> bomb[j:j+3] == UInt8[0x50, 0x4b, 0x01, 0x02], 1:length(bomb)-3); bomb[k+24:k+27] = UInt8[10, 0, 0, 0]
    @test occursin("damaged", refused(() -> E.read_zip(bomb; most=1000)))
    # Every shortened or changed archive is refused in words. None raises another error.
    small = E.write_zip(["a.json" => "{\"x\": 1}", "b.csv" => "1,2\n"]); rng = Xoshiro(5)
    @test all(n -> !isempty(refused(() -> E.read_zip(small[1:n]; most=1000))), 0:length(small)-1)
    @test all(1:3000) do _
        b = copy(small); for _ in 1:rand(rng, 1:4); b[rand(rng, eachindex(b))] = rand(rng, UInt8); end
        why = refused(() -> E.read_zip(b; most=1000)); isempty(why) || startswith(why, "The archive cannot be read")
    end
end

@testset "records and messages" begin
    r = Data(); for (name, x) in ("digest" => "d", "results.points+" => 1, "results.points+" => 2, "results.run" => Data("a" => 1), "tables+" => 3); E.assemble!(r, name, x); end
    @test r == Data("digest" => "d", "results" => Data("points" => Any[1, 2], "run" => Data("a" => 1)), "tables" => Any[3])
    @test E.without_display(Data("a" => Any[Data("math" => 1, "text" => "x")], "svg" => "", "scene" => 2, "parts" => 3)) == Data("a" => Any[Data("text" => "x")])
    # Constants may have the names of display data. Where they are keys, nothing is left out. Everywhere else the display data is.
    names = Data(n => "3" for n in ("math", "parts", "scene", "svg", "text")); request_ = Data("constants" => Any["math", "svg"], "values" => names); formula, title = Data("math" => Any["mi", "x"], "text" => "x"), Data("parts" => Any["A"], "text" => "A")
    record = Data("request" => request_, "previous_request" => request_, "results" => Data("run" => Data("constants" => names, "status" => "completed"), "quantities" => Any[Data("title" => title, "lines" => Any[formula, formula])], "points" => Any[Data("scene" => 1, "values" => Any[formula])]),
        "figures" => Any[Data("id" => "a", "svg" => "<svg/>", "scene" => Data("layers" => Any[]), "title" => title, "record" => Data("legend" => Any["x"], "grids" => Any[Data("constants" => names), Data("constants" => names)])), Data("id" => "b", "svg" => "", "record" => Data())], "math" => 1)
    formula, title = Data("text" => "x"), Data("text" => "A"); saved = E.without_display(record)
    @test saved == Data("request" => request_, "previous_request" => request_, "results" => Data("run" => Data("constants" => names, "status" => "completed"), "quantities" => Any[Data("title" => title, "lines" => Any[formula, formula])], "points" => Any[Data("values" => Any[formula])]),
        "figures" => Any[Data("id" => "a", "title" => title, "record" => Data("legend" => Any["x"], "grids" => Any[Data("constants" => names), Data("constants" => names)])), Data("id" => "b", "record" => Data())])
    @test E.without_display(saved) == saved && haskey(record["figures"][1], "svg") && length(names) == 5                            # nothing else is lost when it is done again, and the record itself stays as it was
    io = IOBuffer(); E.write_message(io, Data("id" => 1), "{\"ä\":1}"); E.write_message(io, Data("id" => 2)); seekstart(io)
    @test E.read_message(io; most=100) == (Data("id" => 1), codeunits("{\"ä\":1}")) && E.read_message(io; most=100) == (Data("id" => 2), UInt8[]) && E.read_message(io; most=100) === nothing
    seekstart(io); @test occursin("longer than 5 bytes", refused(() -> E.read_message(io; most=5)))
    whole = take!(io); @test all(n -> E.read_message(IOBuffer(whole[1:n]); most=100) === nothing, 0:16)       # a process that ended while it was writing
    # The two programs share these formats and not only their names.
    @test E.pretty(Data("a" => Any[1, 2])) == "{\"a\":[1,2]}\n"
end
