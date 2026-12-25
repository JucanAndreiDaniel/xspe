;;;; wayland_raw.lisp - the wayland_raw window back end (XSPE_WINDOW_HOST=wayland_raw) as a command ISA: zwp_linux_dmabuf_v1, wp_linux_drm_syncobj_v1, wl_shm pictures and presentation feedback.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, docs/window.md. window/winwlraw.c on the wire protocol of wlraw.c (zero libwayland-client,
;;;; zero SDL 3). Every request is an issue (sent with the next wl_flush, no reply waited for): a picture or an
;;;; exported Vulkan/GPU dma-buf (zwp_linux_dmabuf_v1 [LINUXDMABUF], latched via wp_linux_drm_syncobj_v1 [WLSYNCOBJ]
;;;; with zero copies past the frame's own and zero CPU waits) is wl_surface.attach, damage_buffer, a
;;;; wp_presentation.feedback and wl_surface.commit [WAYLAND] [PRESTIME]. The compositor shows the commit at a
;;;; vblank of its choice, or at the target time a wp_commit_timer_v1 gives it; a commit replaces the one not yet
;;;; shown (mailbox) unless wp_fifo_v1's barriers queue it (the choices below). The feedback's presented event is
;;;; the vblank's stamp (CLOCK_MONOTONIC, from wp_presentation.clock_id) and its sequence; syncobj release points
;;;; (or wl_buffer.release) give the buffer back. Events come on the connection's fd (or epoll with the release
;;;; eventfd). Declared, not measured: the compositor's latch (the time before the vblank at which a commit must
;;;; be in for that vblank) is its own repaint scheduling; 1 ms here, unverified, as android's.

(in-package :isel)

(defhostisa wayland-raw
  :row ("XSPE_WINDOW_HOST" "wayland_raw")
  :clock :monotonic
  :resources ((conn :queue) (surface :surface) (pic :slots 3))
  :sources ((presented :kind :periodic :fd t :latch-real 1000000 :latch-real-verified nil))
  :shows-picture t
  ;; The ways that depend on the compositor and the kernel (the facts: tools/wlprobe at configure with the window
  ;; model native; the run's, at the connect, when it is dynamic). picture: the window's memory as a dma-buf (a
  ;; udmabuf of its memfd, XR24 LINEAR through zwp_linux_dmabuf_v1: the compositor samples the pages, no copy), or
  ;; wl_shm (the compositor uploads each picture: one copy). latch: a GPU host's dma-buf shown when its fence
  ;; signals, with no wait of ours: an acquire point of a linux-drm-syncobj timeline (the release a point too), or the
  ;; fence put into the dma-buf (DMA_BUF_IOCTL_IMPORT_SYNC_FILE: the compositor's implicit sync), else such a show
  ;; is refused. fifo: FIFO by wp_fifo_v1's barriers, else mailbox. tearing: IMMEDIATE by the tearing-control
  ;; hint async, else mailbox. timing: a commit's target time (the vblank the frame aims at, framewait.h) by
  ;; wp_commit_timer_v1, else none. release: with the syncobj latch, a GPU buffer's release point signals an eventfd
  ;; (DRM_IOCTL_SYNCOBJ_EVENTFD) that is in the one fd the frame loop waits on, so the release wakes the loop and the
  ;; idle check reads a flag; else the idle check asks the timeline (SYNCOBJ_QUERY) each time: it polls. guest: a
  ;; display buffer of the machine's display memory (HOST-FMEM-DISPLAY) shown in place, its pages a udmabuf of the
  ;; shared memfd that backs that memory, through zwp_linux_dmabuf_v1 (no copy between the guest and the
  ;; compositor's sampling), where the compositor takes the machine's display format LINEAR (XSPE_MACHINE_DISPLAY_FOURCC,
  ;; probed); else copied into the window's picture.
  :choices ((picture (dmabuf :needs (:udmabuf :wl-dmabuf-xr24-linear))
                     (shm :copies 1))
            (latch (syncobj :needs (:wl-dmabuf :wl-syncobj))
                   (import :needs (:wl-dmabuf :dmabuf-import-sync-file))
                   (none :refuses 1))
            (fifo (barrier :needs (:wl-fifo))
                  (mailbox :degrades 1))
            (tearing (hint :needs (:wl-tearing))
                     (vsync :degrades 1))
            (timing (timer :needs (:wl-commit-timing))
                    (none :degrades 1))
            (release (eventfd :needs (:wl-syncobj :drm-syncobj-eventfd))
                     (query :polls 1))
            (guest (dmabuf :needs (:udmabuf :wl-dmabuf-display-linear))
                   (copy :copies 1)))
  :scanout (:source presented :complete wait-presented :poll read-events :issue (attach-damage commit)))

(defhostcmd wayland-raw attach-damage
  :kind :issue :operands ((pic :slot)) :reads (pic) :writes (conn surface))
(defhostcmd wayland-raw dmabuf-import
  :kind :issue :operands ((pic :slot) (dmabuf :fd)) :writes (conn pic))
(defhostcmd wayland-raw syncobj-latch
  :kind :issue :operands ((pic :slot) (acquire-fence :fd)) :reads (pic) :writes (conn surface))
(defhostcmd wayland-raw commit
  :kind :issue :writes (conn surface) :gives presented :holds (pic :until released))
(defhostcmd wayland-raw wait-presented :kind :wait :takes presented :on :vblank :fd t)
(defhostcmd wayland-raw read-events :kind :poll :takes presented :fd t)
