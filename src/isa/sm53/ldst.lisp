;;;; ldst.lisp - SM53 loads and stores: global, shared, local and constant memory, written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ScarletNX's Sail (sm53_memory.sail) describes its translator's buffers
;;;; (global buffer slots, the shared and local arrays), not the address the
;;;; hardware forms, so these bodies are written from the encoding and the
;;;; Sail's comments. The size at 48-50 (size): 0 u8, 1 s8, 2 u16, 3 s16,
;;;; 4 32 bits, 5 64 bits (Rd, Rd + 1), 6 and 7 128 bits (Rd .. Rd + 3). A
;;;; byte or halfword is the part of its word that the address picks.
;;;; Atomics (ATOM, ATOMS, RED and their CAS forms) are not written yet.

(in-package :isa.sm53)

;; the words of a size
(defmacro size-words (size) `(case ,size (5 2) ((6 7) 4) (t 1)))

;; a byte (size 0, 1) or halfword (2, 3) of word at the byte address a, zero
;; or sign extended (Sail SubwordExtract, SubwordOffset)
(defmacro subword-get (word a size)
  `(case ,size
     (0 (bit-field ,word (* 8 (bit-field ,a 0 2)) 8))
     (1 (wrap 32 (sext 8 (bit-field ,word (* 8 (bit-field ,a 0 2)) 8))))
     (2 (bit-field ,word (* 16 (bit-at ,a 1)) 16))
     (t (wrap 32 (sext 16 (bit-field ,word (* 16 (bit-at ,a 1)) 16))))))

;; word with the byte or halfword at the byte address a made v's low bits
(defmacro subword-put (word a size v)
  `(if (< ,size 2)
       (dpb ,v (byte 8 (* 8 (bit-field ,a 0 2))) ,word)
       (dpb ,v (byte 16 (* 16 (bit-at ,a 1))) ,word)))

;;; ---- LDG, STG: global memory ([sm53_memory.sail] execute_LDG) ---------------
;; the address is Ra plus the signed 24-bit offset; e (.E, bit 45, which the
;; Sail does not read and emit_memory.c does) makes Ra a pair, Ra + 1 the
;; high word; MEM takes it at 64 bits, and the core's memory the low 32
;; (state.lisp)
(defmacro ldg-address ()
  `(+ (logior (reg gpr ra) (if (= e 1) (ash (reg gpr (wrap 8 (+ ra 1))) 32) 0)) (sext 24 offset)))

(defsm53 ldg (:doc "LDG")
  (let ((ea (ldg-address)))
    (if (< size 4)
        (set-reg gpr rd (subword-get (mem 32 (logand ea (lognot 3))) ea size))
        (dotimes (k (size-words size))
          (set-reg gpr (wrap 8 (+ rd k)) (mem 32 (+ ea (* k 4))))))))

(defsm53 stg (:doc "STG")
  (let ((ea (ldg-address)))
    (case size
      ((0 1) (set-mem 8 ea (wrap 8 (reg gpr rd))))
      ((2 3) (set-mem 16 ea (wrap 16 (reg gpr rd))))
      (t (dotimes (k (size-words size))
           (set-mem 32 (+ ea (* k 4)) (reg gpr (wrap 8 (+ rd k)))))))))

;;; ---- LDS, STS: shared memory ([sm53_memory.sail] execute_LDS) ---------------
;; Ra plus the signed 24-bit offset (RZ: the offset alone, as RZ reads 0),
;; in words of the block's shared memory
(defmacro shared-address () `(wrap 32 (+ (reg gpr ra) (sext 24 offset))))

(defsm53 lds (:doc "LDS")
  (let ((a (shared-address)))
    (if (< size 4)
        (set-reg gpr rd (subword-get (shared-word (ash a -2)) a size))
        (dotimes (k (size-words size))
          (set-reg gpr (wrap 8 (+ rd k)) (shared-word (+ (ash a -2) k)))))))

(defsm53 sts (:doc "STS")
  (let ((a (shared-address)))
    (if (< size 4)
        (setf (shared-word (ash a -2)) (subword-put (shared-word (ash a -2)) a size (reg gpr rd)))
        (dotimes (k (size-words size))
          (setf (shared-word (+ (ash a -2) k)) (reg gpr (wrap 8 (+ rd k))))))))

;;; ---- LDL, STL: the lane's local memory ([sm53_memory.sail] execute_LDL) -----
(defsm53 ldl (:doc "LDL")
  (let ((a (shared-address)))
    (if (< size 4)
        (set-reg gpr rd (subword-get (local-word (ash a -2)) a size))
        (dotimes (k (size-words size))
          (set-reg gpr (wrap 8 (+ rd k)) (local-word (+ (ash a -2) k)))))))

(defsm53 stl (:doc "STL")
  (let ((a (shared-address)))
    (if (< size 4)
        (setf (local-word (ash a -2)) (subword-put (local-word (ash a -2)) a size (reg gpr rd)))
        (dotimes (k (size-words size))
          (setf (local-word (+ (ash a -2) k)) (reg gpr (wrap 8 (+ rd k))))))))

;;; ---- LDC: constant memory ([sm53_memory.sail] execute_LDC) ------------------
;; the word of c[bank] at Ra plus the signed 16-bit offset; with dyn (bit
;; 44) Ra's high half is added to the bank and its low half is the address;
;; a byte or halfword of it, or a pair (size 5)
;; HYPOTHESIS: a bank past 31 wraps to 5 bits; the Sail leaves it to the
;; translator's CbufReadBank.
(defsm53 ldc (:doc "LDC")
  (let* ((r (reg gpr ra))
         (b (if (= dyn 1) (wrap 5 (+ bank (ash r -16))) bank))
         (a (wrap 32 (+ (if (= dyn 1) (logand r #xFFFF) r) (sext 16 offset))))
         (word (cbuf b a)))
    (if (< size 4)
        (set-reg gpr rd (subword-get word a size))
        (set-reg gpr rd word))
    (when (= size 5)
      (set-reg gpr (wrap 8 (+ rd 1)) (cbuf b (wrap 32 (+ a 4)))))))
