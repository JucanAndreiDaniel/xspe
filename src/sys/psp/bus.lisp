;;;; bus.lisp - the PSP's memory map under the Allegrex's loads, stores and fetches (XSPE_MIPS_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every access drops the address's kernel and uncached bits (31 and 30,
;;;; and 29: the 0x2000_0000 mirror) and lands in the core's flat memory at
;;;; the address left when it is in the scratchpad, VRAM (its 2 MiB seen four
;;;; times up to 0480_0000h) or RAM (params.lisp) [PPSSPP] Core/MemMap.h;
;;;; any other address is a bus error: the CPU's exception (+exc-dbe+, a
;;;; fetch's +exc-ibe+), the address kept in *bus-fault-addr* for the run's
;;;; message. Devices (the GE's registers, the display's) are not described
;;;; here: their functions are the HLE's.

(in-package :sys.psp)

(declaim (type mips *cpu*) (type u32 *bus-fault-addr*))
(defparameter *cpu* (make-mips))
(defparameter *bus-fault-addr* 0)

;;; ---- code lines (the recompiler) -------------------------------------------------------------
;; A recompiler (src/rec/psp.lisp) translates the CPU's code from RAM; what it translated must not change under
;; it. It marks the 256-byte lines of RAM it read code from (*CODE-LINES*); a store of the CPU into a marked line
;; unmarks it and queues it (*CODE-DIRTY*), and the recompiler drops the blocks that may hold its code before it
;; runs another (all of them when more lines were written than the queue holds: *CODE-OVERFLOW*), as the PS1's
;; (src/sys/ps1/sched.lisp). The HLE's stores count as the CPU's (HLE-WRITE): a message pipe copies what a program
;; gives it, and a new thread's stack may be where code ran. The loader writes its code before the CPU runs. A
;; build whose CPU runs in its interpreter only (the interp switch) has none of this.
;; the lines, the queue, CODE-MARK, CODE-LINE-CHECK and CODE-RANGE-CHECK (core, DEFINE-CODE-WATCH)
(define-code-watch :base #x08000000 :bytes #x2000000 :views (0 #x80000000)) ; RAM (+ram-base+ to +ram-end+): 00000000h, 80000000h

(defmacro code-write (p)
  "the CPU stored at physical P (above)"
  `(build-case (:interp nil) (t (code-line-check ,p))))

(defmacro hle-write (bits p v &rest order)
  "the HLE stores V, BITS wide, at physical P, as MEM-WRITE: on code a block holds, as a CPU store (above)"
  (let ((q (gensym "P")))
    `(let ((,q (wrap 32 ,p)))
       (code-write ,q)
       ,@(when (> bits 8) `((code-write (wrap 32 (+ ,q ,(1- (ash bits -3)))))))
       (mem-write ,bits ,q ,v ,@order))))

(defun bus-error (a)
  "a bus error on a data access of the CPU at A"
  (declare (type u32 a))
  (setf (mips-exc *cpu*) +exc-dbe+ *bus-fault-addr* a)
  0)
(defun fetch-error (a)
  "a bus error on an instruction's fetch of the CPU at A"
  (declare (type u32 a))
  (setf (mips-exc *cpu*) +exc-ibe+ *bus-fault-addr* a)
  0)

;; the CPU's loads and stores; the top three bits are not decoded, and a bus error keeps the address as it was
(defbusmap isa.mips::mips-bus (:order :le :sizes (8 16 32 64 128) :aligned t
                               :default (:read (bus-error a) :write (bus-error a))
                               :fetch (isa.mips::mips-bus-fetch32 32 :default (fetch-error a))
                               ;; where the HLE finds what a program's address names: FFFFFFFFh is no memory
                               :flat (psp-map #xFFFFFFFF))
  (ram     (:decode #x1E000000 #x08000000) :ram +ram-base+ :mirror #x2000000 :after-write (code-write (+ +ram-base+ off)))
  (vram    (:decode #x1F800000 #x04000000) :ram +vram-base+ :mirror #x200000 :after-write (code-write (+ +vram-base+ off)))
  (scratch (:decode #x1FFFC000 #x00010000) :ram +scratch-base+ :mirror #x4000
           :after-write (code-write (+ +scratch-base+ off))))
