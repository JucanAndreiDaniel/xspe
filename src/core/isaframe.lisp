;;;; isaframe.lisp - shared CPU ISA frame macros: encoders, emitters, encoding tables, run loops, and model accessors.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded only by the ISAs that use it (src/core/isaframe.cmake); no plan search reads it.
;;;;
;;;;   (define-isa-encoders SPEC
;;;;     :prefix STR            ; encoder name prefix (e.g. "FOO-ENC/"), unless :per-model t
;;;;     :name-fn SYM           ; optional eval-when helper (SYM insn-name) or (SYM model insn-name)
;;;;     :type TYPE             ; field parameter type, default (unsigned-byte 32)
;;;;     :result-type TYPE      ; optional return type wrapper (and field widen cast when 64-bit)
;;;;     :family FAMILY         ; expand over (family-models FAMILY :cpu) instead of explicit ISA(s)
;;;;     :per-model T           ; with :family, emit <MODEL>-ENC/<INSN> per model instead of deduplicating
;;;;     :refuse FORM           ; if non-nil, reject out-of-range fields with FORM instead of masking with LDB
;;;;     :export T              ; export generated encoder symbols from the current package
;;;;     :extra-bits INT)       ; optional fixed bit mask ORed into every encoded word
;;;;
;;;;   (define-isa-emit NAME
;;;;     :width 8|16|32         ; byte width written (1, 2, or 4 bytes)
;;;;     :endian :little|:big   ; byte order (default :little)
;;;;     :array SPEC            ; byte buffer dimension spec (default (16384))
;;;;     :word-type TYPE        ; word parameter type (default (unsigned-byte WIDTH))
;;;;     :refuse FORM)          ; optional refused-word sentinel: write nothing and return POS
;;;;
;;;;   (define-isa-run-loop NAME
;;;;     :state TYPE            ; CPU state struct type (or nil to omit state type declaration)
;;;;     :step FN               ; single-step function (FN cpu)
;;;;     :stop-pc FORM          ; when given, define 3-arg (NAME cpu stop max); else 2-arg (NAME cpu max)
;;;;     :stop-type TYPE        ; STOP parameter type (default (unsigned-byte 32))
;;;;     :mask-stop FORM        ; optional expression on STOP bound to an aligned stop value
;;;;     :stop-guard FORM       ; optional extra predicate required alongside (= stop-pc stop)
;;;;     :max-type TYPE         ; MAX and step counter type (default (unsigned-byte 32))
;;;;     :while FORM            ; continue condition (loop stops when false)
;;;;     :until FORM            ; stop condition (loop stops when true)
;;;;     :count-when FORM       ; if given, increment counter only when FORM holds after each step
;;;;     :return :count|:nil)   ; return step count (default) or nil
;;;;
;;;;   (define-isa-model-accessors FAMILY
;;;;     :prefix PFX            ; prefix for -models, -model-isa, with-*-model (default FAMILY)
;;;;     :sym-prefix SPFX       ; prefix for -sym (default PFX; :none omits -sym)
;;;;     :define-family T       ; emit (define-model-family FAMILY) (default T)
;;;;     :role ROLE             ; optional role filter for (family-models FAMILY ROLE)
;;;;     :with-model T          ; emit (defmacro with-<PFX>-model ((m) &body body) ...) (default T)
;;;;     :prop T                ; emit (<PFX>-model-prop m key &optional default)
;;;;     :has T                 ; emit (<PFX>-model-has m feature)
;;;;     :model-value T)        ; emit (<PFX>-model-value m key)
;;;;
;;;;   (define-isa-encoding-table PREFIX
;;;;     :isa ISA               ; target ISA for :definer (default PREFIX)
;;;;     :fields (SPEC ...)     ; extra keyword fields stored after (name encoding) in each table entry
;;;;     :feature FIELD         ; field name exposed as <PREFIX>-feature and passed as (:feature ...)
;;;;     :accessors ((FN FIELD) ...) ; extra 1-arg entry accessors
;;;;     :enc-macro SYM         ; entry-recording macro name (default DEF<PREFIX>ENC)
;;;;     :definer SYM           ; optional instruction-defining macro (default nil)
;;;;     :doc-name STR)         ; human-readable label for missing-encoding error messages

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(define-isa-encoders
            define-isa-emit
            define-isa-run-loop
            define-isa-model-accessors
            define-isa-encoding-table))

  (defun isaframe-sym (pkg &rest parts)
    (intern (apply #'concatenate 'string (mapcar #'string parts)) pkg))

  (defun isaframe-wide-result-p (arg-type result-type)
    (and result-type
         (consp result-type)
         (eq (first result-type) 'unsigned-byte)
         (>= (second result-type) 64)
         (not (equal arg-type result-type))))

  (defun isaframe-encoder-defun (fn insn arg-type result-type refuse extra-bits)
    (let* ((fields (insn-fields insn))
           (params (mapcar #'first fields))
           (wide-cast (isaframe-wide-result-p arg-type result-type))
           (body
             (if refuse
                 (let ((core-expr
                         (if params
                             `(if (or ,@(mapcar (lambda (f) `(> ,(first f) ,(1- (ash 1 (third f))))) fields))
                                  ,refuse
                                  (logior ,(insn-match insn)
                                          ,@(when extra-bits (list extra-bits))
                                          ,@(mapcar (lambda (f)
                                                      `(ash ,(if wide-cast
                                                                 `(the ,result-type ,(first f))
                                                                 (first f))
                                                            ,(second f)))
                                                    fields)))
                             `(logior ,(insn-match insn) ,@(when extra-bits (list extra-bits))))))
                   (if result-type `(the ,result-type ,core-expr) core-expr))
                 (let ((core-expr
                         `(logior ,(insn-match insn)
                                  ,@(when extra-bits (list extra-bits))
                                  ,@(mapcar (lambda (f)
                                              `(ash (ldb (byte ,(third f) 0) ,(first f)) ,(second f)))
                                            fields))))
                   (if result-type `(the ,result-type ,core-expr) core-expr)))))
      `(defun ,fn ,params
         ,@(when params
             `((declare ,@(mapcar (lambda (f) `(type ,arg-type ,(first f))) fields))))
         ,body))))

(defmacro define-isa-encoders (&optional target &key prefix name-fn (type '(unsigned-byte 32))
                                          result-type family per-model refuse export extra-bits)
  "Define run-time instruction encoders for TARGET (an ISA symbol or list of (ISA &key type prefix))
   or for all CPU models of FAMILY."
  (let* ((pkg *package*)
         (pkg-kw (intern (package-name pkg) :keyword))
         (enc-forms nil)
         (name-def
           (when name-fn
             (if per-model
                 `(eval-when (:compile-toplevel :load-toplevel :execute)
                    (defun ,name-fn (model insn-name)
                      (let ((sym (intern (concatenate 'string (symbol-name model) "-ENC/" (symbol-name insn-name))
                                         ,pkg-kw)))
                        ,@(when export `((export sym ,pkg-kw)))
                        sym)))
                 `(eval-when (:compile-toplevel :load-toplevel :execute)
                    (defun ,name-fn (insn-name)
                      (let ((sym (intern (concatenate 'string ,prefix (symbol-name insn-name)) ,pkg-kw)))
                        ,@(when export `((export sym ,pkg-kw)))
                        sym)))))))
    (labels ((make-fn-sym (pfx insn-name)
               (let ((sym (intern (concatenate 'string pfx (symbol-name insn-name)) pkg)))
                 (when export (export sym pkg))
                 sym)))
      (cond
        ((and family per-model)
         (dolist (m (family-models family :cpu))
           (let ((isa (model-isa-of m (intern (symbol-name m) pkg)))
                 (mpfx (concatenate 'string (symbol-name m) "-ENC/")))
             (dolist (i (isa-insn-list isa))
               (push (isaframe-encoder-defun (make-fn-sym mpfx (insn-name i))
                                             i type result-type refuse extra-bits)
                     enc-forms)))))
        (family
         (let ((done nil))
           (dolist (m (family-models family :cpu))
             (let ((isa (model-isa-of m (intern (symbol-name m) pkg))))
               (dolist (i (isa-insn-list isa))
                 (unless (member (insn-name i) done)
                   (push (insn-name i) done)
                   (push (isaframe-encoder-defun (make-fn-sym prefix (insn-name i))
                                                 i type result-type refuse extra-bits)
                         enc-forms)))))))
        (t
         (let ((specs (if (consp target) target (list (list target :type type :prefix prefix)))))
           (dolist (sp specs)
             (let* ((isa (if (consp sp) (first sp) sp))
                    (plist (if (consp sp) (rest sp) nil))
                    (atype (getf plist :type type))
                    (apfx (getf plist :prefix prefix)))
               (dolist (i (isa-insn-list isa))
                 (push (isaframe-encoder-defun (make-fn-sym apfx (insn-name i))
                                               i atype result-type refuse extra-bits)
                       enc-forms))))))))
    `(progn
       ,@(when name-def (list name-def))
       ,@(nreverse enc-forms))))

(defmacro define-isa-emit (name &key (width 32) (endian :little) (array '(16384)) word-type refuse)
  "Define a static-subset byte-buffer emitter (NAME code pos word) -> pos + bytes."
  (let* ((nbytes (ecase width (8 1) (16 2) (32 4)))
         (wtype (or word-type `(unsigned-byte ,width)))
         (shifts (ecase width
                   (8 '(0))
                   (16 (ecase endian (:little '(0 8)) (:big '(8 0))))
                   (32 (ecase endian (:little '(0 8 16 24)) (:big '(24 16 8 0))))))
         (writes
           `(progn
              (setf ,@(loop for sh in shifts
                            for idx from 0
                            append (list (if (= idx 0) '(aref code pos) `(aref code (+ pos ,idx)))
                                         (if (and (= width 8) (equal wtype '(unsigned-byte 8)))
                                             'word
                                             `(ldb (byte 8 ,sh) word)))))
              (+ pos ,nbytes))))
    `(defun ,name (code pos word)
       (declare (type (simple-array (unsigned-byte 8) ,array) code)
                (type (unsigned-byte 32) pos)
                (type ,wtype word))
       ,(if refuse
            `(if (= word ,refuse) pos ,writes)
            writes))))

(defmacro define-isa-run-loop (name &key state step stop-pc (stop-type '(unsigned-byte 32))
                                    mask-stop stop-guard (max-type '(unsigned-byte 32))
                                    while until count-when (return :count))
  "Define a static-subset CPU run loop (NAME cpu [stop] max) stepping via STEP."
  (let* ((pkg *package*)
         (cpu (intern "CPU" pkg))
         (stop (intern "STOP" pkg))
         (max (gensym "MAX"))
         (n (gensym "N"))
         (st (when mask-stop (gensym "ST")))
         (params (if stop-pc (list cpu stop max) (list cpu max)))
         (pc-cond (when stop-pc
                    (let ((eq-form `(= ,stop-pc ,(or st stop))))
                      (if stop-guard `(and ,eq-form ,stop-guard) eq-form))))
         (stop-clauses (append (when pc-cond (list pc-cond))
                               (when until (list until))
                               (when while (list `(not ,while)))
                               (list `(>= ,n ,max))))
         (inc-form (if count-when
                       `(when ,count-when (setq ,n (+ ,n 1)))
                       `(setq ,n (+ ,n 1))))
         (ret-val (ecase return (:count n) (:nil nil))))
    `(defun ,name ,params
       (declare ,@(when state `((type ,state ,cpu)))
                ,@(when stop-pc `((type ,stop-type ,stop)))
                (type ,max-type ,max))
       (let ((,n 0)
             ,@(when st `((,st ,mask-stop))))
         (declare (type ,max-type ,n)
                  ,@(when st `((type ,stop-type ,st))))
         (loop
           (when (or ,@stop-clauses) (return ,ret-val))
           (,step ,cpu)
           ,inc-form)))))

(defmacro define-isa-model-accessors (family &key prefix sym-prefix (define-family t)
                                             role (with-model t) prop has model-value)
  "Define the standard model-family accessors (<PFX>-models, <PFX>-model-isa, <SPFX>-sym,
   with-<PFX>-model, and optional -model-prop / -model-has / -model-value) in the current package."
  (let* ((pkg *package*)
         (pkg-kw (intern (package-name pkg) :keyword))
         (pfx (or prefix family))
         (spfx (if (eq sym-prefix :none) nil (or sym-prefix pfx)))
         (models-fn (isaframe-sym pkg pfx "-MODELS"))
         (isa-fn (isaframe-sym pkg pfx "-MODEL-ISA"))
         (sym-fn (when spfx (isaframe-sym pkg spfx "-SYM")))
         (with-fn (when with-model (isaframe-sym pkg "WITH-" pfx "-MODEL")))
         (prop-fn (when prop (isaframe-sym pkg pfx "-MODEL-PROP")))
         (has-fn (when has (isaframe-sym pkg pfx "-MODEL-HAS")))
         (val-fn (when model-value (isaframe-sym pkg pfx "-MODEL-VALUE")))
         (fam-call (if role `(family-models ',family ,role) `(family-models ',family))))
    `(progn
       ,@(when define-family `((define-model-family ,family)))
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (defun ,models-fn ()
           (mapcar (lambda (m) (intern (symbol-name m) :keyword)) ,fam-call))
         (defun ,isa-fn (m)
           (model-isa-of m (intern (symbol-name m) ,pkg-kw)))
         ,@(when sym-fn
             `((defun ,sym-fn (m suffix)
                 (intern (concatenate 'string (symbol-name m) "-" (string suffix)) ,pkg-kw))))
         ,@(when prop-fn
             `((defun ,prop-fn (m key &optional (default nil defaultp))
                 (let ((v (getf (find-model m) key :none)))
                   (cond ((not (eq v :none)) v)
                         (defaultp default)
                         (t (error "model ~(~A~) has no ~S" m key)))))))
         ,@(when has-fn
             `((defun ,has-fn (m feature)
                 (and (model-has-all m (list feature)) t))))
         ,@(when val-fn
             `((defun ,val-fn (m key)
                 (model-prop (,isa-fn m) key)))))
       ,@(when with-fn
           `((defmacro ,with-fn ((m) &body body)
               (list* 'with-isa (list (,isa-fn m)) body)))))))

(defmacro define-isa-encoding-table (prefix &key isa fields feature accessors enc-macro definer doc-name)
  "Define a compile-time encoding table (*<PREFIX>-encodings*, <PREFIX>-encoding-entry,
   <PREFIX>-encoding, optional <PREFIX>-feature and extra accessors, <PREFIX>-encodings,
   DEF<PREFIX>ENC, and optional instruction definer macro)."
  (let* ((pkg *package*)
         (target-isa (or isa prefix))
         (var (isaframe-sym pkg "*" prefix "-ENCODINGS*"))
         (entry-fn (isaframe-sym pkg prefix "-ENCODING-ENTRY"))
         (enc-fn (isaframe-sym pkg prefix "-ENCODING"))
         (feat-fn (when feature (isaframe-sym pkg prefix "-FEATURE")))
         (list-fn (isaframe-sym pkg prefix "-ENCODINGS"))
         (rec-macro (or enc-macro (isaframe-sym pkg "DEF" prefix "ENC")))
         (label (or doc-name (symbol-name prefix)))
         (nm (gensym "NAME"))
         (enc (gensym "ENC"))
         (parsed (mapcar (lambda (sp)
                           (if (consp sp)
                               (let ((fname (first sp))
                                     (rest (rest sp)))
                                 (list fname
                                       (getf rest :default nil)
                                       (not (eq (getf rest :default :__none__) :__none__))
                                       (getf rest :quote nil)))
                               (list sp nil nil nil)))
                         fields))
         (key-params (mapcar (lambda (p)
                               (if (third p) (list (first p) (second p)) (first p)))
                             parsed))
         (list-forms (mapcar (lambda (p)
                               (if (fourth p)
                                   `(list 'quote ,(first p))
                                   (first p)))
                             parsed))
         (field-pos (lambda (fname)
                      (let ((idx (position fname parsed :key #'first :test #'same-name-p)))
                        (unless idx (error "define-isa-encoding-table ~S: unknown field ~S" prefix fname))
                        (+ 2 idx)))))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (defvar ,var nil)
         (defun ,entry-fn (name)
           (or (assoc name ,var)
               (error "no ~A encoding ~S" ,label name)))
         (defun ,enc-fn (name)
           (second (,entry-fn name)))
         ,@(when feat-fn
             `((defun ,feat-fn (name)
                 (nth ,(funcall field-pos feature) (,entry-fn name)))))
         ,@(loop for (acc-fn acc-field) in accessors
                 collect `(defun ,acc-fn (name)
                            (nth ,(funcall field-pos acc-field) (,entry-fn name))))
         (defun ,list-fn ()
           (reverse ,var)))
       (defmacro ,rec-macro (,nm ,enc &key ,@key-params)
         (list 'eval-when '(:compile-toplevel :load-toplevel :execute)
               (list 'setq ',var
                     (list 'cons (list 'list (list 'quote ,nm) ,enc ,@list-forms)
                           (list 'remove (list 'quote ,nm) ',var :key '#'first)))
               (list 'quote ,nm)))
       ,@(when definer
           (if feat-fn
               `((defmacro ,definer (name &rest options-and-body)
                   (list* 'definsn ',target-isa name (,enc-fn name)
                          (list :feature (,feat-fn name)) options-and-body)))
               `((defmacro ,definer (name &rest options-and-body)
                   (list* 'definsn ',target-isa name (,enc-fn name) options-and-body))))))))
