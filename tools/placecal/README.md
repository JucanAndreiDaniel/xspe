<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `tools/placecal`: Live Host-Silicon Cost Calibrator

Measures real host CPU and GPU silicon characteristics on the current machine and
exports canonical declarative `xspe` Lisp cost overlays plus zero-PII structured JSON
(`xspe-silicon-cal-v1`, compatible with Amberlith's cost export pipeline).

## What It Measures

1. **CPU silicon (`x86-64`, `AArch64`, `RISC-V`, and portable C99 fallback):**
   - Boost clock (`f_cpu`, GHz) from dependent integer ADD latency.
   - Scalar micro-op latency and 8-way independent throughput: `:alu`, `:imul`, `:idiv`,
     `:fp-add`, `:fp-mul`, `:fp-fma`.
   - Auto-vectorized FP32 throughput (`:simd-fadd`) and streaming `memcpy` bandwidth
     across `4 KiB`, `64 KiB`, `1 MiB`, and `16 MiB` (L1/L2/L3/DRAM).
2. **GPU compute & transfer silicon (dynamic `libvulkan`, graceful CPU-only fallback):**
   - Empty compute dispatch submit-to-fence latency `D` (median, p10, p90).
   - Compute-to-compute `vkCmdPipelineBarrier` incremental overhead `B`.
   - Saturated compute FP32 throughput `F_gpu` (using device `timestampPeriod`).
   - Asymmetric Host-to-Device (`H2D`), Device-to-Host (`D2H`), and round-trip transfer
     sweeps (`4 KiB`..`4 MiB`) with Theil-Sen median-slope fits `(launch_us, per_kib_us, GB/s)`.
   - Exact CPU-vs-GPU crossover item counts (`N*` in 64-FLOP work-items) at `0` (resident),
     `4`, `16`, `64`, `256`, and `1024 KiB` payloads.

## Exports

- **Declarative Lisp (`--format lisp` / `--out-lisp FILE`):**
  - `(defcostmodel <slug>-cpu ...)` for `src/core/cost.lisp` (unit `:cycle`)
  - `(define-pass-host :<slug> ...)` for `src/core/passplan.lisp` (unit: picoseconds per 64-op item / transfer / barrier)
  - `(define-buffer-host :<slug> ...)` for `src/core/gfx/bufplan.lisp` (unit: femtoseconds per byte / call)
  - Legacy `src/rec/place.lisp` constants (`+place-k-ppm+`, `+place-dispatch-units+`, `+place-window-units+`)
- **JSON (`--format json` / `--out-json FILE`):** `xspe-silicon-cal-v1`, zero local paths or PII.

## Build and Run

No external shader compiler (`glslc`) or link-time Vulkan library is required; the minimal
SPIR-V 1.0 compute probes (`empty.comp`, `fadd.comp`) are built programmatically at run time
(or loaded from `--spv-dir DIR` when provided).

```sh
cmake -S tools/placecal -B build-placecal
cmake --build build-placecal
./build-placecal/placecal --format all --out-lisp host-cal.lisp --out-json host-cal.json
```

For fast CI/headless checks:

```sh
./build-placecal/placecal --mock --format json
./build-placecal/placecal --cpu-only --quick --format lisp
```
