;; the recompiler on several host threads (block.lisp, hosts.lisp), lowered to
;; C with threads.c: four threads run one program of 200 blocks, each from its
;; own state with its own count of turns, translating the blocks as they meet
;; them. Each must end as the interpreter ends from that state; every block is
;; translated once (a translation looks again under the lock), and the run
;; counters, each thread's own, add up to the four runs'. The reference
;; host-test-threads (and ECL) runs the four in turn.
(in-package :rec)

(defun lv2-syscall (cpu)
  (declare (type ppu cpu))
  (setf (aref (ppu-gpr cpu) 3) (wrap 64 (+ (aref (ppu-gpr cpu) 3) 1000))))
(defun hle-trap (cpu index)
  (declare (type ppu cpu) (ignore index))
  (setf (ppu-npc cpu) (ppu-lr cpu)))

(defconstant +org+ #x10000)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *threads-blocks* 200)
  (defun threads-label (k) (intern (format nil "B~D" k) :rec))
  (defun threads-program ()
    "r5 turns of 200 blocks: block K adds K+1 to r3 and K to r6, mixes them
     into r8 and branches to the next; the last one's bdnz goes back to the first"
    (append '((mtctr 5) (li 3 0) (li 6 0) (li 8 0))
            (loop for k below *threads-blocks*
                  append `(,(threads-label k)
                           (addi 3 3 ,(+ k 1)) (addi 6 6 ,k) (xor 7 3 6) (add 8 8 7)
                           ,(if (< k (- *threads-blocks* 1)) `(b ,(threads-label (+ k 1))) `(bdnz ,(threads-label 0)))))
            '(done (nop))))
  (defun threads-done ()
    (let ((pc +org+))
      (dolist (x (threads-program) (error "no done"))
        (cond ((eq x 'done) (return pc))
              ((and x (symbolp x)))
              (t (incf pc 4)))))))

(defmacro define-threads-program (name)
  (let ((words (ppu-assemble (threads-program) +org+)))
    `(progn
       (declaim (type (simple-array u32 (,(length words))) ,name))
       (defparameter ,name (make-array ,(length words) :element-type '(unsigned-byte 32)
                                                       :initial-contents ',words)))))
(define-threads-program *threads-prog*)
(defmacro threads-done-pc () (threads-done))

(defvar *t0* (make-ppu))
(defvar *t1* (make-ppu))
(defvar *t2* (make-ppu))
(defvar *t3* (make-ppu))
(defvar *tref* (make-ppu))

(defun thread-cpu (i)
  (declare (type u32 i))
  (case i (0 *t0*) (1 *t1*) (2 *t2*) (t *t3*)))

(defun thread-turns (i)
  (declare (type u32 i))
  (* 1000 (+ i 1)))

(defun thread-init (cpu i)
  (declare (type ppu cpu) (type u32 i))
  (dotimes (r 32) (setf (aref (ppu-gpr cpu) r) 0))
  (setf (aref (ppu-gpr cpu) 5) (thread-turns i)
        (ppu-pc cpu) +org+ (ppu-npc cpu) (+ +org+ 4)))

;; thread I's run (threads.c starts it on a host thread of its own)
(define-entry rec-thread-body "rec_thread_body" (i)
  (declare (type u32 i))
  (rec-run (thread-cpu i) (threads-done-pc) #xFFFFFFFF)
  nil)

(defhost host-test-threads ((n u32)) nil
  (dotimes (i n) (rec-thread-body i))
  nil)

(define-entry main "main" ()
  (dotimes (i (length *threads-prog*))
    (mem-write 32 (+ +org+ (* 4 i)) (aref *threads-prog* i)))
  (dotimes (i 4) (thread-init (thread-cpu i) i))
  (host-test-threads 4)
  (dotimes (i 4)
    (let ((cpu (thread-cpu i)))
      (thread-init *tref* i)
      (ppu-run *tref* (threads-done-pc) #xFFFFFFFF)
      (host-write-string "thread ") (host-write-udec i)
      (host-write-string ": r3 ") (host-write-hex (aref (ppu-gpr cpu) 3) 8)
      (host-write-string ", r6 ") (host-write-hex (aref (ppu-gpr cpu) 6) 8)
      (host-write-string ", r8 ") (host-write-hex (aref (ppu-gpr cpu) 8) 16)
      (host-write-string (if (and (= (aref (ppu-gpr cpu) 3) (aref (ppu-gpr *tref*) 3))
                                  (= (aref (ppu-gpr cpu) 6) (aref (ppu-gpr *tref*) 6))
                                  (= (aref (ppu-gpr cpu) 8) (aref (ppu-gpr *tref*) 8))
                                  (= (ppu-pc cpu) (ppu-pc *tref*)))
                             ", as the interpreter" ", NOT as the interpreter"))
      (host-newline)))
  (host-write-string "blocks translated ") (host-write-udec *rec-blocks*)
  (host-write-string ", run ") (host-write-udec (rec-entered))
  (host-write-string ", instructions in them ") (host-write-udec (rec-ran))
  (host-write-string ", natively ") (host-write-udec (rec-ran-native))
  (host-newline))
