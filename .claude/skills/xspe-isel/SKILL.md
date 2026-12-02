---
name: xspe-isel
description: "Add or extend a guest and host pair of xspe. It covers the host tiles, the cover, the e-graph, CEGIS, the SAT proofs, the sample checks and the recompiler glue. Use it when an instruction falls back to the interpreter, or when a covering changes. Use it also when you add a pair, a rewrite or a host layer."
---

# Instruction selection and the recompiler

`docs/isel.md` gives the pairs and their state. `docs/meta.md` gives the method (the search, the proofs, the costs).
`docs/rec.md` gives the recompiler. Nobody writes a translation rule by hand. The guest and host descriptions use
one vocabulary, and the matcher finds the host code.

## The rule that the maintainers enforce

Do not write a peephole, a shortcut, a special case or a selector by hand (PRs #44, #46, #54).
When the cover misses an instruction, find the reason:

| Reason | Fix |
| --- | --- |
| guest and host write one meaning with two forms | change one of them to the form of core (`docs/norm.md`) |
| an identity that is true on each host | a `defrewrite` in `src/isel/tile.lisp`, proved by SAT (`isel_egraph` proves each axiom) |
| several host instructions for one guest operation | the e-graph or CEGIS finds them (`search.lisp`) |
| the host lacks a tile | the tile comes from the semantics of the host instruction. Add the semantics, not a tile |
| the guest semantics is wrong or too wide | fix the guest semantics, then check it against the manual |

A pair declares only what is its own: the guest front, the memory model and the register map. Put each part that
two pairs share in the generic files (PRs #10 to #21).

## Where things are

| File | What |
| --- | --- |
| `symexec.lisp` | the semantics of a body as an expression tree |
| `tile.lisp`, `match.lisp` | the tiles of a host, the normal form, `defrewrite`, the cover (BURS with costs) |
| `guest.lisp`, `host.lisp` | the guest front and the host table of each DEFINSN ISA |
| `search.lisp` | one search driver with strategies: `cover-strategy`, `egraph-strategy`, `synth-strategy` |
| `egraph.lisp`, `synth.lisp` | saturation with the proved axioms, and CEGIS with holes |
| `prove.lisp` | bit-blast both sides, ask the CDCL solver of `tools/ctil/src/sat.c` |
| `verify.lisp` | `verify-plans`: the guest and the plan on random states, with aliased fields |
| `pair.lisp` | the shared pair driver: `insn-pair-tilings`, `prove-insn-pair`, `verify-insn-pair`, `lane-tilings` |
| `<host>.lisp` | a host layer: `x86.lisp`, `spv.lisp`, `rv64.lisp`, `mips.lisp` |
| `<guest><host>*.lisp` | a pair: `ppcx86*.lisp`, `spuspv*.lisp`, `rsxspv*.lisp`, `rv64rv64*.lisp`, `mipsmips.lisp`, `gcnspv*.lisp` |
| `src/rec/` | the x86-64 recompiler: `block`, `emit`, `gen`, `regmap`, and `ppcx86.lisp`, `ppcx86m.lisp` |

`src/isel/files.cmake` finds the files of a pair by their names: `<guest><host>*.lisp`, with the pair name of each
ISA (`spv` for SPIR-V). It sets `XSPE_ISEL_<PAIR>` for the tests.

## Add or extend a pair

1. Start from `rv64rv64.lisp`, the smallest pair. Read `docs/isa.md`, "The pair".
2. Write the guest front with the shared driver (`insn-pair-tilings`). It keeps instructions that write one
   register, or memory and nothing else. It computes the guards on the fields.
3. Give the memory model when the byte orders differ. Example: `guest-memory-model` in `ppcx86.lisp` reads a
   big-endian guest word as `bswap` of a host load.
4. Add a test in `tests/isel/` that prints each plan with `verified n/n`, and a proof test.
5. For a CPU host, add the recompiler glue in `src/rec/<guest><host>.lisp` and a register map (`docs/rec.md`).

## Proofs and samples

- SAT proves an integer covering write by write, under its guards. The register fields stay free, so the proof
  covers aliased registers. Today SAT proves each covering of the CPU pairs. Keep it so. A covering with only
  samples is a regression.
- The prover does not bit-blast a float rule. An identity of the operations or an exact case proves it, else the
  report says "not proved". A float rule with only samples stays a labelled secondary check, and the report counts
  it apart.
- A refuted covering is a bug in the guest semantics, the host semantics or a rewrite. Read the counterexample.
  Never remove the proof to make the test pass.
- Two multipliers in another operand order are hard for CDCL. The prover builds sums and products in one order
  (`docs/meta.md`, "Proofs"). Keep that order when you change `prove.lisp`.

## Tests

| Test | What | Time |
| --- | --- | --- |
| `isel_ppu`, `isel_tile`, `isel_spu` | the PPU and SPU coverings and their samples | 4 min for `isel_ppu` |
| `isel_prove`, `isel_prove_rv64` | each integer covering proved, wrong plans refuted | 7 min for `isel_prove` |
| `isel_egraph`, `isel_synth` | the axioms proved, saturation, CEGIS programs proved | 3 to 5 min each |
| `isel_rv64`, `isel_mips`, `isel_norm` | the identity pairs, the normalized forms as isel reads them | short |
| `isel_rsxspv*`, `isel_rsxshape` | the RSX programs to SPIR-V (`docs/shade.md`) | short, `_gpu` needs a device |
| `rec_enc`, `rec_diff` | the bytes of each emitter against its plan, and 50 programs interpreted and recompiled | 6 min, 1 min |
| `rec_bench`, `rec_disc` | the speed, and a disc interpreted and recompiled to the same state | `rec_disc` needs `XSPE_TEST_DISC` |

```sh
ctest --test-dir build -R 'isel_|rec_' -j3 --output-on-failure
```

- A change in the cover changes the plans in the golden files. Read each changed plan. A cost that goes up needs a
  reason.
- Give the counts in the PR body: coverings, proved, refuted, not supported, and the time of the solver.
- `rec_diff` compares the full state after each program: registers, CR, XER, LR, CTR, pc, the exception, memory.
  A new emitter must pass it with hot registers and with aliased operands.

## Costs

The price of each host form comes from the cost model of the build (`docs/cost.md`): `x86-form-cost`,
`spv-op-cost`, summed as `cost-units`. The golden files use the default models. A change for speed measures with
`rec_bench` and a disc run, before and after (`xspe-profile`).
