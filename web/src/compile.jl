# The first page and the first archive should not wait for the compiler. Their code is compiled when the
# package is installed, with a service without calculation processes and a small record written by hand.

function sample_job(s::Service, key::String)::Job
    formula = Data("text" => "y = 1", "latex" => "y = 1"); condition = merge(formula, Data("status" => "proved", "witness" => Any["y = 1"], "constant" => false)); check = Data("title" => "Check", "status" => "refuted", "interval" => formula, "functions" => Any[formula],
        "equations" => Any[merge(formula, Data("equation" => "y", "status" => "nonzero"))], "initial" => Any[], "conditions" => Any[condition], "reason" => "")
    quantity = Data("id" => "speed", "title" => "Speed", "status" => "conditional", "lines" => Any[formula], "entries" => Any[Data("name" => "y", "value" => "1")], "conditions" => Any[condition], "convention" => "y", "rules" => Any["y"], "reason" => "y")
    parts = ["schema" => RECORD_SCHEMA, "request" => Data("schema" => REQUEST_SCHEMA, "kind" => "equations", "title" => "Sample", "parameters" => Any["t", "y"], "values" => Data()), "digest" => "sha256:" * "0"^64,
        "environment" => Data("versions" => Data("julia" => "1"), "rules" => "y", "revision" => "0", "platform" => "y", "source" => "y"),
        "interpretation" => Data("statement" => Any[formula], "domain" => Any[formula], "hypotheses" => Any[], "inferred" => Any[condition], "conventions" => Any["y"]), "results.quantities+" => quantity,
        "results.points+" => Data("label" => "P1", "at" => Any[formula], "values" => Any[merge(formula, Data("id" => "position", "title" => "Position", "status" => "valid", "reason" => "", "numbers" => Any[1.0]))]), "results.checks+" => check,
        "results.exact_solution" => Data("status" => "verified", "reason" => "", "branches" => Any[Data("case" => "y", "line" => formula, "check" => check)]),
        "results.run" => Data("status" => "completed", "reason" => "", "diagnostics" => Data("solver" => "y", "abstol" => 1e-9, "reltol" => 1e-9, "type" => "Float64")),
        "tables+" => Data("id" => "samples", "title" => "Samples", "columns" => Any[Data("id" => "t", "kind" => "exact", "title" => "t"), Data("id" => "y", "kind" => "number", "title" => "y")], "rows" => Any[Any["1/2", 0.5], Any["1", nothing]]),
        "figures+" => Data("id" => "solution", "title" => "Solution", "kind" => "plane", "svg" => "<svg/>", "caption" => Any["y"], "record" => Data()), "outcome" => Data("status" => "finished")]
    j = Job(random_key(), 1, key, "calculate", UInt8[], :running, "", "", Any[], [name => Vector{UInt8}(write_json(x)) for (name, x) in parts], 0, time(), 0.0); settle!(j, :finished); push!(s.clients[key].jobs, j); j
end
"Load the page as a browser does, send a request, read a result and save it."
function rehearse()
    s = start(; port=0, workers=0)
    try
        ask(method, path, head=[], body=UInt8[]) = HTTP.request(method, s.address * path, ["Origin" => chop(s.address), "Sec-Fetch-Site" => "same-origin", head...], body; status_exception=false, retry=false)
        foreach(path -> ask("GET", path), ("", "main.js", "api/info", "api/presets", "none")); head = ["X-DiffGeoJl-Key" => read_json(ask("POST", "api/session").body; most=1000)["key"]]
        ask("POST", "api/jobs?task=review", head, "{}"); id = sample_job(s, last(only(head))).id; ask("GET", "api/jobs/$id?since=0&wait=1", head); ask("GET", "api/jobs/$id/files/record.json", head)
        ask("POST", "api/jobs/$id/archive", head, write_json(Data("view" => Data("scale" => 1.0), "image" => "data:image/png;base64,iVBORw0KGgoAAAAN"))); ask("DELETE", "api/session", head)
    finally
        close(s)
    end
end
@compile_workload begin
    try rehearse() catch e; @debug "The service is compiled when it is started." exception = e end           # nothing depends on it
end
