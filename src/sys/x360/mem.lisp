;;;; mem.lisp - Xbox 360 512 MiB unified big-endian memory map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Address regions (32-bit effective addresses in core's sparse flat 4 GiB space, big-endian):
;;;;   00000000-1FFFFFFF  512 MiB unified GDDR3 physical memory (pool allocations from 01000000h)
;;;;   40000000-6EFFFFFF  Virtual memory heap (NtAllocateVirtualMemory, 64 KiB aligned)
;;;;   6F000000-70000000  Thread stacks (main thread stack top at 70000000h)
;;;;   80000000-8000FFFF  Kernel PCR / per-thread KPCR blocks (r13 points here)
;;;;   80010000-8002FFFF  HLE import thunk stubs (hletrap <slot>; blr)
;;;;   80030000-8003FFFF  Kernel / XAM exported data variables (XboxKrnlVersion, HardwareInfo, ...)
;;;;   82000000-9FFFFFFF  XEX2 / ELF64 title image space (default XEX base 82000000h)
;;;;   A0000000-BFFFFFFF  Physical uncached / write-combined alias (-> 00000000-1FFFFFFF)
;;;;   C0000000-DFFFFFFF  Physical cached / write-combined alias (-> 00000000-1FFFFFFF)
;;;;   E8000000-EBFFFFFF  File loader staging area
;;;;   EC000000-EFFFFFFF  Basic-compression / PE unpack scratch

(in-package :sys.x360)

(defconstant +phys-base+       #x00000000)
(defconstant +phys-size+       #x20000000) ; 512 MiB unified GDDR3
(defconstant +stack-top+       #x70000000)
(defconstant +stack-size+      #x00100000)
(defconstant +kpcr-base+       #x80000000)
(defconstant +image-base+      #x82000000)
(defconstant +image-end+       #xA0000000)
(defconstant +stage-base+      #xE8000000)
(defconstant +inflate-scratch+ #xEC000000)

(defun x360-phys-translate (va)
  "Translate an Xbox 360 virtual address VA to its 32-bit physical address (masked to 512 MiB)."
  (declare (type u32 va))
  (cond ((< va +phys-size+) va)
        ((and (>= va #xA0000000) (< va #xC0000000)) (- va #xA0000000))
        ((and (>= va #xC0000000) (< va #xE0000000)) (- va #xC0000000))
        (t (logand va #x1FFFFFFF))))

;; one flat space, big-endian: no access is translated, the physical aliases are the allocators' alone
;; (X360-PHYS-TRANSLATE)
(defbusmap x360 (:bits 32 :order :be :aligned t :open 0)
  (ram #x00000000 #x100000000 :ram 0))

(defun x360-peek32 (va)
  "Non-side-effecting big-endian 32-bit peek for --peek and tests."
  (declare (type u32 va))
  (mem-read 32 va))
