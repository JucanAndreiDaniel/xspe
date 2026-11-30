;;;; ldst.lisp - SM53 global loads and stores (LDG and STG so far), written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ScarletNX's Sail (sm53_memory.sail execute_LDG) describes its
;;;; translator's global buffer slots, not the address the hardware forms, so
;;;; these bodies are written from the encoding: the address is register a
;;;; plus the signed 24-bit offset at 20 (f20w24); bit 45 (.E) makes it 64
;;;; bits from a and a + 1 (emit_memory.c reads a + 1 under it; the Sail does
;;;; not read the bit, so the scaffold does not name it). The size at 48-50
;;;; (f48w3): 0 u8, 1 s8, 2 u16, 3 s16, 4 32 bits, 5 64 bits (d, d + 1),
;;;; 6 and 7 128 bits (d .. d + 3). Addresses are modulo 2^32, the core's
;;;; guest memory (state.lisp).

(in-package :isa.sm53)

(defmacro ldg-address ()
  `(wrap 32 (+ (gpr ra) (sext 24 f20w24))))

(defsm53 ldg (:doc "LDG")
  (let ((ea (ldg-address)))
    (case f48w3
      (0 (set-gpr rd (gl-load 8 ea)))
      (1 (set-gpr rd (wrap 32 (sext 8 (gl-load 8 ea)))))
      (2 (set-gpr rd (gl-load 16 ea)))
      (3 (set-gpr rd (wrap 32 (sext 16 (gl-load 16 ea)))))
      (4 (set-gpr rd (gl-load 32 ea)))
      (5 (set-gpr rd (gl-load 32 ea))
         (set-gpr (wrap 8 (+ rd 1)) (gl-load 32 (wrap 32 (+ ea 4)))))
      (t (dotimes (k 4)
           (set-gpr (wrap 8 (+ rd k)) (gl-load 32 (wrap 32 (+ ea (* k 4))))))))))

(defsm53 stg (:doc "STG")
  (let ((ea (ldg-address)))
    (case f48w3
      ((0 1) (gl-store 8 ea (gpr rd)))
      ((2 3) (gl-store 16 ea (gpr rd)))
      (4 (gl-store 32 ea (gpr rd)))
      (5 (gl-store 32 ea (gpr rd))
         (gl-store 32 (wrap 32 (+ ea 4)) (gpr (wrap 8 (+ rd 1)))))
      (t (dotimes (k 4)
           (gl-store 32 (wrap 32 (+ ea (* k 4))) (gpr (wrap 8 (+ rd k)))))))))
