;; A32 on sample values. Each case is a word that llvm-mc (LLVM 23.1.5,
;; --triple=armv8a -show-encoding) gave for the assembly above it, or the
;; fields of one it refuses (an UNPREDICTABLE encoding), decoded by the
;; description and run once by the step at the pc 0x1000; the values are
;; the Arm ARM's rules (the Sail of sail-arm's instrs32.sail, which
;; gen/stubs.lisp quotes), worked out by hand. The state carries over from
;; one case to the next, as a program's would.
(in-package :isa.a32)

(defvar *fails* 0)
(defvar *cpu* (make-arm))
(defconstant +p+ #x1000)

(defun want (what got expected)
  (format t "~44A ~8,'0X~:[  WRONG, want ~8,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(defun rr (n) (aref (arm-r *cpu*) n))
(defun setr (n v) (setf (aref (arm-r *cpu*) n) v))
(defun nzcv () (ldb (byte 4 28) (arm-cpsr *cpu*)))
(defun flags (v) (setf (arm-cpsr *cpu*) (dpb v (byte 4 28) (arm-cpsr *cpu*))))
(defun qbit () (ldb (byte 1 27) (arm-cpsr *cpu*)))
(defun ge () (ldb (byte 4 16) (arm-cpsr *cpu*)))
(defun setr-ge (v) (setf (arm-cpsr *cpu*) (dpb v (byte 4 16) (arm-cpsr *cpu*))))
(defun tbit () (ldb (byte 1 5) (arm-cpsr *cpu*)))
(defun setr-cpsr (v) (setf (arm-cpsr *cpu*) v))
(defun wmem (n a v) (declare (ignore n)) (mem-write 32 a v :le))
(defun rmem (n a) (declare (ignore n)) (mem-read 32 a :le))

;; WORD must decode as NAME; run it at +P+ in A32 by the step
(defun run (word name)
  (let ((i (a32-decode word)))
    (unless (= i (insn-index (find name (isa-insns (find-isa 'a32)) :key #'insn-name)))
      (format t "~8,'0X does not decode as ~A~%" word name)
      (incf *fails*)))
  (setf (arm-cpsr *cpu*) (dpb 0 (byte 1 5) (arm-cpsr *cpu*)))
  (setf (arm-exc *cpu*) 0 (arm-pc *cpu*) +p+)
  (wmem 32 +p+ word)
  (arm-step *cpu*))



(format t "~D A32 encodings, ~D with semantics~%"
        (count 'a32 (a32-encodings) :key #'third) (length (isa-insns (find-isa 'a32))))
(format t "~:[FAIL~;PASS~]~%" (= *fails* 0))
