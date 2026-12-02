---
name: xspe-ctil
description: "Take a ctil failure to a minimal case, a fix in ctil and a test of ctil. A failure is a reader or evaluator error, a refusal to lower, wrong C or a trap. Use it when ctil rejects or lowers wrong Lisp that the static subset allows. Use it also when you change tools/ctil."
---

# Fix ctil, not the description

ctil (`tools/ctil/`, C99) reads, evaluates and lowers the description (`docs/ctil.md`). When ctil fails on Lisp
that `docs/lisp.md` allows, the bug is in ctil. Do not flatten a macro, inline a function by hand, or change the
description to get past it. The description must stay readable, and it must load in ECL the same way.

## 1. Find the step that fails

| Symptom | Step | File |
| --- | --- | --- |
| `ctil: <file>:<line>: ...` from `--read` | the reader | `tools/ctil/src/reader.c` |
| an error from `--eval` (undefined function, wrong type, macro error) | the evaluator, the builtins or the prelude | `eval.c`, `builtin.c`, `tools/ctil/lisp/prelude.lisp` |
| a refusal from `--emit` (`... at run time needs ...`) | the lower | `lower.c` |
| the C does not compile, or has a warning | the lower, or a resolute | `lower.c`, `tools/ctil/resolute/` |
| the C runs and differs from `--eval`, or traps | the lower, or `ctilrt.h` | `lower.c`, `tools/ctil/resolute/common/ctilrt.h` |
| a crash of ctil itself | the GC or a root | `obj.c`, `CTIL_GC_STRESS=N` |

First decide if the Lisp is in the static subset. A closure as a value, `flet`, `labels`, a special binding,
multiple values, `catch` and `unwind-protect` are not available at run time (`docs/ctil.md`, "Not yet"). For these,
the refusal is correct. Then change the description, or extend ctil on purpose with the maintainer.

## 2. Make a minimal case

Copy the form that fails into a new file in the scratchpad. Remove forms until the error goes away, and keep the
last file that fails.

```sh
build/tools/ctil/ctil --read  case.lisp
build/tools/ctil/ctil --eval  case.lisp
build/tools/ctil/ctil --emit  case.c case.lisp && cc -std=c99 -ffp-contract=off -Wall -Wextra -Werror \
  -Itools/ctil/resolute/common -Itools/ctil/resolute/unix case.c tools/ctil/resolute/unix/unix.c -lm -o case
ecl --norc -q --load case.lisp --eval '(ext:quit 0)'   # the reference: ctil must give the same output
```

- Find the ctil binary with `find build -name ctil -type f` if the path differs.
- A lowered case needs an entry: `(define-entry main "main" () ...)`, and `#-ctil (main)` at the end for ECL.
- A case that needs core loads `src/core/*.lisp` first, in the order of `src/files.cmake`.
- `CTIL_GC_STRESS=1` makes a GC bug show at once. `CTIL_GC_STATS=1` prints each collection.
- `-DCTIL_UNCHECKED` on the C compile removes the overflow checks. Use it only to find out if a trap is a check.

## 3. Fix ctil

- An integer has an exact type in ctil. A trap at run time is a real overflow, as a safe Common Lisp signals it.
  First check the Lisp: a register result needs `wrap`, `ldb` or `logand` of a mask.
- An expansion has a cache for each form, and a collection clears the cache. A fix that keeps a pointer over a
  collection must register a root.
- Keep ctil machine-neutral. Do not put the name of a machine, an ISA or a package of `src/` in ctil or a resolute.
  A name that the generated C shares with a resolute uses the prefix (`CTIL_N(name)`, `CTIL_ENV("NAME")`).
- Keep the C99 of ctil and of the generated code clean under `-Wall -Wextra -Werror`, with GCC and Clang.

## 4. Add the test of ctil

| What the case shows | Where | Test name |
| --- | --- | --- |
| the reader accepts or rejects a form | `tests/reader/err_<name>.lisp` and `.out` | `reader_err_<name>` |
| the evaluator rejects a form | `tests/eval/err_<name>.lisp` and `.out` | `eval_err_<name>` |
| the evaluator gives a value | add a check to `tests/eval/basic.lisp`, `package.lisp`, `menv.lisp` or `shadow.lisp` | `eval_basic` and the others |
| the lower refuses a form | `tests/reject/<name>.lisp` and `.out` | `reject_<name>` |
| the lower gives correct C | `tests/lower/<name>.lisp`, a line `xspe_lower_test(<name> ...)` in `tests/CMakeLists.txt` | `lower_<name>` |

- A new `err_*.lisp` or `reject/*.lisp` gets its test at the next configure. A new evaluation file needs its name
  in the `foreach` of `tests/CMakeLists.txt`.
- The `.out` file holds stdout, then stderr, then `[exit N]`. Paths show as `<src>` and `<bin>`. Accept it with
  `XSPE_ACCEPT` (the `xspe-test` skill), and read it.
- Show that the test fails before the fix.

## 5. Check the whole description

A change to the evaluator or the lower changes how each area lowers.

```sh
ctest --test-dir build -R '^(reader_|eval_|reject_|lower_)' --output-on-failure
ctest --test-dir build -j3
cmake -B build -DXSPE_ECL_ORACLE=ON && ctest --test-dir build -L oracle -j3
```

- Run the oracle after each change to the evaluator or to the semantics of a Common Lisp form.
- A golden file of a lowering test that changes must change for a reason that you can name. Read each line.
- Measure the time of the lower of the binary before and after a change to `lower.c` (`xspe-profile`).
