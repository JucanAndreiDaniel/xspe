<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/io/pl011` — ARM PrimeCell PL011 UART

Reusable ARM PrimeCell UART (PL011) peripheral with 16-byte TX/RX FIFOs, loopback, configurable FIFO interrupt watermarks, error status (FE/PE/BE/OE), and PrimeCell IDs.

## Specification

- ARM PrimeCell UART (PL011) Technical Reference Manual (`[PL011]`, ARM DDI 0183G): registers `DR`, `RSR`/`ECR`, `FR`, `ILPR`, `IBRD`, `FBRD`, `LCR_H`, `CR`, `IFLS`, `IMSC`, `RIS`, `MIS`, `ICR`, `DMACR`, and PrimeCell peripheral/cell IDs (`0xFE0..0xFFC`).

## Wiring

Instantiate with `make-pl011`, reset with `pl011-reset`, map the 4 KiB window to `pl011-read` / `pl011-write`, push incoming characters with `pl011-receive`, and drain transmitted bytes with `pl011-take-tx`.
