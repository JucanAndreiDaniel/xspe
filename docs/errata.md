# Chip Errata, Quirks and Bans

A chip's known hardware faults, microarchitecture penalties, driver/firmware quirks, and untried-hardware bans are declared once as rows of its model (`src/core/errata.lisp`, `XSPE_CORE_ERRATA`, `#4286`). Start-up refusals, cost-model prices, instruction/path substitutions, waits, flushes, and the table below are derived from those rows so no presenter or ISA backend names a fault by itself.

## Index

* [The form](#the-form)
* [Blame, severity and source](#blame-severity-and-source)
* [Consequences and queries](#consequences-and-queries)
* [Verification](#verification)
* [Known rows](#known-rows)

## The form

Each row is declared with `deferrata` (package `CORE`, loaded via `XSPE_CORE_ERRATA` so no plan search reads it):

```lisp
(deferrata name
  :models (model ...)         ; or :model model (each must exist in src/isa/)
  :steppings :all             ; :all, string, or list of strings
  :revisions :all             ; :all, string, or list of strings
  :driver nil                 ; kernel/user driver name(s)
  :firmware nil               ; firmware/microcode version(s)
  :kernel nil                 ; kernel version(s)
  :blame :chip                ; :chip :driver :firmware :ours :unknown :untried
  :issue nil                  ; required when :blame is :ours
  :worst :slow                ; :slow :wrong-result :lost-channel :hung-card :hung-desktop :unknown
  :what "..."                 ; what happens on the affected chip/driver
  :source (...)               ; (:doc ...), (:driver ...), (:run ...), (:both ...), or (:none ...)
  :test nil                   ; test or probe that shows it
  :needs-card nil             ; t when running :test requires the real hardware
  :lifts nil                  ; (:run "..." :card "..." [:issue N]); required for :refuse, :ours, :untried
  :effect (...))              ; (:refuse ...), (:price ...), (:substitute ...), (:wait ...), or (:flush ...)
```

## Blame, severity and source

| Field | Values | Rule |
|---|---|---|
| `:blame` | `:chip`, `:driver`, `:firmware`, `:ours`, `:unknown`, `:untried` | `:ours` requires `:issue` (its ban ends with the repair); `:untried` is a first-class state for untested hardware |
| `:worst` | `:slow`, `:wrong-result`, `:lost-channel`, `:hung-card`, `:hung-desktop`, `:unknown` | `erratum-safe-interactive-p` returns `nil` for `:hung-card` and `:hung-desktop` |
| `:source` | `(:doc "...")`, `(:driver "...")`, `(:run :date ... :card ... [:program ...] [:kernel-msg ...])`, `(:both doc run)`, `(:none "...")` | `(:run ...)` records the date, card, program and kernel message so the observation can be reproduced; `(:none ...)` is valid only when `:blame` is `:untried` |

## Consequences and queries

| Effect | Shape | Query |
|---|---|---|
| Refusal | `(:refuse :scope KEY :reason "...")` | `erratum-refusal-row`, `erratum-refusal-text`, `when-erratum-refused` (names `[row]` in the start-up text; expands to `nil` on unaffected models) |
| Price | `(:price :key KEY :cost N [:unit U] [:baseline B])` | `erratum-price`, `erratum-price-baseline`, `model-price-with-errata` |
| Substitute | `(:substitute :from KEY :to KEY [:note "..."])` | `erratum-substitute-p` |
| Wait | `(:wait :kind KEY :cycles N [:note "..."])` | `erratum-wait-cycles` |
| Flush | `(:flush :kind KEY [:note "..."])` | `erratum-flush-p` |

## Verification

- `core_errata` (`tests/core/errata.lisp`) checks refusal, price, substitute, wait, flush, interactive-safety and Markdown table derivation across the real rows and synthetic cases.
- `core_errataslips` (`tests/core/errataslips.lisp`) verifies that malformed rows are refused with clear reasons.
- `errata_check` (`tools/ci/check-errata.py`) verifies that every row's model exists in `src/isa/`, that code in `src/` reads every row, and that the table below matches the rows (`python3 tools/ci/check-errata.py --write` regenerates it).
- `ci_check_errata` (`tools/ci/test-check-errata.py`) self-tests the checker.

## Known rows

<!-- errata -->

| Row | Models | Blame | Worst | What | Source | Consequence | Test / Lifts |
|---|---|---|---|---|---|---|---|
| `cell-ppu-lhs-stall` | `cell`, `cellhv` | `chip` | `slow` | store-to-load hit on the same word (stw then lwz) has no forwarding and stalls until the store retires (64 cycles same word vs 3 cycles other line) | [CBEPH] (PPE Execution Pipeline, LHS: 40 cycles); run 2026-12-22 on Cell BE PPU (PS3) (Amberlith PPU LHS probe (#4282)) | price `:lhs-stall-cycles` = 64 cycle (base 3) | `amberlith_ppu_lhs` (card) |
| `gen9-wc-readback` | `kbl`, `cfl` | `chip` | `slow` | CPU reads through a write-combined GEM map bypass cache (~100 ns/word: 65,536 words in 6 ms WC vs 0.06 ms cached) | run 2026-12-23 on Intel HD Graphics 620 (KBL GT2, 8086:5921) (i915 presenter readback (#4268)) | price `:wc-read-factor` = 100 x-cached (base 1) | `i915_frame_hw` (card) |
| `gfx9-amraster-untried` | `gfx902`, `gfx90c` | `untried` | `hung-desktop` | amraster has never run on a GFX9 card; kept gated until verified on silicon | none (amraster has never been tested on a GFX9 card; am3d's earlier Vega hang (#4261) was fixed separately) | refuse `:amraster`: the amdgpu rasterizer: it does not draw on a GFX9 card yet | `n64_gpu_state` (card); lifts: n64_gpu_state / present_ps1am on a GFX9 card on Radeon Vega 8 (gfx902/gfx90c) (#4261) |
| `p2-a61-msr16` | `pentium2` | `chip` | `wrong-result` | RDMSR and WRMSR decode only ECX bits 15:0; some invalid high-bit MSR numbers do not raise #GP(0) | [P2SPEC] erratum A61 (all steppings, no fix); low-16-bit mask observed in Pentium II BIOS writing MTRRdefType with ECX=001002FFh | substitute `:msr32` -> `:msr16`: mask ECX with #xFFFF before MSR lookup | `i386_sys` |
| `pascal-vtx-oob-read` | `gp107`, `gp108` | `chip` | `lost-channel` | a vertex read past a stream's end goes to address 0 and loses the channel unless SET_VERTEX_STREAM_SUBSTITUTE_A/B is set | run 2026-12-23 on GTX 1050 (GP107) and GTX 1060 (GP106) (nvrm_input3d_hw) | substitute `:vertex-oob-read` -> `:set-vertex-stream-substitute`: program SET_VERTEX_STREAM_SUBSTITUTE_A/B to a zero buffer VA | `nvrm_input3d_hw` (card) |

<!-- /errata -->
