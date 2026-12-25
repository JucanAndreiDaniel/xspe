<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/video/pl110` — ARM PrimeCell PL110 / PL111 Color LCD Controller

Reusable ARM PrimeCell PL110 and PL111 Color LCD Controller deriving from `:dev.video.fb`, supporting Timing0..3, UPBASE/LPBASE, UPCURR/LPCURR, IMSC/Control (with PL110 vs PL111 offset swap), RIS/MIS/ICR interrupts, 256-entry palette RAM, and PrimeCell IDs.

## Specification

- ARM PrimeCell Color LCD Controller (PL110) Technical Reference Manual (`[PL110]`, ARM DDI 0161E).
- ARM PrimeCell Color LCD Controller (PL111) Technical Reference Manual (`[PL111]`, ARM DDI 0293C).

## Wiring

Instantiate with `make-pl110`, select variant (`+pl110-variant+` or `+pl111-variant+`) via `pl110-set-variant`, reset with `pl110-reset`, map the 4 KiB window to `pl110-read` / `pl110-write`, and call `pl110-vblank` each frame.
