<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/bus/smbus` — Intel PIIX4 / ICH SMBus Host Controller

Reusable Intel PIIX4 / ICH SMBus Host Controller over `:dev.bus.i2c` and `:dev.bus.pci`, supporting Quick, Byte, Byte Data, Word Data, Process Call, Block (32-byte FIFO), and I2C Read transactions.

## Specification

- Intel 82371AB (PIIX4) PCI-to-ISA / IDE Xcelerator Datasheet (`[PIIX4]`, Section 7.2) and SMBus Specification Version 2.0 (`[SMBUS20]`): I/O register bank (`HST_STS`, `HST_CNT`, `HST_CMD`, `XMIT_SLVA`, `HST_D0`, `HST_D1`, `HOST_BLK_DB`, `PEC`, `AUX_STS`, `AUX_CTL`) and PCI configuration (`8086:7113`, SMBBA at `90h`, HOSTC at `D2h`).

## Wiring

Instantiate with `make-smbus`, reset with `smbus-reset`, attach I2C/SMBus slaves to `(smbus-bus s)` via `dev.bus.i2c:i2c-attach`, map PCI config space to `smbus-pci-read`/`smbus-pci-write`, and map the 32-byte SMBus I/O BAR to `smbus-read`/`smbus-write`.
