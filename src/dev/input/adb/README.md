<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Apple Desktop Bus (ADB) Controller & Devices (`src/dev/input/adb`)

Reusable description of an Apple Desktop Bus (ADB) host controller with
built-in ADB Keyboard and ADB Mouse devices, package `:dev.input.adb`, from the
*Apple Guide to the Macintosh Family Hardware* (2nd ed., 1990), Chapter 8
(`[APPLE-ADB]`) and *Apple Technical Note HW01* (`[APPLE-HW01]`).

## Scope

- **ADB bus protocol** (`adb-command`, `adb-bus-reset`, `adb-autopoll`):
  8-bit ADB commands `SendReset` (`00h`), `Flush` (`aaaa 0001`), `Listen`
  (`aaaa 10rr`), and `Talk` (`aaaa 11rr`) over Registers 0..3, dynamic address
  relocation (`handler = FEh`), handler ID negotiation, collision detection,
  and SRQ (Service Request) polling.
- **Built-in ADB Keyboard** (default address 2, handler ID 2): 16-entry keycode
  FIFO, 2-byte Register 0 keycode packets (bit 7 = key-up, `FFh` = none),
  Register 2 modifier & LED status, and Register 3 device ID / SRQ control.
- **Built-in ADB Mouse** (default address 3, handler ID 1): 2-byte Register 0
  relative motion packets (7-bit signed dx/dy clamped to `-64..+63` + 2 button
  bits), handler ID 1/2/4 support, and Register 3 device ID / SRQ control.
- **MMIO host interface** (`defdevice adb`, 256 bytes with `:parts`): `CTRL`,
  `STATUS`, `CMD`, `TX_DATA0..1`, `RX_DATA0..1`, `POLL_MASK`, and `dev-irq`.
- **Host HID bridge** (`adb-poll-host`): maps USB HID keyboard usages to Apple
  ADB keycodes via a compile-time lookup table.
