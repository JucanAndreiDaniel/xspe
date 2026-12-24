# The C++ front end: lexer, grammar, tree

C++23 [N4950](../../../docs/refs.md) with GNU extensions. This is a parser
only: there is no typing, no template instantiation and no lowering, and the
`xcc` binary does not take C++ files. Everything is in the static subset
([docs/lisp.md](../../../docs/lisp.md#the-static-subset)). `cxxparse [--tree]
FILE` writes `ok`, the tree, or the place and the reason (exit 0, 1 refused or
a syntax error, 2 the file or the preprocessor).

The preprocessor is xcc's (`src/pp.lisp`, `src/ppdir.lisp`). With `(pp cxx)`
set it also reads raw strings, literal suffixes, `::`, `.*`, `->*` and `<=>`.
`cxx-preprocess` defines `__cplusplus` as 202302L.

| File | What it does |
| --- | --- |
| `package.lisp` | The package `xcc.cxx` |
| `lex.lisp` | Preprocessing tokens to the grammar's tokens, and the reasons of the refusals |
| `tree.lisp` | The tree (a structure of arrays) |
| `names.lisp` | The scoped name table |
| `sema.lisp` | The grammar's predicates and actions, checkpoints, the operator stack |
| `gram.lisp` | The grammar, for [the generator](../ebnf/README.md), LL(1) with predicates |
| `parse.lisp` | Held-back member bodies, `cxx-parse`, the report and the dump |
| `main.lisp`, `cxx.cmake` | The program `cxxparse` |

## Name knowledge

The grammar of C++ needs to know what a name is. `names.lisp` keeps, for each
scope (namespace, class, template parameters, parameters, block,
enumeration), the bits of each name: type, template, namespace, object,
concept, dependent. A scope also searches its base classes, its using
directives and its inline namespaces. Predicates ask it (`starts-type`,
`qn-scan`, `template-here`); actions declare names. There is no typing and no
overload resolution.

A name in a dependent scope is a type only after `typename`, or where
[temp.res.general] lets `typename` be left out. A qualified name that the table
does not find, before another name or on the right of `using X =`, is taken as
a type of a base that is not searched.

## Trials

These places use an ordered choice (`/`) or a predicate that parses and then
rewinds: a statement that may be a declaration or an expression
([stmt.ambig]), a condition, a template argument (type-id or expression), a
cast or a parenthesised expression, `sizeof`, `alignof`, `typeid` and
`typeof`, a `new` placement or a parenthesised type, and a parameter list or an
initializer ([dcl.ambig.res]). A checkpoint holds the token, the tree, the
contexts, the names and the scopes.

A member function's body is skipped, and parsed when the outermost class is
complete ([class.mem]).

## The operator stack

Binary operators use a precedence stack (`sema.lisp`), not the generator's
`{ @left }`. `@left` picks an operator by its token kind only. In C++ the kind
is not enough: `>` closes a template argument list in one place and is `>`,
`>>` or `>=` in another, and `&&` before `...` belongs to a fold.

## What is refused

Each refusal names its place. Modules and module declarations, a fold operand
without parentheses, a declaration without a type, unbalanced brackets, a
character that starts no token, an unterminated literal, and a full capacity
have their own reasons. Anything else is `no rule takes`.

## Known limits

- After `x.` or `x->`, the parser takes `<` as a template argument list from
  the names that were declared as member templates anywhere.
- Default arguments and default member initialisers are not held back to the
  end of the class.
- Dependent base classes are not searched.
- A partial specialisation's members are searched through the template's name.
- The preprocessor has no digraphs, no alternative tokens in `#if`, no
  `__has_cpp_attribute` and no non-ASCII identifiers. A raw string that
  crosses a streamed chunk can be refused. A line marker inside a macro's
  arguments (some `g++ -E` output) is refused.
- There are no C++ standard headers: `#include <...>` finds only xcc's C
  built-ins.
- Semantic rules are not checked. The parser accepts some ill-formed programs
  that need typing to refuse.

## Test

`ctest -R '^xcc_cxx_'` (`tests/xcc/cxx/`): trees in `xcc_cxx_tree`, refusals in
`xcc_cxx_refuse`.
