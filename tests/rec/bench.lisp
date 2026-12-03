;; the recompiler's speed against the interpreter's, lowered to C (bench.cmake):
;; each loop runs interpreted (ppu-run) and recompiled (rec-run) from the
;; same state, which must end the same; the times are host timebase ticks
;; (79.8 MHz). Not compared with ECL: it measures.
(in-package :rec)

(defun lv2-syscall (cpu)
  (declare (type ppu cpu))
  (setf (aref (ppu-gpr cpu) 3) (wrap 64 (+ (aref (ppu-gpr cpu) 3) 1000))))
(defun hle-trap (cpu index)
  (declare (type ppu cpu) (ignore index))
  (setf (ppu-npc cpu) (ppu-lr cpu)))

(defconstant +org+ #x10000)

(defmacro define-bench (name program)
  (let ((words (ppu-assemble program +org+)))
    `(progn
       (declaim (type (simple-array u32 (,(length words))) ,name))
       (defparameter ,name (make-array ,(length words) :element-type '(unsigned-byte 32)
                                                       :initial-contents ',words)))))

;; covered instructions only, bdnz ends the block: 25 instructions an iteration
(define-bench *alu*
  ((lis 6 #x1E) (mtctr 6) (li 3 0) (li 4 1) (li 5 3)
   top (add 3 3 4) (mulld 7 3 5) (xor 8 7 3) (subf 9 8 7) (ori 10 9 #x55) (andc 11 10 4)
   (nor 12 11 3) (extsw 13 12) (addi 4 4 1) (mullw 14 4 5) (eqv 15 14 13) (neg 16 15)
   (addis 17 16 1) (xoris 18 17 #x8000) (oris 19 18 #x8001) (mulli 20 19 -7) (nand 21 20 19)
   (orc 22 21 0) (and 23 22 20) (or 24 23 21) (xori 25 24 #xFFFF) (add 0 25 3) (subf 3 0 3)
   (bdnz top)))

;; a sum over an array: loads, a compare and a conditional branch (no plans
;; yet), so mostly interpreter calls from the blocks
(define-bench *sum*
  ((lis 6 #x40) (li 3 0) (li 4 0) (lis 5 #x10)
   top (lwzx 7 6 4) (add 3 3 7) (addi 4 4 4) (cmpw 4 5) (blt top)))

(declaim (type ppu *a* *b*))
(defvar *a* (make-ppu))
(defvar *b* (make-ppu))

(defun same-p (a b)
  (declare (type ppu a b))
  (let ((ok t))
    (dotimes (i 32)
      (unless (= (aref (ppu-gpr a) i) (aref (ppu-gpr b) i)) (setq ok nil)))
    (and ok (= (ppu-cr a) (ppu-cr b)) (= (ppu-xer a) (ppu-xer b)) (= (ppu-ctr a) (ppu-ctr b))
         (= (ppu-pc a) (ppu-pc b)) (= (ppu-npc a) (ppu-npc b)))))

(defun bench (what prog)
  (let ((end (+ +org+ (* 4 (length prog)))) (t0 0) (t1 0) (t2 0) (n1 0) (n2 0))
    (dotimes (i (length prog)) (mem-write 32 (+ +org+ (* 4 i)) (aref prog i)))
    (setf (ppu-pc *a*) +org+ (ppu-pc *b*) +org+)
    (rec-reset)
    (setq t0 (isa.ppc::host-timebase))
    (setq n1 (ppu-run *a* end #xFFFFFFFF))
    (setq t1 (isa.ppc::host-timebase))
    (setq n2 (rec-run *b* end #xFFFFFFFF))
    (setq t2 (isa.ppc::host-timebase))
    (host-write-string what)
    (host-write-string ": ") (host-write-udec n1) (host-write-string " instructions; interpreter ")
    (host-write-udec (floor (* (- t1 t0) 1000) 79800000)) (host-write-string " ms, recompiled ")
    (host-write-udec (floor (* (- t2 t1) 1000) 79800000)) (host-write-string " ms, speed-up x")
    (let ((x (floor (* 100 (- t1 t0)) (max 1 (- t2 t1)))))
      (host-write-udec (floor x 100)) (host-write-string ".")
      (host-write-udec (floor (mod x 100) 10)) (host-write-udec (mod x 10)))
    (host-write-string (if (and (= n1 n2) (same-p *a* *b*)) " same" " DIFFER"))
    (host-newline)))

(define-entry main "main" ()
  (bench "alu" *alu*)
  (bench "sum" *sum*)
  (host-write-string "blocks ") (host-write-udec *rec-blocks*)
  (host-write-string ", run ") (host-write-udec (rec-entered))
  (host-write-string "; instructions native ") (host-write-udec *rec-native*)
  (host-write-string ", interpreted ") (host-write-udec *rec-fallback*)
  (host-newline))
