<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/crypto/virtrng` — VirtIO Entropy Source (`virtio-rng`)

Reusable VirtIO entropy source device (device ID 4) over `:dev.bus.virtio`, serving entropy requests on `requestq` from an optional injected entropy buffer with deterministic SplitMix64 fallback.

## Specification

- OASIS Virtual I/O Device (VIRTIO) Version 1.2 (`[VIRTIO12]` Section 5.4): device ID 4, single `requestq`, writable descriptor chains filled with entropy bytes.

## Wiring

Instantiate with `make-virtrng`, call `virtrng-setup`, optionally seed via `virtrng-set-seed` or inject exact entropy bytes via `virtrng-feed`, call `vio-memory` and a transport init (`vio-pci-init` or `vio-mmio-init`), and forward transport events to `virtrng-event`.
