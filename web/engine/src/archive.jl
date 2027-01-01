# Archives of a calculation as ZIP files. Both packages include this file. The writer stores a list
# of names with their contents. The reader accepts only small archives with plain names and never
# writes to the disk.

using CodecZlib: DeflateCompressor, DeflateDecompressorStream, transcode

const CRC_TABLE = [reduce((c, _) -> isodd(c) ? 0xedb88320 ⊻ (c >> 1) : c >> 1, 1:8; init=UInt32(n)) for n in 0:255]
crc32(b::AbstractVector{UInt8}) = ~foldl((c, x) -> CRC_TABLE[(c ⊻ x) & 0xff + 1] ⊻ (c >> 8), b; init=0xffffffff)
"A file name without folders outside the archive: letters, digits, dots, hyphens, underscores and single slashes."
plain_name(s) = length(s) <= 100 && occursin(r"^[A-Za-z0-9_-][A-Za-z0-9._-]*(/[A-Za-z0-9_-][A-Za-z0-9._-]*)?$", s)

"""
Pack pairs of a name and its contents, texts or bytes, into a ZIP file. The entries carry the fixed
date 1 January 1980, so equal contents give equal files.
"""
function write_zip(files)::Vector{UInt8}
    out, directory = IOBuffer(), IOBuffer(); count_ = 0
    put(io, xs...) = foreach(x -> write(io, htol(x)), xs)
    for (name, contents) in files
        plain_name(name) || throw(ArgumentError("invalid name in an archive: $name"))
        bytes = Vector{UInt8}(codeunits(contents isa AbstractString ? String(contents) : String(copy(contents))))
        packed = transcode(DeflateCompressor, bytes); at = UInt32(position(out)); count_ += 1
        head = (0x0014, 0x0800, 0x0008, 0x0000, 0x0021, crc32(bytes), UInt32(length(packed)), UInt32(length(bytes)), UInt16(ncodeunits(name)), 0x0000)
        put(out, 0x04034b50, head...); write(out, name, packed)
        put(directory, 0x02014b50, 0x0014, head..., 0x0000, 0x0000, 0x0000, UInt32(0), at); write(directory, name)
    end
    at, list = UInt32(position(out)), take!(directory)
    write(out, list); put(out, 0x06054b50, 0x0000, 0x0000, UInt16(count_), UInt16(count_), UInt32(length(list)), at, 0x0000)
    take!(out)
end
"""
The files of an archive as a dictionary. An archive with more than 64 files, with a name outside of
it, or whose contents exceed `most` bytes is refused.
"""
function read_zip(b::AbstractVector{UInt8}; most::Int)::Dict{String,Vector{UInt8}}
    bad(why) = throw(FormatError("The archive cannot be read: $why."))
    number(T, at) = at >= 0 && at + sizeof(T) <= length(b) ? ltoh(only(reinterpret(T, b[at+1:at+sizeof(T)]))) : bad("it ends early")
    tail = findlast(k -> number(UInt32, k) == 0x06054b50, max(0, length(b) - 65_557):length(b)-22)
    tail === nothing && bad("it is no ZIP file")
    tail += max(0, length(b) - 65_557) - 1; n = Int(number(UInt16, tail + 10)); at = Int(number(UInt32, tail + 16))
    n <= 64 || bad("it holds more than 64 files")
    out = Dict{String,Vector{UInt8}}(); total = 0
    for _ in 1:n
        number(UInt32, at) == 0x02014b50 || bad("its list of files is damaged")
        method, sum_, size_, whole = number(UInt16, at + 10), number(UInt32, at + 16), Int(number(UInt32, at + 20)), Int(number(UInt32, at + 24))
        lengths = Int.((number(UInt16, at + 28), number(UInt16, at + 30), number(UInt16, at + 32))); from = Int(number(UInt32, at + 42))
        at + 46 + lengths[1] <= length(b) || bad("it ends early")
        name = String(b[at+47:at+46+lengths[1]]); at += 46 + sum(lengths)
        isvalid(name) && endswith(name, '/') && continue
        isvalid(name) && plain_name(name) && !haskey(out, name) || bad("it contains an unexpected file name")
        (total += whole) <= most || bad("its contents are longer than $most bytes")
        number(UInt32, from) == 0x04034b50 || bad("a file in it is damaged")
        start = from + 30 + Int(number(UInt16, from + 26)) + Int(number(UInt16, from + 28))
        start + size_ <= length(b) || bad("it ends early")
        packed = b[start+1:start+size_]
        bytes = method == 0 ? packed : method == 8 ? inflated(packed, whole) : bad("it uses an unknown compression")
        bytes !== nothing && length(bytes) == whole && crc32(bytes) == sum_ || bad("the file $name is damaged")
        out[name] = bytes
    end
    out
end
"The contents of a compressed file, or nothing if they are damaged, whatever the decompressor says about it. No more than `whole` bytes and one are read."
inflated(packed, whole::Int) = try read(DeflateDecompressorStream(IOBuffer(packed)), whole + 1) catch e
    e isa InterruptException && rethrow()
    nothing
end
