;; The reads of the block's constant pool past their end (src/rec/vec.lisp):
;; one value, read more often than a block's instructions may. As a full
;; pool, the run must stop and say the counts.
(in-package :rec)

(dotimes (k 7000)
  (setq *rec-pos* 0)
  (rec-begin-insn)
  (rec-vec-begin)
  (rec-vconst-in 1 2))
(format t "NOT STOPPED: ~D reads of a pool that takes ~D~%" *rec-nfix* +rec-pool-loads+)
