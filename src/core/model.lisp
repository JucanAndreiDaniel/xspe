;;;; model.lisp - CPU and GPU models: one mechanism, several models per build, resolved at transpile time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/norm.md, topic 9. What a specification leaves to the implementation,
;;;; or what differs between members of a family, is a model: a name, the
;;;; family (the description it instantiates), the ISA its instructions are
;;;; defined under, features (keywords) and properties (any other key).
;;;;
;;;;   (defmodel cell :family ppc :isa ppu :endian :big
;;;;     :features (:estimate-tables :fctiw-sext :vmx-left-right) :cache-line 128)
;;;;   (defmodel r3000a :family mips :xlen 32 :features (:load-delay :gte))   ; ISA R3000A
;;;;   (defmodel host :family x86 :isa x86 :role :host :features (:sse2 :avx2))
;;;;
;;;; :role is :cpu (the default), :host (the CPU the build is for: which host
;;;; forms exist), :gpu (a GPU device the build drives, whose instructions are
;;;; its commands and register writes: src/isa/voodoo's boards; assisted by the
;;;; build's CPU host, docs/gfx.md "Hybrid GPUs"), :machine (a machine hardware
;;;; revision: cmake/models.cmake's xspe_machine_revisions) or :cost (a cost
;;;; model, cost.lisp, registers itself so). The ISA of a :cpu, :host or :gpu
;;;; model resolves MODEL-CASE and the others to it.
;;;;
;;;; A :machine model family carries hardware revisions of a machine:
;;;;
;;;;   (define-model-family board :role :machine)
;;;;   (defmodel rev-a :family board :role :machine :features (:f0 :f1) :clock 100)
;;;;   (defmodel rev-b :family board :role :machine :features (:f0 :f2) :clock 200)
;;;;
;;;; With one subscribed revision (the default), MODEL-CASE, FEATURE-CASE,
;;;; MODEL-VALUE and MODEL-HAS inside (with-machine-model (board) ...) or via
;;;; MACHINE-MODEL-CASE / :family constant-fold completely at macroexpansion
;;;; time with zero runtime checks. When a build subscribes to multiple
;;;; revisions, only those revisions are compiled in: queries where every
;;;; subscribed revision agrees still constant-fold with zero runtime dispatch,
;;;; while queries where subscribed revisions differ emit a static-subset CASE
;;;; over (MODEL-SELECT-ID family-id), switched at run time by SET-ACTIVE-MODEL
;;;; or SET-ACTIVE-MODEL-INDEX (all fixed-width u8, no conses or symbols).
;;;; Every model file loaded is a model of the build: the MIPS models
;;;; coexist, each its own ISA; PowerPC's build loads one, under the ISA PPU.
;;;; :isa may list several ISAs that share one state and one model (AArch32's
;;;; A32, T32 and T16: (defmodel a9 :family a32 :isa (a32 t32 t16) ...)).
;;;;
;;;; A build's models of a family (cmake/models.cmake: XSPE_<FAMILY>_MODELS, the
;;;; models' files in the list's order). A family that says so,
;;;;
;;;;   (define-model-family a32)         before its model files load
;;;;
;;;; has its description expanded once per model of the build: its definer
;;;; defines each instruction under every model's ISA, and it gives each model
;;;; its executors and step (WITH-FAMILY-MODELS). A model whose file names an
;;;; ISA that an earlier model of the family holds gets that ISA as
;;;; <ISA>-<MODEL> (AArch32's arm946e then arm7tdmi: A32, T32, T16 the first's,
;;;; A32-ARM7TDMI, T32-ARM7TDMI, T16-ARM7TDMI the second's), so the list's
;;;; order decides the names: the first model listed keeps the ISAs' names. A
;;;; family whose models each name their own ISA (MIPS's R3000A, R5900 ...)
;;;; renames nothing.
;;;;
;;;;   (family-models family)        the build's models of FAMILY, in load order
;;;;   (model-isa-of model isa)      the ISA MODEL has for the ISA its file names
;;;;   (with-family-models (m family) form...)
;;;;                                 FORMS evaluated when it expands, once per
;;;;                                 model of FAMILY with M its name, each
;;;;                                 giving a form: their PROGN
;;;;
;;;; In a body, with the ISA in scope (isa.lisp, WITH-ISA), these are
;;;; resolved for the ISA's model when they expand:
;;;;
;;;;   (model-case (:cell form...) ((:gekko :broadway) form...) (t form...))
;;;;   (feature-case (:mmi form...) (t form...))
;;;;   (model-value :xlen)         a property, a constant
;;;;   (model-has :load-delay)     t or nil, a constant
;;;;   (with-model (isa) body...)  BODY with ISA (so its model) in scope
;;;;
;;;; and (definsn isa name enc (:feature :zbb ...) ...) defines the
;;;; instruction only when the ISA's model has every feature listed.
;;;;
;;;; The build itself is a model too (docs/design.md, "Build switches"):
;;;; cmake/switch.cmake writes <build>/gen/build.lisp,
;;;;
;;;;   (defmodel build :family build :role :build :machine :ps1 :mode :hle
;;;;     :features (:hle :interp :mips-bus))
;;;;
;;;; whose features are the build's switches that are on. Anywhere, with no
;;;; ISA in scope, these are resolved when they expand:
;;;;
;;;;   (build-case (:hle form...) (t form...))
;;;;   (build-has :hle)            t or nil, a constant
;;;;   (build-value :mode :hle)    a property (:machine, :mode), else the default
;;;;
;;;; Without a build model (a test that loads core and one area) every
;;;; switch is off and build-value gives its default.

(in-package :core)

(defconstant +model-select-max+ 32
  "Maximum number of runtime-selectable model families in *MODEL-SELECT*.")

(declaim (type (simple-array u8 (32)) *model-select*))
(defvar *model-select* (make-array 32 :element-type 'u8 :initial-element 0)
  "Active model index per model family (0 = first subscribed model in load order).")

(defun model-select-id (family-id)
  "Active model index (u8) for FAMILY-ID in *MODEL-SELECT*."
  (declare (type u8 family-id))
  (aref *model-select* family-id))

(defun set-model-select-id (family-id model-idx)
  "Set active model index MODEL-IDX (u8) for FAMILY-ID in *MODEL-SELECT*."
  (declare (type u8 family-id model-idx))
  (setf (aref *model-select* family-id) model-idx)
  model-idx)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *models* nil "every model loaded, ((name . plist) ...), the last defined first")
  (defvar *models-by-name* (make-hash-table :test 'equal) "symbol-name -> model plist")
  (defvar *isa-models* (make-hash-table :test 'eq) "an ISA -> its CPU model's name")
  (defvar *model-families* nil "the families declared via DEFINE-MODEL-FAMILY")
  (defvar *model-family-roles* (make-hash-table :test 'equal) "family symbol-name -> role (:cpu or :machine)")
  (defvar *model-family-ids* (make-hash-table :test 'equal) "family symbol-name -> u8 slot in *MODEL-SELECT*")
  (defvar *model-family-count* 0 "number of model families assigned a slot in *MODEL-SELECT*")
  (defvar *machine-model-context* nil
    "machine model family in scope outside WITH-MACHINE-MODEL (what %MACHINE-MODEL expands to)")

  (defun model-family-p (family)
    (member family *model-families* :test #'same-name-p))

  (defun model-family-key (family)
    (unless (and family (symbolp family))
      (error "model family must be a symbol, got ~S" family))
    (symbol-name family))

  (defun model-family-id (family)
    "Compile-time u8 slot index of FAMILY in *MODEL-SELECT* (assigning one if new)."
    (let* ((k (model-family-key family))
           (id (gethash k *model-family-ids*)))
      (or id
          (progn
            (when (>= *model-family-count* +model-select-max+)
              (error "too many model families for *MODEL-SELECT* (max ~D)" +model-select-max+))
            (let ((next *model-family-count*))
              (incf *model-family-count*)
              (setf (gethash k *model-family-ids*) next)
              next)))))

  (defun model-family-role (family)
    "Declared role of FAMILY (:cpu or :machine), or :cpu if undeclared."
    (gethash (model-family-key family) *model-family-roles* :cpu))

  (defun register-model-family (family &optional (role :cpu))
    (let ((k (model-family-key family)))
      (unless (model-family-p family) (push family *model-families*))
      (setf (gethash k *model-family-roles*) role)
      (when (eq role :machine)
        (model-family-id family))
      family))

  (defun own-isa (isa name family)
    "ISA for model NAME of FAMILY: ISA, or <ISA>-<NAME> when an earlier model of the family holds ISA"
    (let ((holder (gethash isa *isa-models*)))
      (if (and holder (not (same-name-p holder name)) (model-family-p family)
               (same-name-p (getf (find-model holder nil) :family) family))
          (intern (format nil "~A-~A" (symbol-name isa) (symbol-name name)) (symbol-package isa))
          isa)))

  (defun register-model (name props)
    (let ((props (copy-list props)))
      (unless (getf props :isa) (setf (getf props :isa) name))
      (unless (getf props :role) (setf (getf props :role) :cpu))
      (when (eq (getf props :role) :machine)
        (let ((fam (getf props :family)))
          (when fam (register-model-family fam :machine))))
      (when (and (member (getf props :role) '(:cpu :host :gpu)) (model-family-p (getf props :family)))
        (let ((isas (getf props :isa)))
          (setf (getf props :file-isa) isas
                (getf props :isa) (if (listp isas)
                                      (mapcar (lambda (i) (own-isa i name (getf props :family))) isas)
                                      (own-isa isas name (getf props :family))))))
      (setq *models* (cons (cons name props)
                           (remove name *models* :key #'car :test #'same-name-p)))
      (setf (gethash (symbol-name name) *models-by-name*) props)
      (when (member (getf props :role) '(:cpu :host :gpu))
        (let ((isas (getf props :isa)))
          (dolist (isa (if (listp isas) isas (list isas)))
            (setf (gethash isa *isa-models*) name))))
      name))

  (defun find-model (name &optional (errorp t))
    "the plist of model NAME (any package or a keyword)"
    (or (and (symbolp name) (gethash (symbol-name name) *models-by-name*))
        (and errorp (error "no model ~S is loaded (DEFMODEL)" name))))

  (defun isa-model (isa &optional (errorp t))
    "the name of ISA's model"
    (or (gethash isa *isa-models*)
        (and errorp (error "the ISA ~S has no model (DEFMODEL ... :isa ~(~A~))" isa isa))))

  (defun model-prop (model key)
    "MODEL's property KEY. Optional cost hints default to zero (unknown or disabled).
     Capacities and lines are bytes, ways count associativity, decoded cache and loop
     buffer count native entries. Latencies and penalties are cycles. Alignment applies
     when a branch crosses or ends on a window boundary (bytes)."
    (let* ((props (find-model model))
           (v (getf props key :none)))
      (if (eq v :none)
          (case key
            ((:l1i-line :l1d-line :dcache-line-bytes)
             (if (eq key :dcache-line-bytes)
                 (getf props :l1d-line (getf props :cache-line 0))
                 (getf props :cache-line 0)))
            (:icache-bytes (getf props :l1i-size 0))
            (:uop-cache-uops (getf props :uop-cache-size 0))
            (:page-bytes 4096)
            (:hot-section-name ".stext")
            (:pipe-width (getf props :dispatch 0))
            (:pipe-queue (getf props :sched 0))
            ((:ports :port-caps :port-classes :macro-fusion :branch) nil)
            ((:l1i-size :l1d-size :l1i-ways :l1d-ways :load-use-latency
              :uop-cache-size :loop-buffer-size :mispredict :taken-branch-penalty
              :branch-align-window :branch-align-penalty :vector-regs :gpr-regs) 0)
            (t (error "the model ~(~A~) has no ~S" model key)))
          v)))

  (defun model-features (model) (getf (find-model model) :features))

  (defun model-has-all (model features)
    "does MODEL have every feature of FEATURES? (a :features of :all has all)"
    (let ((fs (model-features model)))
      (or (eq fs :all) (every (lambda (f) (member f fs)) features))))

  (defun family-models (family &optional role)
    "the names of FAMILY's models (of ROLE), in load order"
    (loop for (name . props) in (reverse *models*)
          when (and (same-name-p (getf props :family) family)
                    (or (null role) (eq (getf props :role) role)))
            collect name))

  (defun subscribed-family-models (family)
    "Subscribed models of FAMILY in load order (restricted to :machine role for :machine families)."
    (if (eq (model-family-role family) :machine)
        (or (family-models family :machine) (family-models family))
        (family-models family)))

  (defun family-multiplexed-p (family)
    "True when FAMILY has more than one subscribed model in this build."
    (> (length (subscribed-family-models family)) 1))

  (defun family-model-index (family model-name &optional (errorp t))
    "0-based load-order index of MODEL-NAME among FAMILY's subscribed models."
    (let* ((ms (subscribed-family-models family))
           (pos (position model-name ms :test #'same-name-p)))
      (or pos
          (and errorp
               (error "model ~S is not subscribed in family ~S (subscribed: ~{~A~^ ~})"
                      model-name family ms)))))

  (defun model-clause (clauses test)
    (find-if (lambda (c)
               (let ((k (car c)))
                 (or (eq k t) (and (keywordp k) (funcall test k))
                     (and (consp k) (some test k)))))
             clauses))

  (defun env-model (env form)
    (isa-model (isa-in-scope env form)))

  (defun machine-model-in-scope (env)
    "The machine model family in scope in macro environment ENV (WITH-MACHINE-MODEL), or nil."
    (let ((x (macroexpand-1 '(%machine-model) env)))
      (and (consp x) (eq (car x) 'quote) (second x))))

  (defun resolve-model-scope (env form)
    "Resolve active model scope for FORM in ENV -> (values family models).
     Inside WITH-MACHINE-MODEL, returns (values family subscribed-models);
     otherwise returns (values nil (list (isa-model (isa-in-scope env form))))."
    (let ((fam (machine-model-in-scope env)))
      (if fam
          (let ((ms (subscribed-family-models fam)))
            (unless ms
              (error "~S: model family ~S has no subscribed models (DEFMODEL ... :family ~(~A~))"
                     form fam fam))
            (values fam ms))
          (values nil (list (env-model env form))))))

  (defun resolve-model-target (family env form)
    "Resolve target (values family models) for FORM: explicit FAMILY if given,
     else WITH-MACHINE-MODEL in ENV, else ISA-IN-SCOPE in ENV."
    (if family
        (let ((ms (subscribed-family-models family)))
          (unless ms
            (error "~S: model family ~S has no subscribed models (DEFMODEL ... :family ~(~A~))"
                   form family family))
          (values family ms))
        (resolve-model-scope env form)))

  (defun emit-model-dispatch (family models per-model-outcomes body-fn &key (test #'equal))
    "Emit zero-cost folded form or static-subset runtime CASE for MODELS of FAMILY.
     When only one model is subscribed, or every subscribed model produces the same
     outcome under TEST, returns (funcall BODY-FN outcome) directly with ZERO runtime
     selector checks. Otherwise emits a static-subset CASE on (MODEL-SELECT-ID id),
     grouping model indices that share an outcome so each distinct branch is emitted once."
    (declare (ignore models))
    (let ((groups nil)
          (idx 0))
      (dolist (out per-model-outcomes)
        (let ((g (assoc out groups :test test)))
          (if g
              (setf (cdr g) (append (cdr g) (list idx)))
              (setq groups (append groups (list (list out idx))))))
        (incf idx))
      (if (null (cdr groups))
          (funcall body-fn (car (first groups)))
          `(case (model-select-id ,(model-family-id family))
             ,@(mapcar (lambda (g) `(,(cdr g) ,(funcall body-fn (car g)))) (butlast groups))
             (otherwise ,(funcall body-fn (car (car (last groups)))))))))

  (defun quote-model-value (v)
    (if (or (consp v) (and (symbolp v) (not (keywordp v)) v (not (eq v t)))) `',v v))

  (defun expand-model-case (family models clauses)
    (emit-model-dispatch
     family models
     (mapcar (lambda (m)
               (let ((c (model-clause clauses (lambda (k) (same-name-p k m)))))
                 (and c `(progn ,@(cdr c)))))
             models)
     #'identity))

  (defun expand-feature-case (family models clauses)
    (emit-model-dispatch
     family models
     (mapcar (lambda (m)
               (let* ((fs (model-features m))
                      (c (model-clause clauses (lambda (k) (or (eq fs :all) (member k fs))))))
                 (and c `(progn ,@(cdr c)))))
             models)
     #'identity))

  (defun expand-model-value (family models key)
    (emit-model-dispatch
     family models
     (mapcar (lambda (m) (model-prop m key)) models)
     #'quote-model-value))

  (defun expand-model-has (family models feature)
    (emit-model-dispatch
     family models
     (mapcar (lambda (m) (and (model-has-all m (list feature)) t)) models)
     #'identity))

  (defun model-isa-of (model isa)
    "the ISA MODEL has for ISA, the one its file names (its own when an earlier model of its family holds it)"
    (let* ((p (find-model model)) (file (getf p :file-isa (getf p :isa))) (own (getf p :isa)))
      (cond ((and (listp file) (member isa file)) (nth (position isa file) own))
            ((eq isa file) own)
            (t (error "the model ~(~A~) names no ISA ~S (~S)" model isa file))))))

(defmacro define-model-family (family &key (role :cpu))
  "Declare model FAMILY of ROLE (:cpu, the default, or :machine).
   A :cpu family's description expands once per model of the build; a :machine
   family carries machine hardware revisions with zero-cost default (1 revision)
   and opt-in runtime multiplexing (>1 revisions)."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-model-family ',family ,role)
     ',family))

(defmacro with-family-models ((var family) &body forms)
  "FORMS evaluated when this expands, once per model of FAMILY in load order with VAR its name; each value a
   form, the expansion their PROGN. A cost model (REGISTER-COST-MODEL) is of its host's family with no ISA, and is none
   of them"
  `(macrolet ((%each-model ()
                (cons 'progn (mapcar (lambda (,var) (progn ,@forms))
                                     (remove :cost (family-models ',family)
                                             :key (lambda (m) (getf (find-model m) :role)))))))
     (%each-model)))

(defmacro defmodel (name &rest props)
  "define model NAME with PROPS (:family :isa :role :doc :features, any other
   property); see the header"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-model ',name ',props)
     ',name))

(defmacro %machine-model ()
  "the machine model family in scope (a quoted symbol, or nil): WITH-MACHINE-MODEL binds it locally"
  `',*machine-model-context*)

(defmacro with-machine-model ((family) &body body)
  "BODY with machine model FAMILY in scope for MODEL-CASE, FEATURE-CASE, MODEL-VALUE and MODEL-HAS"
  `(macrolet ((%machine-model () '',family)) ,@body))

(defmacro with-model ((isa) &body body)
  `(macrolet ((%isa () '',isa)
              (%machine-model () ''nil))
     ,@body))

(defmacro model-case (&rest clauses &environment env)
  (let ((family nil))
    (when (and (consp clauses) (eq (car clauses) :family))
      (setq family (second clauses)
            clauses (cddr clauses)))
    (multiple-value-bind (fam models) (resolve-model-target family env '(model-case))
      (expand-model-case fam models clauses))))

(defmacro feature-case (&rest clauses &environment env)
  (let ((family nil))
    (when (and (consp clauses) (eq (car clauses) :family))
      (setq family (second clauses)
            clauses (cddr clauses)))
    (multiple-value-bind (fam models) (resolve-model-target family env '(feature-case))
      (expand-feature-case fam models clauses))))

(defmacro model-value (key &key family &environment env)
  (multiple-value-bind (fam models) (resolve-model-target family env `(model-value ,key))
    (expand-model-value fam models key)))

(defmacro model-has (feature &key family &environment env)
  (multiple-value-bind (fam models) (resolve-model-target family env `(model-has ,feature))
    (expand-model-has fam models feature)))

(defmacro machine-model-case (family &rest clauses)
  (multiple-value-bind (fam models) (resolve-model-target family nil `(machine-model-case ,family))
    (expand-model-case fam models clauses)))

(defmacro machine-feature-case (family &rest clauses)
  (multiple-value-bind (fam models) (resolve-model-target family nil `(machine-feature-case ,family))
    (expand-feature-case fam models clauses)))

(defmacro machine-model-value (family key)
  (multiple-value-bind (fam models) (resolve-model-target family nil `(machine-model-value ,family ,key))
    (expand-model-value fam models key)))

(defmacro machine-model-has (family feature)
  (multiple-value-bind (fam models) (resolve-model-target family nil `(machine-model-has ,family ,feature))
    (expand-model-has fam models feature)))

(defmacro model-multiplexed-p (family)
  "Compile-time constant T when FAMILY has more than one subscribed model, else NIL."
  (and (family-multiplexed-p family) t))

(defmacro model-active-index (family)
  "Active model index (u8) of FAMILY: constant 0 when <= 1 model is subscribed,
   else (MODEL-SELECT-ID family-id)."
  (if (family-multiplexed-p family)
      `(model-select-id ,(model-family-id family))
      0))

(defmacro active-model-id (family)
  "Active model index (u8) of FAMILY: constant 0 when <= 1 model is subscribed,
   else (MODEL-SELECT-ID family-id)."
  (if (family-multiplexed-p family)
      `(model-select-id ,(model-family-id family))
      0))

(defmacro model-id (family model-name)
  "Compile-time u8 load-order index of subscribed MODEL-NAME in FAMILY."
  (family-model-index family model-name t))

(defmacro set-active-model (family model-name)
  "Select MODEL-NAME as active model of FAMILY at run time (u8 index).
   Constant-folds to 0 with zero runtime write when <= 1 model is subscribed;
   refuses at transpile time if MODEL-NAME is not subscribed in FAMILY."
  (let ((idx (family-model-index family model-name t)))
    (if (family-multiplexed-p family)
        `(set-model-select-id ,(model-family-id family) ,idx)
        0)))

(defmacro set-active-model-index (family idx-form)
  "Select active model of FAMILY from a runtime u8 index IDX-FORM.
   Clamps out-of-range indices to 0 and reports the given and used values.
   Constant-folds to 0 with no runtime code when <= 1 model is subscribed and IDX-FORM is 0."
  (let ((n (length (subscribed-family-models family))))
    (cond
      ((> n 1)
       (let ((v (gensym "IDX")))
         `(let ((,v ,idx-form))
            (declare (type u8 ,v))
            (if (< ,v ,n)
                (set-model-select-id ,(model-family-id family) ,v)
                (progn
                  (host-write-string ,(format nil "model: ~(~A~) index " family))
                  (host-write-udec ,v)
                  (host-write-string ,(format nil " out of range (0..~D), using 0" (1- n)))
                  (host-newline)
                  (set-model-select-id ,(model-family-id family) 0))))))
      ((eql idx-form 0)
       0)
      (t
       (let ((v (gensym "IDX")))
         `(let ((,v ,idx-form))
            (declare (type u8 ,v))
            (when (/= ,v 0)
              (host-write-string ,(format nil "model: ~(~A~) index " family))
              (host-write-udec ,v)
              (host-write-string " out of range (0..0), using 0")
              (host-newline))
            0))))))

;; ---- the build (cmake/switch.cmake, <build>/gen/build.lisp) ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun build-features ()
    "the build's switches that are on (keywords); nil without a build model"
    (getf (find-model 'build nil) :features))

  (defun host-setting-active-p (when)
    "T when WHEN matches the current build model (defmodel build).
     WHEN is NIL (always active), a feature keyword, (:any s...), (:all s...), (:not s),
     (:machine m...), (:platform p...), or (:os o...)."
    (cond ((null when) t)
          ((keywordp when) (and (member when (build-features)) t))
          ((consp when)
           (ecase (first when)
             (:any (some #'host-setting-active-p (rest when)))
             (:all (every #'host-setting-active-p (rest when)))
             (:not (not (host-setting-active-p (second when))))
             (:machine (and (member (getf (find-model 'build nil) :machine) (rest when)) t))
             (:platform (and (member (getf (find-model 'build nil) :platform :unix) (rest when)) t))
             (:os (and (member (getf (find-model 'build nil) :os :unix) (rest when)) t))))
          (t (error "define-host-setting: bad :when spec ~S" when))))

  (defun active-host-settings ()
    "Active platform settings declared via DEFINE-HOST-SETTING as cli.lisp (:setting OPTION NAME META WHAT) forms."
    (loop for (name meta what when option) in *host-settings*
          when (host-setting-active-p when)
            collect (list :setting option name meta what))))

(defmacro build-case (&rest clauses)
  (let* ((fs (build-features))
         (c (model-clause clauses (lambda (k) (member k fs)))))
    (and c `(progn ,@(cdr c)))))

(defmacro build-has (switch)
  (and (member switch (build-features)) t))

(defmacro build-value (key &optional default)
  (let ((v (getf (find-model 'build nil) key default)))
    (if (or (consp v) (and (symbolp v) (not (keywordp v)) v (not (eq v t)))) `',v v)))
;; ---- the build's models of its host (cmake/buildmodel.cmake, <build>/gen/buildmodel.lisp) ----
;;
;;   (defmodel host-facts :role :facts :build-model "portable" :cpu :x86-64-v2 :gpu :dynamic :window :dynamic)
;;
;; One value per family of host facts (docs/build-models.md): :native (probed at configure time and
;; baked), a baseline's keyword (baked, no probe), or :dynamic (only the floor baked; the run checks
;; the rest). Resolved when they expand, as BUILD-CASE is:
;;
;;   (host-model :gpu)                     :native, :dynamic or the baseline, a constant
;;   (host-dynamic-p :gpu)                 t when the family is dynamic, a constant
;;   (host-model-case :gpu (:dynamic form...) (t form...))
;;
;; Without the file (a test that loads core and one area) every family is :native.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun host-model-of (family)
    "FAMILY's value (:cpu, :gpu, :window): :native, :dynamic or a baseline's keyword"
    (unless (member family '(:cpu :gpu :window))
      (error "no host fact family ~S (:cpu, :gpu or :window; cmake/buildmodel.cmake)" family))
    (getf (find-model 'host-facts nil) family :native)))

(defmacro host-model (family)
  (host-model-of family))

(defmacro host-dynamic-p (family)
  (eq (host-model-of family) :dynamic))

(defmacro host-model-case (family &rest clauses)
  (let* ((v (host-model-of family))
         (c (model-clause clauses (lambda (k) (eq k v)))))
    (and c `(progn ,@(cdr c)))))
