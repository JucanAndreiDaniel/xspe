;; The LS write hook (spu-mem-wrote, defmem spu): every write into the
;; local store from the SPU's side says its range once, as a recompiler
;; that keeps blocks of LS code needs (src/rec/lcode.lisp); loads, puts and
;; the channel writes that only set parameters say nothing.

(in-package :isa.spu)

(defvar *written* nil)
(defun spu-mem-wrote (cpu addr nbytes)
  (declare (ignore cpu))
  (push (list addr nbytes) *written*)
  nil)

(defun show-written (what)
  (format t "~A:~{ ~{~5,'0X+~D~}~}~%" what (reverse *written*))
  (setq *written* nil))

;; PROGRAM assembled at 0, the words it puts in the LS not counted, then run
(defun run-quiet (program &optional (cpu (make-spu)))
  (spu-load-program cpu program 0)
  (setq *written* nil)
  (spu-start cpu 0)
  (format t "ran ~D status ~X~%" (spu-run cpu 1000) (spu-status cpu))
  cpu)

(dotimes (i 64) (mem-write 32 (+ #x10000 (* 4 i)) (* #x01010101 (1+ i))))

(run-quiet '((ila 1 #x2000) (stqd 1 0 1)        ; a store: 16 bytes at 0x2000
             (lqd 2 0 1) (stop 0)))
(show-written "store, load")

(run-quiet '((ila 1 #x1000) (wrch 16 1) (il 2 0) (wrch 17 2) (ilhu 3 1) (wrch 18 3)
             (il 4 32) (wrch 19 4) (il 5 3) (wrch 20 5)
             (il 6 #x40) (wrch 21 6)            ; get: 32 bytes at 0x1000
             (il 6 #x20) (wrch 21 6)            ; put: nothing in the LS
             (stop 0)))
(show-written "get, put")

(run-quiet '((ila 1 #x4000) (wrch 16 1) (ilhu 3 1) (wrch 18 3)
             (il 6 #xD0) (wrch 21 6) (rdch 20 27) ; getllar: the 128-byte line at 0x4000
             (il 6 #xB4) (wrch 21 6) (rdch 21 27) ; putllc: nothing in the LS
             (stop 0)))
(show-written "getllar, putllc")

;; a list get: 16 bytes from 0x10000 to 0x5000, then 32 from 0x10040 to 0x5010
(let ((cpu (make-spu)))
  (ls-write 64 #x3000 #x0000001000010000)
  (ls-write 64 #x3008 #x0000002000010040)
  (run-quiet '((ila 1 #x5000) (wrch 16 1) (ila 3 #x3000) (wrch 18 3) (il 4 16) (wrch 19 4)
               (il 6 #x44) (wrch 21 6) (stop 0))
             cpu)
  (show-written "getl"))
