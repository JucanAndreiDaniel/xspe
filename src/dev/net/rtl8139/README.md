<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Realtek RTL8139 Fast Ethernet (`src/dev/net/rtl8139`)

Reusable description of the Realtek RTL8139 10/100 Mbps Fast Ethernet PCI
controller, package `:dev.net.rtl8139`, from the *Realtek RTL8139(A/B)
Single-Chip-Multifunction 100/10Mbps Ethernet Controller Datasheet* (`[RTL8139]`).

## Scope

- **Registers** (`defdevice` over 256-byte BAR0/BAR1 with 8/16/32-bit `:parts`):
  `IDR0..5` (MAC address), `MAR0..7` (64-bit multicast filter), 4 TX
  descriptors `TSD0..3`/`TSAD0..3`, `RBSTART`, `CR`, `CAPR`/`CBR`, `IMR`/`ISR`,
  `TCR`, `RCR`, `TCTR`, `MPC`, `9346CR`, `CONFIG0..4`, `TIMERINT`, `MSR`,
  `MULINT`, `TSAD` summary, and internal MII PHY registers `BMCR`/`BMSR`/`ANAR`/`ANLPAR`/`ANER`.
- **EEPROM**: 64-word 93C46 Microwire serial EEPROM bit-banged via `9346CR`.
- **TX/RX DMA**: 4 round-robin TX descriptors with short-frame padding and
  loopback (`TCR.LBK`), and continuous RX ring (`8/16/32/64 KiB + 16 B`,
  honouring `RCR.WRAP`), 4-byte RTL8139 RX packet header, CRC-32 FCS, and
  `CAPR`/`CBR` overflow detection.
