;; MIPS semantics on sample values, in every model: each instruction run once
;; through the model's executor, the results checked against [MIPSIV] (and
;; [R3000] for the 32-bit CPU). What differs by model is checked per model:
;; 32-bit results are sign-extended on the R5900, stored as they are on the
;; R3000A.
(in-package :isa.mips)

(defvar *fails* 0)

(defun run1 (m cpu name &rest fields)
  "run instruction NAME of model M with FIELDS (a plist) on CPU at pc #x1000"
  (mips-reset cpu #x1000)
  (funcall (intern (format nil "~A-EXECUTE" m) :isa.mips) cpu
           (apply #'isa-encode (mips-model-isa m) name fields))
  cpu)

(defun want (m what got expected)
  (format t "~(~6A~) ~28A ~16,'0X~:[  WRONG, want ~16,'0X~;~]~%" m what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(dolist (m (mips-models))
  (let* ((cpu (make-mips)) (x64 (= (getf (cdr (assoc m *mips-models*)) :xlen) 64)))
    (flet ((r (n) (aref (mips-gpr cpu) n))
           (setr (n v) (setf (aref (mips-gpr cpu) n) v))
           (w32 (v) (if x64 (ldb (byte 64 0) (sext 32 v)) (ldb (byte 32 0) v))))
      (setr 1 (w32 #xFFFFFFFF)) (setr 2 5) (setr 3 (w32 #x7FFFFFFF)) (setr 4 70)
      ;; addu: 32-bit wrap, sign-extended in a 64-bit model
      (run1 m cpu 'addu :rd 10 :rs 1 :rt 2) (want m "addu -1 + 5" (r 10) 4)
      (run1 m cpu 'addu :rd 10 :rs 3 :rt 2) (want m "addu 2^31-1 + 5" (r 10) (w32 #x80000004))
      ;; add: the same with an overflow exception and no write
      (setr 10 0)
      (run1 m cpu 'add :rd 10 :rs 3 :rt 2) (want m "add overflows" (mips-exc cpu) +exc-overflow+)
      (want m "add: rd unwritten" (r 10) 0)
      (run1 m cpu 'add :rd 10 :rs 1 :rt 2) (want m "add -1 + 5" (r 10) 4)
      (run1 m cpu 'subu :rd 10 :rs 0 :rt 2) (want m "subu 0 - 5" (r 10) (w32 #xFFFFFFFB))
      ;; a sign-extended 16-bit immediate
      (run1 m cpu 'addiu :rs 2 :rt 11 :imm #x8000) (want m "addiu 5 + -32768" (r 11) (w32 #xFFFF8005))
      (run1 m cpu 'andi :rs 1 :rt 12 :imm #x8001) (want m "andi zero-extends" (r 12) #x8001)
      (run1 m cpu 'ori :rs 2 :rt 12 :imm #x8000) (want m "ori" (r 12) #x8005)
      (run1 m cpu 'lui :rt 13 :imm #x8001) (want m "lui #x8001" (r 13) (w32 #x80010000))
      (run1 m cpu 'nor :rd 14 :rs 0 :rt 2) (want m "nor 0 5" (r 14) (if x64 #xFFFFFFFFFFFFFFFA #xFFFFFFFA))
      (run1 m cpu 'sll :rd 15 :rt 3 :sa 1) (want m "sll 2^31-1 << 1" (r 15) (w32 #xFFFFFFFE))
      ;; slt compares signed, sltu unsigned
      (run1 m cpu 'slt :rd 16 :rs 1 :rt 2) (want m "slt -1 < 5" (r 16) 1)
      (run1 m cpu 'sltu :rd 16 :rs 1 :rt 2) (want m "sltu #xFFFFFFFF < 5" (r 16) 0)
      ;; r0 stays zero
      (run1 m cpu 'addiu :rs 2 :rt 0 :imm 1) (want m "addiu r0 is dropped" (r 0) 0)
      ;; memory is little-endian; lw sign-extends on the R5900
      (setr 5 (w32 #x81020304)) (setr 6 #x2000)
      (run1 m cpu 'sw :rs 6 :rt 5 :imm #xFFFC) (want m "sw: byte at #x1FFC" (mem-read 8 #x1FFC) 4)
      (want m "sw: byte at #x1FFF" (mem-read 8 #x1FFF) #x81)
      (run1 m cpu 'lw :rs 6 :rt 17 :imm #xFFFC)
      (if (member :load-delay (mips-model-features m))
          (progn (want m "lw: in its delay slot" (mips-ldr cpu) 17)
                 (want m "lw: the value in flight" (mips-ldv cpu) #x81020304))
          (want m "lw -4(r6)" (r 17) (w32 #x81020304)))
      (run1 m cpu 'lw :rs 6 :rt 17 :imm 2) (want m "lw misaligned" (mips-exc cpu) +exc-adel+)
      ;; branches: to the delay slot + offset * 4, through nnpc
      (run1 m cpu 'bne :rs 1 :rt 2 :offset #xFFFE) (want m "bne taken, -8" (mips-nnpc cpu) #xFFC)
      (run1 m cpu 'bne :rs 2 :rt 2 :offset #xFFFE) (want m "bne not taken" (mips-nnpc cpu) #x1008)
      (run1 m cpu 'jal :target #x100004) (want m "jal target" (mips-nnpc cpu) #x400010)
      (want m "jal link" (r 31) #x1008)
      ;; an encoding without semantics is a reserved instruction
      (mips-reset cpu #x1000)
      (funcall (intern (format nil "~A-EXECUTE" m) :isa.mips) cpu #x74000000)
      (want m "jalx is illegal" (mips-exc cpu) +exc-illegal+))))

(format t "~D wrong~%" *fails*)
(unless (= *fails* 0) (error "MIPS semantics differ from the manual"))
