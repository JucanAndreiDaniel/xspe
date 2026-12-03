;; SPU single precision on x86-64 (src/isel/x86vec.lisp's float lanes, docs/isel.md), in an hle
;; build (no FPSCR flags): the float instructions isel covers, each covering proved (the proof
;; row cites the exact cases it used and whether every host float form's operands are finite
;; for every input), then each plan run on edge operands (exponent 255, past the single range,
;; under the smallest normal, exponent-0 operands, truncation) by the x86 model of each form (its
;; SDM semantics, MXCSR at its reset value) against the SPU interpreter.
(in-package :isel)

;; 1. the coverings and their proofs
(defparameter *float-names* (list 'isa.spu::fm 'isa.spu::fa 'isa.spu::fs 'isa.spu::fma 'isa.spu::fms 'isa.spu::fnms
                                   'isa.spu::fceq 'isa.spu::fcgt 'isa.spu::fcmeq 'isa.spu::fcmgt
                                   'isa.spu::csflt 'isa.spu::cflts 'isa.spu::cfltu))
(defparameter *float-tilings* (spu-x86-search *float-names*))

(defun plan-size (plan)
  "-> the tiles of PLAN, each node once (a node it uses twice is the same
   list), and as a tree (each use)"
  (let ((seen (make-hash-table :test 'eq)))
    (labels ((tree (p) (cond ((and (consp p) (eq (car p) :op)) (1+ (reduce #'+ (mapcar #'tree (cddddr p)))))
                             ((and (consp p) (eq (car p) :static)) (+ (tree (third p)) (tree (fourth p))))
                             (t 0)))
             (dag (p) (cond ((and (consp p) (eq (car p) :op) (not (gethash p seen)))
                             (setf (gethash p seen) t)
                             (1+ (reduce #'+ (mapcar #'dag (cddddr p)))))
                            ((and (consp p) (eq (car p) :static)) (+ (dag (third p)) (dag (fourth p))))
                            (t 0))))
      (values (dag plan) (tree plan)))))

(let ((*print-pretty* nil))
  (dolist (x *float-tilings*)
    (let ((v (first (cdr x))))
      (if v
          (multiple-value-bind (dag tree) (plan-size (cdr (first (third v))))
            (format t "~(~A~): cost ~D, ~D tiles (~D as a tree)~%" (car x) (first v) dag tree))
          (format t "~(~A~): not covered~%" (car x)))))
  (print-guest-proofs "spu -> x86-64 floats" 'isa.spu::spu (isel-host :x86) *float-tilings*))

;; 2. the plans on edge operands, each form run by the x86 model
(defvar *model-fields* nil "alist: field -> value, for a plan's static leaves and choices")

(defun model-static-value (e)
  "E, an expression of the instruction's fields, valued (*MODEL-FIELDS*)"
  (eval `(let ,(mapcar (lambda (f) (list (car f) (cdr f))) *model-fields*) ,e)))

(defun x86-model-run (plan regs cpu &optional (memo (make-hash-table :test 'eq)))
  "PLAN's 128-bit value, each tile's form run by its function on CPU (an x86
   model: MXCSR at its reset value); REGS: alist (:reg r) -> value. A subplan
   the plan repeats (the same list) runs once (MEMO), as the emitter computes it"
  (if (and (consp plan) (eq (car plan) :op))
      (multiple-value-bind (v found) (gethash plan memo)
        (if found v (setf (gethash plan memo) (x86-model-run-1 plan regs cpu memo))))
      (x86-model-run-1 plan regs cpu memo)))

(defun x86-model-run-1 (plan regs cpu memo)
  (cond
    ((eq (car plan) :leaf)
     (let ((x (second plan)))
       (cond ((integerp x) x)
             ((assoc x regs :test #'equal) (cdr (assoc x regs :test #'equal)))
             ;; a lane value splatted: an integer, a constant's name or an expression of fields
             ((and (consp x) (eq (car x) 'vsplat) (integerp (second x)))
              (let ((k (model-static-value (third x))) (r 0))
                (dotimes (i (floor 128 (second x)) r)
                  (setq r (logior r (ash (ldb (byte (second x) 0) k) (* i (second x))))))))
             ;; a field, a constant or an expression of fields (an immediate)
             ((and (or (symbolp x) (consp x)) (not (and (consp x) (keywordp (car x))))) (model-static-value x))
             (t (error "x86-model-run: a leaf it cannot value: ~S" x)))))
    ((eq (car plan) :op)
     (let* ((f (isa.x86:find-x86-form (second plan)))
            (tile (x86-tile-of (second plan)))
            (args (mapcar (lambda (a) (x86-model-run a regs cpu memo)) (cddddr plan)))
            (explicit (remove-if (lambda (o) (eq (second o) :fixed)) (isa.x86:x86f-operands f)))
            (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) explicit))
            (next 0) (dest-reg nil)
            (call-args
              (loop for o in explicit
                    collect (let ((k (position (first o) (getf tile :params))))
                              (if (x86-imm-operand-p o)
                                  (if k (nth k args) (error "x86-model-run: ~S's immediate ~S has no value" (second plan) (first o)))
                                  (let ((r (incf next)))
                                    (setf (aref (isa.x86::x86-xmm cpu) r) (if k (nth k args) 0))
                                    (when (eq o dest) (setq dest-reg r))
                                    r))))))
       (unless dest-reg (error "x86-model-run: ~S writes no xmm operand" (second plan)))
       (apply (symbol-function (isa.x86::x86-fn-name (second plan))) cpu call-args)
       (aref (isa.x86::x86-xmm cpu) dest-reg)))
    ;; a choice on the fields
    ((eq (car plan) :static)
     (x86-model-run (if (model-static-value (second plan)) (third plan) (fourth plan)) regs cpu memo))
    (t (error "x86-model-run: a plan node it does not run: ~S" (car plan)))))

(defun spu-run-one (insn ra rb &optional rc)
  "rt of INSN (rt 3, ra 1, rb 2, rc 4 when given) run by the SPU interpreter"
  (let ((cpu (isa.spu::make-spu)))
    (setf (aref (isa.spu::spu-gpr cpu) 1) ra (aref (isa.spu::spu-gpr cpu) 2) rb)
    (when rc (setf (aref (isa.spu::spu-gpr cpu) 4) rc))
    (isa.spu::spu-load-program cpu (list (if rc (list insn 3 1 2 4) (list insn 3 1 2)) '(isa.spu::stop 0)) 0)
    (isa.spu::spu-start cpu 0)
    (isa.spu::spu-run cpu 10)
    (aref (isa.spu::spu-gpr cpu) 3)))

(defun single-bits (s e f) (logior (ash s 31) (ash e 23) f))
(defun quad (a b c d) (logior (ash a 96) (ash b 64) (ash c 32) d))

;; each pair: four lanes of ra and of rb. Exponent 255 is a large normal on the SPU, an
;; infinity or a NaN in IEEE single; exponent 0 is a zero whatever the fraction.
(defparameter *fm-edges*
  (list
   ;; exponent 255 operands: 2^128 * 1, the largest * 1, -2^128 * 1, 1.5 * 2^128 * 0.5
   (list (quad (single-bits 0 255 0) (single-bits 0 255 #x7FFFFF) (single-bits 1 255 0) (single-bits 0 255 #x400000))
         (quad (single-bits 0 127 0) (single-bits 0 127 0) (single-bits 0 127 0) (single-bits 0 126 0)))
   ;; products past the single range: saturated to the largest magnitude, its sign
   (list (quad (single-bits 0 255 #x7FFFFF) (single-bits 1 255 #x7FFFFF) (single-bits 0 200 0) (single-bits 0 128 1))
         (quad (single-bits 0 255 #x7FFFFF) (single-bits 0 128 0) (single-bits 1 200 0) (single-bits 0 255 #x7FFFFF)))
   ;; at the top: the largest * (1 + 2^-23) saturates, 2^128 * 2 is 2^129 (past 255) saturates
   (list (quad (single-bits 0 255 #x7FFFFF) (single-bits 0 255 0) (single-bits 0 255 #x7FFFFF) (single-bits 1 254 #x7FFFFF))
         (quad (single-bits 0 127 1) (single-bits 0 128 0) (single-bits 0 126 #x7FFFFF) (single-bits 0 128 0)))
   ;; underflow to +0, the smallest normal result, exponent-0 operands (zeros), a zero's sign
   (list (quad (single-bits 0 1 0) (single-bits 0 64 0) (single-bits 0 0 5) (single-bits 1 0 0))
         (quad (single-bits 0 1 0) (single-bits 0 64 0) (single-bits 0 200 0) (single-bits 0 127 0)))
   ;; just under the smallest normal (+0), truncation of an inexact product
   (list (quad (single-bits 0 64 0) (single-bits 0 127 #x7FFFFF) (single-bits 1 127 #x7FFFFF) (single-bits 0 63 #x7FFFFF))
         (quad (single-bits 0 63 #x7FFFFF) (single-bits 0 127 #x7FFFFF) (single-bits 0 127 #x7FFFFF) (single-bits 0 64 0)))
   ;; squares (ra the same value as rb): 2^128 squared and the largest squared saturate,
   ;; -1.5 squared, the smallest normal squared underflows
   (let ((x (quad (single-bits 0 255 0) (single-bits 0 255 #x7FFFFF) (single-bits 1 127 #x400000) (single-bits 0 1 0)))) (list x x))))

(defparameter *add-edges*
  (list
   ;; exponent 255 operands: the largest + itself saturates, 2^128 + 2^128 is 2^129 (saturates),
   ;; 2^128 - 2^128 is +0, the largest + 1 truncates to the largest
   (list (quad (single-bits 0 255 #x7FFFFF) (single-bits 0 255 0) (single-bits 0 255 0) (single-bits 0 255 #x7FFFFF))
         (quad (single-bits 0 255 #x7FFFFF) (single-bits 0 255 0) (single-bits 1 255 0) (single-bits 0 127 0)))
   ;; truncation toward zero: 1 + 2^-24, -1 - 2^-24, 1 - 2^-25 (below 1), 3 + 2^-23
   (list (quad (single-bits 0 127 0) (single-bits 1 127 0) (single-bits 0 127 0) (single-bits 0 128 #x400000))
         (quad (single-bits 0 103 0) (single-bits 1 103 0) (single-bits 1 102 0) (single-bits 0 104 0)))
   ;; exponent-0 operands are zeros, a sum under the smallest normal is +0, x + -x is +0
   (list (quad (single-bits 0 0 #x7FFFFF) (single-bits 0 1 1) (single-bits 1 50 #x123456) (single-bits 1 0 0))
         (quad (single-bits 0 127 0) (single-bits 1 1 0) (single-bits 0 50 #x123456) (single-bits 0 0 0)))))

(defparameter *fma-edges*
  (list
   ;; a product past the single range brought back by the addend (one rounding):
   ;; 2^128 * 2 - 2^128, the largest * 2 - the largest, 2^-126 * 2^-126 + 1, 1.5 * 1.5 - 2.25
   (list (quad (single-bits 0 255 0) (single-bits 0 255 #x7FFFFF) (single-bits 0 1 0) (single-bits 0 127 #x400000))
         (quad (single-bits 0 128 0) (single-bits 0 128 0) (single-bits 0 1 0) (single-bits 0 127 #x400000))
         (quad (single-bits 1 255 0) (single-bits 1 255 #x7FFFFF) (single-bits 0 127 0) (single-bits 1 128 #x100000)))
   ;; saturation of the sum, an exponent-0 addend, truncation of a product plus a tiny addend
   (list (quad (single-bits 0 255 #x7FFFFF) (single-bits 0 127 #x7FFFFF) (single-bits 1 127 #x7FFFFF) (single-bits 0 0 1))
         (quad (single-bits 0 128 0) (single-bits 0 127 #x7FFFFF) (single-bits 0 127 #x7FFFFF) (single-bits 0 127 0))
         (quad (single-bits 0 255 #x7FFFFF) (single-bits 0 0 #x7FFFFF) (single-bits 1 80 0) (single-bits 0 127 0)))))

(defparameter *compare-edges*
  (list
   ;; +0 and -0, an exponent-0 operand against +0 (both zero), exponent 255 against 254,
   ;; -1 against -2 (greater, but not in magnitude)
   (list (quad (single-bits 0 0 0) (single-bits 0 0 5) (single-bits 0 255 0) (single-bits 1 127 0))
         (quad (single-bits 1 0 0) (single-bits 0 0 0) (single-bits 0 254 #x7FFFFF) (single-bits 1 128 0)))
   ;; -3 against 3 (equal magnitudes), the largest negative against the largest, 1 against
   ;; the next single above it, the smallest normal against an exponent-0 operand
   (list (quad (single-bits 1 128 #x400000) (single-bits 1 255 #x7FFFFF) (single-bits 0 127 0) (single-bits 0 1 0))
         (quad (single-bits 0 128 #x400000) (single-bits 0 255 #x7FFFFF) (single-bits 0 127 1) (single-bits 1 0 #x7FFFFF)))))

(defun edge-check-scaled (name words scales)
  "NAME (rt ra and a scale: csflt, cuflt, cflts, cfltu) on the words WORDS
   (four lanes each) at each of SCALES: the plan run by the x86 model, its
   field i8 the scale's encoding, against the interpreter"
  (let* ((*print-pretty* nil)
         (v (or (first (cdr (assoc name *float-tilings*)))
                (error "edge-check-scaled: ~(~A~) has no covering to run" name)))
         (plan (cdr (first (third v))))
         (cpu (isa.x86::make-x86))
         (base (if (member name '(isa.spu::csflt isa.spu::cuflt)) 155 173))
         (lanes 0) (alike 0))
    (dolist (scale scales)
      (dolist (ra words)
        (let* ((spu (let ((c (isa.spu::make-spu)))
                      (setf (aref (isa.spu::spu-gpr c) 1) ra)
                      (isa.spu::spu-load-program c (list (list name 3 1 scale) '(isa.spu::stop 0)) 0)
                      (isa.spu::spu-start c 0)
                      (isa.spu::spu-run c 10)
                      (aref (isa.spu::spu-gpr c) 3)))
               (host (let ((*model-fields* (list (cons 'isa.spu::i8 (- base scale)))))
                       (x86-model-run plan (list (cons '(:reg isa.spu::ra) ra)) cpu))))
          (dotimes (k 4)
            (let ((s (ldb (byte 32 (* 32 k)) spu)) (h (ldb (byte 32 (* 32 k)) host)))
              (incf lanes)
              (if (= s h)
                  (incf alike)
                  (format t "  ~(~A~) scale ~D lane ~8,'0X: interpreter ~8,'0X, plan ~8,'0X~%" name scale
                          (ldb (byte 32 (* 32 k)) ra) s h)))))))
    (format t "~(~A~) on edge operands at scales ~{~D~^ ~}, the plan run by the x86 model: ~D of ~D lanes as the interpreter~%"
            name scales alike lanes)))

;; words for the integer conversions: 0, 1, -1, the extremes of both readings, 2^24 + 1
;; (a single cannot hold it: truncated), a large odd value
(defparameter *int-words*
  (list (quad 0 1 #xFFFFFFFF #x7FFFFFFF) (quad #x80000000 #x01000001 #x7FFFFFC1 #x12345679)))

;; singles for the conversions to integers: 2.5 and -2.5 (truncated toward zero), 2^31 and
;; -2^31 - 1 (the extremes of a word), exponent 255 (saturates), an exponent-0 operand (zero),
;; 0.75, the largest below 1, -0.75, 2^32 (past an unsigned word)
(defparameter *float-words*
  (list (quad (single-bits 0 128 #x200000) (single-bits 1 128 #x200000) (single-bits 0 158 0) (single-bits 1 158 1))
        (quad (single-bits 0 255 #x7FFFFF) (single-bits 1 0 #x7FFFFF) (single-bits 0 126 #x400000) (single-bits 0 126 #x7FFFFF))
        (quad (single-bits 1 126 #x400000) (single-bits 0 159 0) (single-bits 1 255 0) (single-bits 0 157 #x7FFFFF))))

(defun edge-check (name edges naive)
  "NAME's plan (an SPU instruction of ra, rb and for a fused one rc) run by
   the x86 model on EDGES ((ra rb [rc]) ...) against the interpreter, lane by
   lane; NAIVE, an x86 form run on ra and rb as they are, for contrast"
  (let* ((*print-pretty* nil)
         (v (or (first (cdr (assoc name *float-tilings*)))
                (error "edge-check: ~(~A~) has no covering to run" name)))
         (plan (cdr (first (third v))))
         (cpu (isa.x86::make-x86))
         (lanes 0) (alike 0) (naive-differ 0))
    (dolist (p edges)
      (let* ((ra (first p)) (rb (second p)) (rc (third p))
             (spu (spu-run-one name ra rb rc))
             (host (x86-model-run plan (list* (cons '(:reg isa.spu::ra) ra) (cons '(:reg isa.spu::rb) rb)
                                              (and rc (list (cons '(:reg isa.spu::rc) rc))))
                                  cpu))
             (plain (when naive
                      (setf (aref (isa.x86::x86-xmm cpu) 1) ra (aref (isa.x86::x86-xmm cpu) 2) rb)
                      (funcall (symbol-function (isa.x86::x86-fn-name naive)) cpu 1 2)
                      (aref (isa.x86::x86-xmm cpu) 1))))
        (dotimes (k 4)
          (let ((s (ldb (byte 32 (* 32 k)) spu)) (h (ldb (byte 32 (* 32 k)) host)))
            (incf lanes)
            (if (= s h)
                (incf alike)
                (format t "  ~(~A~) lane ~8,'0X, ~8,'0X: interpreter ~8,'0X, plan ~8,'0X~%" name
                        (ldb (byte 32 (* 32 k)) ra) (ldb (byte 32 (* 32 k)) rb) s h))
            (when (and naive (/= s (ldb (byte 32 (* 32 k)) plain))) (incf naive-differ))))))
    (format t "~(~A~) on edge operands, the plan run by the x86 model: ~D of ~D lanes as the interpreter~%"
            name alike lanes)
    (when naive
      (format t "  ~(~A~) on the singles as they are (wrong): ~D of ~D lanes differ~%" naive naive-differ lanes))))

(edge-check 'isa.spu::fm *fm-edges* 'isa.x86::mulps.xmm.xmm/m128)
(edge-check 'isa.spu::fa *add-edges* 'isa.x86::addps.xmm.xmm/m128)
(edge-check 'isa.spu::fs *add-edges* 'isa.x86::subps.xmm.xmm/m128)
(edge-check 'isa.spu::fma *fma-edges* nil)
(edge-check 'isa.spu::fms *fma-edges* nil)
(edge-check 'isa.spu::fnms *fma-edges* nil)
(edge-check 'isa.spu::fceq *compare-edges* nil)
(edge-check 'isa.spu::fcgt *compare-edges* nil)
(edge-check 'isa.spu::fcmeq *compare-edges* nil)
(edge-check 'isa.spu::fcmgt *compare-edges* nil)
(edge-check-scaled 'isa.spu::csflt *int-words* '(0 1 31 127))
(edge-check-scaled 'isa.spu::cflts *float-words* '(0 1 8 31))
(edge-check-scaled 'isa.spu::cfltu *float-words* '(0 1 8 31))
