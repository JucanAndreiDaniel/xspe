# src/lib/libcore - Rust's core library, declared once

Package `LIBCORE` (uses `CL` and `CORE`). Each module of `core` is one `defcore`
form: what the module declares and what each function does, after [RUSTSTD] and
[RUSTREF], in our own words. It is the Rust half of
[libc/README.md](../libc/README.md), and the same rules hold: a declaration
names no ISA, host, word size, byte order or representation and has no variant
for a target.

The forms are constants. The Rust front end
([tools/xcc/rust](../../../tools/xcc/rust/README.md), `core.lisp`) makes Rust
text of them when it is built and checks that text after each program, so each
declaration and each body is typed by the checker itself.

| File | Contents |
| --- | --- |
| `form.lisp` | `defcore` |
| `marker.lisp` | `Copy`, `Clone` and the impls of the primitive types, references and raw pointers |
| `cmp.lisp` | `PartialEq`, `Eq`, `PartialOrd`, `Ord`, `Ordering` |
| `option.lisp` | `Option`, `Result`, `mem::replace`, `From` |
| `ops.lisp` | The range types and the operator traits |
| `iter.lisp` | `Iterator`, `IntoIterator` and `Step` |
| `prelude.lisp` | the prelude |

## The form

```lisp
(defcore "module" (:clause "core::module") item...)
```

| Item | Shape |
| --- | --- |
| trait | `(:trait name generics supertraits member...)`; `(:private-trait name)` |
| struct | `(:struct name generics field...)`: `(name type)` or `(:pub name type)` |
| associated type | in a trait `(:type name bound...)`, in an impl `(:type name type)` |
| methods not declared | `(:missing name...)` in a trait |
| enum | `(:enum name generics (variant type...)...)` |
| impl | `(:impl generics trait-or-() self-type [:args (type...)] [:where ((name bound)...)] method...)` |
| function | `(:fn name generics params result [body])` |
| method | `(:fn name params result [body])`; without a body, the trait requires it |
| one item for each type | `(:each (name...) item...)`: `"$"` is the type |
| re-export | `(:use path)` |

A name is a string. A generic parameter is `"T"` or `("Rhs" :self)`, which is
`Self` when not written. A bound is `"Trait"` or `("Trait" type...)`. A type is a
string, `(:ref t)`, `(:mut t)`, `(:ptr t)`, `(:mutptr t)`, `(:unit)` or
`("Name" type...)`. A parameter is `:self`, `(:ref :self)`, `(:mut :self)` or
`(name type)`.

A body is a string (a name or a path), or `(:deref e)`, `(:not e)`,
`(:bin op a b)`, `(:call name e...)`, `(:mcall e name e...)`, `(:tuple e...)`,
`(:if c a b)`, `(:match e (pattern e)...)`, `(:loop)` (does not return: a panic)
or `(:intrinsic name)`, which the language cannot say: lowering must give it.

A method of the real `core` that is not declared here is refused by name when a
program calls it. Declare it with the same signature, or leave it out: a wrong
signature accepts a wrong program.
