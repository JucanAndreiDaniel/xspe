;; program D of casprg.lisp in the deterministic scheduler: four threads,
;; 500 atomic increments each, slices of 100 instructions so that slices end
;; between a lwarx and its stwcx.
(in-package :sys.ps3.lv2)

(defvar *cpu* (make-ppu))
(setq *sched-quantum* 100)
(let ((n (run-program-d *cpu* 500 10000000)))
  (format t "count ~D, stop ~D, threads ~D~%" n *sched-stop* *thr-created*))
(setq *sched-quantum* 10000)

;; with an SPU (spucas.lisp): 500 increments a PPU thread, 500 by the SPU
(setq *sched-quantum* 100)
(let ((n (run-program-e *cpu* 500 500 10000000)))
  (format t "count with the SPU ~D, stop ~D~%" n *sched-stop*))
(setq *sched-quantum* 10000)
