;; the recompiler's emitters, unit by unit: each covered PPU instruction is
;; emitted for a sample, its bytes decoded with x86-decode, and the decoded
;; forms compared with the isel plans of its first variant (the plans'
;; forms in order, a static choice's forms those of one branch, plus only
;; moves between registers and the state); then the guards (an instruction
;; outside its plan's assumptions is not native) and the trampolines
(in-package :rec)

(defvar *names* (let ((v (make-array isa.x86::+x86-forms+ :initial-element nil)))
                  (dolist (f (x86-form-list) v) (setf (aref v (x86f-index f)) (x86f-name f)))))
(defvar *moves* '(isa.x86::mov.r64.r/m64 isa.x86::mov.r/m64.r64 isa.x86::mov.r64.imm64
                  isa.x86::mov.r32.r/m32 isa.x86::mov.r/m32.r32))
(defvar *fails* 0)

(defun decoded (start end)
  "the forms of the bytes of *rec-code* from START to END: ((name reg rm mem) ...)"
  (let ((x (make-x86-insn)) (p start) (out nil))
    (loop while (< p end)
          do (let ((f (x86-decode *rec-code* p x)))
               (when (< f 0) (push (list :bad (aref *rec-code* p)) out) (return))
               (push (list (aref *names* f) (x86i-reg x) (x86i-rm x) (x86i-mem x)) out)
               (setq p (+ p (x86i-len x)))))
    (nreverse out)))

(defun show (what forms)
  (format t "~A:~{ ~(~A~)~}~%" what
          (mapcar (lambda (d) (if (eq (car d) :bad) "BAD"
                                  (format nil "~A~:[(~D,~D)~;[mem]~]" (first d) (= (fourth d) 1) (second d) (third d))))
                  forms)))

(defvar *tilings* (ppu-x86-tilings))

(defun variant-plans (name)
  "the plans of NAME's first variant, in the order they are emitted (stores last)"
  (let ((writes (third (second (find name *tilings* :key #'first)))))
    (mapcar #'cdr (append (remove :store writes :key #'caar)
                          (remove-if-not (lambda (w) (eq (caar w) :store)) writes)))))

(defun plan-forms (name)
  (mapcan (lambda (op)
            (cond ((and (consp op) (eq (car op) :cc))
                   ;; a flags pair: the producer, the consumer, a SETcc's MOVZX
                   (if (string= (subseq (isa.x86::x86-mnemonic (find-x86-form (third op))) 0 3) "set")
                       (list (second op) (third op) 'isa.x86::movzx.r32.r/m8)
                       (list (second op) (third op))))
                  ;; a carry pair: the producer, the consumer, a carry out's SETB or SETO and MOVZX
                  ((and (consp op) (eq (car op) :cf)) (list (second op) (third op)))
                  ((and (consp op) (eq (car op) :cfout))
                   (list (second op) (third op) 'isa.x86::setb.r/m8 'isa.x86::movzx.r32.r/m8))
                  ((and (consp op) (eq (car op) :ofout))
                   (list (second op) (third op) 'isa.x86::seto.r/m8 'isa.x86::movzx.r32.r/m8))
                  ;; a result in an implicit register: its form (RAX and RDX moved around it)
                  ((and (consp op) (eq (car op) :out)) (list (second op)))
                  ;; one form's carry or overflow: the form, SETB or SETO, MOVZX
                  ((and (consp op) (eq (car op) :cfout1))
                   (list (second op) 'isa.x86::setb.r/m8 'isa.x86::movzx.r32.r/m8))
                  ((and (consp op) (eq (car op) :ofout1))
                   (list (second op) 'isa.x86::seto.r/m8 'isa.x86::movzx.r32.r/m8))
                  ((and (consp op) (eq (car op) :mem)) (list (second op)))
                  ((consp op) (error "plan-forms: a node kind this test does not know: ~S" op))
                  (t (list op))))
          (variant-ops (third (second (find name *tilings* :key #'first))))))

(defun static-plans-p (name)
  (some (lambda (p) (isel::mentions-p p '(:static))) (variant-plans name)))

(defun check-plan (name forms)
  "are FORMS the plans' forms in order, with only moves between? (with a
   static choice: some of them in order, those of the branches taken)"
  (let ((want (plan-forms name)) (got (mapcar #'first forms)) (static (static-plans-p name)))
    (loop for g in got
          do (cond ((and want (eq g (car want))) (pop want))
                   ((member g *moves*))
                   ((and static (member g want)) (setq want (cdr (member g want))))
                   (t (return-from check-plan nil))))
    (or static (null want))))

(defun enc (name &rest fields)
  "a PPU instruction word; NAME read in any package"
  (apply #'isa-encode 'ppu (intern (symbol-name name) :isa.ppc) fields))

(defun sample (name &rest overrides)
  (apply #'isa-encode 'ppu name
         ;; bo 20: branch always (bc, bclr: plans need BO's bit 2, no CTR decrement)
         (append overrides '(:rt 3 :ra 4 :rb 5 :rs 6 :si #xFFFB :ui #x1234 :spr #x100 :bo 20 :bi 6 :bf 2))))

(defun hot (&rest pairs)
  "guest GPR, host register, ...: the block's aliases"
  (dotimes (g 32) (setf (aref *rec-alias* g) 255))
  (loop for (g r) on pairs by #'cddr do (setf (aref *rec-alias* g) r))
  (setq *rec-dirty* 0))

(defun emit-one (insn)
  (setq *rec-pos* 0)
  (rec-begin)
  (rec-begin-insn)
  (rec-native insn t))

(defvar *largest* 0 "the most bytes an emitter wrote")

;; every covered instruction: all in the state, then with hot registers
(dolist (name (rec-covered-names))
  (dolist (aliases (list nil (list 4 11 3 12) (list 3 13 5 14 6 15)))
    (apply #'hot aliases)
    (let* ((ok (emit-one (sample name))) (forms (decoded 0 *rec-pos*))
           (good (and ok (check-plan name forms))))
      (setq *largest* (max *largest* *rec-pos*))
      (unless good (incf *fails*))
      (show (format nil "~(~A~)~@[ hot ~{r~D->~D~^ ~}~]~:[ MISMATCH~;~]" name aliases good) forms))))

;; destination = source, in aliases: the two-address copy must not clobber
(hot 3 11 4 12)
(emit-one (enc 'subf :rt 4 :ra 3 :rb 4))
(show "subf r4,r3,r4" (decoded 0 *rec-pos*))
(emit-one (enc 'add :rt 3 :ra 3 :rb 3))
(show "add r3,r3,r3" (decoded 0 *rec-pos*))
(emit-one (enc 'mullw :rt 3 :ra 4 :rb 3))
(show "mullw r3,r4,r3" (decoded 0 *rec-pos*))

;; guards: outside the plan's assumptions there is no native code
(hot)
(dolist (c (list (list "addi r3,0,5" (enc 'addi :rt 3 :ra 0 :si 5))
                 (list "addi r3,r4,5" (enc 'addi :rt 3 :ra 4 :si 5))
                 (list "add. r3,r4,r5" (enc 'add :rt 3 :ra 4 :rb 5 :rc 1))
                 (list "addo r3,r4,r5" (enc 'add :rt 3 :ra 4 :rb 5 :oe 1))
                 (list "and. r3,r4,r5" (enc 'and :ra 3 :rs 4 :rb 5 :rc 1))
                 (list "b +8" (enc 'b :li 2))
                 (list "lwz r3,0(r4)" (enc 'lwz :rt 3 :ra 4))))
  (format t "~A: native ~:[no~;yes~], ends block ~:[no~;yes~]~%"
          (first c) (emit-one (second c)) (rec-ends-block-p (second c))))

;; the trampolines: entry, an interpreter call, the end
(rec-begin)
(dotimes (g 32) (setf (aref *rec-uses* g) 0))
(rec-count 3) (rec-count 3) (rec-count 4) (rec-count 4) (rec-count 4) (rec-count 5)
(rec-choose-hot)
(format t "hot:~{ ~A~}~%" (loop for g below 32 unless (= (aref *rec-alias* g) 255)
                                 collect (format nil "r~D->~D" g (aref *rec-alias* g))))
(let ((entry (rec-emit-prologue)))
  (show "exit" (decoded 0 entry))
  (let ((p *rec-pos*))
    (show "entry" (decoded entry p))
    (rec-native (enc 'add :rt 3 :ra 4 :rb 5) t)
    (setq p *rec-pos*)
    (let ((w (enc 'subf :rt 3 :ra 4 :rb 5)))
      (rec-emit-fallback #x10004 1 w (rec-step-address w)))
    (show "fallback" (decoded p *rec-pos*))
    (setq *largest* (max *largest* (- *rec-pos* p)))
    (setq p *rec-pos*)
    (rec-emit-end #x10008 2 nil)
    (show "end" (decoded p *rec-pos*))))

(format t "~D emitters, ~D mismatches~%" (length (rec-covered-names)) *fails*)
;; a translator ends a block before an instruction that might not fit, sized by this bound
(format t "the largest instruction's code: ~D bytes, ~:[OVER~;under~] the bound of ~D~%"
        *largest* (<= *largest* +rec-insn-max-bytes+) +rec-insn-max-bytes+)
