;; BLOCK and TAGBODY exits that stay in their form, and ones a closure carries out of it: each exit goes
;; to its own activation of the form, even when the same form runs again inside it
(defun call-it (f) (funcall f))
;; an exit taken from inside the form, many times over
(format t "loop ~S~%" (let ((s 0)) (dotimes (i 1000 s) (block b (when (oddp i) (return-from b)) (incf s i)))))
(format t "dolist ~S~%" (dolist (x '(1 2 3 4) 'none) (when (> x 2) (return x))))
(format t "go ~S~%" (let ((n 0)) (tagbody top (incf n) (when (< n 100) (go top))) n))
;; a closure made while the form runs, called while it still runs
(format t "closure return ~S~%" (block b (call-it (lambda () (return-from b 'out))) 'not-here))
(format t "closure go ~S~%" (let ((n 0)) (tagbody again (incf n) (when (< n 3) (call-it (lambda () (go again))))) n))
;; two closures over one block, made at different times, share its exit
(format t "two closures ~S~%"
        (block b (let ((f (lambda () (return-from b 'first)))) (call-it (lambda () 'second)) (call-it f) 'not-here)))
;; the same BLOCK form running twice, one inside the other: the closure leaves the outer one, so the inner
;; activations' LISTs never run
(defun rec (n k)
  (block b
    (list n (if (= n 0) (funcall k) (rec (1- n) (or k (lambda () (return-from b 'out))))))))
(format t "outer block ~S~%" (rec 2 nil))
(defun rec-go (n k)
  (let ((r nil))
    (tagbody
     top
       (push n r)
       (if (= n 0) (funcall k) (push (rec-go (1- n) (or k (lambda () (go out)))) r))
     out
       (push 'end r))
    (reverse r)))
(format t "outer tagbody ~S~%" (rec-go 2 nil))
;; RETURN-FROM's value form makes a closure over the block it leaves, which moves the block's entry to the
;; heap after RETURN-FROM found it
(format t "value closes over ~S~%" (funcall (block b (let ((v 3)) (return-from b (lambda () (* v 2)))))))
;; a closure kept past its form ended: the exit is gone, anything else it reads is still there
(defvar *k* nil)
(format t "kept ~S~%" (block b (let ((v 7)) (setq *k* (lambda (x) (if x (return-from b x) v)))) 'ended))
(format t "kept reads ~S~%" (funcall *k* nil))
;; UNWIND-PROTECT between an exit and its form: the cleanup runs, the exit lands
(format t "unwind ~S~%" (let ((log nil)) (list (block b (unwind-protect (call-it (lambda () (return-from b 1))) (push 'cleanup log))) log)))
