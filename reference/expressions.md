# Expressions and domains

Every statement is built from exact expressions. An [`Ex`](#ex-type) consists of names, integers, fractions, $\pi$, the four operations, integer powers and the functions `sin`, `cos`, `tan`, `sqrt`, `abs`, `exp` and `log`. Nothing is cancelled when it is built, so the restrictions of the written form are known before any simplification.

| Name | Use |
|---|---|
| [`var`](#var), [`num`](#num), [`PI`](#pi-constant) | The parts of an expression. Integers and fractions beside an `Ex` become exact numbers by themselves. |
| [`parse_expression`](#parse_expression), [`parse_relation`](#parse_relation), [`text`](#text) | From a string to an expression and back |
| [`Relation`](#relation-type) | A hypothesis about constants, or a joint restriction of the domain |
| [`open_interval`](#open_interval), [`closed_interval`](#closed_interval), [`real_line`](#real_line), [`Interval`](#interval-type) | The values that a parameter may take |

## Examples

Write a fraction with `//`. In a text a decimal number stands for the exact fraction.

```julia-repl
julia> using DiffGeoJl

julia> t, a = var(:t), var(:a);

julia> e = (a*t + 1//2)/(t - 1)
(a*t + 1/2)/(t - 1)

julia> parse_expression("(a*t + 0.5)/(t - 1)") == e
true

julia> t/t
t/t

julia> 0.1*t
ERROR: ProblemError: floating-point constant 0.1 in exact input. Write a rational such as 1//10.
```

The last two arguments of `Interval` say whether an end is left out.

```julia-repl
julia> closed_interval(0, 2PI), open_interval(0, Inf), Interval(num(0), num(1), false, true)
([0, 2*pi], (0, inf), [0, 1))
```

Every name must be a parameter or a declared constant. Hypotheses that contradict each other are refused, but the program detects this in simple cases only.

```julia-repl
julia> curve([t, a*t], :t => real_line())
ERROR: ProblemError: a component uses undeclared or disallowed name(s): a

julia> curve([t, a*t], :t => real_line();
                     constants=[:a], assumptions=[Relation(a, :>, 0), Relation(a, :<, 0)])
ERROR: ProblemError: interval for a is empty or a single point
```

## Limits

An expression may have 2000 characters, 300 nodes, a depth of 24, exponents up to 32 and numbers of up to 80 digits. A statement may have 8 constants and 16 relations. A name has at most 24 letters, digits or underscores. Anything longer is refused, usually with a [`LimitError`](#limiterror-type). Results can be longer.

## Expressions

<!-- doc: Ex -->
### `Ex` (type)

An exact expression. Build one from [`var`](#var), [`num`](#num) and [`PI`](#pi-constant)
with `+`, `-`, `*`, `/`, integer powers and `sin`, `cos`, `tan`, `sqrt`, `abs`,
`exp`, `log`. Nothing is cancelled, so `t/t` stays a quotient that excludes zero.
<!-- end -->

<!-- doc: var -->
### `var`

```julia
var(name::Symbol)
```

`var(:t)` is the name `t` as an expression.
<!-- end -->

<!-- doc: num -->
### `num`

```julia
num(x)
```

`num(2)` and `num(1//3)` are exact numbers as expressions. Floating-point numbers are not accepted.
<!-- end -->

<!-- doc: PI -->
### `PI` (constant)

The number pi as an expression. The Julia constant `π` is accepted as well.
<!-- end -->

<!-- doc: parse_expression -->
### `parse_expression`

```julia
parse_expression(s)
```

Read one expression in the portable grammar, for example `"a*cos(2*t)/3 + pi"`. A decimal number in
the text is read exactly, so `"0.1"` is 1/10.
<!-- end -->

<!-- doc: text -->
### `text`

```julia
text(x)
```

Printed form of an expression, a relation, an interval or a condition. For an expression it is the
notation that [`parse_expression`](#parse_expression) reads.
<!-- end -->

## Hypotheses and intervals

<!-- doc: Relation -->
### `Relation` (type)

```julia
Relation(a, sign, b)
```

A relation between two expressions, such as `Relation(a, :>, 0)`. The signs are `:>`, `:>=`, `:<`,
`:<=` and `:!=`. As an assumption it is a hypothesis about constants, and as a joint relation it
restricts the domain.

Fields: `lhs`, `op`, `rhs`
<!-- end -->

<!-- doc: parse_relation -->
### `parse_relation`

```julia
parse_relation(s)
```

Read two expressions with one of the signs <, <=, >, >= or != between them, for example `"a > 0"`.
<!-- end -->

<!-- doc: Interval -->
### `Interval` (type)

```julia
Interval(lower, upper, lower_open, upper_open)
```

Interval with exact end points. `nothing` means unbounded. The last two arguments say whether an end
is left out, so `Interval(num(0), num(1), false, true)` contains 0 but not 1.

Fields: `lo`, `hi`, `lo_open`, `hi_open`
<!-- end -->

<!-- doc: open_interval -->
### `open_interval`

```julia
open_interval(a, b)
```

The interval from `a` to `b` without its ends. `-Inf` and `Inf` stand for a missing bound.
<!-- end -->

<!-- doc: closed_interval -->
### `closed_interval`

```julia
closed_interval(a, b)
```

The interval from `a` to `b` with both ends. `-Inf` and `Inf` stand for a missing bound.
<!-- end -->

<!-- doc: real_line -->
### `real_line`

```julia
real_line()
```

The interval from minus infinity to infinity.
<!-- end -->

## Errors

An inadmissible statement raises an error. An admissible one that has no value gives a result with a [status](README.md#statuses) instead.

<!-- doc: ProblemError -->
### `ProblemError` (type)

Error for a statement that is not admissible, for example with an undeclared name or a floating-point number.
<!-- end -->

<!-- doc: LimitError -->
### `LimitError` (type)

Error for a calculation that exceeds a size limit or that the polynomial library cannot finish.
<!-- end -->

<!-- doc: ParseError -->
### `ParseError` (type)

Error for text that [`parse_expression`](#parse_expression) or [`parse_relation`](#parse_relation) cannot read.
<!-- end -->

<!-- doc: UndefinedExpression -->
### `UndefinedExpression` (type)

An expression that is undefined for every value of its variables.
<!-- end -->

<!-- doc: BackendError -->
### `BackendError` (type)

Error for a derivative that Symbolics.jl returns in an unsupported form.
<!-- end -->
