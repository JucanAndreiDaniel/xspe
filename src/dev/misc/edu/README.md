<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/misc/edu` — QEMU `edu` Educational PCI Test Device

Reusable PCI test peripheral modelling the QEMU `edu` device (`1234:11E8`): identification register, liveness XOR inverter, 32-bit factorial accelerator, IRQ raise/acknowledge (INTx + MSI), and a 4 KiB internal DMA buffer at device offset `0x40000`.

## Specification

- QEMU `docs/specs/edu.txt` (`[QEMU-EDU]`, *unverified*): BAR0 MMIO registers (`00h` ID, `04h` liveness, `08h` factorial, `20h` status, `24h` IRQ status, `60h` IRQ raise, `64h` IRQ ack, `80h..9Ch` DMA src/dst/cnt/cmd).

## Wiring

Instantiate with `make-edu`, reset with `edu-reset`, wire PCI configuration to `edu-pci-read`/`edu-pci-write`, and wire BAR0 MMIO to `edu-read`/`edu-write`.
