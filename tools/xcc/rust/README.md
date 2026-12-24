# The Rust front end: lexer, grammar, tree

Rust, **edition 2024**, after the Rust Reference [RUSTREF](../../../docs/refs.md).
This is a parser only. There is no macro expansion, name resolution, typing or
lowering, and the `xcc` binary does not take `.rs` files yet. Everything is in
the static subset ([docs/lisp.md](../../../docs/lisp.md#the-static-subset)).

| File | What it does |
| --- | --- |
| `package.lisp` | The package `xcc.rust` |
| `lex.lisp` | UTF-8 bytes to tokens, and the reasons of the refusals |
| `tree.lisp` | The tree (a structure of arrays), and the grammar's predicates and actions |
| `gram.lisp` | The grammar, for [the generator](../ebnf/README.md), LL(2) |
| `parse.lisp` | `rs-parse`, the report and `rs-dump` |

The caller puts the source in `*src*` and its length in `*nsrc*`. `rs-parse`
gives `+rs-ok+` with the file's node in `*root*`, `+rs-refused+` with `*why*`
and `*why-pos*`, or `+rs-syntax+` with `*fail-pos*` and `*fail-id*`.
`rs-report` writes one line: `ok`, or the line, the column and the reason.

## The tree

A node has a kind (`+n-...+`), flags (`+fl-...+`), its first token and the
token after its last one, an operator's token, and its children. A leaf is
`ident`, `lifetime`, `lit`, `doc` or `inner-doc`; its text is its token's.
A `tt` node is the token trees of a macro or an attribute, as a range of
tokens. An outer attribute and what it is on are the children of an
`attributed` node. A name alone in a pattern is a `pat-path`: name resolution
says whether it binds or names a constant.

## What LL(k) does not decide, and how it is decided

The generator refuses these, so each has a predicate (`? p ?`), a greedy
`]!`, or tokens cut differently. No rule uses the ordered choice `/`, so the
parser never backtracks.

| Place | Decision |
| --- | --- |
| `>>` closes two generic lists | `<` `>` `&` `\|` are tokens of one character, each marked when the next one touches it. The grammar joins them (`>>`, `<=`, `&&`, `\|=`). `as u32 <= x` compares |
| A block-like expression that starts a statement ends it, unless `.` or `?` follows | An action marks the statement as ended; each operator's loop asks `cont`. A macro with braces does the same, but not as a match arm's body |
| No struct literal in the head of `if`, `while`, `match`, `for` | A context flag, which each bracket clears and puts back (`struct-ok`) |
| `let` chains | `let` is an operand of `&&` only inside a condition or a guard (`let-here`); a node above an `&&` chain that holds a `let` is refused |
| An item or an expression at a statement's start (`const {`, `unsafe {`, `async {`, `union`, `macro_rules`, `safe`) | `item-start` and `fn-ahead` look at up to 6 tokens |
| `impl <T>` or `impl <T as Tr>::X` | `impl-generics`, the rule that rustc uses; the same for `where <` |
| `a::<T>` against `a < b`; `::` before another segment | `turbofish`, `more-seg`, `colon-args`, `type-args` |
| `Item = T` or `Item: B` among generic arguments | The type is parsed, then `=` or `:` makes it a binding; it must be one plain segment |
| `+` in bounds, with a trailing `+` | `more-bound` |
| `::`, `!`, `(` after a type; `(` after `.name`; `mut` after `&`; `else` | Greedy `]!` and `}!`, as rustc takes them |
| `'&' [ raw const ]` | `raw-ref` |
| Token trees | A hand loop (`skip-trees`) that balances the delimiters, not grammar rules |
| `t.0.1` | The lexer reads digits only after a `.` |

## What is refused

Each refusal names its reason and its place; nothing is skipped. Among them:

- Unstable features: `const` traits, impls, bounds and closures, `impl(...)`
  restrictions, specialization, negative impls, auto traits, trait aliases,
  extern types, `super let`, `f16`, `f128`, and each reserved keyword
  (`macro`, `try`, `gen`, `box`, `yield`, ...).
- **Non-ASCII identifiers.** rustc takes them. xcc has no XID tables yet.
- What rustc's parser takes and a later pass refuses: a body or a value that is
  missing or not allowed, a visibility in a trait or a trait impl, a bad
  literal suffix, a bare `A + B` type, `...` patterns, a variadic in a
  definition, an unknown fragment specifier.
- Nesting deeper than 512 rules (`+depth-cap+`), about 256 parentheses.

## Known gaps

The grammar refuses these, which rustc's parser takes, with a plain syntax
error: `&..x` and `&..` (a range with no start as the operand of `&`), and
`impl <'a + Tr>::X` (a bare trait object in a qualified path). It takes one
thing that rustc refuses: an operator after `..if c {} else {}` at the start
of a statement.

It does not check what rustc checks after parsing beyond the list above, for
example `..` two times in one tuple pattern, a `pub` enum variant, or the
repetitions of a macro's matcher (`$( )` needs `*`, `+` or `?`).

## Tests

`tests/xcc/rust/`: `xcc_rust_parse` (a tree for each production),
`xcc_rust_refuse` (each refusal and each recursion's cap) and `lower_xcc_rust`
(the parser lowered to C).

One measurement, not a test, against the sources of rust 1.100.1
(`20ddd01716a8`, MIT or Apache-2.0, not in the tree), with
`rustc -Z parse-crate-root-only` as the oracle:

| Files | rustc parses | Of those, this parser | rustc refuses | Of those, this parser refuses |
| --- | --- | --- | --- | --- |
| `library/**.rs` (2024) | 2024 | 1776 (87.8%) | 0 | - |
| `tests/ui/parser/**.rs` (920) | 222 | 162 (73.0%) | 698 | 696 |

In `library/`, each of the 248 files that is refused uses an unstable feature
or a compiler intrinsic with no body.
