<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/misc/sftest` — SiFive Test Finisher (`sifive,test0`)

Reusable RISC-V SiFive Test Finisher MMIO peripheral decoding exit/poweroff/reboot commands (`0x3333` FAIL, `0x5555` PASS, `0x7777` RESET) and recording the 16-bit failure exit code.

## Specification

- SiFive FE310 / QEMU `sifive_test` specification (`[SIFIVE-TEST]`, *unverified*): single 32-bit MMIO finisher register at offset `0x000` (reads `0`; write encodes status in bits `15:0` and exit code in bits `31:16`).

## Wiring

Instantiate with `make-sftest`, reset with `sftest-reset`, map the 4 KiB window to `sftest-read`/`sftest-write`, and poll `sftest-halted-p`, `sftest-action`, and `sftest-exit-code` from the machine loop.
