<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# AMD Am79C970A PCnet-PCI II (`src/dev/net/pcnet`)

Reusable description of the AMD Am79C970A PCnet-PCI II 10BASE-T Ethernet PCI
controller, package `:dev.net.pcnet`, from the *AMD Am79C970A PCnet-PCI II
Single-Chip Full-Duplex Ethernet Controller for PCI Local Bus Technical Manual*
(Publication #19436, `[AMD-PCNET]`).

## Scope

- **I/O register window** (`defdevice` with `:ports t` over 32 bytes `00h..1Fh`):
  - `00h..0Fh`: 16-byte `APROM` (MAC address, checksum, `57h 57h` signature).
  - 16-bit WIO mode (default after reset): `10h` `RDP`, `12h` `RAP`, `14h` `RST`,
    `16h` `BDP`.
  - 32-bit DWIO mode (entered on 32-bit write to `10h`): `10h` `RDP`, `14h`
    `RAP`, `18h` `RST`, `1Ch` `BDP`.
- **CSR0..CSR124 & BCR0..BCR32**: `CSR0` (`INIT`/`STRT`/`STOP`/`TDMD`/`TXON`/
  `RXON`/`IENA`/`INTR`/`IDON`/`TINT`/`RINT`/`MISS`), `CSR1..2` (`IADR`), `CSR3`
  interrupt masks, `CSR4` features (`APAD_XMT`), `CSR8..11` `LADRF`, `CSR12..14`
  `PADR`, `CSR15` `MODE`, `CSR24..25` `BADR`, `CSR30..31` `BADX`, `CSR76`/`CSR78`
  ring lengths, `CSR88..89` chip ID (`02621003h`), `BCR18` (`DWIO`), `BCR20`
  (`SSTYLE`/`SSIZE32`).
- **Init Block & Rings**: both 16-bit LANCE (`SSIZE32=0`) and 32-bit PCnet-PCI
  (`SSIZE32=1`, SWSTYLE 2/3) initialization blocks and TX/RX descriptor rings.
