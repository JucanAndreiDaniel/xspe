;; The block's constant pool filled past its end (src/rec/vec.lisp): the
;; translator ends a block before an instruction that might not fit, so a
;; full pool is its fault. The run must stop there and say the counts, never
;; go on with a load of a slot that was not filled.
(in-package :rec)

(setq *rec-pos* 0)
(dotimes (k 600)
  (rec-begin-insn)
  (rec-vec-begin)
  (rec-vconst-in k (+ k 1)))
(format t "NOT STOPPED: ~D values in a pool of ~D~%" *rec-npool* +rec-pool-max+)
