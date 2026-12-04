;;;; params.lisp - the Switch's constants for Horizon's shared area: its address space, where code goes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A 64-bit program's address space has 39 bits (NPDM's address space
;;;; type 3, which every 64-bit application has); the core's wide space is
;;;; that big (src/isa/a64/state.lisp, DEFMEM :space 39). Code goes at
;;;; 0x08000000, the start of the code region of a 39-bit space, each module
;;;; after the last on a page boundary, as the loader places them
;;;; (Switchbrew "NSO", "Address space"; ScarletNX's loader.h, SNX_CODE_BASE,
;;;; and loader.c, load_modules). A program without an NPDM gets its
;;;; defaults: a 1 MiB main thread stack, priority 44, core 0, a 39-bit
;;;; space (ScarletNX's default_npdm, after Eden's program_metadata.cpp,
;;;; GetDefault). The kernel keeps the bytes of a shared memory that is not
;;;; mapped in the last 256 MiB of the space (src/sys/horizon/kernel/
;;;; shmem.lisp), which no region of a 39-bit space's program reaches: its
;;;; stack and its heap are below 0x7800000000 (Switchbrew "Address
;;;; space") *(unverified)*. Below that, the nn hooks (src/sys/horizon/nn)
;;;; keep their trampolines in the 64 KiB at 0x7FE0000000, and the blocks of
;;;; their allocator from 0x7800000000 to there, which no program region
;;;; reaches either.

(in-package :sys.horizon)

(defconstant +aspace-bits+ 39)
(defconstant +code-base+ #x08000000)
(defconstant +code-end+ #x2000000000)     ; the end of the code region of a 39-bit space
(defconstant +stack-size-default+ #x100000)
(defconstant +max-modules+ 13)            ; rtld, main, subsdk0-9, sdk
(defconstant +tls-base+ #x06000000)       ; the threads' TLS blocks, 0x200 bytes a slot (the kernel's)
(defconstant +shm-base+ #x7FF0000000)      ; the backing blocks of shared memory (the kernel's)
(defconstant +hook-base+ #x7FE0000000)     ; the nn hooks' resume word and trampolines, 64 KiB
(defconstant +alloc-lo+ #x7800000000)      ; the window of the nn hooks' allocator (malloc's blocks)
(defconstant +alloc-hi+ #x7FE0000000)

;;; Hotplug. The build fixes the layout of the machine, and also the list of
;;; the devices that can attach and detach while a program runs, each with
;;; its bound: nothing else hotplugs (the maintainer's rule). The Switch's
;;; list, *HOTPLUG*, as (device bound):
;;;
;;;   * npad: the controllers on the Npads. A Pro Controller or a Joy-Con
;;;     connects to one of No1 to No8, and a Joy-Con attaches to the
;;;     console (Handheld) or detaches from it. Other never has one.
;;;   * USB comes later.
;;;
;;; The kit does not hotplug yet: the list fixes the bounds that the
;;; devices size their tables with.

(defconstant +npad-max+ 8)                          ; No1 to No8
(defconstant +npad-hotplug+ (+ +npad-max+ 1))       ; and Handheld
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *hotplug* `((npad ,+npad-hotplug+))))

;;; The kernel's events (src/sys/horizon/kernel/event.lisp). The build fixes
;;; the table from the devices: each device has its events at fixed slots
;;; from the boot on, and no event comes into existence on first use (the
;;; maintainer's answer to question 3 of PR #221). After them come the
;;; events that a request makes for one handle or one service object (an
;;; event that nobody signals, an am lock accessor's): each has a handle
;;; or an object that keeps it, so the kernel's 128 handles and IPC's 128
;;; service objects bound them, and the table is never full.

(defconstant +am-events+ 4)               ; am: the message, sleep lock, applet launchable and resolution events
(defconstant +npad-entries+ (+ +npad-hotplug+ 1))   ; hid: a style set update event for each Npad entry, and Other
(defconstant +nv-fds+ 256)                ; nvdrv's fds (0 is never one)
(defconstant +nv-ctrl-slots+ 64)          ; the event slots of an nvhost-ctrl fd
(defconstant +nv-fd-events+ 4)            ; the events of another fd: ids 1 to 3 (0 is not one)
(defconstant +ev-requests+ (+ 128 128))   ; the kernel's handles (handle-max), IPC's service objects (obj-max)

(defconstant +ev-am+ 0)
(defconstant +ev-hid+ (+ +ev-am+ +am-events+))
(defconstant +ev-nv-ctrl+ (+ +ev-hid+ +npad-entries+))
(defconstant +ev-nv-fd+ (+ +ev-nv-ctrl+ (* +nv-fds+ +nv-ctrl-slots+)))
(defconstant +ev-devices+ (+ +ev-nv-fd+ (* +nv-fds+ +nv-fd-events+)))
(defconstant +event-max+ (+ +ev-devices+ +ev-requests+))
