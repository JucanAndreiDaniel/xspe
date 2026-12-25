<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Intel 82540EM / 8254x Gigabit Ethernet (`src/dev/net/e1000`)

Reusable description of the Intel 82540EM / 8254x Gigabit Ethernet MAC/PHY
controller, package `:dev.net.e1000`, from the *Intel PCI/PCI-X Family of
Gigabit Ethernet Controllers Software Developer's Manual* (`[INTEL-E1000]`).

## Scope

- **Registers** (`defdevice` over 128 KiB BAR0): `CTRL`, `STATUS`, `EECD`,
  `EERD`, `CTRL_EXT`, `MDIC`, `ICR`/`ITR`/`ICS`/`IMS`/`IMC`, `RCTL`, `TCTL`,
  `TIPG`, `RDBAL`/`RDBAH`/`RDLEN`/`RDH`/`RDT`/`RDTR`/`RADV`,
  `TDBAL`/`TDBAH`/`TDLEN`/`TDH`/`TDT`/`TIDV`/`TADV`, `RXCSUM`, 128-word
  `MTA`, 16 `RAL`/`RAH` MAC filter pairs, 128-word `VFTA`, and basic MAC
  statistics counters.
- **EEPROM**: 64-word 93C46 Microwire serial EEPROM accessible via both
  `EERD` and bit-banged `EECD`, pre-populated with MAC address, PCI IDs
  (`8086:100E`), and valid `0xBABA` checksum.
- **PHY**: 32-register MII/GMII PHY (M88E1011S ID `0141:0C20`) accessed
  through `MDIC` with link-up and auto-negotiation status.
- **DMA rings**: legacy and TCP/IP context/data transmit descriptors with
  IP/TCP/UDP checksum offload (`IXSM`/`TXSM`), short-frame padding (`PSP`),
  internal loopback (`RCTL.LBM`), and receive descriptor ring with address
  filtering (`RAL`/`RAH`, `MTA`, `UPE`, `MPE`, `BAM`) and checksum reporting.
- **Hooks**: `e1000-dma-read8`, `e1000-dma-write8`, and `e1000-tx-hook` are
  `notinline` defaults that a machine or test may override.
