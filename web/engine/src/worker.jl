# The loop of a calculation process. The service sends one task at a time through the standard
# input, and the process answers on the standard output. It keeps nothing of a task for the next one,
# writes no file, opens no connection and can be ended at any moment.
#
#   task         body of the message    answer
#   review       a request              the part `review`: normalized request, digest, interpretation
#   calculate    a request              the parts of the record, as soon as they exist
#   replay       a saved file           the parts of the new record, then the part `replay` with the comparison
#
# Every answer ends with a message that has the field `end`: `done`, `invalid` with the problems of the
# request, or `failed` with a message.

"What the review of a request shows before anything is calculated."
review(r::Request) = Data("request" => r.data, "digest" => r.digest, "interpretation" => interpretation(r), "revision" => revision(r))
"Answer one message. The sum of all parts must not be longer than the limit for the output."
function answer(head::AbstractDict, body::AbstractVector{UInt8}, output::IO)
    id = head["id"]; sent = 0
    function emit(name, value)
        name == "progress" && return write_message(output, Data("id" => id, "progress" => value))
        s = write_json(value); (sent += ncodeunits(s)) <= LIMITS.output_bytes || throw(LimitError("The results are longer than $(LIMITS.output_bytes ÷ 1_000_000) MB. Use fewer nodes or output times"))
        write_message(output, Data("id" => id, "part" => name), s)
    end
    finish(kind; more...) = write_message(output, Data("id" => id, "end" => kind, "memory" => resident(), (string(k) => v for (k, v) in more)...))
    try
        task = head["task"]
        if task == "replay"
            emit("replay", report_data(replay(body; emit)))
        else
            r = read_request(read_json(body; most=LIMITS.request_bytes)); task == "review" ? emit("review", review(r)) : calculate(r, emit)
        end
        finish("done")
    catch e
        e isa InvalidRequest ? finish("invalid"; issues=Any[Data("field" => x.field, "message" => x.message) for x in e.issues[1:min(end, 60)]]) :
            e isa FormatError ? finish("invalid"; issues=Any[Data("field" => "", "message" => e.msg)]) :
            finish("failed"; message=e isa PACKAGE_ERRORS ? explained(e) : "The calculation ended with an unexpected error of the type $(nameof(typeof(e))).")
    end
end

# ---- limits that the process keeps by itself ----
const MEMORY_EXIT, SERVICE_EXIT = 43, 44         # exit codes
"The memory in use, in bytes."
resident() = (x = Ref{Csize_t}(0); ccall(:uv_resident_set_memory, Cint, (Ptr{Csize_t},), x) == 0 ? Int(x[]) : 0)
exists(pid::Int) = ccall(:uv_kill, Cint, (Cint, Cint), pid, 0) == 0
"End the process if it needs more than `memory` bytes or if the service `parent` has ended."
function watch(parent::Int, memory::Int)
    while true
        sleep(0.2)
        resident() > memory && ccall(:_exit, Cvoid, (Cint,), MEMORY_EXIT)
        exists(parent) || ccall(:_exit, Cvoid, (Cint,), SERVICE_EXIT)
    end
end
"""
    serve(input, output; parent, memory)

Answer the messages from `input` until it ends. `parent` is the number of the process of the service and
`memory` the limit in bytes. The process runs with a priority below normal.

The calculations run in a thread of their own. The first thread, which also handles the timers,
stays free and can therefore end the process while a calculation is busy.
"""
function serve(input::IO, output::IO; parent::Int, memory::Int)
    ccall(:uv_os_setpriority, Cint, (Cint, Cint), 0, 10)
    Threads.threadpool() === :interactive && Threads.nthreads(:default) == 1 || error("The calculation process needs one interactive thread and one other thread.")
    errormonitor(@async watch(parent, memory)); environment()
    write_message(output, Data("id" => 0, "end" => "ready", "memory" => resident()))
    while true
        message = read_message(input; most=LIMITS.record_bytes)
        message === nothing && return
        wait(Threads.@spawn :default (answer(message..., output); GC.gc(false)))
    end
end
