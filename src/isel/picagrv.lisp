;;;; picagrv.lisp - PICA200 shader programs -> core:grv RVSDG graphs (lowered by grvspv or any grv back end).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#4365): PICA200 structured-flow & operand-descriptor glue (operations, fields, dispatch, and lanes derived from isa/pica DEFINSNs).
;;;;
;;;; Host-neutral front end for the 3DS's PICA200 shader units (src/isa/pica):
;;;;   - Build time: every instruction's role, fields, and source descriptors are derived from src/isa/pica
;;;;     DEFINSNs (zero hardcoded opcode tables); every lane-wise operation (guest-pica.lisp's PICA-LANE-MAP,
;;;;     with PICA-MUL-LANE inlined: 0 * inf = +0) is covered by core:grv kinds via LANE-TILINGS and emitted
;;;;     through grvop.lisp's GRV-OP-FORM; operand negation (PICA-NEG-LANE), MOVA conversion (PICA-TO-S32),
;;;;     address-register uniform indexing (PICA-ADDR-INDEX), CMP comparisons (*PICA-COMPARE-FORMS*), and
;;;;     format-2 conditions (*PICA-COND-REF-FORMS*, *PICA-COND-FORMS*) are covered and SAT-proved by
;;;;     GRV-OP-PLAN directly from src/isa/pica's declarative forms.
;;;;   - Run time (PICAGRV-VS-GRAPH): lifts a shader unit's program and 128 operand descriptors from ENTRY
;;;;     into an active core:grv vertex-stage graph (inputs v0..v15, cbank 0 c0..c95, cbank 1 i0..i3 + b0..b15,
;;;;     outputs o0..o15 and in harness mode r0..r15 at slots 16..31). Structured flow control (IF/JMP as γ,
;;;;     LOOP as θ, CALL inlined, END/BREAK via active-lane flags) matches the interpreter and Azahar's GLSL
;;;;     decompiler [AZAHAR] for nested scopes.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(picagrv-plans print-picagrv-plans picagrv-plan picagrv-covered-p
            picagrv-setup-iface picagrv-vs-graph
            *pg-why* *pg-fail-pc* *pg-fail-op*
            +pg-why-dst+ +pg-why-litp+ +pg-why-jump+ +pg-why-depth+ +pg-why-long+ +pg-why-memory+ +pg-why-full+))
  (defconstant +pg-why-dst+ 1)    (defconstant +pg-why-litp+ 2)  (defconstant +pg-why-jump+ 16)
  (defconstant +pg-why-depth+ 17) (defconstant +pg-why-long+ 18) (defconstant +pg-why-memory+ 19)
  (defconstant +pg-why-full+ 20))

;;; ---- build time: DEFINSN classification, SAT-proved grv plans, and decode tables -----------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun picagrv-host ()
    (list :tiles #'grv-op-tiles
          :leaf-p (lambda (expr kind leaves)
                    (if (member expr leaves) (eq kind :u32)
                        (and (integerp expr) (<= 0 expr (if (eq kind :bool) 1 #xFFFFFFFF)))))
          :cost (lambda (op kind) (declare (ignore op kind)) 1)
          :unify-hook #'grv-op-unify-hook
          :operand (lambda (kind x) (if (eq kind :u32) `(wrap 32 ,x) x))))

  (defvar *picagrv-plans* nil)

  (defun picagrv-plans ()
    "for each PICA operation: (name cost plan params sources) over grv kinds, cost nil when uncovered"
    (or *picagrv-plans*
        (let* ((insns (isa-insn-list 'isa.pica::pica))
               (fl (remove-if-not (lambda (i) (eq (pica-lane-kind i) :f32)) insns))
               (*rewrites* (append *rewrites* *grv-op-rewrites*))
               (ts (lane-tilings fl #'pica-lane-map (picagrv-host) :u32)))
          (setq *picagrv-plans*
                (mapcar (lambda (insn)
                          (let ((x (assoc insn ts)))
                            (if (and x (second x))
                                (destructuring-bind (i cost plan params sources) x
                                  (declare (ignore i))
                                  (list (insn-name insn) cost plan params (mapcar #'cons params sources)))
                                (list (insn-name insn) nil nil nil nil))))
                        insns)))))

  (defun print-picagrv-plans ()
    (let ((ps (picagrv-plans)) (*print-pretty* nil))
      (dolist (p ps)
        (when (second p)
          (format t "~(~A~) [~D]~{ ~S~}~%" (first p) (second p)
                  (let ((ssa (if (eq (car (third p)) :leaf) (list (list :leaf (second (third p)))) (plan-ssa (third p)))))
                    (sublis (mapcar (lambda (s)
                                      (cons (car s) (list (intern (string-downcase (symbol-name (car (cdr s)))) :keyword)
                                                          (cadr (cdr s)))))
                                    (fifth p))
                            ssa)))))
      (format t "pica: ~D operations, ~D covered by grv kinds; by the translator or refused:~{ ~(~A~)~}~%"
              (length ps) (count-if #'second ps) (mapcar #'first (remove-if #'second ps)))))

  (defun picagrv-emit-plan (plan rkind leafmap)
    "run-time Lisp form emitting PLAN's core:grv nodes via GRV-OP-FORM over LEAFMAP ((param . var) ...)"
    (multiple-value-bind (res bs) (grv-op-form plan rkind leafmap)
      (if bs `(let* ,bs (declare (type u32 ,@(mapcar #'first bs))) ,res) res)))

  (defun picagrv-prove-form (params okinds rkind body leafmap)
    "SAT-proved core:grv node form for (lambda PARAMS BODY) via GRV-OP-PLAN + GRV-OP-FORM"
    (picagrv-emit-plan (or (grv-op-plan `(lambda ,params ,(float-literals body)) rkind okinds)
                           (error "picagrv: no SAT-proved grv plan for ~S" body))
                       rkind leafmap))

  ;; Derived instruction tag from DEFINSN bodies: (logior kind (ash aux 4)), kinds 0..11:
  ;;   0 lane-map (aux 1 = pure multiply), 1 dot (aux = 2*n + hom), 2 mova, 3 cmp, 4 vs-nop,
  ;;   5 end, 6 break (aux = cond-kind), 7 if (aux = cond-kind),
  ;;   8 call (aux = cond-kind), 9 loop, 10 jmp (aux = cond-kind), 11 refuse (aux = why).
  (defun picagrv-classify-insn (insn plans)
    "derive packed (kind | aux<<4) for PICA DEFINSN INSN from its semantics body and PLANS (zero hardcoded opcodes)"
    (let ((body (insn-body insn)))
      (labels ((find-call (x name)
                 (cond ((atom x) nil)
                       ((and (symbolp (car x)) (string= (symbol-name (car x)) name)) x)
                       (t (some (lambda (sub) (find-call sub name)) x))))
               (ck () (cond ((find-call body "PICA-CONDITION") 1)
                            ((and (find-call body "PICA-BOOL") (find-call body "/=")) 3)
                            ((find-call body "PICA-BOOL") 2)
                            (t 0)))
               (tag (k a) (logior k (ash a 4))))
        (let ((dot (find-call body "PICA-DOT")))
          (cond ((and (pica-lane-kind insn) (second (assoc (insn-name insn) plans)))
                 (tag 0 (if (and (find-call body "PICA-MUL") (not (find-call body "FADD"))) 1 0)))
                (dot (tag 1 (+ (* (second dot) 2) (fifth dot))))
                ((find-call body "PICA-TO-S32") (tag 2 0))
                ((find-call body "PICA-COMPARE") (tag 3 0))
                ((find-call body "PICA-DST-VEC") (tag 11 +pg-why-dst+))
                ((find-call body "PICA-LITP-VEC") (tag 11 +pg-why-litp+))
                ((find-call body "PICA-DONE") (tag 5 0))
                ((find-call body "PICA-BRK") (tag 6 (ck)))
                ((find-call body "PICA-IF") (tag 7 (ck)))
                ((find-call body "PICA-CALL") (tag 8 (ck)))
                ((find-call body "PICA-LOOPS") (tag 9 0))
                ((find-call body "PICA-NPC") (tag 10 (ck)))
                ((or (null body) (find-call body "PICA-GEOMETRY")) (tag 4 0))
                (t (tag 11 3)))))))

  (defparameter *picagrv-fields* '("DEST" "DESC" "ADDR" "REFX" "REFY" "COND" "NUM" "ID" "CMPX" "CMPY")))

(defmacro pg-f (index word name)
  `(pg-field ,index ,word ,(or (position (symbol-name name) *picagrv-fields* :test #'string=)
                               (error "picagrv: unknown field ~S" name))))

(defmacro pg-proved (name okinds rkind &rest args)
  "emit a SAT-proved core:grv form for isa.pica DEFLANE NAME applied to ARGS"
  (let* ((entry (or (assoc name *shade-lanes*) (error "picagrv: missing deflane ~S" name)))
         (params (second entry)) (binds nil) (lmap nil))
    (unless (= (length args) (length params))
      (error "picagrv: ~S expects ~D args, got ~D" name (length params) (length args)))
    (loop for p in params for a in args do
      (if (and (consp a) (eq (car a) 'grv) (equal (second a) "const"))
          (push (cons p a) lmap)
          (let ((v (gensym (symbol-name p)))) (push (list v a) binds) (push (cons p v) lmap))))
    (let ((body (picagrv-prove-form params okinds rkind (third entry) (nreverse lmap))))
      (if binds `(let ,(nreverse binds) (declare (type u32 ,@(mapcar #'first binds))) ,body) body))))

(defmacro pg-proved-case (op table-sym okinds rkind &rest args)
  "emit a CASE over OP whose arms are SAT-proved core:grv plans for declarative TABLE-SYM ((params) . rows)"
  (let* ((spec (symbol-value table-sym)) (params (car spec)) (rows (cdr spec))
         (vars (mapcar (lambda (p) (gensym (symbol-name p))) params)) (lmap (mapcar #'cons params vars)))
    (unless (= (length args) (length params))
      (error "picagrv: ~S expects ~D args, got ~D" table-sym (length params) (length args)))
    `(let ,(mapcar #'list vars args)
       (declare (type u32 ,@vars) (ignorable ,@vars))
       (case ,op
         ,@(loop for (code form) in (butlast rows)
                 collect `(,code ,(picagrv-prove-form params okinds rkind form lmap)))
         (otherwise ,(picagrv-prove-form params okinds rkind (second (car (last rows))) lmap))))))

(defmacro define-picagrv-tables ()
  (let* ((insns (isa-insn-list 'isa.pica::pica)) (plans (picagrv-plans))
         (cases nil) (covered nil) (tag-cases nil)
         (end-insn (or (find 5 insns :key (lambda (i) (logand (picagrv-classify-insn i plans) 15)))
                       (error "picagrv: no END insn")))
         (mul-insn (or (find #x10 insns :key (lambda (i) (picagrv-classify-insn i plans)))
                       (error "picagrv: no MUL insn"))))
    (dolist (p plans)
      (let ((index (insn-index (find-insn 'isa.pica::pica (first p)))))
        (when (second p)
          (push `(,index ,(picagrv-emit-plan (third p) :u32
                                             (mapcar (lambda (s) (cons (car s) (nth (- (second (cdr s)) 1) '(s0 s1 s2))))
                                                     (fifth p))))
                cases)
          (push `(,index 1) covered))))
    (dolist (i insns) (push `(,(insn-index i) ,(picagrv-classify-insn i plans)) tag-cases))
    `(progn
       (defconstant +pg-end-word+ ,(isa.pica:pica-assemble (insn-name end-insn)))
       (defconstant +pg-mul-index+ ,(insn-index mul-insn))
       (defun picagrv-plan (insn-index s0 s1 s2)
         "grv node id for one lane of covered PICA instruction INSN-INDEX on scalar node ids S0 S1 S2, or 0"
         (declare (type s32 insn-index) (type u32 s0 s1 s2) (ignorable s0 s1 s2))
         (case insn-index ,@(reverse cases) (otherwise 0)))
       (defun picagrv-covered-p (insn-index)
         (declare (type s32 insn-index))
         (case insn-index ,@(reverse covered) (otherwise 0)))
       (defun pg-op-tag (insn-index)
         (declare (type s32 insn-index))
         (case insn-index ,@(reverse tag-cases) (otherwise #x3B)))
       (defun pg-field (insn-index word code)
         (declare (type s32 insn-index) (type u32 word) (type u8 code))
         (case code
           ,@(loop for name in *picagrv-fields* for code from 0
                   collect `(,code
                             (case insn-index
                               ,@(loop for i in insns
                                       for f = (find name (insn-fields i) :key (lambda (f) (symbol-name (first f))) :test #'string=)
                                       when f collect `(,(insn-index i) (ldb (byte ,(third f) ,(second f)) word)))
                               (otherwise 0))))
           (otherwise 0)))
       (defun pg-src-info (insn-index n word what)
         (declare (type s32 insn-index) (type (unsigned-byte 2) n what) (type u32 word))
         (case insn-index
           ,@(loop for i in insns
                   for srcs = (pica-source-forms (insn-body i))
                   when srcs
                     collect `(,(insn-index i)
                               (case n
                                 ,@(loop for (k field addressed x) in (remove-duplicates srcs :key #'first :from-end t)
                                         for f = (find (symbol-name field) (insn-fields i)
                                                       :key (lambda (f) (symbol-name (first f))) :test #'string=)
                                         collect `(,k (case what (0 (ldb (byte ,(third f) ,(second f)) word))
                                                        (1 ,addressed) (2 ,x) (otherwise 1))))
                                 (otherwise 0))))
           (otherwise 0))))))

(define-picagrv-tables)

;;; ---- run time: Data-Oriented PICA200 -> core:grv container & structured flow (C99-lowerable) -----

;; State vector (135 slots, <= 255 region cap): 0..63 r0..r15, 64..127 o0..o15,
;; 128 a0.x, 129 a0.y, 130 aL, 131 cc.x (bool), 132 cc.y (bool), 133 done (bool), 134 brk (bool).
(defconstant +pg-slots+ 135) (defconstant +pg-a0x+ 128) (defconstant +pg-a0y+ 129) (defconstant +pg-al+ 130)
(defconstant +pg-ccx+ 131)   (defconstant +pg-ccy+ 132) (defconstant +pg-done+ 133) (defconstant +pg-brk+ 134)
(defconstant +pg-max-depth+ 32)

(declaim (type (simple-array u32 (4096)) *pg-code*) (type (simple-array u32 (128)) *pg-opdesc*)
         (type (simple-array u32 (135)) *pg-s*) (type (simple-array u32 (4320)) *pg-save*)
         (type u32 *pg-sp* *pg-why* *pg-fail-pc* *pg-steps* *pg-ifs* *pg-calls* *pg-loops* *pg-loop-inc*)
         (type s32 *pg-fail-op*))

(defvar *pg-code* (make-array 4096 :element-type 'u32 :initial-element 0))
(defvar *pg-opdesc* (make-array 128 :element-type 'u32 :initial-element 0))
(defvar *pg-s* (make-array 135 :element-type 'u32 :initial-element 0))
(defvar *pg-save* (make-array 4320 :element-type 'u32 :initial-element 0))
(defparameter *pg-sp* 0)   (defparameter *pg-why* 0)    (defparameter *pg-fail-pc* 0) (defparameter *pg-fail-op* -1)
(defparameter *pg-steps* 0) (defparameter *pg-ifs* 0)   (defparameter *pg-calls* 0)
(defparameter *pg-loops* 0) (defparameter *pg-loop-inc* 0)

(defun pg-fail (why pc index)
  (declare (type u32 why pc) (type s32 index))
  (when (= *pg-why* 0) (setq *pg-why* why *pg-fail-pc* pc *pg-fail-op* index))
  nil)

(defun pg-slot-type (i) (declare (type u32 i)) (if (>= i +pg-ccx+) +grv-bool+ +grv-u32+))
(defun pg-bconst (v) (declare (type u32 v)) (grv-make (grv-kind "const") +grv-bool+ v 0 0 0 0))
(defun pg-active () (grv "band" (grv "bnot" (aref *pg-s* +pg-done+)) (grv "bnot" (aref *pg-s* +pg-brk+))))

(defun pg-stopped-p ()
  (let ((d (aref *pg-s* +pg-done+)) (b (aref *pg-s* +pg-brk+)))
    (declare (type u32 d b))
    (if (or (and (grv-const-p d) (/= (grv-imm-of d) 0)) (and (grv-const-p b) (/= (grv-imm-of b) 0))) 1 0)))

(defun pg-set-u32 (slot v)
  (declare (type u32 slot v))
  (setf (aref *pg-s* slot) (grv "select" (pg-active) v (aref *pg-s* slot)))
  nil)

(defun pg-set-bool (slot v)
  (declare (type u32 slot v))
  (let ((act (pg-active)))
    (declare (type u32 act))
    (setf (aref *pg-s* slot) (grv "bor" (grv "band" act v) (grv "band" (grv "bnot" act) (aref *pg-s* slot)))))
  nil)

(defun pg-int (id c)
  "component C (0=count-1, 1=start, 2=inc) of int uniform ID (bank 1, dword ID)"
  (declare (type u32 id c))
  (let ((w (grv "cbank" (grv "const" :imm id) :imm 1)))
    (declare (type u32 w))
    (grv "and" (if (= c 0) w (grv "shr" w (grv "const" :imm (* 8 c)))) (grv "const" :imm #xFF))))

(defun pg-bool (id)
  "bool uniform ID (bank 1, dword 4 bit ID)"
  (declare (type u32 id))
  (grv "ne" (grv "and" (grv "cbank" (grv "const" :imm 4) :imm 1) (grv "const" :imm (ash 1 id)))
       (grv "const" :imm 0)))

(defun pg-eval-cond (ck index word)
  "evaluate format-2 condition kind CK (1=cc, 2=bool, 3=bool xor num[0]) using SAT-proved isa.pica rules"
  (declare (type u32 ck word) (type s32 index))
  (case ck
    (1 (let ((bx (pg-proved-case (pg-f index word refx) isa.pica:*pica-cond-ref-forms* (:bool) :bool (aref *pg-s* +pg-ccx+)))
             (by (pg-proved-case (pg-f index word refy) isa.pica:*pica-cond-ref-forms* (:bool) :bool (aref *pg-s* +pg-ccy+))))
         (declare (type u32 bx by))
         (pg-proved-case (pg-f index word cond) isa.pica:*pica-cond-forms* (:bool :bool) :bool bx by)))
    (2 (pg-bool (pg-f index word id)))
    (3 (pg-proved-case (- 1 (ldb (byte 1 0) (pg-f index word num))) isa.pica:*pica-cond-ref-forms*
                       (:bool) :bool (pg-bool (pg-f index word id))))
    (otherwise (pg-bconst 1))))

(defun pg-reg-comp (reg addr c)
  "component C (0..3) of source register REG (7-bit) with address register ADDR (0..3)"
  (declare (type u32 reg addr c))
  (cond ((< reg #x10) (grv "input" :imm (+ (* reg 4) c)))
        ((< reg #x20) (aref *pg-s* (+ (* (- reg #x10) 4) c)))
        ((= addr 0) (grv "cbank" (grv "const" :imm (+ (* (- reg #x20) 4) c)) :imm 0))
        (t (let* ((idx (pg-proved isa.pica:pica-addr-index (:u32 :u32 :u32 :u32) :u32
                                  (grv "const" :imm isa.pica:+pica-addr-min+)
                                  (grv "const" :imm isa.pica:+pica-addr-max+)
                                  (grv "const" :imm (- reg #x20))
                                  (aref *pg-s* (+ +pg-a0x+ (- addr 1)))))
                  (in (grv "ult" idx (grv "const" :imm isa.pica:+pica-uniforms+)))
                  (safe (grv "select" in idx (grv "const" :imm 0)))
                  (u (grv "cbank" (grv "or" (grv "shl" safe (grv "const" :imm 2)) (grv "const" :imm c)) :imm 0)))
             (declare (type u32 idx in safe u))
             (grv "select" in u (grv "const" :imm (fconst :f32 1.0)))))))

(defun pg-src-comp (index word n c)
  "component C of source N (1..3) through its operand descriptor (swizzle, optional x-broadcast, negate)"
  (declare (type s32 index) (type u32 word n c))
  (let* ((pat (aref *pg-opdesc* (pg-f index word desc)))
         (sel (isa.pica:pica-pattern-sel pat n))
         (sc (if (= (pg-src-info index n word 2) 1) (ldb (byte 2 0) sel) (ldb (byte 2 (* 2 c)) sel)))
         (v (pg-reg-comp (pg-src-info index n word 0) (if (= (pg-src-info index n word 1) 1) (pg-f index word addr) 0) sc)))
    (declare (type u32 pat sel sc v))
    (if (= (isa.pica:pica-pattern-neg pat n) 1) (pg-proved isa.pica:pica-neg-lane (:u32) :u32 v) v)))

(defun pg-write-vec (index word v0 v1 v2 v3)
  (declare (type s32 index) (type u32 word v0 v1 v2 v3))
  (let* ((dest (pg-f index word dest))
         (mask (isa.pica:pica-pattern-mask (aref *pg-opdesc* (pg-f index word desc))))
         (base (if (< dest #x10) (+ 64 (* dest 4)) (* (- dest #x10) 4))))
    (declare (type u32 dest mask base))
    (when (/= (logand mask 1) 0) (pg-set-u32 base v0))
    (when (/= (logand mask 2) 0) (pg-set-u32 (+ base 1) v1))
    (when (/= (logand mask 4) 0) (pg-set-u32 (+ base 2) v2))
    (when (/= (logand mask 8) 0) (pg-set-u32 (+ base 3) v3)))
  nil)

(defun pg-dot (index word n homogeneous)
  (declare (type s32 index) (type u32 word n homogeneous))
  (let ((s (grv "const" :imm 0)))
    (declare (type u32 s))
    (dotimes (k n)
      (let* ((a (if (and (= k 3) (= homogeneous 1)) (grv "const" :imm (fconst :f32 1.0)) (pg-src-comp index word 1 k)))
             (p (picagrv-plan +pg-mul-index+ a (pg-src-comp index word 2 k) 0)))
        (declare (type u32 a p))
        (setq s (grv "fadd" s p))))
    (pg-write-vec index word s s s s))
  nil)

;;; ---- structured flow control (γ for IF/CALL/JMP, θ for LOOP) -------------------------------------

(defun pg-scope-ok (pc from to end index)
  (declare (type u32 pc from to end) (type s32 index))
  (cond ((> to isa.pica:+pica-code-words+) (pg-fail +pg-why-memory+ pc index) 0)
        ((or (< from (+ pc 1)) (< to from) (> to end)) (pg-fail +pg-why-jump+ pc index) 0)
        (t 1)))

(defun pg-push-state (pc index)
  (declare (type u32 pc) (type s32 index))
  (when (>= *pg-sp* +pg-max-depth+) (pg-fail +pg-why-depth+ pc index) (return-from pg-push-state 0))
  (let ((base (* *pg-sp* +pg-slots+)))
    (declare (type u32 base))
    (dotimes (i +pg-slots+) (setf (aref *pg-save* (+ base i)) (aref *pg-s* i)))
    (setq *pg-sp* (+ *pg-sp* 1))
    1))

(defun pg-gamma (cond t-beg t-end e-beg e-end pc index)
  (declare (type u32 cond t-beg t-end e-beg e-end pc) (type s32 index))
  (when (= (pg-push-state pc index) 0) (return-from pg-gamma nil))
  (let ((rt (grv-region-open)) (base (* (- *pg-sp* 1) +pg-slots+)))
    (declare (type u32 rt base))
    (pg-range t-beg t-end)
    (dotimes (i +pg-slots+) (grv-stage i (aref *pg-s* i)))
    (grv-region-close rt +pg-slots+)
    (dotimes (i +pg-slots+) (setf (aref *pg-s* i) (aref *pg-save* (+ base i))))
    (let ((re (grv-region-open)))
      (declare (type u32 re))
      (when (< e-beg e-end) (pg-range e-beg e-end))
      (dotimes (i +pg-slots+) (grv-stage i (aref *pg-s* i)))
      (grv-region-close re +pg-slots+)
      (setq *pg-sp* (- *pg-sp* 1))
      (let ((g (grv-gamma cond rt re)))
        (declare (type u32 g))
        (dotimes (i +pg-slots+) (setf (aref *pg-s* i) (grv-out g i (pg-slot-type i)))))))
  nil)

(defun pg-range (begin end)
  (declare (type u32 begin end))
  (let ((pc begin))
    (declare (type u32 pc))
    (loop
      (when (or (>= pc end) (/= *pg-why* 0) (/= *grv-full* 0) (= (pg-stopped-p) 1)) (return))
      (setq *pg-steps* (+ *pg-steps* 1))
      (when (> *pg-steps* 16384) (pg-fail +pg-why-long+ pc -1) (return))
      (let* ((word (if (< pc (- isa.pica:+pica-code-words+ 1)) (aref *pg-code* pc) +pg-end-word+))
             (index (isa.pica:pica-decode word))
             (tag (if (< index 0) 4 (pg-op-tag index)))
             (kind (logand tag 15)) (aux (ash tag -4))
             (dest (pg-f index word dest)) (num (pg-f index word num)) (next (+ pc 1)))
        (declare (type u32 word tag kind aux dest num next) (type s32 index))
        (case kind
          (0 ; covered lane-map instruction
           (let ((mask (isa.pica:pica-pattern-mask (aref *pg-opdesc* (pg-f index word desc))))
                 (e1 (pg-src-info index 1 word 3)) (e2 (pg-src-info index 2 word 3)) (e3 (pg-src-info index 3 word 3))
                 (v0 0) (v1 0) (v2 0) (v3 0))
             (declare (type u32 mask e1 e2 e3 v0 v1 v2 v3))
             (dotimes (c 4)
               (when (/= (logand mask (ash 1 c)) 0)
                 (let ((r (picagrv-plan index (if (= e1 1) (pg-src-comp index word 1 c) 0)
                                        (if (= e2 1) (pg-src-comp index word 2 c) 0)
                                        (if (= e3 1) (pg-src-comp index word 3 c) 0))))
                   (declare (type u32 r))
                   (case c (0 (setq v0 r)) (1 (setq v1 r)) (2 (setq v2 r)) (otherwise (setq v3 r))))))
             (pg-write-vec index word v0 v1 v2 v3)))
          (1 (pg-dot index word (ash aux -1) (logand aux 1)))
          (2 ; MOVA: float -> s32 into a0.x / a0.y
           (let ((mask (isa.pica:pica-pattern-mask (aref *pg-opdesc* (pg-f index word desc)))) (ax 0) (ay 0))
             (declare (type u32 mask ax ay))
             (when (/= (logand mask 1) 0) (setq ax (pg-proved isa.pica:pica-to-s32 (:u32) :u32 (pg-src-comp index word 1 0))))
             (when (/= (logand mask 2) 0) (setq ay (pg-proved isa.pica:pica-to-s32 (:u32) :u32 (pg-src-comp index word 1 1))))
             (when (/= (logand mask 1) 0) (pg-set-u32 +pg-a0x+ ax))
             (when (/= (logand mask 2) 0) (pg-set-u32 +pg-a0y+ ay))))
          (3 ; CMP: update cc.x / cc.y
           (let ((opx (pg-f index word cmpx)) (opy (pg-f index word cmpy)) (cx 0) (cy 0))
             (declare (type u32 opx opy cx cy))
             (when (< opx 6)
               (setq cx (pg-proved-case opx isa.pica:*pica-compare-forms* (:u32 :u32) :bool
                                        (pg-src-comp index word 1 0) (pg-src-comp index word 2 0))))
             (when (< opy 6)
               (setq cy (pg-proved-case opy isa.pica:*pica-compare-forms* (:u32 :u32) :bool
                                        (pg-src-comp index word 1 1) (pg-src-comp index word 2 1))))
             (when (< opx 6) (pg-set-bool +pg-ccx+ cx))
             (when (< opy 6) (pg-set-bool +pg-ccy+ cy))))
          (4 nil) ; vertex-stage no-op (NOP / EMIT / SETEMIT / unknown)
          (5 (setf (aref *pg-s* +pg-done+) (grv "bor" (aref *pg-s* +pg-done+) (pg-active))))
          (6 ; BREAK / BREAKC
           (when (> *pg-loops* 0)
             (let ((fire (if (= aux 0) (pg-active) (grv "band" (pg-active) (pg-eval-cond aux index word)))))
               (declare (type u32 fire))
               (setf (aref *pg-s* +pg-al+) (grv "select" fire (grv "add" (aref *pg-s* +pg-al+) *pg-loop-inc*) (aref *pg-s* +pg-al+))
                     (aref *pg-s* +pg-brk+) (grv "bor" (aref *pg-s* +pg-brk+) fire)))))
          (7 ; IFU / IFC
           (when (and (= (pg-scope-ok pc next (+ dest num) end index) 1) (= (pg-scope-ok pc next dest end index) 1))
             (if (>= *pg-ifs* 8) (pg-fail +pg-why-depth+ pc index)
                 (progn (setq *pg-ifs* (+ *pg-ifs* 1))
                        (pg-gamma (pg-eval-cond aux index word) next dest dest (+ dest num) pc index)
                        (setq *pg-ifs* (- *pg-ifs* 1) next (+ dest num))))))
          (8 ; CALL / CALLC / CALLU
           (cond ((> (+ dest num) isa.pica:+pica-code-words+) (pg-fail +pg-why-memory+ pc index))
                 ((>= *pg-calls* 4) (pg-fail +pg-why-depth+ pc index))
                 (t (setq *pg-calls* (+ *pg-calls* 1))
                    (if (= aux 0) (pg-range dest (+ dest num))
                        (pg-gamma (pg-eval-cond aux index word) dest (+ dest num) 0 0 pc index))
                    (setq *pg-calls* (- *pg-calls* 1)))))
          (9 ; LOOP
           (when (= (pg-scope-ok pc next (+ dest 1) end index) 1)
             (if (>= *pg-loops* 4) (pg-fail +pg-why-depth+ pc index)
                 (let* ((id (pg-f index word id)) (cnt (pg-int id 0)) (start (pg-int id 1)) (inc (pg-int id 2))
                        (outer-brk (aref *pg-s* +pg-brk+)) (outer-inc *pg-loop-inc*))
                   (declare (type u32 id cnt start inc outer-brk outer-inc))
                   (pg-set-u32 +pg-al+ start)
                   (setf (aref *pg-s* +pg-brk+) (pg-bconst 0))
                   (when (= (pg-push-state pc index) 1)
                     (let* ((r (grv-theta-open (+ +pg-slots+ 1))) (down (grv-arg r +pg-slots+ +grv-u32+)))
                       (declare (type u32 r down))
                       (dotimes (i +pg-slots+) (setf (aref *pg-s* i) (grv-arg r i (pg-slot-type i))))
                       (setq *pg-loops* (+ *pg-loops* 1) *pg-loop-inc* inc)
                       (pg-range next (+ dest 1))
                       (setq *pg-loops* (- *pg-loops* 1) *pg-loop-inc* outer-inc)
                       (let* ((still (pg-active))
                              (al-next (grv "select" still (grv "add" (aref *pg-s* +pg-al+) inc) (aref *pg-s* +pg-al+)))
                              (down-next (grv "sub" down (grv "const" :imm 1)))
                              (cont (grv "band" still (grv "ne" down (grv "const" :imm 0)))))
                         (declare (type u32 still al-next down-next cont))
                         (setf (aref *pg-s* +pg-al+) al-next)
                         (dotimes (i +pg-slots+) (grv-stage i (aref *pg-s* i)))
                         (grv-stage +pg-slots+ down-next) (grv-stage (+ +pg-slots+ 1) cont)
                         (grv-region-close r (+ +pg-slots+ 2)))
                       (let ((base (* (- *pg-sp* 1) +pg-slots+)))
                         (declare (type u32 base))
                         (dotimes (i +pg-slots+) (grv-stage i (aref *pg-save* (+ base i)))))
                       (grv-stage +pg-slots+ cnt) (setq *pg-sp* (- *pg-sp* 1))
                       (let ((th (grv-theta r (+ +pg-slots+ 1))))
                         (declare (type u32 th))
                         (dotimes (i +pg-slots+) (setf (aref *pg-s* i) (grv-out th i (pg-slot-type i)))))
                       (setf (aref *pg-s* +pg-brk+) outer-brk)
                       (when (> *pg-loops* 0) (pg-set-u32 +pg-al+ start))
                       (setq next (+ dest 1))))))))
          (10 ; JMPC / JMPU
           (when (= (pg-scope-ok pc next dest end index) 1)
             (pg-gamma (grv "bnot" (pg-eval-cond aux index word)) next dest 0 0 pc index)
             (setq next dest)))
          (otherwise (pg-fail aux pc index)))
        (setq pc next))))
  nil)

;;; ---- entry points --------------------------------------------------------------------------------

(defun picagrv-setup-iface (f position)
  "configure core:shade-iface F for a PICA200 vertex shader (o-register POSITION as BuiltIn Position, 255 none)"
  (declare (type shade-iface f) (type u8 position))
  (shade-iface-reset f (gfx-code shade-stage vertex))
  (setf (aref (sif-bank-size f) 0) 96 (aref (sif-bank-size f) 1) 2)
  (dotimes (k 16)
    (shade-iface-input f k (gfx-code shade-slot attribute) k (gfx-code shade-interp smooth))
    (shade-iface-output f k (if (= k position) (gfx-code shade-slot position) (gfx-code shade-slot varying)) k))
  nil)

(defun picagrv-vs-graph (cpu entry harness position)
  "lift PICA200 vertex program in CPU from ENTRY into the active core:grv graph -> 1 on success, 0 refused
   (*PG-WHY*, *PG-FAIL-PC*, *PG-FAIL-OP* say why). HARNESS 1 writes o0..o15 at slots 0..15 and r0..r15 at
   slots 16..31; HARNESS 0 negates Position.yz on o-register POSITION (255 none)."
  (declare (type isa.pica:pica cpu) (type u32 entry) (type u1 harness) (type u8 position))
  (grv-reset)
  (setq *pg-sp* 0 *pg-why* 0 *pg-fail-pc* 0 *pg-fail-op* -1 *pg-steps* 0
        *pg-ifs* 0 *pg-calls* 0 *pg-loops* 0 *pg-loop-inc* 0)
  (dotimes (i 4096) (setf (aref *pg-code* i) (aref (isa.pica:pica-code cpu) i)))
  (dotimes (i 128) (setf (aref *pg-opdesc* i) (aref (isa.pica:pica-opdesc cpu) i)))
  (let ((z (grv "const" :imm 0)) (no (pg-bconst 0)))
    (declare (type u32 z no))
    (dotimes (i +pg-ccx+) (setf (aref *pg-s* i) z))
    (loop for i from +pg-ccx+ below +pg-slots+ do (setf (aref *pg-s* i) no)))
  (pg-range entry isa.pica:+pica-code-words+)
  (when (/= *grv-full* 0) (pg-fail +pg-why-full+ 0 -1))
  (when (/= *pg-why* 0) (return-from picagrv-vs-graph 0))
  (let ((st (grv "state0" :imm 0)))
    (declare (type u32 st))
    (dotimes (k 16)
      (dotimes (c 4)
        (let ((v (aref *pg-s* (+ 64 (* k 4) c))))
          (declare (type u32 v))
          (when (and (= harness 0) (= k position) (or (= c 1) (= c 2)))
            (setq v (pg-proved isa.pica:pica-neg-lane (:u32) :u32 v)))
          (setq st (grv "output" st v :imm (+ (* k 4) c))))))
    (when (= harness 1)
      (dotimes (k 16)
        (dotimes (c 4)
          (setq st (grv "output" st (aref *pg-s* (+ (* k 4) c)) :imm (+ 64 (* k 4) c))))))
    (grv-root st))
  (grv-p-optimize)
  1)
