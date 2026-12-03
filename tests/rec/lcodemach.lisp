;; A table of local code with fewer instances than the machine runs is
;; refused when the build makes it, with both counts: an instance past the
;; table would index out of it.
(in-package :rec)

(defun test-fetch (ls addr)
  (declare (type (simple-array (unsigned-byte 8) (262144)) ls) (type u32 addr))
  (logior (ash (aref ls addr) 24) (ash (aref ls (+ addr 1)) 16) (ash (aref ls (+ addr 2)) 8)
          (aref ls (+ addr 3))))

(defconstant +pool+ 8 "the instances a machine runs")
(define-local-code isa.spu::spu :instances 6 :machine +pool+ :fetch test-fetch
  :mem-type (simple-array (unsigned-byte 8) (262144)))
(format t "not reached~%")
