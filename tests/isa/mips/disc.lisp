;; Real R3000A code: the boot executable of a PS1 disc (psexe.c extracts it
;; into exe.lisp, loaded before this file; XSPE_TEST_PS1_DISC, Vib-Ribbon
;; (Europe) by default, the golden file is its). Every word of its text
;; decoded by r3000a-decode (how many decode as each instruction, and those
;; that decode as none, by primary opcode: data in the text, or encodings
;; with nonzero unused fields), then the program run from its entry point
;; by r3000a-sys-step until it leaves its text (a call of the BIOS at A0h,
;; B0h or C0h, which there is none of here) or a step limit.
(in-package :isa.mips)

(let ((counts (make-hash-table)) (illegal (make-hash-table)) (nill 0))
  (dotimes (i +exe-nwords+)
    (let* ((w (aref *exe-words* i)) (k (r3000a-decode w)))
      (if (< k 0)
          (progn (incf nill) (incf (gethash (ldb (byte 6 26) w) illegal 0)))
          (incf (gethash k counts 0)))))
  (format t "~A: ~D words of text at ~8,'0X, entry ~8,'0X~%" *exe-name* +exe-nwords+ +exe-addr+ +exe-pc0+)
  (format t "decoded as ~D instructions:~%" (hash-table-count counts))
  (let ((rows nil))
    (maphash (lambda (k n) (push (cons (insn-name (find k (isa-insn-list 'r3000a) :key #'insn-index)) n) rows))
             counts)
    (setq rows (sort rows #'string< :key (lambda (r) (symbol-name (car r)))))
    (loop for (name . n) in rows for i from 1
          do (format t " ~(~7A~)~6D" name n)
             (when (= (mod i 6) 0) (terpri)))
    (terpri))
  (format t "decoded as none: ~D, by primary opcode:" nill)
  (let ((ops nil))
    (maphash (lambda (op n) (push (cons op n) ops)) illegal)
    (loop for (op . n) in (sort ops #'< :key #'car) do (format t " ~2,'0Xh:~D" op n)))
  (terpri))

(let ((cpu (make-mips)) (lo +exe-addr+) (hi (+ +exe-addr+ (* 4 +exe-nwords+))) (n 0) (seen (make-hash-table)))
  (dotimes (i +exe-nwords+)
    (mips-store 32 (+ +exe-addr+ (* 4 i)) (aref *exe-words* i)))
  (mips-reset cpu +exe-pc0+)
  (setf (aref (mips-gpr cpu) 29) #x801FFFF0
        (aref (mips-cop0 cpu) 12) #x40000000)
  (loop while (and (< n 200000) (<= lo (mips-pc cpu)) (< (mips-pc cpu) hi))
        do (setf (gethash (r3000a-decode (mips-fetch (mips-pc cpu))) seen) t)
           (r3000a-sys-step cpu)
           (incf n))
  (format t "ran ~D steps from the entry, ~D different instructions; left the text at ~8,'0X (r9 ~2,'0X, ra ~8,'0X)~%"
          n (hash-table-count seen) (mips-pc cpu) (aref (mips-gpr cpu) 9) (aref (mips-gpr cpu) 31))
  (format t "SR ~8,'0X Cause ~8,'0X EPC ~8,'0X~%"
          (aref (mips-cop0 cpu) 12) (aref (mips-cop0 cpu) 13) (aref (mips-cop0 cpu) 14)))
