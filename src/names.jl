# Help texts for the exported names that come from M0 without one.

@doc """
An exact expression. Build one from [`var`](@ref), [`num`](@ref) and [`PI`](@ref)
with `+`, `-`, `*`, `/`, integer powers and `sin`, `cos`, `tan`, `sqrt`, `abs`,
`exp`, `log`. Nothing is cancelled, so `t/t` stays a quotient that excludes zero.
""" Ex
@doc "`var(:t)` is the name `t` as an expression." var
@doc "`num(2)` and `num(1//3)` are exact numbers as expressions. Floating-point numbers are not accepted." num
@doc "The number pi as an expression. The Julia constant `π` is accepted as well." PI
@doc "Printed form of an expression, a relation, an interval or a condition." text
@doc "`Relation(a, :>, 0)` states a hypothesis. The other signs are `:>=`, `:<`, `:<=` and `:!=`." Relation
@doc "`open_interval(a, b)` leaves out both ends. `-Inf` and `Inf` stand for a missing bound." open_interval
@doc "`closed_interval(a, b)` contains both ends. `-Inf` and `Inf` stand for a missing bound." closed_interval
@doc "The interval from minus infinity to infinity." real_line
@doc """
A scalar result. `value` is the formula, or `nothing`. `status` is
`:valid_on_domain`, `:conditional`, `:undefined` or `:not_established`.
`conditions` lists what the formula needs, each as a [`Condition`](@ref).
""" Quantity
@doc """
One condition of a result. `status` is `:proved`, `:assumed`, `:contradicted` (it
fails somewhere on the domain, at `witness` if a point is known) or `:unresolved`.
""" Condition
@doc """
Exact value at a point, or the reason there is none. `status` is `:valid`,
`:outside_domain`, `:undefined`, `:not_established`, `:undecided` or `:invalid_point`.
""" PointResult
@doc "Error for a statement that is not admissible, for example with an undeclared name or a floating-point number." ProblemError
@doc "Error for a calculation that exceeds a size limit or that the polynomial library cannot finish." LimitError
@doc "Error for text that [`parse_expression`](@ref) or [`parse_relation`](@ref) cannot read." ParseError
@doc "Error for a derivative that Symbolics.jl returns in an unsupported form." BackendError
