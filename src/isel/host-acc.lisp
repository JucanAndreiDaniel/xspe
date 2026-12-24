;;;; host-acc.lisp - hosts whose instructions name their registers themselves: an accumulator, A and Q, A X Y.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; On most hosts a tile's register operand is a field of the instruction (host.lisp, INSN-HOST: the kind
;;;; :i64). On an accumulator machine no field says it: the instruction works on A. DEFINE-FIXED-HOST makes
;;;; the host layer of such an ISA from its description, as host-stack.lisp does for a stack machine's; the
;;;; ISA's file names it (XSPE_ISEL_FAMILY_<isa>, src/isel/files.cmake) and holds one declaration:
;;;;
;;;;   (define-fixed-host f8
;;;;     :registers ((:a isa.f8::a))                              the operand kinds: (KIND FILE [N]) of DEFREGS
;;;;     :cost (lambda (model op) ...))                           a tile's price on MODEL (a keyword)
;;;;
;;;; and, where the ISA needs them:
;;;;
;;;;   :isa I           a form, the ISA a call without one means
;;;;   :width W         the bits of a register that a value is read in, when not all that DEFREGS gives it
;;;;   :assume ((F (G . N) ...) ...)    an instruction with a field F is taken with its fields G at N
;;;;   :holds ((PLACE . N) ...)         what a register of the machine holds while the host's code runs
;;;;   :functions ((NAME W) ...)        functions of the bodies that are values of W bits: a tile may call them
;;;;   :beside ((ACCESSOR [NAME]) ...)  state outside DEFREGS that an instruction writes beside its result: the
;;;;                                    write falls away, and the tile clobbers NAME
;;;;   :rewrites ((WRITE READ LO HI))   (WRITE cpu k (READ cpu k)) stores what it read: nothing, unless K is in
;;;;                                    LO..HI, where the tile is undefined
;;;;   :memory M        the host's memory forms (HOST-MEMORY-MODEL)
;;;;   :before (lambda (op) ...)        the instructions that must run just before OP
;;;;
;;;; What the tiles are is not written anywhere: they come from the bodies (TILE-WRITES). An instruction is a
;;;; tile when, its condition codes (DEFREGS :codes), its :scratch registers and what :beside names apart, it
;;;; writes one place, a register of :registers or memory, with a value of those registers, its fields and
;;;; memory. One that reads a code, another register or the state's record is none.
;;;;
;;;; A slip in the declaration would lose tiles or change their prices in silence, so FIXED-HOST-FAULTS says it:
;;;; an unknown key, a :cost left out, two registers under one kind, and a line that no tile has a use for, as one
;;;; with a wrong name.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(define-fixed-host fixed-host-registers fixed-host-kind fixed-host-target fixed-host-assume
            fixed-host-fixed-p fixed-host-result fixed-host-tiles fixed-host-table fixed-host-code))

  (defparameter +fixed-host-keys+
    '(:isa :registers :cost :width :assume :holds :functions :beside :rewrites :memory :before)
    "what a declaration may say (the header)")

  (defvar *fixed-host-met* nil "the lines of the declaration that a tile has a use for")

  (defun fixed-host-line (spec key name)
    "the line of SPEC's KEY that begins with NAME, or nil"
    (let ((line (assoc name (getf spec key) :test #'equal)))
      (when line (setq *fixed-host-met* (adjoin line *fixed-host-met* :test #'eq)))
      line))

  (defun fixed-host-faults (spec &optional isa tiles)
    "what is wrong in SPEC, a list of texts: its keys; and once ISA's instructions made TILES, its lines"
    (append
     (loop for (k) on spec by #'cddr
           unless (member k +fixed-host-keys+)
             collect (format nil "no key ~S; the keys: ~{~S~^ ~}" k +fixed-host-keys+))
     (loop for k in '(:registers :cost) unless (getf spec k) collect (format nil "no ~S" k))
     (loop for ((kind . place) . more) on (getf spec :registers)
           when (assoc kind more) collect (format nil ":registers ~S: that kind stands for ~S too" (cons kind place) (cdr (assoc kind more))))
     (when isa
       (flet ((fields (i) (mapcar #'first (insn-fields i))))
         (append
          (loop for (kind file n) in (getf spec :registers)
                unless (some (lambda (tl) (or (eq (getf tl :rkind) kind) (member kind (getf tl :okinds)))) tiles)
                  collect (format nil ":registers ~S: no tile reads or writes it" (list* kind file (and n (list n)))))
          (loop for (f . values) in (getf spec :assume)
                for has = (remove-if-not (lambda (i) (member f (fields i))) (isa-insn-list isa))
                unless has collect (format nil ":assume ~S: no instruction has that field" f)
                append (loop for (g) in values
                             when (and has (notany (lambda (i) (member g (fields i))) has))
                               collect (format nil ":assume ~S: no instruction with that field has ~S" f g)))
          (loop for k in '(:holds :functions :beside :rewrites)
                append (loop for line in (getf spec k)
                             unless (member line *fixed-host-met* :test #'eq)
                               collect (format nil "~(~S~) ~S: no tile has a use for it" k line))))))))

  (defun fixed-host-refuse (name faults)
    "an error when the declaration of NAME has FAULTS"
    (when faults (error "define-fixed-host ~A:~{ ~A~^;~}" name faults)))

  (defun fixed-host-registers (spec isa)
    "((kind place param width) ...): each register of SPEC's :registers as symexec spells it, the variable
     that stands for it in a tile's body, and the bits of it that are read"
    (loop for (kind file n) in (getf spec :registers)
          for f = (core::regs-file isa file)
          collect (list kind
                        (cond ((null n) (list :rf file))
                              ((eq (core::rf-role f) :gpr) (list :reg n))
                              (t (list :rf file n)))
                        (intern (symbol-name kind) :isel)
                        (or (getf spec :width) (file-value-width isa f)))))

  (defun fixed-host-entry (spec key)
    "the entry of :registers that KEY, the place an instruction writes, is; or nil"
    (let ((place (if (eq (car key) :place) (second key) key)))
      (find-if (lambda (r) (destructuring-bind (kind file &optional n) r
                             (declare (ignore kind))
                             (or (equal place (list* :rf file (and n (list n)))) (and n (equal place (list :reg n))))))
               (getf spec :registers))))

  (defun fixed-host-kind (spec key)
    "the operand kind of KEY, the place an instruction writes: a register's of :registers, :effect for a
     store, else nil"
    (if (eq (car key) :effect)
        (and (member (second key) '(mem-write smem-write)) :effect)
        (first (fixed-host-entry spec key))))

  (defun fixed-host-target (spec key)
    "the target (tile.lisp) of KEY, the place an instruction writes: the register, or a store"
    (if (eq (car key) :effect)
        '(:store)
        (destructuring-bind (kind file &optional n) (fixed-host-entry spec key)
          (declare (ignore kind))
          (list* :rf file (and n (list (if (symbolp n) (symbol-value n) n)))))))

  (defun fixed-host-assume (spec insn)
    "the field values INSN is taken under: :assume's for the fields it has, else GUEST-ASSUMPTIONS"
    (if (getf spec :assume)
        (loop for (f . values) in (getf spec :assume)
              when (find f (insn-fields insn) :key #'first) append values)
        (guest-assumptions insn)))

  (defun fixed-host-fixed-p (spec insn field)
    "does :assume fix FIELD of INSN?"
    (and (getf spec :assume) (assoc field (fixed-host-assume spec insn)) t))

  (defun fixed-host-record-p (spec x)
    "does X read the state's record, by a function that :functions does not name?"
    (and (consp x) (not (eq (car x) 'quote))
         (or (and (symbolp (car x)) (not (fixed-host-line spec :functions (car x)))
                  (some (lambda (y) (and (symbolp y) (string= (symbol-name y) "CPU"))) (cdr x)))
             (some (lambda (y) (fixed-host-record-p spec y)) x))))

  (defun fixed-host-numbered-p (insn x)
    "does X read a register that a field of INSN numbers? Those are other hosts' (:i64), no kind here"
    (and (consp x) (not (eq (car x) 'quote))
         (or (and (eq (car x) :reg) (find (second x) (insn-fields insn) :key #'first) t)
             (some (lambda (y) (fixed-host-numbered-p insn y)) x))))

  (defun fixed-host-beside (spec isa w)
    "how W, a write of symexec's, falls away beside a result: (t [clobber]), or nil when it is a result"
    (let* ((key (car w)) (code (code-write-file w isa))
           (place (and (eq (car key) :place) (consp (second key)) (second key)))
           (beside (fixed-host-line spec :beside (if (eq (car key) :effect) (second key) (car place)))))
      (cond (code (list t code))
            (beside (list* t (cdr beside)))
            ((eq (car key) :effect) (and (fixed-host-line spec :functions (second key)) (list t)))
            ((member (car place) '(:rf :flag))
             (and (member (second place) (guest-scratch-registers isa) :test #'core::same-name-p) (list t))))))

  (defun fixed-host-rewrite (spec w)
    "the entry of :rewrites that W, a write of symexec's, is: a store of what was read there"
    (let ((key (car w)) (e (cdr w)))
      (and (eq (car key) :effect) (consp e)
           (let ((r (fixed-host-line spec :rewrites (second key))))
             (and r (eq (car e) (first r)) (equal (fourth e) (list (second r) (second e) (third e))) r)))))

  (defun fixed-host-result (spec insn)
    "-> the place INSN writes, its value, the names it clobbers, and the condition under which the value is
     not all it does; nil when it is no tile"
    (let ((isa (insn-isa insn)))
      (multiple-value-bind (w traps)
          (let ((*pure-fns* (append (guest-readers isa) *pure-fns*))) (tile-writes insn (fixed-host-assume spec insn)))
        (when (and (listp w) (every (lambda (x) (and (consp x) (consp (car x)))) w) (null traps))
          (let* ((w (latest-writes w))
                 (rest (remove-if (lambda (x) (or (fixed-host-beside spec isa x) (fixed-host-rewrite spec x))) w))
                 (key (car (first rest)))
                 (e (cdr (first rest)))
                 (e (sublis (loop for (place) in (getf spec :holds)
                                  when (tree-has place e) collect (fixed-host-line spec :holds place))
                            e :test #'equal)))
            (when (and (= (length rest) 1) (fixed-host-kind spec key) (not (eq e :unknown))
                       (or (not (eq (car key) :effect)) (consp e))
                       (not (reads-other-state-p (sublis (fixed-host-variables spec isa) e :test #'equal)))
                       (not (fixed-host-numbered-p insn e)) (not (fixed-host-record-p spec e)))
              (values key e
                      (remove-duplicates (loop for x in w append (cdr (fixed-host-beside spec isa x))))
                      (let ((back (find-if (lambda (x) (fixed-host-rewrite spec x)) w)))
                        (and back (destructuring-bind (wr rd lo hi) (fixed-host-rewrite spec back)
                                    (declare (ignore wr rd))
                                    `(and (>= ,(third (cdr back)) ,lo) (<= ,(third (cdr back)) ,hi))))))))))))

  (defun fixed-host-variables (spec isa)
    "((place . variable) ...) of the registers"
    (loop for (nil place param) in (fixed-host-registers spec isa) collect (cons place param)))

  (defun fixed-host-narrow (spec isa e)
    "E, a register's value, in the bits that :width reads"
    (if (loop for (nil file) in (getf spec :registers)
              always (<= (file-value-width isa (core::regs-file isa file)) (getf spec :width)))
        e
        `(wrap ,(getf spec :width) ,e)))

  (defun fixed-host-tile (spec insn)
    "the tile of INSN, from its body, or nil"
    (multiple-value-bind (key e clobbers undefined) (fixed-host-result spec insn)
      (when key
        (let* ((isa (insn-isa insn)) (store (eq (car key) :effect))
               (e (if (and (getf spec :width) (not store)) (fixed-host-narrow spec isa e) e))
               (body (simp (if (getf spec :memory) (host-memory-model e (list :memory (getf spec :memory)) isa) e)))
               (regs (remove-if-not (lambda (r) (tree-has (second r) body)) (fixed-host-registers spec isa)))
               (imms (loop for f in (insn-fields insn)
                           when (and (not (fixed-host-fixed-p spec insn (first f))) (tree-has (first f) body))
                             collect f))
               (vars (fixed-host-variables spec isa))
               (value (sublis vars body :test #'equal)))
          (append (list :op (insn-name insn)
                        :rkind (fixed-host-kind spec key)
                        :params (append (mapcar #'third regs) (mapcar #'first imms))
                        :okinds (append (mapcar #'first regs) (mapcar (lambda (f) (list :field (third f))) imms))
                        :body (if undefined `(if ,undefined (undefined) ,value) value)
                        :traps nil
                        :insn (insn-name insn)
                        :raw (sublis vars e :test #'equal))
                  (and clobbers (list :clobbers clobbers)))))))

  (defvar *fixed-host-tiles* (make-hash-table :test 'equal) "(ISA width) -> its tiles")

  (defun fixed-host-made (spec isa)
    "-> the tiles of ISA, and what is wrong in SPEC"
    (let ((met nil) (tiles nil))
      (dolist (i (isa-insn-list isa))
        (let* ((*fixed-host-met* nil) (tile (fixed-host-tile spec i)))
          (when tile (push tile tiles) (setq met (union *fixed-host-met* met :test #'eq)))))
      (let ((tiles (nreverse tiles)) (*fixed-host-met* met))
        (values tiles (fixed-host-faults spec isa tiles)))))

  (defun fixed-host-tiles (spec isa &optional (name (symbol-name isa)))
    "the tiles of ISA, by the declaration of NAME"
    (let ((k (list isa (getf spec :width))))
      (or (gethash k *fixed-host-tiles*)
          (multiple-value-bind (tiles faults) (fixed-host-made spec isa)
            (fixed-host-refuse name faults)
            (setf (gethash k *fixed-host-tiles*) tiles)))))

  (defun fixed-host-leaf-p (reg expr)
    "is EXPR the register REG (of FIXED-HOST-REGISTERS) as the guest left it: itself, or its low bits when
     no more of it is read"
    (or (equal expr (second reg))
        (and (consp expr) (eq (car expr) 'wrap) (>= (second expr) (fourth reg)) (equal (third expr) (second reg)))))

  (defun fixed-host-table (spec isa &optional (name (symbol-name isa)))
    "the host table (tile.lisp) of ISA: INSN-HOST's, with an operand kind for each of :registers"
    (let ((regs (fixed-host-registers spec isa)))
      (apply #'insn-host isa
             :tiles (lambda () (fixed-host-tiles spec isa name))
             :leaf-p (lambda (expr kind fields)
                       (let ((r (assoc kind regs)))
                         (if r (fixed-host-leaf-p r expr) (insn-leaf-p expr kind fields))))
             :operand (lambda (kind x)
                        (let ((r (assoc kind regs)))
                          (if r `(wrap ,(fourth r) ,x) (insn-operand-value kind x))))
             :bind-target (lambda (tile var kind sub)
                            (let ((r (assoc kind regs)))
                              (if (and r (not (fixed-host-leaf-p r sub)))
                                  ;; the host's registers and functions in SUB are as wide as they are declared
                                  (let* ((outer *uwidth-leaf*)
                                         (*uwidth-leaf*
                                           (lambda (x)
                                             (or (fourth (find x regs :key #'second :test #'equal))
                                                 (and (consp x) (second (assoc (car x) (getf spec :functions))))
                                                 (and outer (funcall outer x))))))
                                    (funcall (width-bind-target (fourth r)) tile var :i64 sub))
                                  sub)))
             (append (let ((cost (getf spec :cost)) (model (intern (symbol-name isa) :keyword)))
                       (and cost (list :cost (lambda (op kind)
                                               (declare (ignore kind))
                                               (or (funcall cost model op) (error "~S: no :cost of ~S" isa op))))))
                     (and (getf spec :memory) (list :memory (getf spec :memory)))))))

  (defun fixed-host-code (spec plan)
    "PLAN's instructions in the order they run: ((op operand ...) ...), an operand a field's leaf (a guest's
     field or a constant). An operand in a register is the plan before it, which leaves its result there"
    (if (eq (car plan) :leaf)
        nil
        (let ((code nil) (vals nil))
          (loop for k in (fourth plan) for sp in (nthcdr 4 plan)
                do (if (assoc k (getf spec :registers))
                       (let ((c (fixed-host-code spec sp)))
                         (when (and c code)
                           (error "~S: two operands of ~S are made in fixed registers" plan (second plan)))
                         (setq code (append code c)))
                       (push (second sp) vals)))
          (append code (and (getf spec :before) (funcall (getf spec :before) (second plan)))
                  (list (cons (second plan) (nreverse vals)))))))

  (defmacro define-fixed-host (prefix &rest spec)
    "Define and export <PREFIX>-INSN-RESULT, -TILES, -HOST, -PLAN-CODE, -PLACE, -TARGET, -ASSUME and -FIXED-P of
     the ISA that SPEC declares (the header); :isa is what a call without an ISA means, and -TILES and -HOST
     take a width in place of :width"
    (fixed-host-refuse prefix (fixed-host-faults spec))
    (flet ((sym (suffix) (intern (format nil "~A-~A" (symbol-name prefix) suffix) :isel)))
      (let ((var (intern (format nil "*~A-FIXED-HOST*" (symbol-name prefix)) :isel))
            (isa (list 'isa (getf spec :isa))))
        `(eval-when (:compile-toplevel :load-toplevel :execute)
           (export '(,(sym "INSN-RESULT") ,(sym "TILES") ,(sym "HOST") ,(sym "PLAN-CODE") ,(sym "PLACE")
                     ,(sym "TARGET") ,(sym "ASSUME") ,(sym "FIXED-P")))
           (defvar ,var (list ,@(loop for (k v) on spec by #'cddr
                                      append (list k (if (member k '(:cost :before)) v (list 'quote v)))))
             "what DEFINE-FIXED-HOST says of this host")
           (defun ,(sym "INSN-RESULT") (insn) (fixed-host-result ,var insn))
           (defun ,(sym "TILES") (&optional ,isa width)
             (fixed-host-tiles (if width (list* :width width ,var) ,var) isa ',prefix))
           (defun ,(sym "HOST") (&optional ,isa width)
             (fixed-host-table (if width (list* :width width ,var) ,var) isa ',prefix))
           (defun ,(sym "PLAN-CODE") (plan) (fixed-host-code ,var plan))
           (defun ,(sym "PLACE") (key) (fixed-host-kind ,var key))
           (defun ,(sym "TARGET") (key) (fixed-host-target ,var key))
           (defun ,(sym "ASSUME") (insn) (fixed-host-assume ,var insn))
           (defun ,(sym "FIXED-P") (insn field) (fixed-host-fixed-p ,var insn field)))))))
