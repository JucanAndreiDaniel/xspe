;;;; state.lisp - the PPU's architected state (the contract other areas use).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The HLE (src/sys/ps3/lv2) reads arguments from and writes results to this
;;;; struct, so these slot names are fixed. Slots may be added, not renamed.
;;;; Register files are indexed by register number; FPRs hold IEEE double
;;;; bits; VRs are v128 with big-endian lanes (src/core/vec.lisp).

(in-package :isa.ppc)

(defstruct (ppu (:conc-name ppu-))
  (gpr (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (fpr (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (vr (make-array 32 :element-type '(unsigned-byte 128) :initial-element 0)
   :type (simple-array (unsigned-byte 128) (32)))
  (cr 0 :type (unsigned-byte 32))       ; 8 fields of 4 bits, CR0 most significant
  (lr 0 :type (unsigned-byte 64))
  (ctr 0 :type (unsigned-byte 64))
  (xer 0 :type (unsigned-byte 64))      ; SO OV CA and the byte count, PowerPC layout
  (fpscr 0 :type (unsigned-byte 32))
  (vscr 0 :type (unsigned-byte 32))
  (pc 0 :type (unsigned-byte 64))       ; address of the instruction being executed
  (npc 0 :type (unsigned-byte 64))      ; address of the next instruction
  (reserve-addr 0 :type (unsigned-byte 64))   ; lwarx/ldarx reservation
  (reserve-valid 0 :type (unsigned-byte 1))
  ;; added by src/isa/ppc (not part of the HLE contract above)
  (reserve-data 0 :type (unsigned-byte 64))   ; value loaded by lwarx/ldarx
  (vrsave 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))       ; pending exception, see util.lisp
  (fpx 0 :type (unsigned-byte 8)))      ; scratch: flags of the last FP operation (fpu.lisp)

;; The registers as docs/norm.md declares them: the struct's slots, the CR's
;; fields (CR0 the most significant nibble; CRB the 32 bits in the manual's
;; MSB-0 numbering) and XER's and VSCR's, LSB-0
(defregs ppu
  (gpr :count 32 :width 64 :role :gpr)
  (fpr :count 32 :width 64)
  (vr :count 32 :width 128)
  (cr :width 32 :fields ((crf 28 4 :count 8 :stride -4) (crb 31 1 :count 32 :stride -1)
                         (lt 31) (gt 30) (eq 29) (so 28)))
  (xer :width 64 :fields ((so 31) (ov 30) (ca 29) (count 0 7)))
  (lr :width 64)
  (ctr :width 64)
  (fpscr :width 32)
  (vscr :width 32 :fields ((sat 0) (nj 16)))
  (vrsave :width 32)
  (fpx :width 8 :scratch t))

;; The PPU's sc instruction calls (lv2-syscall cpu), which src/sys/ps3/lv2 defines:
;; it reads the syscall number from r11 and arguments from r3..r10, and
;; writes the result to r3. Opcode 1 (an HLE thunk, see branch.lisp) calls
;; (hle-trap cpu index), which src/sys/ps3/lv2 defines too.
