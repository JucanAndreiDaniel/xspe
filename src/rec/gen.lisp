;;;; gen.lisp - emitters made from isel plans, at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Nobody writes a guest -> x86-64 (or IA-32) translation here. The isel (a pair's
;;;; front-end, src/isel/<guest>x86.lisp) finds, for each guest
;;;; instruction it can cover, variants: each the cheapest plans of x86-64
;;;; forms for what the instruction writes (a GPR, a state slot, guest
;;;; memory), checked against the guest semantics, and the field tests
;;;; (guards) under which they hold. GEN-EMITTER turns the variants into a
;;;; run-time function (a guest's pair glue, src/rec/<guest>x86.lisp,
;;;; defines one per instruction)
;;;;
;;;;   (rec-native/NAME insn emit) -> t, or nil when a guard fails
;;;;
;;;; which, with EMIT, writes the plan's forms for the decoded instruction
;;;; (emit.lisp places the guest registers), and without it counts the guest
;;;; registers the instruction would use (to choose the hot ones). A plan is
;;;; a tree: (:op form kind operand-kinds child...) or (:leaf x); its children
;;;; are the form's operands in the order of the tile's parameters, and the
;;;; form's operand list says which encoding role (reg, rm, vvvv, imm) each
;;;; one has. The generated code is post-order:
;;;;
;;;;   leaf, register      (rec-gpr-in ra)          its alias, or loaded
;;;;   leaf, 64-bit const  (rec-const-in value)     MOV r64, imm64
;;;;   leaf, immediate     the value, as the form's imm
;;;;   leaf, state slot    (rec-state-in off width) loaded from the state
;;;;   leaf, float reg     (rec-state-in (rec-fpr-off f) 64): its bits, from
;;;;                       the state
;;;;   form                (rec-dest want rwin o1 o2), then x86-emit
;;;;                       (255: no register)
;;;;   128-bit operand     an XMM register (vec.lisp): a guest register
;;;;                       (rec-vec-in g), a state slot (rec-vstate-in off),
;;;;                       a static value from the block's constant pool
;;;;                       (rec-vconst-in hi lo); the form's result
;;;;                       (rec-vdest ...)
;;;;   declared space      (:smem form): the r/m is the guest's space at the
;;;;                       address (rec-x86-space, the guest's
;;;;                       define-rec-space); after a store's instruction is
;;;;                       committed the space's write hook hears of it
;;;;                       (rec-space-store-check)
;;;;   static choice       (if test ...): decided when the instruction is
;;;;                       translated (its fields, its address PC)
;;;;
;;;; Every write's plan runs first (stores last: a load sees memory as the
;;;; instruction found it), then each root register becomes its target
;;;; (rec-gpr-out, rec-state-out), so no write clobbers what another reads.
;;;; A write whose plan is, under a static test, the target's own value is
;;;; left out then (mtspr writes one SPR of several).
;;;; An instruction with no plan, or whose guards fail, is not native: the
;;;; translator calls the interpreter for it (rec-emit-fallback).

(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun tile-of (op)
    "the host's tile OP (the register map's :host: x86.lisp's or i386.lisp's)"
    (or (funcall (find-symbol (if (rec-i386-p) "I386-TILE-OF" "X86-TILE-OF") :isel) op)
        (error "no ~(~A~) tile ~S" (rec-host-key) op)))

  (defun rec-find-form (name)
    "the host's form NAME (read in any package), which the build's host CPU
     runs: on IA-32 the build model has it (src/isa/i386/model.lisp)"
    (if (rec-i386-p)
        (let ((f (funcall (i386-sym "I386-FORM") (intern (symbol-name name) :isa.i386))))
          (unless (and f (funcall (i386-sym "I386-FORM-IN-MODEL-P") f))
            (error "the build's i386 model has no form ~S" name))
          f)
        (if (x86-form-host-p name)
            (find-x86-form name)
            (error "the build CPU cannot run ~S" name))))

  (defun mem-leaf-p (p)
    "a value of the pool a form reads from memory (POOL-OPERANDS)"
    (and (eq (car p) :leaf) (consp (second p)) (eq (car (second p)) :pool)))

  (defun pool-leaf-p (p kind)
    "a 128-bit static leaf: a value of the block's constant pool, loaded
     into a register or read where it lies (MEM-LEAF-P)"
    (and (eq (car p) :leaf) (eq kind :v128)
         (or (mem-leaf-p p) (not (and (consp (second p)) (keywordp (car (second p))))))))

  (defun pool-leaf-value (p)
    (if (mem-leaf-p p) (second (second p)) (second p)))

  (defun pool-operand-form-p (op i)
    "may operand I of the plain form OP be the block's pool, read where it
     lies: its r/m, 128 bits of memory there, only read, and no immediate
     after the displacement (REC-X86-POOL patches the code's last four
     bytes)?"
    (and (symbolp op)
         (let* ((tile (isel::x86-tile-of op))
                (form (and tile (not (getf tile :mem)) (x86-form-host-p op) (find-x86-form op)))
                (ops (and form (x86f-operands form)))
                (o (and ops (find (nth i (getf tile :params)) ops :key #'first))))
           (and o (eq o (isa.x86::x86-mem-operand ops)) (= (isa.x86::x86-mem-width o) 128)
                (not (member (fifth o) '(:w :rw)))
                (notany (lambda (f)
                          (destructuring-bind (w pos) (isa.x86::x86-enc-field f)
                            (/= (ldb (byte w pos) (x86f-enc form)) 0)))
                        '(isa.x86::imm isa.x86::imm2 isa.x86::is4))))))

  (defvar *pool-operands* (make-hash-table :test 'eq)
    "plan node -> POOL-OPERANDS of it: a subplan the plans repeat as one list stays one list")

  (defun pool-operands (plan)
    "PLAN with each static 128-bit leaf a form may read from memory made
     (:leaf (:pool value)): an operand in the block's pool, no register"
    (cond ((or (null plan) (eq (car plan) :leaf)) plan)
          ((gethash plan *pool-operands*))
          (t
           (setf (gethash plan *pool-operands*)
                 (if (eq (car plan) :static)
                     (let ((a (pool-operands (third plan))) (b (pool-operands (fourth plan))))
                       (if (and (eq a (third plan)) (eq b (fourth plan))) plan (list :static (second plan) a b)))
                     (destructuring-bind (op rkind okinds &rest children) (cdr plan)
                       (let ((new (loop for c in children for k in okinds for i from 0
                                        collect (if (and (eq k :v128) (pool-leaf-p c k) (not (mem-leaf-p c))
                                                         (pool-operand-form-p op i))
                                                    (list :leaf (list :pool (second c)))
                                                    (pool-operands c)))))
                         (if (every #'eq new children) plan (list* :op op rkind okinds new)))))))))

  (defun writes-pool-operands (writes)
    (mapcar (lambda (w) (cons (car w) (pool-operands (cdr w)))) writes))

  (defun gen-plan (plan kind want &optional share path)
    "-> the forms emitting PLAN (a value of KIND), the variable holding its
     result register (nil for an effect), and the variables to bind (name .
     type); WANT: the preferred result register (a form). SHARE (a variant's,
     VARIANT-SHARE) makes a subplan the variant's plans repeat computed once:
     its first occurrence pins its register (rec-pin), a later one that the
     first always precedes (PATH: the static choices and conditional writes
     this plan is under) reads that register, and the last of all unpins it
     for its reader to take; a write's result stays pinned, the commits
     read it"
    (let ((forms nil) (vars nil) (n 0)
          (frames nil))                 ; a list a form being read: the shared values its operands so far gave it
      (labels ((new-var (type)
                 (let ((v (intern (format nil "V~D" (incf n)) :rec)))
                   (push (cons v type) vars)
                   v))
               (leaf (x kind)
                 (cond ((eq kind :v128)
                        (let ((v (new-var 'u8)))
                          (cond ((and (consp x) (eq (car x) :reg))
                                 (push `(setq ,v (rec-vec-in ,(second x))) forms))
                                ((and (consp x) (eq (car x) :slot))
                                 (push `(setq ,v (rec-vstate-in (rec-state-off ,(second x)))) forms))
                                ((and (consp x) (keywordp (car x)))
                                 (error "no emitter for the 128-bit leaf ~S" x))
                                ;; a static value: from the block's constant pool
                                (t (let ((c (new-var '(unsigned-byte 128))))
                                     (push `(setq ,c (wrap 128 ,x)) forms)
                                     (push `(setq ,v (rec-vconst-in (ldb (byte 64 64) ,c) (ldb (byte 64 0) ,c)))
                                           forms))))
                          v))
                       ((and (consp x) (eq (car x) :reg))
                        (let ((v (new-var 'u8)))
                          (push `(setq ,v (rec-gpr-in ,(second x))) forms)
                          v))
                       ((and (consp x) (eq (car x) :fpr))
                        (let ((v (new-var 'u8)))
                          (push `(setq ,v (rec-state-in (rec-fpr-off ,(second x)) 64)) forms)
                          v))
                       ((and (consp x) (eq (car x) :slot))
                        (let ((v (new-var 'u8)))
                          (push `(setq ,v (rec-state-in (rec-state-off ,(second x)) (rec-state-width ,(second x))))
                                forms)
                          v))
                       ;; a place of the state this emitter cannot load is no constant
                       ((and (consp x) (keywordp (car x)))
                        (error "no emitter for the leaf ~S" x))
                       ((eq kind :i64)
                        (let ((v (new-var 'u8)))
                          (push `(setq ,v (rec-const-in (wrap 64 ,x))) forms)
                          v))
                       (t
                        (let ((v (new-var 'u64)))
                          (push `(setq ,v (wrap 64 ,x)) forms)
                          v))))
               (form-call (name vals)
                 "FORM NAME with its operands (in the form's order) VALS"
                 (let* ((form (rec-find-form name))
                        (ops (x86f-operands form)))
                   (flet ((role (role)
                            (let ((i (or (position role ops :key #'second)
                                         (and (eq role :rm) (position :opreg ops :key #'second)))))
                              (if i (nth i vals) 0))))
                     `(rec-x86 (rec-form-exact ,name) ,(role :reg) ,(role :rm) ,(role :vvvv) ,(role :imm)))))
               (cc-node (p want)
                 "a flags pair (:cc producer consumer): the producer (CMP, TEST,
                  BT) on the first two operands, then SETcc and MOVZX r32,
                  r/m8 (operands pa pb), or CMOVcc (pa pb src dest: the
                  result is dest, then src when the condition holds)"
                 (destructuring-bind ((cc producer consumer) rkind okinds &rest children) (cdr p)
                   (declare (ignore cc rkind))
                   (let* ((args (loop for c in children for k in okinds collect (node c k 255)))
                          (pa (first args))
                          (pb (if (eq (second okinds) :i64) (second args) 255))
                          (r (new-var 'u8)))
                     (if (= (length args) 2)
                         (progn
                           (push `(setq ,r (rec-cc-dest ,want ,pa ,pb)) forms)
                           (push (form-call producer (list pa (second args))) forms)
                           (push (form-call consumer (list r)) forms)
                           (push (form-call 'isa.x86::movzx.r32.r/m8 (list r r)) forms))
                         (progn
                           (push `(setq ,r (rec-dest-cmov ,want ,(fourth args) ,pa ,pb ,(third args))) forms)
                           (push (form-call producer (list pa (second args))) forms)
                           (push (form-call consumer (list r (third args))) forms)))
                     (loop for a in args for k in okinds
                           when (eq k :i64)
                             do (push `(rec-temp-free ,a ,r) forms))
                     r)))
               (carry-node (p want)
                 "a carry pair (:cf producer consumer), (:cfout producer
                  consumer) or (:ofout producer consumer): the producer (BT,
                  CMP ...) on the first two operands sets CF, then the
                  consumer (ADC, SBB ...) on the rest, its destination
                  copied in first; :cf is the consumer's result, :cfout and
                  :ofout its carry out or overflow (SETB or SETO, then MOVZX
                  r32, r/m8). The copy comes after the producer, so the
                  result may be one of the producer's registers"
                 (destructuring-bind ((ckind producer consumer) rkind okinds &rest children) (cdr p)
                   (declare (ignore rkind))
                   (let* ((tile (tile-of (second p)))
                          (params (getf tile :params))
                          (args (loop for c in children for k in okinds collect (node c k 255)))
                          (cform (rec-find-form consumer))
                          (cops (x86f-operands cform))
                          (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) cops))
                          (cargs (loop for pn in (cddr params) for a in (cddr args) collect (cons pn a)))
                          (ckinds (cddr okinds))
                          (rwin (or (cdr (assoc (first dest) cargs)) 255))
                          (regargs (loop for (pn . a) in cargs for k in ckinds
                                         when (and (eq k :i64) (not (eq pn (first dest)))) collect a))
                          (out (and (not (eq ckind :cf)) (new-var 'u8)))
                          (r (new-var 'u8)))
                     (when (> (length regargs) 2)
                       (error "~S: more than two register inputs" (second p)))
                     (push (form-call producer (list (first args) (second args))) forms)
                     (push `(setq ,r (rec-dest ,(if out 255 want) ,rwin ,(or (first regargs) 255)
                                               ,(or (second regargs) 255)))
                           forms)
                     (flet ((role (role)
                              (let ((o (find role cops :key #'second)))
                                (cond ((null o) 0)
                                      ((eq o dest) r)
                                      (t (or (cdr (assoc (first o) cargs)) 0))))))
                       (push `(rec-x86 (rec-form-exact ,consumer) ,(role :reg) ,(role :rm) ,(role :vvvv) ,(role :imm))
                             forms))
                     (when out
                       (push `(setq ,out (rec-cc-dest ,want 255 255)) forms)
                       (push (form-call (if (eq ckind :cfout) 'isa.x86::setb.r/m8 'isa.x86::seto.r/m8) (list out)) forms)
                       (push (form-call 'isa.x86::movzx.r32.r/m8 (list out out)) forms)
                       (push `(rec-temp-free ,r ,out) forms))
                     (loop for a in args for k in okinds
                           when (eq k :i64)
                             do (push `(rec-temp-free ,a ,(or out r)) forms))
                     (or out r))))
               (out-node (p want)
                 "a result in an implicit register (:out form result): a
                  one-operand MUL's or IMUL's (r/m64) high half (RDX) or low
                  (RAX), its other operand in RAX (REC-MUL-HIGH)"
                 (destructuring-bind ((o form result) rkind okinds &rest children) (cdr p)
                   (declare (ignore o rkind))
                   (let* ((params (getf (tile-of (second p)) :params))
                          (args (loop for c in children for k in okinds collect (node c k 255)))
                          (a (nth (position-if #'isel::x86-implicit-gpr-p params) args))
                          (b (nth (position-if-not #'isel::x86-implicit-gpr-p params) args))
                          (r (new-var 'u8)))
                     (push `(setq ,r (rec-mul-high (rec-form-exact ,form) ,want ,a ,b
                                                   ,(if (string= (symbol-name result) "RDX") 1 0)))
                           forms)
                     (loop for x in args for k in okinds
                           when (eq k :i64)
                             do (push `(rec-temp-free ,x ,r) forms))
                     r)))
               (flag-node (p want)
                 "one form's carry or overflow (:cfout1 form), (:ofout1 form):
                  the form on the operands, its destination (if it has one)
                  a scratch copy of that operand, then SETB or SETO and MOVZX
                  r32, r/m8 into the result (a move between keeps the flags)"
                 (destructuring-bind ((fkind name) rkind okinds &rest children) (cdr p)
                   (declare (ignore rkind))
                   (let* ((params (getf (tile-of (second p)) :params))
                          (args (loop for c in children for k in okinds collect (node c k 255)))
                          (form (if (x86-form-host-p name)
                                    (find-x86-form name)
                                    (error "~S: the build CPU cannot run ~S" (second p) name)))
                          (ops (x86f-operands form))
                          (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) ops))
                          (regargs (loop for a in args for k in okinds for pn in params
                                         when (and (eq k :i64) (not (eq pn (first dest)))) collect a))
                          (rwin (let ((i (and dest (position (first dest) params)))) (if i (nth i args) 255)))
                          (r (and dest (new-var 'u8)))
                          (out (new-var 'u8)))
                     (when (> (length regargs) 2)
                       (error "~S: more than two register inputs" (second p)))
                     (when r
                       (push `(setq ,r (rec-dest 255 ,rwin ,(or (first regargs) 255) ,(or (second regargs) 255)))
                             forms))
                     (flet ((role (role)
                              (let ((o (or (find role ops :key #'second)
                                           (and (eq role :rm) (find :opreg ops :key #'second)))))
                                (cond ((null o) 0)
                                      ((eq o dest) r)
                                      (t (let ((i (position (first o) params))) (if i (nth i args) 0)))))))
                       (push `(rec-x86 (x86-form-index ,name) ,(role :reg) ,(role :rm) ,(role :vvvv) ,(role :imm))
                             forms))
                     (push `(setq ,out (rec-cc-dest ,want 255 255)) forms)
                     (push (form-call (if (eq fkind :cfout1) 'isa.x86::setb.r/m8 'isa.x86::seto.r/m8) (list out)) forms)
                     (push (form-call 'isa.x86::movzx.r32.r/m8 (list out out)) forms)
                     (when r (push `(rec-temp-free ,r ,out) forms))
                     (loop for a in args for k in okinds
                           when (eq k :i64)
                             do (push `(rec-temp-free ,a ,out) forms))
                     out)))
               (branch (p kind want)
                 "-> the forms of P (nil: none, a guard excludes it) and its result"
                 (let ((saved forms))
                   (setq forms nil)
                   (let* ((r (and p (node p kind want))) (mine (nreverse forms)))
                     (setq forms saved)
                     (values mine r))))
               (node (p kind want)
                 "P's result: computed (NODE-1), or the register of the same subplan computed before"
                 (let* ((key (cons kind p))
                        (uses (and share (member kind '(:i64 :v128)) (not (eq (car p) :static))
                                   (cdr (assoc key (getf (cdr share) :uses) :test #'equal))))
                        (shared (and uses (> uses 1)))
                        (def (and shared
                                  (find-if (lambda (d)
                                             (and (equal (first d) key)
                                                  (or (null (second d)) (loop for x on path thereis (eq x (second d))))))
                                           (getf (cdr share) :defs)))))
                   (cond (def
                          ;; its last reader may take the register, unless which reader is
                          ;; the last is decided when the instruction is translated (one
                          ;; under a static choice), or a form that has not run yet got it
                          ;; from an operand before this one, or it is a write's result,
                          ;; read again at the commits: FOURTH is then nil
                          (when path (setf (fourth def) nil))
                          (when (fourth def)
                            (decf (fourth def))
                            (when (= (fourth def) 0)
                              (if (some (lambda (f) (member key (car f) :test #'equal)) frames)
                                  (setf (fourth def) nil)
                                  (push `(,(if (eq kind :v128) 'rec-vunpin 'rec-unpin) ,(third def)) forms))))
                          (when (and shared frames) (push key (car (first frames))))
                          (third def))
                         (t
                          (let ((r (progn (push (list nil) frames)
                                          (prog1 (node-1 p kind want) (pop frames)))))
                            (when (and shared frames) (push key (car (first frames))))
                            ;; one register a shared value: an occurrence its first does not
                            ;; always precede is computed again, as a tree's
                            (when (and shared (not (find key (getf (cdr share) :defs) :key #'first :test #'equal)))
                              (push `(,(if (eq kind :v128) 'rec-vpin 'rec-pin) ,r) forms)
                              (push (list key path r (and (null path) (1- uses))) (getf (cdr share) :defs)))
                            r)))))
               (node-1 (p kind want)
                 (cond
                   ((eq (car p) :leaf) (leaf (second p) kind))
                   ((eq (car p) :static)
                    (let ((r (and (not (eq kind :effect)) (new-var 'u8))) (outer path))
                      (multiple-value-bind (fa ra) (progn (setq path (cons (list p 1) outer)) (branch (third p) kind want))
                        (multiple-value-bind (fb rb) (progn (setq path (cons (list p 2) outer)) (branch (fourth p) kind want))
                          (setq path outer)
                          (push `(if ,(second p)
                                     (progn ,@fa ,@(and r ra `((setq ,r ,ra))))
                                     (progn ,@fb ,@(and r rb `((setq ,r ,rb)))))
                                forms)))
                      r))
                   ((and (consp (second p)) (eq (car (second p)) :cc))
                    (cc-node p want))
                   ((and (consp (second p)) (member (car (second p)) '(:cf :cfout :ofout)))
                    (carry-node p want))
                   ((and (consp (second p)) (eq (car (second p)) :out))
                    (out-node p want))
                   ((and (consp (second p)) (member (car (second p)) '(:cfout1 :ofout1)))
                    (flag-node p want))
                   ((and (consp (second p)) (not (member (car (second p)) '(:mem :smem))))
                    (error "no emitter for the plan node ~S" (second p)))
                   (t
                    ;; a form: each operand in the register class of its kind (a
                    ;; general register, an XMM one), its r/m a register, guest
                    ;; memory (:mem) or the guest's declared space (:smem)
                    (destructuring-bind (op rkind okinds &rest children) (cdr p)
                      (let* ((tile (tile-of op))
                             (space (and (consp op) (eq (car op) :smem)))
                             (name (if (consp op) (second op) op))
                             (params (getf tile :params))
                             (pool (find-if #'mem-leaf-p children))
                             (args (loop for c in children for k in okinds
                                         collect (if (or (eq k :space) (mem-leaf-p c)) nil (node c k 255))))
                             ;; isel selects no form the host cannot run (hostcpu.lisp, the i386 model)
                             (form (rec-find-form name))
                             (ops (x86f-operands form))
                             (mem (getf tile :mem))
                             (addr (and mem (nth (position 'isel::addr params) args)))
                             (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) ops))
                             (store (and mem (eq mem (first dest))))
                             (vec (eq rkind :v128))
                             ;; the inputs that share the result's class: the result may be none of them
                             (regargs (loop for a in args for k in okinds for pn in params
                                            when (and a (eq k (if vec :v128 :i64)) (not (eq pn (first dest))))
                                              collect a))
                             (rwin (let ((i (position (first dest) params)))
                                     (if i (nth i args) 255)))
                             (r (if store nil (new-var 'u8)))
                             (c (and pool (new-var '(unsigned-byte 128)))))
                        (when (> (length regargs) 2)
                          (error "~S: more than two register inputs" op))
                        (when pool (push `(setq ,c (wrap 128 ,(second (second pool)))) forms))
                        (unless store
                          (push `(setq ,r (,(if vec 'rec-vdest 'rec-dest) ,want ,rwin ,(or (first regargs) 255)
                                           ,(or (second regargs) 255)))
                                forms))
                        (flet ((role (role)
                                 (let ((o (or (find role ops :key #'second)
                                              ;; a register in the opcode (BSWAP r32) is the r/m's
                                              (and (eq role :rm) (find :opreg ops :key #'second)))))
                                   (cond ((null o) 0)
                                         ((eq o dest) (or r 0))
                                         (t (let ((i (position (first o) params)))
                                              (if i (nth i args) 0)))))))
                          (push (cond (pool
                                       ;; the r/m is the value in the block's pool
                                       `(rec-x86-pool (x86-form-index ,name) ,(role :reg)
                                                      (ldb (byte 64 64) ,c) (ldb (byte 64 0) ,c) ,(role :vvvv)))
                                      (space
                                       ;; the r/m is the declared space at addr
                                       `(rec-x86-space (rec-form-exact ,name) ,(role :reg) ,addr
                                                       ,(role :vvvv) ,(role :imm)))
                                      (mem
                                       ;; the r/m is the memory operand [membase + addr]
                                       `(rec-x86-mem (rec-form-exact ,name) ,(role :reg) ,addr
                                                     ,(role :vvvv) ,(role :imm)))
                                      (t
                                       `(rec-x86 (rec-form-exact ,name) ,(role :reg) ,(role :rm)
                                                 ,(role :vvvv) ,(role :imm))))
                                forms))
                        ;; a store into the space: its write hook hears of it once
                        ;; the instruction's writes are committed (gen-variant)
                        (when (and space store)
                          (push `(rec-space-stored ,addr ,(floor (second (getf tile :body)) 8)) forms))
                        ;; the operands' temporaries are free again
                        (loop for a in args for k in okinds
                              do (cond ((null a))
                                       ((eq k :i64) (push `(rec-temp-free ,a ,(if vec 255 (or r 255))) forms))
                                       ((eq k :v128) (push `(rec-vtemp-free ,a ,(if vec r 255)) forms))))
                        r))))))
        (let ((root (node plan kind want)))
          ;; a shared value that is this write's result: pinned to the commits
          (when (and share root)
            (dolist (d (getf (cdr share) :defs))
              (when (eq (third d) root)
                (setf (fourth d) nil)
                (when (and forms (member (car (first forms)) '(rec-unpin rec-vunpin)) (eq (second (first forms)) root))
                  (pop forms)))))
          (values (nreverse forms) root (nreverse vars))))))

  (defun plan-gprs (plan &optional (kind :i64))
    "the register fields a plan (a value of KIND) reads into general registers"
    (cond ((null plan) nil)
          ((eq (car plan) :leaf)
           (let ((x (second plan))) (and (eq kind :i64) (consp x) (eq (car x) :reg) (list (second x)))))
          ((eq (car plan) :static)
           (remove-duplicates (append (plan-gprs (third plan) kind) (plan-gprs (fourth plan) kind))))
          (t (remove-duplicates (loop for c in (cddddr plan) for k in (fourth plan) append (plan-gprs c k))))))

  (defun plan-temps (plan kind &optional (class :i64))
    "-> the most scratch registers of CLASS (:i64 the general ones, :v128
     the XMM ones) PLAN (a value of KIND) holds at once, and how many its
     result holds (0 or 1). A form's operands are computed in order, each
     holding its register until the form reads it (then rec-temp-free,
     rec-vtemp-free); the result is taken after them"
    (cond ((null plan) (values 0 0))
          ((eq (car plan) :leaf) (if (and (eq kind class) (not (mem-leaf-p plan))) (values 1 1) (values 0 0)))
          ((eq (car plan) :static)
           (let ((a (plan-temps (third plan) kind class)) (b (plan-temps (fourth plan) kind class)))
             (values (max a b) (if (eq kind class) 1 0))))
          (t
           (let ((need 0) (held 0))
             (loop for c in (cddddr plan) for k in (fourth plan)
                   do (multiple-value-bind (n h) (plan-temps c k class)
                        (setq need (max need (+ held n)) held (+ held h))))
             (cond ((not (eq kind class)) (values (max need held) 0))
                   ;; RAX and RDX, which a result in an implicit register
                   ;; passes over (REC-TEMP-AVOIDING)
                   ((and (consp (second plan)) (eq (car (second plan)) :out)) (values (max need (+ held 3)) 1))
                   ;; the form's scratch destination and the flag's register
                   ((and (consp (second plan)) (member (car (second plan)) '(:cfout1 :ofout1)))
                    (values (max need (+ held 2)) 1))
                   ;; the result in an operand's register: SETcc's after
                   ;; the compare read them (REC-CC-DEST), a two-address
                   ;; form's in its destination operand's (REC-DEST). Each
                   ;; operand counts one register, an alias too, so when
                   ;; the operands are aliases the new temporary is one of
                   ;; those counted
                   ((or (and (consp (second plan)) (eq (car (second plan)) :cc) (= (length (fourth plan)) 2))
                        (result-in-operand-p plan))
                    (values (max need held 1) 1))
                   (t (values (max need (+ held 1)) 1)))))))

  (defun result-in-operand-p (plan)
    "is PLAN a form (no flags pair, no implicit result) whose destination
     is one of its register operands (a two-address form: REC-DEST)?"
    (let ((op (second plan)))
      (and (not (and (consp op) (keywordp (car op))))
           (let* ((tile (tile-of op))
                  (params (getf tile :params))
                  (form (rec-find-form (if (consp op) (second op) op)))
                  (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) (x86f-operands form)))
                  (i (and dest (not (getf tile :mem)) (position (first dest) params))))
             (and i (eq (nth i (fourth plan)) :i64))))))

  (defun then-write-p (w) (eq (caar w) :gpr-then))

  (defun plan-kind (target plan)
    "the kind of the value PLAN computes for TARGET: :effect for a store,
     a GPR's 64 bits for a (:gpr-then n) write, the plan's own for a form,
     else by the target's width where a guest is known (GEN-EMITTER binds
     isel's *prove-isa*)"
    (cond ((eq (car target) :store) :effect)
          ((eq (car target) :gpr-then) :i64)
          ((and plan (eq (car plan) :op)) (third plan))
          (isel::*prove-isa* (isel::write-kind target))
          (t :i64)))

  (defun writes-temps (writes &optional (class :i64))
    "the most scratch registers of CLASS a variant's WRITES hold at once:
     each plan's result is held until the commits; a (:gpr-then ...)
     write's plan runs after them"
    (let ((need 0) (held 0) (then (remove-if-not #'then-write-p writes)) (writes (remove-if #'then-write-p writes)))
      (dolist (w (append (remove :store writes :key #'caar)
                         (remove-if-not (lambda (w) (eq (caar w) :store)) writes)))
        (multiple-value-bind (n h) (plan-temps (cdr w) (plan-kind (car w) (cdr w)) class)
          (setq need (max need (+ held n)) held (+ held h))))
      ;; the others' results stay taken (a temporary is dead at the
      ;; instruction's end only)
      (dolist (w then need)
        (multiple-value-bind (n h) (plan-temps (cdr w) :i64 class)
          (setq need (max need (+ held n)) held (+ held h))))))

  (defun plan-count (plan test)
    "how many nodes and leaves of PLAN satisfy TEST (a function of the node
     and the kind it is a value of)"
    (labels ((walk (p kind)
               (cond ((null p) 0)
                     ((eq (car p) :leaf) (if (funcall test p kind) 1 0))
                     ((eq (car p) :static) (max (walk (third p) kind) (walk (fourth p) kind)))
                     (t (+ (if (funcall test p kind) 1 0)
                           (loop for c in (cddddr p) for k in (fourth p) sum (walk c k)))))))
      (walk plan nil)))

  (defun space-store-p (p kind)
    (declare (ignore kind))
    (and (eq (car p) :op) (consp (second p)) (eq (car (second p)) :smem) (eq (third p) :effect)))

  (defun target-leaf (target)
    "the leaf that reads TARGET's own value"
    (case (car target)
      ((:gpr :gpr-then) (list :reg (second target)))
      (:slot (list :slot (second target)))
      (:fpr (list :fpr (second target)))
      (t nil)))

  (defun plan-same (plan target)
    "a static test under which PLAN's value is TARGET's own (t: always), or nil"
    (cond ((null plan) nil)
          ((and (eq (car plan) :leaf) (target-leaf target) (equal (second plan) (target-leaf target))) t)
          ((eq (car plan) :static)
           (let ((a (plan-same (third plan) target)) (b (plan-same (fourth plan) target)) (c (second plan)))
             (cond ((and (eq a t) (eq b t)) t)
                   ((and (null a) (null b)) nil)
                   ((null a) (if (eq b t) `(not ,c) `(and (not ,c) ,b)))
                   ((null b) (if (eq a t) c `(and ,c ,a)))
                   (t `(if ,c ,a ,b)))))
          (t nil)))

  (defun shared-temps (writes kinds uses class)
    "the most scratch registers of CLASS the emitter holds at once for
     WRITES' plans when each subplan of USES ((key . occurrences) ...) that
     occurs twice is computed once: its register is held from its first
     occurrence to its last one's reader, to the instruction's end when it
     is a write's result. A form's operands hold theirs until it has its
     result (a new register: the copy of a held operand, at worst), a carry
     or flag node one more beside it, and every write's result until the
     commits"
    (let ((live 0) (peak 0) (frames nil)
          (left (mapcar (lambda (e) (cons (car e) (cdr e))) uses))
          ;; the values never released: a write's result, and one with an occurrence under a static choice
          (kept (mapcar (lambda (w) (cons (cdr (assoc (car w) kinds :test #'equal)) (cdr w))) writes)))
      (labels ((take (n) (incf live n) (setq peak (max peak live)))
               (shared-p (key) (> (or (cdr (assoc key uses :test #'equal)) 0) 1))
               (last-p (key)
                 "count an occurrence of KEY -> is it the last (its reader frees the register)?"
                 (let ((e (assoc key left :test #'equal)))
                   (decf (cdr e))
                   (when (or (> isel::*walk-static* 0)
                             ;; a form that has not run yet got it from an operand before this one
                             (and (= (cdr e) 0) (some (lambda (f) (member key (car f) :test #'equal)) frames)))
                     (pushnew key kept :test #'equal))
                   (prog1 (and (= (cdr e) 0) (not (member key kept :test #'equal)))
                     (when frames (push key (car (first frames))))))))
        (isel::walk-shared
         writes (lambda (target) (cdr (assoc target kinds :test #'equal)))
         (lambda (p kind first args)
           ;; -> the registers of CLASS this value's reader frees after it
           (let ((key (cons kind p)))
             ;; the form has run: nothing holds its operands for it any more
             (when (and first (not (eq first :static)) (not (eq (car p) :leaf))) (pop frames))
             (cond ((eq first :static)
                    ;; its register is a branch's: freed by its reader only if either's would be
                    (if (eq kind class) (min (or (first args) 1) (or (second args) 1)) 0))
                   ((not (eq kind class))
                    (unless (or (eq (car p) :leaf) (null first))
                      (take 0)
                      (decf live (reduce #'+ (remove nil args))))
                    0)
                   ((mem-leaf-p p) 0)
                   ;; a pool value is loaded where it is read, never held for a later reader
                   ((and (null first) (shared-p key)) (if (last-p key) 1 0))
                   ((eq (car p) :leaf)
                    (take 1)
                    (if (shared-p key) (if (last-p key) 1 0) 1))
                   (t
                    (let ((extra (if (and (eq class :i64) (consp (second p))
                                          (member (car (second p)) '(:cfout :ofout :cfout1 :ofout1 :cf)))
                                     1 0)))
                      (take (+ 1 extra))
                      (decf live (+ extra (reduce #'+ (remove nil args))))
                      (if (shared-p key) (if (last-p key) 1 0) 1))))))
         nil
         ;; a form's operands are read when it runs: what they gave it is held till then
         (lambda (p kind) (declare (ignore p kind)) (push (list nil) frames)))
        peak)))

  (defun variant-share-need (writes)
    "the subplans WRITES' plans repeat, for GEN-PLAN to compute each once
     ((:share :uses ((key . occurrences) ...) :defs nil :temps n :vtemps n
     :values n :loads n), KEY (kind . subplan); the scratch registers the
     shared plans hold at once (SHARED-TEMPS) and the pool values and reads
     of them), or nil: nothing repeats, or a plan has a result in an implicit register
     (REC-MUL-HIGH takes its operands' registers), or a write is left out
     under a static test"
    (let* ((writes (writes-pool-operands writes))
           (kinds (mapcar (lambda (w) (cons (car w) (plan-kind (car w) (cdr w)))) writes))
           (uses nil))
      (isel::walk-shared writes (lambda (target) (cdr (assoc target kinds :test #'equal)))
                         (lambda (p kind first args)
                           (declare (ignore args))
                           (when (and (member kind '(:i64 :v128)) (not (eq first :static)) (not (pool-leaf-p p kind)))
                             (let ((e (assoc (cons kind p) uses :test #'equal)))
                               (if e (incf (cdr e)) (push (cons (cons kind p) 1) uses))))
                           nil))
      (and (some (lambda (e) (> (cdr e) 1)) uses)
           ;; a write left out under a static test (PLAN-SAME): what it computes is not always there
           (notany (lambda (w)
                     (and (not (eq (car (car w)) :store))
                          (let ((same (plan-same (cdr w) (car w)))) (and same (not (eq same t))))))
                   writes)
           (notany (lambda (w) (> (plan-count (cdr w) (lambda (p kind)
                                                        (declare (ignore kind))
                                                        (and (eq (car p) :op) (consp (second p)) (eq (car (second p)) :out))))
                                  0))
                   writes)
           (let ((temps (shared-temps writes kinds uses :i64)) (vtemps (shared-temps writes kinds uses :v128))
                 (values nil) (loads 0))
             ;; the pool's values it reads: a read each time a form that is emitted has one
             (isel::walk-shared writes (lambda (target) (cdr (assoc target kinds :test #'equal)))
                                (lambda (p kind first args)
                                  (declare (ignore first args))
                                  (when (pool-leaf-p p kind)
                                    (incf loads)
                                    (pushnew (pool-leaf-value p) values :test #'equal))
                                  nil))
             (list :share :uses uses :defs nil :temps temps :vtemps vtemps
                         :values (length values) :loads loads)))))

  (defun variant-share (writes)
    "VARIANT-SHARE-NEED of WRITES when the plans so shared fit the scratch
     registers and an instruction's share of the pool, else nil: the
     variant is then emitted as trees, if those fit"
    (let ((share (variant-share-need writes)))
      (and share
           (<= (getf (cdr share) :temps) +rec-nscratch+) (<= (getf (cdr share) :vtemps) +rec-nvscratch+)
           (<= (getf (cdr share) :values) +rec-pool-insn+) (<= (getf (cdr share) :loads) +rec-pool-insn-loads+)
           share)))

  (defun variant-needs (variant)
    "what the variant's plans need, as the emitter would write them at its
     cheapest: (general-scratch xmm-scratch pool-values pool-reads), the
     shared plans' where they share and hold fewer XMM registers than the
     trees"
    (let* ((writes (writes-pool-operands (third variant)))
           (reads (loop for w in writes sum (plan-count (cdr w) #'pool-leaf-p)))
           (tree (list (writes-temps writes) (writes-temps writes :v128) reads reads))
           (share (variant-share-need (third variant)))
           (shared (and share (list (getf (cdr share) :temps) (getf (cdr share) :vtemps)
                                    (getf (cdr share) :values) (getf (cdr share) :loads)))))
      (if (and shared (or (< (second shared) (second tree))
                          (and (= (second shared) (second tree)) (<= (first shared) (first tree)))))
          shared
          tree)))

  (defun rec-unfit-line (insn variants)
    "nil when a variant of INSN fits the map (or isel covers none); else the
     line that says the instruction stays interpreted, with what its least
     demanding variant needs beside what the map and the pool give"
    (and variants (notany #'variant-fits-p variants)
         (let* ((needs (mapcar #'variant-needs variants))
                (best (first (sort (copy-list needs)
                                   (lambda (a b) (or (< (second a) (second b))
                                                     (and (= (second a) (second b)) (< (first a) (first b))))))))
                (over (loop for need in best
                            for have in (list +rec-nscratch+ +rec-nvscratch+ +rec-pool-insn+ +rec-pool-insn-loads+)
                            for what in '("the map's ~D general scratch registers (needs ~D)"
                                          "the map's ~D scratch XMM (needs ~D)"
                                          "an instruction's ~D pool values (needs ~D)"
                                          "an instruction's ~D pool reads (needs ~D)")
                            when (> need have) collect (format nil what have need))))
           (format nil "rec ~(~A~) ~(~A~): covered by isel, no variant fits ~{~A~^ and ~}: interpreted"
                   (insn-isa insn) (insn-name insn) over))))

  (defun rec-say-unfit (insn variants)
    "print REC-UNFIT-LINE where the emitters are generated -> does a variant fit?"
    (let ((line (rec-unfit-line insn variants)))
      (when line (format t "~A~%" line))
      (and variants (null line))))

  (defun variant-ops (writes)
    "the host operations the emitter of WRITES' plans writes, in order: a
     repeated subplan's once where VARIANT-SHARE shares (what a test of the
     emitted code expects)"
    (if (variant-share writes)
        (let ((kinds (mapcar (lambda (w) (cons (car w) (plan-kind (car w) (cdr w)))) writes)))
          (isel::writes-ops writes (lambda (target) (cdr (assoc target kinds :test #'equal)))))
        (mapcan (lambda (w) (isel::plan-ops (cdr w))) (isel::write-order writes))))

  (defun gen-variant (writes)
    "-> the forms that emit the variant's WRITES ((target . plan) ...), the
     forms that count its registers, and its variables. A (:gpr-then n)
     write (a VR4300's high half from its new low half: src/isel/mipsi386.lisp)
     is planned and committed after the others' commits"
    (let* ((writes (writes-pool-operands writes))
           (main (remove-if #'then-write-p writes))
           (single (and (= (count :gpr main :key #'caar) 1) (null (remove :gpr main :key #'caar))
                        (eq (plan-kind (car (first main)) (cdr (first main))) :i64)))
           (order (append (remove :store main :key #'caar) (remove-if-not (lambda (w) (eq (caar w) :store)) main)
                          (remove-if-not #'then-write-p writes)))
           (stores (loop for w in writes sum (plan-count (cdr w) #'space-store-p)))
           (share (variant-share writes))
           (emit nil) (commit nil) (vars nil))
      (when (> stores 1)
        (error "a variant stores ~D times into a declared space: one write hook call an instruction" stores))
      (dolist (w order)
        (let* ((target (car w)) (plan (cdr w)) (kind (plan-kind target plan)) (effect (eq kind :effect))
               (same (and (not effect) (plan-same plan target))))
          (unless (eq same t)
            (multiple-value-bind (forms root vs)
                (gen-plan plan kind (if single `(rec-gpr-want ,(second target)) 255)
                          share
                          ;; a write left out under a static test: what it computes is not there for the others
                          (and same (list (list plan :same))))
              ;; one plan's variables apart from another's
              (let ((alist (mapcar (lambda (v) (cons (car v) (gensym (symbol-name (car v))))) vs)))
                (setq forms (sublis alist forms) root (sublis alist root)
                      vars (append vars (mapcar (lambda (v) (cons (cdr (assoc (car v) alist)) (cdr v))) vs)))
                ;; the shared registers this plan made, under their new names for the plans after it
                (when share
                  (dolist (d (getf (cdr share) :defs))
                    (let ((new (cdr (assoc (third d) alist)))) (when new (setf (third d) new))))))
              (let ((out (if (eq kind :v128)
                             (case (car target)
                               (:gpr `((rec-vec-out ,(second target) ,root)))
                               (:slot `((rec-vstate-out (rec-state-off ,(second target)) ,root)))
                               (t (error "no emitter for the 128-bit target ~S" target)))
                             (case (car target)
                               ((:gpr :gpr-then) `((rec-gpr-out ,(second target) ,root)))
                               (:slot `((rec-state-out (rec-state-off ,(second target)) ,(third target) ,root)))
                               (:field `((rec-state-field-out (rec-state-off ,(second target)) ,(third target)
                                                              ,(fourth target) ,root ,(if (cc-root-p plan) 1 0))))
                               (:fpr `((rec-state-out (rec-fpr-off ,(second target)) 64 ,root)))
                               (:keep `((rec-keep ,(second target) ,root)))
                               (:store nil)
                               (t (error "no emitter for the target ~S" target))))))
                (if (then-write-p w)
                    ;; after every other commit: its plan reads them
                    (progn (push (if same `(unless ,same ,@forms ,@out) `(progn ,@forms ,@out)) commit))
                    (progn
                      (push (if same `(unless ,same ,@forms) `(progn ,@forms)) emit)
                      (when out (push (if same `(unless ,same ,@out) `(progn ,@out)) commit)))))))))
      (let ((gprs (remove-duplicates
                   (append (loop for w in writes
                                 when (and (member (caar w) '(:gpr :gpr-then)) (eq (plan-kind (car w) (cdr w)) :i64))
                                   collect (second (car w)))
                           (mapcan (lambda (w) (plan-gprs (cdr w) (plan-kind (car w) (cdr w)))) writes)))))
        (values (append (nreverse emit) (nreverse commit)
                        ;; the space's write hook, once the instruction's writes are in the state
                        (and (> stores 0) '((rec-space-store-check))))
                `(,@(loop for w in writes
                          when (and (eq (caar w) :slot) (string= (symbol-name (second (car w))) "NPC"))
                            collect (let ((same (plan-same (cdr w) (car w))))
                                      (cond ((eq same t) nil)
                                            (same `(unless ,same (setq *rec-writes-npc* 1)))
                                            (t '(setq *rec-writes-npc* 1)))))
                  (rec-need-temps ,(+ (if share (getf (cdr share) :temps) (writes-temps writes))
                                      ;; a field's commit copies an alias to a temporary
                                      (if (find :field writes :key #'caar) 1 0)))
                  ,@(mapcar (lambda (g) `(rec-count ,g)) gprs))
                vars))))

  (defun cc-root-p (plan)
    "is PLAN's result a SETcc's (0 or 1)?"
    (and (consp plan) (eq (car plan) :op) (consp (second plan)) (eq (car (second plan)) :cc)
         (= (length (fourth plan)) 2)))

  (defun variant-vec-p (variant)
    "does the variant use XMM registers or a declared space (vec.lisp's state)?"
    (let ((writes (writes-pool-operands (third variant))))
      (or (> (writes-temps writes :v128) 0)
          (some (lambda (w) (> (plan-count (cdr w) #'pool-leaf-p) 0)) writes)
          (some (lambda (w) (> (plan-count (cdr w) #'space-store-p) 0)) writes))))

  (defun variant-fits-p (variant)
    "do the variant's plans fit in the scratch registers, general and XMM
     (a field's commit takes one more general one), and the static 128-bit
     values they load in an instruction's share of the pool, as trees or
     with their repeated subplans computed once?"
    (let ((writes (writes-pool-operands (third variant))))
      (or (and (<= (+ (writes-temps writes) (if (find :field writes :key #'caar) 1 0)) +rec-nscratch+)
               (<= (writes-temps writes :v128) +rec-nvscratch+)
               ;; as trees every read may be of a value of its own
               (<= (loop for w in writes sum (plan-count (cdr w) #'pool-leaf-p)) +rec-pool-insn+))
          ;; too wide as trees, but not with its repeated subplans computed once
          (and (variant-share writes) t))))

  (defun gen-value-emitter (fn plan)
    "(FN emit) for PLAN, a 64-bit value of the guest's state (no fields):
     with EMIT its forms, -> the register holding it; without, the scratch
     registers it takes -> that count"
    (multiple-value-bind (forms root vars) (gen-plan plan :i64 255)
      `(defun ,fn (emit)
         (if emit
             (let ,(mapcar (lambda (v) `(,(car v) 0)) vars)
               (declare ,@(mapcar (lambda (v) `(type ,(cdr v) ,(car v))) vars)
                        (ignorable ,@(mapcar #'car vars)))
               ,@forms
               ,root)
             ,(plan-temps plan :i64)))))

  (defun gen-emitter (fn insn variants)
    "(FN insn emit) for INSN's VARIANTS ((cost guards writes assume) ...):
     the first whose guards hold emits (EMIT) or counts its registers -> t;
     none -> nil"
    (let ((fields (insn-fields insn)) (isel::*prove-isa* (insn-isa insn)))
      `(defun ,fn (insn emit)
         (declare (type u32 insn) (ignorable insn))
         (let ((isel::pc *rec-insn-pc*) ,@*rec-statics*
               ,@(mapcar (lambda (f) `(,(first f) (ldb (byte ,(third f) ,(second f)) insn))) fields))
           (declare (type u64 isel::pc ,@(mapcar #'first *rec-statics*))
                    (ignorable isel::pc ,@(mapcar #'first *rec-statics*) ,@(mapcar #'first fields)))
           (cond
             ,@(loop for v in variants
                     when (variant-fits-p v)
                       collect (multiple-value-bind (emit count vars) (gen-variant (third v))
                                 `((and ,@(second v))
                                   (if emit
                                       (let ,(mapcar (lambda (v) `(,(car v) 0)) vars)
                                         (declare ,@(mapcar (lambda (v) `(type ,(cdr v) ,(car v))) vars)
                                                  (ignorable ,@(mapcar #'car vars)))
                                         (rec-begin-insn)
                                         ,@(and (variant-vec-p v) '((rec-vec-begin)))
                                         ,@emit)
                                       (progn ,@count))
                                   t)))
             (t nil)))))))
