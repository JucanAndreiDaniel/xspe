;;;; wayland_raw_iouring.lisp - the wayland_raw_iouring window back end (XSPE_WINDOW_HOST=wayland_raw_iouring): wayland_raw driven over Linux io_uring via raw syscalls.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/window.md, docs/hostisa.md. window/winwlraw.c on wlraw.c + unix/uring.h: inherits wayland_raw's commands,
;;;; sources, scanout and choices (wayland_raw.lisp), including zero-copy Vulkan dma-buf presentation
;;;; (zwp_linux_dmabuf_v1 + wp_linux_drm_syncobj_v1, no WSI), with every socket operation, wait and optional
;;;; syncobj release eventfd read executed on a dedicated io_uring opened via raw io_uring_setup / io_uring_enter
;;;; syscalls.

(in-package :isel)

(defhostisa wayland-raw-iouring
  :extends wayland-raw
  :row ("XSPE_WINDOW_HOST" "wayland_raw_iouring"))
