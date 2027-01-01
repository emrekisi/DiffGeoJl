"""
    DiffGeoJlWeb

The service of the local web calculator (milestone M5). It listens on this computer only, gives the
page to the browser, and passes requests to separate processes that calculate with DiffGeoJl. The
service itself loads no mathematics and never reads a formula. Start it with

    julia --startup-file=no --project=web web/serve.jl

or from Julia with [`start`](@ref) and `close`.
"""
module DiffGeoJlWeb

import HTTP, Sockets
using Base.CoreLogging: NullLogger, with_logger
using Base64: base64decode
using PrecompileTools: @compile_workload
using Random: RandomDevice

include("../engine/src/records.jl")
include("../engine/src/archive.jl")
include("../engine/src/export.jl")
include("jobs.jl")
include("workers.jl")
include("server.jl")
include("compile.jl")

end
