;; lowering: every SPU instruction that only reads and writes registers, stepped by the lowered interpreter from
;; edge and random operands (rt, ra, rb and rc all set, immediates at their edges), against the same step run by
;; ctil's evaluator while this program is lowered; a result that differs is printed with its operands
(in-package :isa.spu)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *spuops-skip*
    '(lqd lqx lqa lqr stqd stqx stqa stqr br bra brasl brhnz brhz brnz brsl brz bi bihnz bihz binz bisl bisled biz
      iret hbr hbra hbrr heq heqi hgt hgti hlgt hlgti mfspr mtspr rchcnt rdch wrch stopd sync dsync nop lnop stop
      fscrrd fscrwr)
    "loads, stores, branches, hints, halts, channels and the special registers: more than registers")
  (defun spuops-mix (x)
    (let ((z (ldb (byte 64 0) (* (logxor x (ash x -29)) #xBF58476D1CE4E5B9))))
      (logxor z (ash z -32))))
  (defun spuops-operands ()
    (append (list 0 (1- (ash 1 128)) #x7F7F7F7F7F7F7F7F7F7F7F7F7F7F7F7F #x80808080808080808080808080808080
                  #x017F80FE00FF7E81017F80FE00FF7E81 #x7FFF80000001FFFF7FFF80000001FFFF
                  #x7FFFFFFF80000000000000017FFFFFFF #x3F8000007F800000FF800000BF800000
                  #x0010203040506070809A0B0C0D0E0F1F #xEEF75D949FC0869AAE4FA501205365C6)
            (loop for k below 6 collect (logior (ash (spuops-mix (* 2 k)) 64) (spuops-mix (1+ (* 2 k)))))))
  (defun spuops-imm (width k)
    "the K-th immediate of WIDTH bits: 0, 1, the top of the positive half, the bottom of the negative, all ones"
    (nth (mod k 5) (list 0 1 (1- (ash 1 (1- width))) (ash 1 (1- width)) (1- (ash 1 width)))))
  (defun spuops-run (word a b c d)
    "rt (r3) after one step of WORD at 0x100 from rt = C, ra = A, rb = B, rc (r6) = D, in the evaluator"
    (let ((cpu (make-spu)))
      (setf (aref (spu-gpr cpu) 3) c (aref (spu-gpr cpu) 4) a (aref (spu-gpr cpu) 5) b (aref (spu-gpr cpu) 6) d)
      (spu-ls-store cpu #x100 4 word)
      (setf (spu-pc cpu) #x100 (spu-status cpu) +spu-running+)
      (spu-step cpu)
      (aref (spu-gpr cpu) 3)))
  (defun spuops-cases ()
    "-> ((index word a b c d) ...) and the instructions' names, for every instruction not skipped"
    (let ((ops (spuops-operands)) (cases nil) (names nil) (k 0))
      (dolist (i (core::isa-insn-list 'spu))
        (unless (member (core::insn-name i) *spuops-skip*)
          (let ((fields (mapcar #'first (core::insn-fields i))))
            (dotimes (j 12)
              (let ((plist nil))
                (dolist (f fields)
                  (let ((nm (symbol-name f)))
                    (setq plist (append plist
                                        (list (intern nm :keyword)
                                              (cond ((string= nm "RT") 3) ((string= nm "RA") 4) ((string= nm "RB") 5)
                                                    ((string= nm "RC") 6)
                                                    (t (spuops-imm (third (assoc f (core::insn-fields i))) j))))))))
                (push (list k (apply #'isa-encode 'spu (core::insn-name i) plist)
                            (nth j ops) (nth (mod (+ (* 5 j) 3) 16) ops) (nth (mod (+ (* 3 j) 7) 16) ops)
                            (nth (mod (+ (* 7 j) 11) 16) ops))
                      cases)))
            (push (core::insn-name i) names)
            (setq k (+ k 1)))))
      (values (nreverse cases) (nreverse names)))))

(defmacro spuops-tables ()
  (multiple-value-bind (cases names) (spuops-cases)
    (let ((n (length cases)))
      `(progn
         (declaim (type (simple-array (unsigned-byte 32) (,n)) *spuops-word*)
                  (type (simple-array (unsigned-byte 128) (,n)) *spuops-a* *spuops-b* *spuops-c* *spuops-d* *spuops-want*)
                  (type (simple-array (unsigned-byte 16) (,n)) *spuops-op*))
         ,@(loop for (var col el) in '((*spuops-word* 1 (unsigned-byte 32)) (*spuops-a* 2 (unsigned-byte 128))
                                       (*spuops-b* 3 (unsigned-byte 128)) (*spuops-c* 4 (unsigned-byte 128))
                                       (*spuops-d* 5 (unsigned-byte 128)) (*spuops-op* 0 (unsigned-byte 16)))
                 collect `(defparameter ,var (make-array ,n :element-type ',el
                                                            :initial-contents ',(mapcar (lambda (c) (nth col c)) cases))))
         (defparameter *spuops-want* (make-array ,n :element-type '(unsigned-byte 128)
                                                    :initial-contents ',(mapcar (lambda (c) (apply #'spuops-run (cdr c))) cases)))
         (defconstant +spuops-n+ ,n)
         (defconstant +spuops-insns+ ,(length names))
         (defun spuops-name (k)
           (declare (type (unsigned-byte 16) k))
           (case k ,@(loop for nm in names for k from 0 collect `(,k (host-write-string ,(string-downcase (symbol-name nm))))))
           nil)))))

(spuops-tables)

(defvar *spuops-cpu* (make-spu))
(declaim (type spu *spuops-cpu*))

(defun spuops-hex (v)
  (declare (type (unsigned-byte 128) v))
  (host-write-hex (ldb (byte 64 64) v) 16) (host-write-hex (ldb (byte 64 0) v) 16))

(define-entry main "main" ()
  (let ((cpu *spuops-cpu*) (all 0) (agree 0) (insns-bad 0))
    (declare (type (unsigned-byte 32) all agree insns-bad))
    (dotimes (k +spuops-insns+)
      (let ((bad 0))
        (declare (type (unsigned-byte 32) bad))
        (dotimes (i +spuops-n+)
          (when (= (aref *spuops-op* i) k)
            (setf (aref (spu-gpr cpu) 3) (aref *spuops-c* i) (aref (spu-gpr cpu) 4) (aref *spuops-a* i)
                  (aref (spu-gpr cpu) 5) (aref *spuops-b* i) (aref (spu-gpr cpu) 6) (aref *spuops-d* i))
            (spu-ls-store cpu #x100 4 (aref *spuops-word* i))
            (setf (spu-pc cpu) #x100 (spu-status cpu) +spu-running+)
            (spu-step cpu)
            (setq all (+ all 1))
            (if (= (aref (spu-gpr cpu) 3) (aref *spuops-want* i))
                (setq agree (+ agree 1))
                (progn
                  (setq bad (+ bad 1))
                  (when (<= bad 2)
                    (host-write-string "  ") (spuops-name k) (host-write-string " word ")
                    (host-write-hex (aref *spuops-word* i) 8) (host-write-string " a ") (spuops-hex (aref *spuops-a* i))
                    (host-write-string " got ") (spuops-hex (aref (spu-gpr cpu) 3)) (host-write-string " want ")
                    (spuops-hex (aref *spuops-want* i)) (host-newline))))))
        (unless (= bad 0)
          (setq insns-bad (+ insns-bad 1))
          (spuops-name k) (host-write-string ": ") (host-write-udec bad) (host-write-string " differ") (host-newline))))
    (host-write-udec +spuops-insns+) (host-write-string " instructions, ") (host-write-udec all)
    (host-write-string " steps: ") (host-write-udec agree) (host-write-string " as the evaluator, ")
    (host-write-udec insns-bad) (host-write-string " instructions with a difference") (host-newline))
  nil)
