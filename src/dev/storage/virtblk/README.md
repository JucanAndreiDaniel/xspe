<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/storage/virtblk` — VirtIO Block Device (`virtio-blk`)

Reusable VirtIO block device (device ID 2) over `:dev.bus.virtio` and `:dev.storage.blk`.

## Specification

- OASIS Virtual I/O Device (VIRTIO) Version 1.2 (`[VIRTIO12]` Section 5.2): configuration space (`capacity`, `size_max`, `seg_max`, `geometry`, `blk_size`, `topology`, `writeback`, `num_queues`, discard and write-zeroes limits), feature negotiation, and `IN`, `OUT`, `FLUSH`, `GET_ID`, `DISCARD`, and `WRITE_ZEROES` request types.

## Wiring

Instantiate with `make-virtblk`, call `virtblk-setup`, attach a medium with `virtblk-attach`, call `vio-memory` and a transport init (`vio-pci-init` or `vio-mmio-init`), and forward transport events to `virtblk-event`.
