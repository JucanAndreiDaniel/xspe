<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/bus/i440fx` — Intel 440FX PMC (`82441FX`) & PIIX3 PCI-to-ISA Bridge (`82371SB`)

Reusable PCI host bridge and southbridge pair modelling the Intel 82441FX PCI and Memory Controller (PMC) and the Intel 82371SB (PIIX3) PCI-to-ISA bridge.

## Specification

- Intel 82440FX PCIset Datasheet: 82441FX PMC (`[440FX]`): PCI config space (`8086:1237`), `PAM0..PAM6` shadow RAM mapping (`0C0000h..0FFFFFh`), `DRB0..DRB7` DRAM row boundaries, `FDHC` fixed DRAM hole, and `SMRAM` locking semantics.
- Intel 82371FB (PIIX) and 82371SB (PIIX3) Datasheet (`[PIIX3]`, `[PIIX3UPD]`): PCI config space (`8086:7000`), `PIRQRC[A:D]` PCI-to-ISA IRQ routing, `XBCS`, `TOM`, `APICBASE`, `DLC`, `SMICNTL`, and `ELCR` (`04D0h`/`04D1h`).

## Wiring

Instantiate `make-i440fx-pmc` and `make-piix3-isa`, reset via `i440fx-pmc-reset` and `piix3-isa-reset`, wire their PCI configuration spaces to `pmc-cfg-read`/`pmc-cfg-write` and `piix3-cfg-read`/`piix3-cfg-write`, query physical shadow/SMRAM routing with `pmc-pam-decode` and `pmc-smram-open-p`, and resolve PCI interrupts with `piix3-pirq-irq`.
