;;;; masks.lisp - a kernel with more :bool masks alive than the AMD card has SGPRs for them (rdna_masks: wave32; rdna_masks_gfx9: wave64).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; +CONDS+ conditions live from the start to the end, across a loop that each lane leaves at its own turn and that
;;;; passes +RING+ masks around (its back edge needs places of its own for them), and across a branch that gives a mask.
;;;; grvrdna.lisp keeps the longest-lived in lanes of VGPRs (core's DEFINE-GRV-RA-FEW). Run on rdnaexec, each lane against Lisp.

(in-package :present)

(defconstant +conds+ 90)
(defconstant +ring+ 6)
(defconstant +wave+ (if (< (isa.rdna:rdna-gfx) 10) 64 32))

(defun cond-of (i w) (< (logand (+ (* w (+ (* 2 i) 1)) i) 31) 16))

(defun build-masks ()
  (sxg-begin)
  (let* ((w (sxg-gid 0)) (zero (sxg-const 0)) (one (sxg-const 1)) (m (sxg-when-begin (sx (< w (param 0)))))
         (c0 (loop for i below (- +conds+ 6)
                   collect (grvk-g "ult" (grvk-g "and" (grvk-g "add" (grvk-g "mul" w (sxg-const (+ (* 2 i) 1))) (sxg-const i)) (sxg-const 31))
                                   (sxg-const 16))))
         ;; exercise spilled :salu-bool makers (band, bor, bxor) alongside :vopc makers
         (c (append c0
                    (list (grvk-g "band" (nth 0 c0) (nth 1 c0))
                          (grvk-g "bor"  (nth 2 c0) (nth 3 c0))
                          (grvk-g "bxor" (nth 4 c0) (nth 5 c0))
                          (grvk-g "band" (nth 6 c0) (nth 7 c0))
                          (grvk-g "bor"  (nth 8 c0) (nth 9 c0))
                          (grvk-g "bxor" (nth 10 c0) (nth 11 c0)))))
         (turns (grvk-g "add" (grvk-g "and" w (sxg-const 3)) one))
         (r (isel::grv-theta-open (+ +ring+ 1)))
         (b (loop for k below +ring+ collect (isel::grv-arg r k isel::+grv-bool+)))
         (n (grvk-g "add" (isel::grv-arg r +ring+ isel::+grv-u32+) one))
         (new (grvk-g "bxor" (first b) (nth 7 c))) (again (grvk-g "ult" n turns)))
    ;; a turn: each mask takes the next one's value, the last the first's with a condition from outside
    (loop for x in (append (rest b) (list new n again)) for k from 0 do (isel::grv-stage k x))
    (isel::grv-region-close r (+ +ring+ 2))
    (dotimes (k +ring+) (isel::grv-stage k (nth k c)))
    (isel::grv-stage +ring+ zero)
    (let* ((th (isel::grv-theta r (+ +ring+ 1)))
           (after (loop for k below +ring+ collect (isel::grv-out th k isel::+grv-bool+)))
           (then (isel::grv-region-open)) (x (grvk-g "band" (nth 11 c) (nth 12 c))))
      (isel::grv-stage 0 x) (isel::grv-region-close then 1)
      (let* ((else (isel::grv-region-open)) (y (grvk-g "bor" (nth 13 c) (first after))))
        (isel::grv-stage 0 y) (isel::grv-region-close else 1)
        (let ((picked (isel::grv-out (isel::grv-gamma (nth 10 c) then else) 0 isel::+grv-bool+)) (sum zero))
          (loop for x in (append c after (list picked)) for i from 1
                do (setq sum (grvk-g "add" sum (grvk-g "select" x (sxg-const (* i i)) zero))))
          (sxg-store 0 (sx (+ (param 2) (ash w 2))) sum))))
    (sxg-when-end m))
  (sxg-end))

(defun want-masks (w)
  (let* ((c0 (loop for i below (- +conds+ 6) collect (cond-of i w)))
         (c (append c0
                    (list (and (nth 0 c0) (nth 1 c0))
                          (or  (nth 2 c0) (nth 3 c0))
                          (not (eq (nth 4 c0) (nth 5 c0)))
                          (and (nth 6 c0) (nth 7 c0))
                          (or  (nth 8 c0) (nth 9 c0))
                          (not (eq (nth 10 c0) (nth 11 c0))))))
         (b (subseq c 0 +ring+)))
    (dotimes (turn (+ (logand w 3) 1))
      (setq b (append (rest b) (list (not (eq (first b) (nth 7 c)))))))
    (let ((picked (if (nth 10 c) (and (nth 11 c) (nth 12 c)) (or (nth 13 c) (first b)))))
      (loop for x in (append c b (list picked)) for i from 1 when x sum (* i i)))))

(defun run-masks (n)
  (setq isel::*grv-group-log2* (if (= +wave+ 64) 6 5))
  (build-masks)
  ;; simulate a compute compile after a textured PS compile: grvrdna-compile must clear *rd-ps-uses-tmu*
  (setq isel::*rd-ps-uses-tmu* 1)
  (let ((ndw (isel::grvrdna-compile)) (ka #x00200000) (buf #x01000000) (out #x4000) (bad 0) (wave (isa.rdna:make-rdna)))
    (when (= ndw 0)
      (format t "masks: refused, why ~D~%" isel::*grvrdna-why*)
      (return-from run-masks nil))
    (unless (and (= isel::*rd-ps-uses-tmu* 0) (> isel::*rd-mask-top* 88))
      (error "masks: stale *rd-ps-uses-tmu* capped *rd-mask-top* at ~D" isel::*rd-mask-top*))
    (isa.rdna:rdna-exec-reset-mem)
    (isa.rdna:rdna-exec-set-nprog ndw)
    (dotimes (i ndw) (isa.rdna:rdna-exec-prog-put i (aref isel::*rd-code* i)))
    (isa.rdna:rdna-exec-map-va buf #x10000)
    (isa.rdna:rdna-exec-map-va ka 256)
    (dotimes (b 4) (isa.rdna:rdna-exec-mem-write64 (+ ka (* b 8)) buf))
    (loop for v in (list +grvk-block+ n 0 out 0 0 0 0) for k from 0
          do (isa.rdna:rdna-exec-mem-write32 (+ ka 64 (* k 4)) v)
             (when (> k 0) (isa.rdna:rdna-exec-mem-write32 (+ buf +grvk-block+ (* (- k 1) 4)) v)))
    (dotimes (g (ceiling n +wave+))
      (unless (= (if (= +wave+ 64)
                     (isa.rdna:rdna-exec-dispatch-w64 wave g 64 ka 500000)
                     (isa.rdna:rdna-exec-dispatch-w32 wave g 32 ka 500000))
                 isa.rdna:+rdna-exec-ended+)
        (incf bad)))
    (dotimes (w (+ n 8))
      (let ((got (isa.rdna:rdna-exec-mem-read32 (+ buf out (* w 4)))) (want (if (< w n) (want-masks w) 0)))
        (unless (= got want)
          (when (< bad 8) (format t "masks: lane ~D ~D, want ~D~%" w got want))
          (incf bad))))
    (format t "masks: ~D conditions, waves of ~D, ~D lanes: ~D wrong; ~D VGPRs of masks~%" +conds+ +wave+ n bad isel::*rd-mask-nreg*)))

(run-masks 100)
