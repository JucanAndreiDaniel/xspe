;;;; flags.lisp - x86's old spellings of core forms (deprecated aliases).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; These were candidates for src/core and are there now, under the names
;;;; without the x86- prefix (docs/norm.md, topic 7): each is an alias until
;;;; the x86 bodies (tools/sdmgen) use the core names.

(in-package :isa.x86)

;; The borrow, the subtraction's overflow and the parity are core's
;; (docs/norm.md, topic 7). deprecated: BORROW-OUT, SUB-OVERFLOW,
;; EVEN-PARITY, which sdmgen is to emit.
(defmacro x86-borrow-out (n a b &optional (bin 0)) `(borrow-out ,n ,a ,b ,bin))
(defmacro x86-sub-overflow (n a b &optional (bin 0)) `(sub-overflow ,n ,a ,b ,bin))
(defmacro x86-even-parity (n x) `(even-parity ,n ,x))

;; Lanes. x86 numbers lanes little-endian: lane 0 of an xmm is its least
;; significant W bits (DEST[31:0]), the core's canonical numbering
;; (docs/norm.md, topic 5). deprecated: core's LANE-LE.
(defmacro x86-lane (w v i)
  `(lane-le ,w ,v ,i))

;; VMAP over a 256-bit (ymm) vector: core's VMAP on each 128-bit half. A
;; lane-wise map doesn't depend on how lanes are numbered.
(defmacro x86-vmap256 (w fn &rest vectors)
  (let ((vars (loop for v in vectors collect (gensym "Y"))))
    `(let ,(mapcar #'list vars vectors)
       (logior (ash (vmap ,w ,fn ,@(loop for v in vars collect `(bit-field ,v 128 128))) 128)
               (vmap ,w ,fn ,@(loop for v in vars collect `(wrap 128 ,v)))))))
