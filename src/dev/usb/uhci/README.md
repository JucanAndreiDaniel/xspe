<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Intel UHCI USB 1.1 Host Controller (`src/dev/usb/uhci`)

Reusable description of an Intel Universal Host Controller Interface (UHCI)
USB 1.1 host controller, package `:dev.usb.uhci`, derived from `:dev.usb.core`'s
`usb-hc`, from the *Intel Universal Host Controller Interface (UHCI) Design
Guide, Revision 1.1* (`[UHCI11]`).

## Scope

- **Registers** (`defdevice uhci`, 32-byte PCI I/O BAR4 with `:parts`):
  `USBCMD` (`00h`), `USBSTS` (`02h`), `USBINTR` (`04h`), `FRNUM` (`06h`),
  `FRBASEADD` (`08h`), `SOFMOD` (`0Ch`), and root-hub ports `PORTSC1` (`10h`)
  and `PORTSC2` (`12h`).
- **Frame list, QH & TD traversal** (`uhci-frame-step` / `uhci-advance`):
  1024-entry Frame List indexed by `FRNUM & 1023`, Queue Head (QH) horizontal
  and element traversal with element-pointer writeback, Transfer Descriptor (TD)
  execution (`SETUP` `2Dh`, `IN` `69h`, `OUT` `E1h`), `IOC` and `SPD`
  interrupts, `Active`/`Stalled`/`CRC-TimeOut` status writeback, and bounded
  per-frame descriptor visits (`usb-hc-visit-p`).
- **Shared USB devices**: integrates `:dev.usb.core`'s `usb-hid-kbd` and
  machine-defined `usb-dev` on either root-hub port.
