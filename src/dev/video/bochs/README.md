<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/video/bochs` — Bochs VBE Dispi / QEMU `stdvga` Linear Framebuffer Interface

Reusable Bochs VBE Display API (DISPI) linear framebuffer device deriving from `:dev.video.fb` and exposing both the classic 16-bit index/data I/O ports (`01CEh`/`01CFh`) and PCI MMIO DISPI registers (`1234:1111`).

## Specification

- Bochs VBE Display API (`[BOCHSVBE]`): `VBE_DISPI_INDEX_ID` (`B0C0h..B0C5h`), `XRES`, `YRES`, `BPP`, `ENABLE` (including `GETCAPS`, `8BIT_DAC`, `LFB_ENABLED`, `NOCLEARMEM`), `BANK`, `VIRT_WIDTH`, `VIRT_HEIGHT`, `X_OFFSET`, `Y_OFFSET`, and `VIDEO_MEMORY_64K`.

## Wiring

Instantiate with `make-bochs-vbe`, reset with `bochs-vbe-reset`, map ports `1CEh`/`1CFh` to `bochs-io-read`/`bochs-io-write` (or PCI BAR2 MMIO to `bochs-mmio-read`/`bochs-mmio-write` and PCI config to `bochs-pci-read`/`bochs-pci-write`), and read pixels via `:dev.video.fb` (`fb-copy-rgba`, `fb-hash`).
