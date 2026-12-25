<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/storage/fdc` — Intel 82077AA / NEC uPD765 Floppy Disk Controller

Reusable single-chip floppy disk controller modelling the Intel 82077AA / NEC uPD765A register file (SRA, SRB, DOR, TDR, MSR, DSR, FIFO/DATA, DIR, CCR) and its command/execution/result state machine over `:dev.storage.blk`.

## Specification

- Intel 82077AA CHMOS Single-Chip Floppy Disk Controller Datasheet (`[82077AA]`, order 290166): registers, 16-byte FIFO, command/result phases, ST0-ST3 status bits, implied seek, configure, specify, version (`90h`), perpendicular mode, and lock.

## Wiring

Instantiate with `make-fdc`, reset with `fdc-reset`, attach up to 4 drives with `fdc-attach` (and `fdc-set-geom` for CHS geometry), and map ports `0..7` to `fdc-read` / `fdc-write`. For DMA transfers, call `fdc-dma-read` / `fdc-dma-write` (or use non-DMA PIO mode through the FIFO register).
