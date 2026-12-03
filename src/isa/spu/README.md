# src/isa/spu — the SPU and its MFC

| File | Contents |
|---|---|
| `state.lisp` | `spu` struct, its `defregs spu` (GPR, FPSCR, SRR0), `ls-read`/`ls-write`/`slot32`/`pref32`/`lane-mask`, `(defisa spu)`, `defcontrol spu`, `defexceptions spu`, `defspu` (instruction forms); `gpr` is a deprecated alias for code outside an instruction |
| `alu.lisp` | integer, logical, constants, shifts/rotates (lane and quadword), compares, selb/shufb, gather/fsm, insertion controls |
| `float.lisp` | single and double precision, conversions, FPSCR: core's IEEE primitives (docs/float.md) with the SPU's rules |
| `ls.lisp` | lqd/lqx/lqa/lqr, stqd/stqx/stqa/stqr |
| `ctl.lisp` | branches, hints, stop/stopd, halts, nop/lnop/sync/dsync, mfspr/mtspr |
| `mfc.lisp` | MFC command queue, DMA get/put/list, getllar/putllc/putlluc, tag groups |
| `chan.lisp` | rdch/wrch/rchcnt, channel counts and logic, PPU-side mailbox/signal helpers |
| `exec.lisp` | `spu-execute`, `spu-decode`, `spu-step`, `spu-start`, `spu-run` |
| `asm.lisp` | compile-time assembler `spu-assemble`, `spu-load-program` |

## Coverage

All 199 SPU ISA 1.2 instructions (every opcode the SPU decoder knows) have a
`definsn`. `tests/isa/spu/isa.lisp` checks that each decodes to itself.

## Conventions

* **Registers** are core's forms inside an instruction (`(reg gpr ra)`,
  `(set-reg gpr rt v)`, `(reg fpscr)`; docs/norm.md, topic 1).
* **Lanes** are big-endian (`src/core/vec.lisp`): word lane 0 is the
  preferred slot; the halfword preferred slot is halfword lane 1 (bytes 2-3).
  Semantics use `vmap`/`vlanes-be`/`lane-be`/`vsplat` and the `bits.lisp` forms.
  Results that go only to the preferred slot are `(pref32 x)` (0 elsewhere).
* **Shifts** are exact integer shifts cut to the lane width
  (`(wrap 32 (ash x n))`, `(ash x (- n))`): counts that reach the width give
  0 (or the sign fill), whatever a host does with oversized shifts.
* **Local store**: every address wraps modulo 256 KiB; quadword accesses mask
  with `0x3FFF0`, branch targets with `0x3FFFC`. Every write into it from
  the SPU's side (the stores' `set-mem`, `spu-ls-store`, which `ls-write`
  is, and the MFC's get, list get and getllar) ends with the space's write
  hook `(spu-mem-wrote cpu addr nbytes)` (`defmem spu`), once per write:
  nothing here, and the recompiler's table of LS code (`src/rec/lcode.lisp`)
  when the build has one (test `spu_lswrite`).
* **Single precision**: exponent 255 is ordinary (no inf/NaN), denormal
  operands are 0, results below 2^-126 are +0, every result is truncated,
  zero results are +0, overflow saturates to `sign|0x7FFFFFFF`.
  fma/fms/fnms round once (fused). Compares use the same extended range.
  Written as a double-precision primitive rounded toward zero, then
  truncated to 24 bits (`spu-wide`, `spu-narrow`).
* **Double precision**: IEEE 754, rounding mode per lane from the FPSCR
  (lane 0 bits 20:21, lane 1 bits 22:23; 0 RN, 1 RZ, 2 RP, 3 RM), denormal
  operands read as signed zero, denormal results are produced, any NaN
  result is the default NaN `0x7FF8000000000000`.
* **FPSCR**: the single-precision OVF UNF DIFF and DBZ, the double-precision
  OVF UNF INX INV NAN DENORM, per slice, sticky until fscrwr. An hle build
  does not set the single-precision ones (`fpscr-or`): a program that reads
  them with fscrrd sees what fscrwr last wrote there (0 from reset).
* **Execution**: `spu-step` sets `npc = pc + 4` (`step-begin`), runs the
  instruction, then `pc = npc` (`step-end`); a branch is core's `branch-to`
  (`defcontrol spu`: 18-bit, word aligned), relative targets `pc-rel`.
  Status flags: `+spu-running+` 1, `+spu-stopped+` 2, `+spu-halted+` 4,
  `+spu-waiting+` 8, `+spu-invalid+` 0x40; an invalid instruction is
  `(raise :illegal)`, which `defexceptions spu` makes halted and invalid.
  `stop`/`stopd` clear running, set stopped and store the 14-bit code in
  `stop-code` (stopd: 0x3FFF); `npc` points after the stop.
* **Channels**: a read from (write to) a channel whose count is 0 stalls:
  status `+spu-waiting+`, `wait-ch` = channel, `npc = pc`. `spu-run`
  resumes it when the channel's count is nonzero, and the rdch/wrch runs
  again. The PPU side uses `spu-write-in-mbox`, `spu-read-out-mbox`,
  `spu-write-signal`.
* **MFC**: writing MFC_Cmd enqueues and drains at once (synchronous DMA, in
  order). Main memory only through `mem-read`/`mem-write`, EA = EAL.
  A bad size/alignment sets `mfc-error` (0x100 | cmd) and halts the SPU.
* **Assembler**: `(spu-assemble '(lbl (il 3 10) (brnz 3 lbl) (stop 0)))`.
  Operand order is each definsn's `:asm`; `lqd rt off ra` takes a byte
  offset, `cflts rt ra scale` the scale, branch operands labels.

## TODO

* frest/frsqest/fi: the hardware's table estimates (now the exact result,
  with fi passing it through).
* fi's own flags (it passes its operand through), interrupts (D/E bits, iret
  with real SRR0 flows), the decrementer counting, SPU_RdMachStat.
* MFC: asynchronous completion and real queue occupancy, list
  stall-and-notify suspension and MFC_WrListStallAck, sndsig to other SPUs,
  the PPU proxy command queue, barrier/fence ordering once asynchronous,
  lock-line reservation loss events from other writers.
