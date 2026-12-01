;;;; defx86.lisp - the x86-64 instruction form: encoding, operands, semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (defx86 add.r/m64.r64 "REX.W + 01 /r"
;;;;   ((dest :rm gpr 64 :rw :mem 64) (src :reg gpr 64 :r))
;;;;   (:asm "ADD r/m64, r64") (:page "ADD") (:opsize 64)
;;;;   (psetq dest (wrap 64 (+ dest src)) cf (carry-out 64 dest src) ...)
;;;;   (setq pf (x86-even-parity 8 dest) zf (b2i (= dest 0)) sf (bit-at dest 63)))
;;;;
;;;; The opcode string is the SDM's opcode column, read here (at compile time)
;;;; into the encoding word that both the emitter and the decoder of enc.lisp
;;;; use. Each operand is (NAME ROLE CLASS WIDTH ACCESS . OPTIONS):
;;;;   ROLE    :reg ModRM.reg, :rm ModRM.r/m, :vvvv VEX.vvvv, :imm an immediate,
;;;;           :is4 a register in imm8[7:4], :opreg the opcode's low 3 bits,
;;;;           :fixed an implicit register (:fixed N) or the constant 1
;;;;   CLASS   gpr, vec (xmm/ymm), imm, mem (memory only), one
;;;;   ACCESS  :r, :w, :rw
;;;;   :mem W  an r/m operand that may be W bits of memory
;;;;   :sext W an immediate sign extended to W bits (Vol. 2A, 2.2.1.5)
;;;; The body is the semantics, in the core vocabulary: a function
;;;; (X86/NAME cpu dest-n src-n ...) of the operands' register numbers (or
;;;; immediates) in which each operand's NAME is bound to its value (a
;;;; register operand's value, at its width), each register named in the
;;;; body (rax ... r15) to its 64 bits, each flag named (cf pf af zf sf of) to
;;;; its bit; what the body sets is written back at the end. A memory operand
;;;; is read as a register (mod = 11); a memory-only one is MVAL.
;;;; (:unread why): the SDM's Operation for the form isn't read; there is no
;;;; function. (:undefined f...) flags the SDM leaves undefined (the body
;;;; keeps them, so they are undefined in some cases at least); (:flags-unread
;;;; f...) flags whose prose isn't read. A body with floating-point arithmetic
;;;; writes it with the forms of fp.lisp (x86-fp ...: core's IEEE primitives
;;;; under MXCSR's rules); it also has MXCSR and FPX, this instruction's
;;;; exceptions, and ends as fp.lisp's X86-FP-END says. X86F-FLOAT is true of it.

(in-package :isa.x86)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (x86-form (:conc-name x86f-))
    name opcode operands asm page (opsize 0) (vlen 0) cpuid undefined flags-unread unread float
    fn (index 0) (enc 0)
    body) ; the semantics forms as written (for instruction selection)

  (defvar *x86-forms* (make-hash-table :test 'eq))
  (defvar *x86-form-list* nil "the forms, last defined first")

  ;; the encoding word's fields: (name width position)
  (defparameter *x86-enc-fields*
    '((opc 8 0) (map 2 8) (p66 1 10) (rep 2 11) (rexw 1 13) (vex 1 14) (vexl 1 15) (pp 2 16)
      (vexw 1 18) (modrm 4 19) (plusr 1 23) (imm 4 24) (imm2 4 28) (extra 9 32) (byte 1 41)
      (rmmem 1 42) (rmreg 1 43) (lig 1 44) (wig 1 45) (is4 1 46)))

  (defun x86-enc-field (name)
    (or (cdr (assoc name *x86-enc-fields*)) (error "no encoding field ~S" name)))

  (defun x86-hex-byte-p (s)
    (and (= (length s) 2) (digit-char-p (char s 0) 16) (digit-char-p (char s 1) 16)))

  (defun x86-words (s)
    "the words of S, apart by spaces and commas"
    (let ((words nil) (start nil))
      (dotimes (i (length s))
        (if (member (char s i) '(#\Space #\,))
            (when start (push (subseq s start i) words) (setq start nil))
            (unless start (setq start i))))
      (when start (push (subseq s start) words))
      (nreverse words)))

  (defun x86-split-dots (s)
    (let ((parts nil) (start 0))
      (dotimes (i (length s))
        (when (char= (char s i) #\.)
          (push (subseq s start i) parts)
          (setq start (1+ i))))
      (push (subseq s start) parts)
      (nreverse parts)))

  (defun x86-encoding (opcode operands opsize vlen)
    "the encoding word of the opcode column OPCODE"
    (let ((f (list 'modrm 0 'extra 0)) (bytes nil) (vex nil) (imms nil))
      (flet ((put (k v) (setf (getf f k) v)))
        (dolist (w (x86-words opcode))
          (cond ((member w '("+" "NP" "NFx") :test #'string=))
                ((string= w "REX.W") (put 'rexw 1))
                ((and (> (length w) 4) (string= (subseq w 0 4) "VEX."))
                 (setq vex t)
                 (put 'vex 1)
                 (dolist (p (cdr (x86-split-dots w)))
                   (cond ((member p '("LZ" "L0" "128") :test #'string=) (put 'vexl 0))
                         ((string= p "LIG") (put 'lig 1))
                         ((member p '("L1" "256") :test #'string=) (put 'vexl 1))
                         ((string= p "66") (put 'pp 1))
                         ((string= p "F3") (put 'pp 2))
                         ((string= p "F2") (put 'pp 3))
                         ((string= p "0F") (put 'map 1))
                         ((string= p "0F38") (put 'map 2))
                         ((string= p "0F3A") (put 'map 3))
                         ((string= p "W1") (put 'vexw 1))
                         ((string= p "W0"))
                         ((string= p "WIG") (put 'wig 1))
                         (t (error "VEX field ~A in ~S" p opcode)))))
                ((and (>= (length w) 2) (string= (subseq w 0 2) "/r")) (put 'modrm 9))
                ((and (= (length w) 2) (char= (char w 0) #\/) (digit-char-p (char w 1) 8))
                 (put 'modrm (1+ (digit-char-p (char w 1)))))
                ((string= w "/is4") (put 'is4 1) (push 1 imms))
                ((member w '("ib" "cb") :test #'string=) (push 1 imms))
                ((member w '("iw" "cw") :test #'string=) (push 2 imms))
                ((member w '("id" "cd") :test #'string=) (push 4 imms))
                ((string= w "io") (push 8 imms))
                ((member w '("rb" "rw" "rd" "ro") :test #'string=) (put 'plusr 1))
                ((and (>= (length w) 2) (x86-hex-byte-p (subseq w 0 2)))
                 (let ((b (parse-integer w :end 2 :radix 16)) (rest (subseq w 2)))
                   (cond ((string= rest ""))
                         ((char= (char rest 0) #\+) (put 'plusr 1))
                         ((string= rest "/r") (put 'modrm 9))
                         ((and (= b #x0F) (x86-hex-byte-p rest)) ; '0F38', the escape run together (S-11)
                          (push b bytes)
                          (setq b (parse-integer rest :radix 16)))
                         (t (error "opcode word ~A in ~S" w opcode)))
                   (if (and (null bytes) (not vex) (member b '(#x66 #xF2 #xF3)))
                       (if (= b #x66) (put 'p66 1) (put 'rep (if (= b #xF3) 1 2)))
                       (push b bytes))))
                (t (error "opcode word ~A in ~S" w opcode))))
        (setq bytes (nreverse bytes) imms (nreverse imms))
        (when (and (not vex) (eql (first bytes) #x0F) (cdr bytes))
          (pop bytes)
          (put 'map 1)
          (when (and (cdr bytes) (member (first bytes) '(#x38 #x3A)))
            (put 'map (if (= (pop bytes) #x38) 2 3))))
        (put 'opc (pop bytes))
        (when bytes (put 'extra (+ 256 (pop bytes))))
        (put 'imm (or (first imms) 0))
        (put 'imm2 (or (second imms) 0))
        ;; a 16-bit operand size is the 66 prefix, which the column leaves out
        (when (and (= opsize 16) (not vex) (= vlen 0)) (put 'p66 1))
        (dolist (o operands)
          (destructuring-bind (name role class width access &rest opts) o
            (declare (ignore name access))
            (when (and (eq class 'gpr) (= width 8) (member role '(:reg :rm :opreg))) (put 'byte 1))
            (when (eq role :rm)
              (when (eq class 'mem) (put 'rmmem 1))
              (unless (or (eq class 'mem) (getf opts :mem)) (put 'rmreg 1))
              ;; SETcc's rows say neither /r nor /digit (erratum E-16)
              (when (and (eql (getf f 'modrm) 0) (eql (getf f 'plusr 0) 0)) (put 'modrm 1)))))
        (let ((word 0))
          (do ((tail f (cddr tail))) ((null tail))
            (destructuring-bind (width pos) (x86-enc-field (first tail))
              (setq word (dpb (second tail) (byte width pos) word))))
          word))))

  (defun x86-fn-name (name)
    (intern (concatenate 'string "X86/" (symbol-name name)) :isa.x86))

  (defun x86-arg-name (operand)
    (intern (concatenate 'string (symbol-name (first operand)) "-N") :isa.x86))

  (defun x86-explicit-p (operand)
    "an operand the form's function takes (not an implicit register or 1)"
    (not (eq (second operand) :fixed)))

  (defun register-x86-form (name opcode operands options &optional body)
    (let* ((old (gethash name *x86-forms*))
           (f (make-x86-form :name name :opcode opcode :operands operands
                             :asm (second (assoc :asm options)) :page (second (assoc :page options))
                             :opsize (or (second (assoc :opsize options)) 0)
                             :vlen (or (second (assoc :vlen options)) 0)
                             :cpuid (cdr (assoc :cpuid options))
                             :undefined (cdr (assoc :undefined options))
                             :flags-unread (cdr (assoc :flags-unread options))
                             :unread (second (assoc :unread options))
                             :float (x86-float-body-p body)
                             :fn (unless (assoc :unread options) (x86-fn-name name))
                             :body body)))
      (setf (x86f-enc f) (x86-encoding opcode operands (x86f-opsize f) (x86f-vlen f)))
      (if old
          (progn (setf (x86f-index f) (x86f-index old))
                 (setq *x86-form-list* (substitute f old *x86-form-list*)))
          (progn (setf (x86f-index f) (length *x86-form-list*))
                 (push f *x86-form-list*)))
      (setf (gethash name *x86-forms*) f)))

  (defun x86-float-body-p (body)
    "does BODY name one of the floating-point forms of fp.lisp?"
    (cond ((symbolp body) (member body *x86-fp-forms*))
          ((atom body) nil)
          (t (or (x86-float-body-p (car body)) (x86-float-body-p (cdr body))))))

  (defun find-x86-form (name)
    (or (gethash name *x86-forms*) (error "unknown x86 form ~S" name)))

  (defun x86-form-list () (reverse *x86-form-list*))

  (defun x86-body-symbols (form written all)
    "the symbols FORM sets (SETQ, PSETQ) into WRITTEN and mentions into ALL (lists), as two values"
    (cond ((symbolp form) (values written (if (member form all) all (cons form all))))
          ((atom form) (values written all))
          (t (when (and (member (car form) '(setq psetq)))
               (do ((tail (cdr form) (cddr tail))) ((null tail))
                 (unless (member (car tail) written) (push (car tail) written))))
             (dolist (x form)
               (multiple-value-setq (written all) (x86-body-symbols x written all)))
             (values written all))))

  (defparameter *x86-gpr-names* '(rax rcx rdx rbx rsp rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15))
  ;; the status flags a body names, fields of RFLAGS (state.lisp's defregs)
  (defparameter *x86-flag-names* '(cf pf af zf sf of))

  (defun x86-operand-read (o vex)
    (declare (ignore vex))
    (destructuring-bind (name role class width access &rest opts) o
      (declare (ignore name access))
      (let ((n (if (eq role :fixed) (getf opts :fixed 0) (x86-arg-name o))))
        (ecase class
          (gpr `(wrap ,width (reg gpr ,n)))
          (vec `(x86-vreg cpu ,n ,width))
          (mem `(x86-mem cpu ,width))
          (one 1)
          ((imm rel) (if (getf opts :sext)
                         `(wrap ,(getf opts :sext) (sext ,width ,n))
                         n))))))

  (defun x86-operand-write (o vex)
    (destructuring-bind (name role class width access &rest opts) o
      (declare (ignore access))
      (let ((n (if (eq role :fixed) (getf opts :fixed 0) (x86-arg-name o))))
        (ecase class
          ;; a 32-bit write zero extends, an 8- or 16-bit one keeps the rest ([SDM] Vol. 1, 3.4.1.1)
          (gpr `(set-reg-ext gpr ,n ,width ,name ,(if (>= width 32) :zero :keep)))
          (vec `(x86-set-vreg cpu ,n ,width ,name ,vex))
          (mem `(x86-set-mem cpu ,width ,name))
          ((imm rel one) (error "a write to the immediate ~S" name))))))

  (defun x86-semantics (operands body vex)
    (multiple-value-bind (written all) (x86-body-symbols body nil nil)
      (let* ((ops (remove-if-not (lambda (o) (member (first o) all)) operands))
             (regs (remove-if-not (lambda (r) (member r all)) *x86-gpr-names*))
             (flags (remove-if-not (lambda (f) (member f all)) *x86-flag-names*))
             (fp (x86-float-body-p body))
             (vars (append (mapcar (lambda (o) (list (first o) (x86-operand-read o vex))) ops)
                           (mapcar (lambda (r) (list r `(reg gpr ,(position r *x86-gpr-names*)))) regs)
                           (mapcar (lambda (f) (list f `(reg-field rflags ,f))) flags)
                           (when fp '((mxcsr (reg mxcsr)) (fpx 0)))))
             (wflags (remove-if-not (lambda (f) (member f written)) flags)))
        `(with-isa (x86)
          (let ,vars
           (declare (ignorable ,@(mapcar #'first vars)))
           (block x86-sem
             ,@body
             ,@(when fp '((x86-fp-end)))
             ,@(loop for o in ops
                     when (and (member (first o) written) (not (member (third o) '(imm rel one))))
                       collect (x86-operand-write o vex))
             ,@(loop for r in regs when (member r written)
                     collect `(set-reg gpr ,(position r *x86-gpr-names*) (wrap 64 ,r)))
             ;; the flags the body set: one write of RFLAGS's fields (docs/norm.md, topic 2)
             ,@(when wflags `((set-reg-fields rflags ,@(loop for f in wflags append (list f f)))))
             ,@(when fp '((set-reg mxcsr mxcsr)))
             nil)))))))

;; deprecated: (x86-raise de) is (raise :divide-error), core's raise of the
;; fault by its meaning (state.lisp's defexceptions); nothing is written back
(defmacro x86-raise (name)
  `(raise ,(x86-fault-kind name)))

(defmacro defx86 (name opcode operands &rest options-and-body)
  (let ((options nil) (body options-and-body))
    (loop while (and (consp (car body)) (keywordp (caar body)))
          do (push (pop body) options))
    (setq options (nreverse options))
    (let ((vex (search "VEX." opcode)))
      `(progn
         (eval-when (:compile-toplevel :load-toplevel :execute)
           (register-x86-form ',name ,opcode ',operands ',options ',body))
         ,@(unless (assoc :unread options)
             `((defun ,(x86-fn-name name) (cpu ,@(mapcar #'x86-arg-name (remove-if-not #'x86-explicit-p operands)))
                 (declare (type x86 cpu))
                 ,(x86-semantics operands body (if vex t nil)))))
         ',name))))
