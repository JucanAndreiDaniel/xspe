<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/io/i8237` — Intel 8237A 4-Channel DMA Controller

Reusable single-chip Intel 8237A 4-channel programmable DMA controller with base/current address and word count registers, byte-pointer flip-flop, command/request/single-mask/all-mask/mode/status registers, external page registers, cascade mode, auto-initialization, and memory-to-memory channel 0-to-1 transfer.

## Specification

- Intel 8237A High Performance Programmable DMA Controller Datasheet (`[8237A]`): registers `00h..0Fh`, transfer modes (verify, write, read), auto-initialization, address decrement, demand/single/block/cascade modes, terminal count, and master clear.

## Wiring

Instantiate one or two chips with `make-i8237` (set `word-mode` to `1` for 16-bit word channels), reset with `i8237-reset`, map its 16 registers to `i8237-read` / `i8237-write`, configure external 8-bit page registers via `i8237-set-page`, and drive DMA transfers via `i8237-step-read`, `i8237-step-write`, or `i8237-m2m-step`.
