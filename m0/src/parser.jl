# Reader for the portable grammar. Input is data: a hand-written tokenizer and
# recursive descent, with no use of Julia's own parser or evaluator.
#
#   sum     := product (("+" | "-") product)*
#   product := factor (("*" | "/") factor)*
#   factor  := "-" factor | power
#   power   := primary ("^" exponent)?
#   exponent:= integer | "(" "-"? integer ")"
#   primary := number | "pi" | name | function "(" sum ")" | "(" sum ")"
#
# Decimals such as 0.1 are read as the exact rational 1/10.

Base.@kwdef struct Limits
    max_file_bytes::Int = 65_536
    max_chars::Int = 2_000
    max_nodes::Int = 300
    max_depth::Int = 24
    max_exponent::Int = 32
    max_digits::Int = 80
    max_name::Int = 24
    max_constants::Int = 8
    max_relations::Int = 16
    max_points::Int = 400
end
const LIMITS = Limits()
# Saved result formulas are longer than inputs. Used only when reading an archive.
const RESULT_LIMITS = Limits(max_chars=200_000, max_nodes=50_000, max_depth=2_000,
                             max_exponent=10_000, max_digits=5_000)

mutable struct Reader
    s::String             # ASCII, checked on construction
    i::Int
    nesting::Int
    lim::Limits
end
function Reader(s::AbstractString, lim::Limits)
    length(s) > lim.max_chars && throw(LimitError("expression longer than $(lim.max_chars) characters"))
    isascii(s) || throw(ParseError("only ASCII input is accepted"))
    Reader(String(s), 1, 0, lim)
end

function peekc(r::Reader)
    while r.i <= ncodeunits(r.s) && r.s[r.i] in (' ', '\t'); r.i += 1; end
    r.i <= ncodeunits(r.s) ? r.s[r.i] : '\0'
end
accept!(r::Reader, c::Char) = peekc(r) == c ? (r.i += 1; true) : false
fail(r::Reader, what) = throw(ParseError("$what at position $(r.i) in \"$(first(r.s, 80))\""))
expect!(r::Reader, c::Char) = accept!(r, c) || fail(r, "expected '$c'")

function digits!(r::Reader)
    peekc(r); j = r.i
    while r.i <= ncodeunits(r.s) && isdigit(r.s[r.i]); r.i += 1; end
    r.i - j > r.lim.max_digits && throw(LimitError("number longer than $(r.lim.max_digits) digits"))
    r.s[j:r.i-1]
end

function read_sum(r::Reader)
    r.nesting += 1
    r.nesting > r.lim.max_depth && throw(LimitError("nesting deeper than $(r.lim.max_depth)"))
    a = read_product(r)
    while true
        if accept!(r, '+'); a = a + read_product(r)
        elseif accept!(r, '-'); a = a - read_product(r)
        else break end
    end
    r.nesting -= 1
    a
end
function read_product(r::Reader)
    a = read_factor(r)
    while true
        if accept!(r, '*'); a = a * read_factor(r)
        elseif accept!(r, '/'); a = a / read_factor(r)
        else return a end
    end
end
function read_factor(r::Reader)
    accept!(r, '-') || return read_power(r)
    r.nesting += 1
    r.nesting > r.lim.max_depth && throw(LimitError("nesting deeper than $(r.lim.max_depth)"))
    a = -read_factor(r)
    r.nesting -= 1
    a
end
function read_power(r::Reader)
    a = read_primary(r)
    accept!(r, '^') || return a
    paren = accept!(r, '(')
    negative = paren && accept!(r, '-')
    d = digits!(r)
    isempty(d) && fail(r, "expected an integer exponent")
    paren && expect!(r, ')')
    n = parse(BigInt, d)
    n > r.lim.max_exponent && throw(LimitError("exponent larger than $(r.lim.max_exponent)"))
    a = a^(negative ? -Int(n) : Int(n))
    peekc(r) == '^' && fail(r, "repeated power needs parentheses")
    a
end
function read_primary(r::Reader)
    c = peekc(r)
    if accept!(r, '(')
        a = read_sum(r); expect!(r, ')')
        return a
    elseif isdigit(c)
        whole = digits!(r)
        if r.i <= ncodeunits(r.s) && r.s[r.i] == '.'
            r.i += 1
            (r.i <= ncodeunits(r.s) && isdigit(r.s[r.i])) || fail(r, "expected digits after the point")
            frac = digits!(r)
            return num(parse(BigInt, whole * frac) // big(10)^length(frac))
        end
        return num(parse(BigInt, whole))
    elseif isletter(c)
        j = r.i
        while r.i <= ncodeunits(r.s) && (isletter(r.s[r.i]) || isdigit(r.s[r.i]) || r.s[r.i] == '_')
            r.i += 1
        end
        w = r.s[j:r.i-1]
        length(w) > r.lim.max_name && throw(LimitError("name longer than $(r.lim.max_name) characters"))
        w == "pi" && return PI
        k = findfirst(f -> string(f) == w, FUNCTIONS)
        if peekc(r) == '('
            k === nothing && fail(r, "unknown function '$w'")
            r.i += 1
            a = read_sum(r); expect!(r, ')')
            return node(FUNCTIONS[k], a)
        end
        k === nothing || fail(r, "function '$w' needs an argument")
        return var(Symbol(w))
    end
    fail(r, c == '\0' ? "unexpected end" : "unexpected character '$c'")
end

function check_size(a::Ex, lim::Limits)
    d = depth(a)
    d > lim.max_depth && throw(LimitError("expression depth $d exceeds $(lim.max_depth)"))
    n = node_count(a)
    n > lim.max_nodes && throw(LimitError("expression has $n nodes, limit $(lim.max_nodes)"))
    check_exponents(a, lim)
    a
end
function check_exponents(a::Ex, lim::Limits)
    a.head === :^ && abs(a.value) > lim.max_exponent &&
        throw(LimitError("exponent larger than $(lim.max_exponent)"))
    foreach(b -> check_exponents(b, lim), a.args)
end

"""
    parse_expression(s)

Read one expression in the portable grammar, for example `"a*cos(2*t)/3 + pi"`. A decimal number in
the text is read exactly, so `"0.1"` is 1/10.
"""
function parse_expression(s::AbstractString; limits::Limits=LIMITS)
    r = Reader(s, limits)
    a = read_sum(r)
    peekc(r) == '\0' || fail(r, "unexpected character '$(peekc(r))'")
    check_size(a, limits)
end

"""
    parse_relation(s)

Read two expressions with one of the signs <, <=, >, >= or != between them, for example `"a > 0"`.
"""
function parse_relation(s::AbstractString; limits::Limits=LIMITS)
    r = Reader(s, limits)
    a = read_sum(r)
    op = if accept!(r, '<'); accept!(r, '=') ? :<= : :<
    elseif accept!(r, '>'); accept!(r, '=') ? :>= : :>
    elseif accept!(r, '!'); expect!(r, '='); :!=
    else fail(r, "expected <, <=, >, >= or !=") end
    b = read_sum(r)
    peekc(r) == '\0' || fail(r, "unexpected character '$(peekc(r))'")
    Relation(check_size(a, limits), op, check_size(b, limits))
end
