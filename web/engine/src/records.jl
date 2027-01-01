# Data formats that the calculation engine and the service share: strict JSON, the digest of a
# request, the assembly of a record from its parts and the messages between two processes.
#
# Both packages include this file. It loads no mathematics, so the service can store a result,
# export it and pack it into an archive without an algebra system in its own process.

import JSON
import SHA

const REQUEST_SCHEMA = "DiffGeoJl.request.1"
const RECORD_SCHEMA = "DiffGeoJl.record.1"
const Data = Dict{String,Any}

"""
Limits of the calculator. The first group protects the service, the second one the engine. They are
stricter than those of the package, which a local Julia session does not need.
"""
const LIMITS = (;
    request_bytes=65_536, record_bytes=32_000_000, json_depth=16, output_bytes=32_000_000, image_bytes=12_000_000,
    title=120, points=16, follow=4, unknowns=6, curve_nodes=1001, surface_nodes=81,
    steps=400, trial_steps=20_000, tolerance=(1e-13, 1e-2))

"The data have the wrong form. `msg` can be shown to the reader."
struct FormatError <: Exception
    msg::String
end
Base.showerror(io::IO, e::FormatError) = print(io, e.msg)

# ---- JSON ----
"""
Check the structure of a JSON text before it is parsed. Nested lists and objects are limited, and
a name must not occur twice in one object, because a reader could keep either value.
"""
function check_structure(s::AbstractString, most::Int)
    names = Vector{Union{Nothing,Set{String}}}(); start = 0; escaped = quoted = false; last_ = ""; b = codeunits(s)
    for (k, c) in enumerate(b)
        if quoted
            escaped ? (escaped = false) : c == UInt8('\\') ? (escaped = true) : c == UInt8('"') && (quoted = false; last_ = String(b[start+1:k-1]))
        elseif c == UInt8('"')
            quoted = true; start = k
        elseif c == UInt8('{') || c == UInt8('[')
            push!(names, c == UInt8('{') ? Set{String}() : nothing)
            length(names) > most && throw(FormatError("The data are nested more than $most levels deep."))
        elseif c == UInt8('}') || c == UInt8(']')
            isempty(names) || pop!(names)
        elseif c == UInt8(':') && !isempty(names) && names[end] !== nothing
            occursin('\\', last_) && throw(FormatError("A name in the data contains an escape sequence."))
            last_ in names[end] && throw(FormatError("The name '$(first(last_, 40))' occurs twice in one object."))
            push!(names[end], last_)
        end
    end
end
"Every text must be valid Unicode and every number finite, in a type that JavaScript can represent."
function check_values(x)
    x isa AbstractDict ? foreach(check_values, values(x)) : x isa AbstractVector ? foreach(check_values, x) :
    x isa AbstractString ? (isvalid(x) || throw(FormatError("A text in the data is not valid Unicode."))) :
    x isa Union{Nothing,Bool,Int64} || x isa Float64 && isfinite(x) || throw(FormatError("A number in the data is out of range."))
    nothing
end
"Read JSON data of at most `most` bytes. Raises `FormatError` with a message for the reader."
function read_json(bytes::AbstractVector{UInt8}; most::Int, depth::Int=LIMITS.json_depth)
    length(bytes) > most && throw(FormatError("The data are longer than $most bytes."))
    s = String(copy(bytes))
    isvalid(s) || throw(FormatError("The data are not valid UTF-8."))
    check_structure(s, depth)
    x = try JSON.parse(s; dicttype=Data) catch e
        e isa Union{ArgumentError,BoundsError} || rethrow()
        throw(FormatError("The data are not valid JSON."))
    end
    check_values(x)
    x
end
read_json(s::AbstractString; kw...) = read_json(codeunits(s); kw...)
write_json(x) = JSON.json(x)

"JSON without spaces and with sorted names, so that equal data give equal texts."
canonical(x::AbstractDict) = "{" * join((JSON.json(k) * ":" * canonical(x[k]) for k in sort!(collect(keys(x)))), ",") * "}"
canonical(x::AbstractVector) = "[" * join(canonical.(x), ",") * "]"
canonical(x) = JSON.json(x)
"""
The identifier of a request, the SHA-256 of its canonical JSON text without the field `based_on`.
A request contains texts, whole numbers and truth values only, so other languages compute the
same one.
"""
digest(request::AbstractDict) = "sha256:" * bytes2hex(SHA.sha256(canonical(filter(p -> p.first != "based_on", request))))

# ---- records ----
"""
Add a part to a record. `results.points` names a place below `results`. A name that ends in `+`
appends to the list at this place. The engine sends its results in such parts, so a calculation
that is stopped leaves a record of what was finished.
"""
function assemble!(record::Data, name::AbstractString, value)
    path = split(rstrip(name, '+'), '.'); at = record
    for key in path[1:end-1]; at = get!(Data, at, String(key))::Data; end
    endswith(name, '+') ? push!(get!(Vector{Any}, at, String(path[end])), value) : (at[String(path[end])] = value)
    record
end
"What the browser needs for the display only: the typeset form of a formula or a title, and the drawing of a figure. It is derived from the rest and is not saved."
const DISPLAY = ("math", "parts", "scene", "svg")
"""
Places of a record that hold no display data and are saved as they are. Here the names of constants are
keys, and a constant can have any name, also `math` or `scene`.
"""
const KEPT = ("request", "previous_request", "results.run", "figures.record")
"""
    without_display(record)

The record as it is saved. `place` is the place of `x` in the record, without the numbers of lists.
"""
without_display(x::AbstractDict, place="") = place in KEPT ? x : Data(k => without_display(v, isempty(place) ? k : "$place.$k") for (k, v) in x if !(k in DISPLAY))
without_display(x::AbstractVector, place="") = Any[without_display(v, place) for v in x]
without_display(x, place="") = x

# ---- messages between two processes ----
# A message is a short head in JSON and a body, which is JSON or the bytes of a file. The service
# passes the results of a calculation on without reading them, so the body stays as it is.

"Write a message as the lengths of its head and body in four bytes each, followed by both."
function write_message(io::IO, head::AbstractDict, body::AbstractVector{UInt8}=UInt8[])
    h = codeunits(write_json(head)); out = IOBuffer(; sizehint=length(h) + length(body) + 8)
    write(out, hton(UInt32(length(h))), hton(UInt32(length(body))), h, body); write(io, take!(out)); flush(io)
    nothing
end
write_message(io::IO, head::AbstractDict, body::AbstractString) = write_message(io, head, codeunits(String(body)))
"Read a message whose body has at most `most` bytes. Returns the head and the body, or nothing at the end of the stream."
function read_message(io::IO; most::Int)
    lengths = read(io, 8)
    length(lengths) == 8 || return nothing
    h, n = Int.(ntoh.(reinterpret(UInt32, lengths)))
    h <= 1_000_000 && n <= most || throw(FormatError("A message is longer than $most bytes."))
    head, body = read(io, h), read(io, n)
    length(head) == h && length(body) == n ? (read_json(head; most=h), body) : nothing
end
