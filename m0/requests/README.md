# Saved requests for the M0 trial

These three requests are independent inputs for the Julia tests in [portable.jl](../test/portable.jl). The [parser](../src/parser.jl) defines the expression grammar. Endpoints and constants are strings so that `7*pi/4` and `1/3` stay exact.

The files in [results](../results) serve as replay fixtures. `hole_changed.archive.toml` is deliberately inconsistent and should fail replay.

The [explorer requests](../../docs/requests) use the same format with denser sampling. The polar example there includes the two poles to test rank loss. The open domain in `b2_sphere.toml` excludes them before evaluation.
