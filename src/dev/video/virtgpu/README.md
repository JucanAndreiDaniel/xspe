<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/video/virtgpu` — VirtIO GPU 2D Device (`virtio-gpu`)

Reusable VirtIO 2D GPU device (device ID 16) over `:dev.bus.virtio` and `:dev.video.fb`, implementing `controlq` and `cursorq` command processing, 2D resource management, guest backing memory attachment, scanout configuration, 2D host transfers, flushes, and EDID queries.

## Specification

- OASIS Virtual I/O Device (VIRTIO) Version 1.2 (`[VIRTIO12]` Section 5.7): configuration space (`events_read`, `events_clear`, `num_scanouts`, `num_capsets`), `GET_DISPLAY_INFO`, `RESOURCE_CREATE_2D`, `RESOURCE_UNREF`, `SET_SCANOUT`, `RESOURCE_FLUSH`, `TRANSFER_TO_HOST_2D`, `RESOURCE_ATTACH_BACKING`, `RESOURCE_DETACH_BACKING`, `GET_EDID`, `UPDATE_CURSOR`, and `MOVE_CURSOR`.

## Wiring

Instantiate with `make-virtgpu`, call `virtgpu-setup`, optionally configure display resolution via `virtgpu-set-display`, call `vio-memory` and a transport init (`vio-pci-init` or `vio-mmio-init`), and forward transport events to `virtgpu-event`.
