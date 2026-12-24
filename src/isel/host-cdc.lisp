;;;; host-cdc.lisp - what the CDC hosts share (src/isel/c12.lisp, c60.lisp, c48.lisp, c16.lisp): the one's complement axioms and the adders' range rewrites.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded before each CDC host layer (XSPE_ISEL_FAMILY_cdc12 and _cdc60
;;;; are cdc). The axioms are true for every integer (DEFAXIOM: they only
;;;; steer the search, PROVE-SAME proves what it extracts), so any host's
;;;; saturation may use them; tests/isel/c12.lisp proves each instance at
;;;; 12, 18 and 60 bits.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; The complement of an n-bit word is its xor with n ones, the
  ;; lognot under the wrap; the subtractive adder's A - B - borrow
  ;; ([CDC160ARM] 2-1, src/isa/cdc12/state.lisp's OC-SUB) is A + not B +
  ;; the carry out, the end-around adder's spelling, which a two's
  ;; complement host's add-with-carry tiles cover.
  (defaxiom oc-ones (w) (ones w) (- (ash 1 w) 1) :when w)
  (defaxiom oc-xor-ones (w x m) (wrap w (logxor x m)) (wrap w (lognot x))
    :when (and w m (= m (1- (ash 1 w)))) :both t)
  (defaxiom oc-sub-borrow (a b) (- a b (b2i (< a b))) (+ a (lognot b) (- 1 (b2i (< a b)))) :both t))

;;; ---- the subtractive adders as two's complement adds, where the operands are small --------------
;;
;; The 6600's long adder (IX) and its 18-bit increment adders (SX) subtract
;; the complement (src/isa/cdc60/state.lisp's OC-ADD, [C170HR]): j - (k xor
;; ones) - borrow. For j and k below 2^(n-2), j is below the complement, the
;; borrow is 1, and the difference modulo 2^n is j + k exactly: the two's
;; complement sum. So a guest's add of
;; small values (a 6502 byte, an address) is the adder's, but only there:
;; for wide operands the end-around borrow and -0 differ (the 6502's DEX of
;; 0 on the 6600 is 376B, not 377B). The :WIDTHS say where: the cover and
;; the e-graph apply a rewrite only where the operands' UWIDTH proves them,
;; tests/isel/ocadd.lisp proves each one for operands of those widths and
;; refutes it for operands of the adder's width, and SAT proves each plan
;; against the instructions' own bodies. They are the CDC hosts' OWN: a sum
;; of small values spelled so on a two's complement host makes a new sum of
;; small values, and its cover did not end (#4549).

;; IX: 60 bits, the sum exact for operands below 2^58 (the sum below 2^59 <
;; 2^60 - 1, which would be -0)
(defrewrite oc-add-60 (j k)
  (+ j k)
  (wrap 60 (- j (logxor k (ones 60)) (b2i (< j (logxor k (ones 60))))))
  :widths ((j 58) (k 58)) :own :cdc-adder)

;; SXi Xj+K: 18 bits sign-extended to 60, the sum exact for operands below
;; 2^16 (the sum below 2^17, which the sign extension keeps); its borrow
;; reads Xj's low 18 bits, as the instruction's body does
(defrewrite oc-add-18 (j k)
  (+ j k)
  (wrap 60 (sext 18 (- j (logxor k (ones 18)) (b2i (< (wrap 18 j) (logxor k (ones 18)))))))
  :widths ((j 16) (k 16)) :own :cdc-adder)

;; a sum of three, as two sums of two: the CDC adders take two operands (a
;; host with an add-with-carry tile covers the three at once, so this stays
;; with the CDC hosts)
(defrewrite add-three-as-two (a b c)
  (+ a b c)
  (+ (+ a b) c)
  :own :cdc-adder)

;;; ---- a compare's flag on the long adder -------------------------------------------------------
;;
;; The 6600 has no instruction that sets a register from a compare; only a
;; branch reads one. subadd.lisp and flagarith.lisp give any host a
;; subtraction as an add and a flag as arithmetic; this is the 6600's own,
;; a range rewrite of its subtractive adder (tests/isel/ocflags.lisp proves
;; it at its :widths and refutes it at 60 bits).

;; a >= b on the long adder: IXi Xj-Xk is a - b, or one's complement
;; negative (bit 59 set) when a < b, for a and b below 2^58; bit 59 of its
;; complement, rotated to bit 0 (LX 1), masked (the 6502's CMP's C)
(defrewrite oc-ge-60 (a b)
  (b2i (>= a b))
  (logand (rotl 60 (wrap 60 (logxor (wrap 60 (- a b (b2i (< a b)))) (- (ash 1 60) 1))) 1) 1)
  :widths ((a 58) (b 58)) :own :cdc-adder)
