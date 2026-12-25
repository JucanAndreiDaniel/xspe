<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/io/pl061` — ARM PrimeCell PL061 GPIO

Reusable ARM PrimeCell PL061 8-bit GPIO controller supporting address-masked data access (`0x000..0x3FC`), direction, edge/both-edge/level interrupt detection, AFSEL, and PrimeCell IDs.

## Specification

- ARM PrimeCell General Purpose Input/Output (PL061) Technical Reference Manual (`[PL061]`, ARM DDI 0190B): masked `GPIODATA` (`0x000..0x3FC`), `GPIODIR`, `GPIOIS`, `GPIOIBE`, `GPIOIEV`, `GPIOIE`, `GPIORIS`, `GPIOMIS`, `GPIOIC`, `GPIOAFSEL`, and PrimeCell IDs (`0xFE0..0xFFC`).

## Wiring

Instantiate with `make-pl061`, reset with `pl061-reset`, map the 4 KiB window to `pl061-read` / `pl061-write`, drive external board pins with `pl061-set-pins`, and read effective pin states with `pl061-get-pins`.
