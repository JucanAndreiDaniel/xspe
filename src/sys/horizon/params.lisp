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
;;;; GetDefault).

(in-package :sys.horizon)

(defconstant +aspace-bits+ 39)
(defconstant +code-base+ #x08000000)
(defconstant +code-end+ #x2000000000)     ; the end of the code region of a 39-bit space
(defconstant +stack-size-default+ #x100000)
(defconstant +max-modules+ 13)            ; rtld, main, subsdk0-9, sdk
(defconstant +tls-base+ #x06000000)       ; the threads' TLS blocks, 0x200 bytes a slot (the kernel's)
