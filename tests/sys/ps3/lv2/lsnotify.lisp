;; The SPU pool's writes into a slot's local store (spu.lisp): each says its
;; slot and range once through spu-ls-changed, as a recompiler that keeps
;; blocks of LS code needs; a slice runs through spu-exec-slice with its slot.

(in-package :sys.ps3.lv2)

(hle-reset)
(defvar *changed* nil)
(defun spu-ls-changed (slot addr nbytes)
  (push (list slot addr nbytes) *changed*)
  nil)
(defun show-changed (what)
  (format t "~A:~{ ~{slot ~D ~5,'0X+~X~}~}~%" what (reverse *changed*))
  (setq *changed* nil))

(spu-reset)
(let ((a (spu-alloc spu-owner-none 0)) (b (spu-alloc spu-owner-none 0)))
  (show-changed "alloc two")
  (spu-ls-put16 b #x1E8 #x544B)
  (spu-ls-put32 b #x1C8 7)
  (spu-ls-put64 a #x1C0 #x0123456789ABCDEF)
  (show-changed "puts")
  (let ((w (isa.spu:spu-assemble '((isa.spu::il 3 1) (isa.spu::stop 0)))))
    (mem-write 32 #x00300000 (first w))
    (mem-write 32 #x00300004 (second w)))
  (spu-ls-from-mem a #x4C00 #x00300000 8)
  (show-changed "a job's code")
  (format t "words ~8,'0X ~8,'0X ~8,'0X~%" (spu-ls-u32 a #x4C00) (spu-ls-u32 b #x1C8) (spu-ls-u32 b #x1E8))
  (spu-go a #x4C00)
  (format t "slice ran ~D, r3 ~D, status ~X~%" (spu-exec-slice a (spu-cpu a) 100) (spu-reg-word a 3)
          (isa.spu:spu-status (spu-cpu a)))
  (show-changed "the slice"))
