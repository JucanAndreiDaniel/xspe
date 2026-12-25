<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# National Semiconductor DP8390 / NE2000 (`src/dev/net/ne2000`)

Reusable description of the National Semiconductor DP8390D / Novell NE2000
Ethernet NIC, package `:dev.net.ne2000`, from the *National Semiconductor
DP8390D/NS32490D NIC Network Interface Controller Datasheet* (`[DP8390]`).

## Scope

- **Registers** (`defdevice` with `:ports t` over 32-byte I/O window `00h..1Fh`):
  `CR` with 4-page register banking (`:when` on `CR.PS`):
  - Page 0 read/write (`PSTART`, `PSTOP`, `BNRY`, `TPSR`, `TBCR0..1`, `ISR`,
    `RSAR0..1`, `RBCR0..1`, `RCR`, `TCR`, `DCR`, `IMR`, `TSR`, `RSR`, `CLDA`,
    `CRDA`, `CNTR0..2`, `ID0..1`).
  - Page 1 (`PAR0..5`, `CURR`, `MAR0..7`).
  - Page 2 readback of Page 0 write registers.
  - Page 3 RTL8029AS configuration registers *(unverified)*.
  - ASIC Data Port (`10h`, 8/16/32-bit Remote DMA) and Reset Port (`1Fh`).
- **On-card memory**: 32-byte doubled MAC/signature PROM (`0000h..001Fh`) and
  16 KiB SRAM packet buffer (`4000h..7FFFh`, 64 pages of 256 bytes).
- **TX/RX engine**: `CR.TXP` packet transmit from `TPSR`/`TBCR` with loopback
  (`TCR.LB`), and ring-buffered RX into `[PSTART..PSTOP)` at `CURR` with 4-byte
  DP8390 receive header, CRC-32 FCS, address/multicast filtering, and `BNRY`
  overflow detection.
