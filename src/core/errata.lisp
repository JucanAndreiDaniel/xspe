;;;; errata.lisp - a chip's known faults, quirks and bans as rows of its model: source, consequence, refusal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One declarative form shared by CPU and GPU models (docs/errata.md):
;;;;
;;;;   (deferrata NAME
;;;;     :models (MODEL ...)          ; or :model MODEL: the models the row holds for
;;;;     :steppings :all              ; or a string / list of strings (default :all)
;;;;     :revisions :all              ; or a string / list of strings (default :all)
;;;;     :driver nil                  ; kernel or user driver name(s), string or list
;;;;     :firmware nil                ; firmware / microcode version(s), string or list
;;;;     :kernel nil                  ; kernel version(s), string or list
;;;;     :blame :chip                 ; :chip :driver :firmware :ours :unknown :untried
;;;;     :issue nil                   ; required when :blame is :ours (integer or string)
;;;;     :worst :slow                 ; :slow :wrong-result :lost-channel :hung-card :hung-desktop :unknown
;;;;     :what "..."                  ; what happens on the affected chip/driver
;;;;     :source (...)                ; provenance:
;;;;                                  ;   (:doc "citation")
;;;;                                  ;   (:driver "citation")
;;;;                                  ;   (:run :date "YYYY-MM-DD" :card "..." [:program "..."] [:kernel-msg "..."])
;;;;                                  ;   (:both (:doc "...") (:run ...))
;;;;                                  ;   (:none "reason")   ; only when :blame is :untried
;;;;     :test nil                    ; name of the test or probe that shows it
;;;;     :needs-card nil              ; t when running :test requires the real hardware
;;;;     :lifts nil                   ; (:run "..." :card "..." [:issue N]); required for :refuse, :ours, :untried
;;;;     :effect (...))               ; what follows from the row:
;;;;                                  ;   (:refuse :scope KEY :reason "...")
;;;;                                  ;   (:price :key KEY :cost N [:unit U] [:baseline B])
;;;;                                  ;   (:substitute :from KEY :to KEY [:note "..."])
;;;;                                  ;   (:wait :kind KEY :cycles N [:note "..."])
;;;;                                  ;   (:flush :kind KEY [:note "..."])
;;;;
;;;; Start-up refusals (WHEN-ERRATUM-REFUSED, ERRATUM-REFUSAL-TEXT), search/cost prices (ERRATUM-PRICE,
;;;; MODEL-PRICE-WITH-ERRATA), instruction/path substitutions (ERRATUM-SUBSTITUTE-P), waits/flushes, and the
;;;; documentation table (ERRATA-MARKDOWN-TABLE) are derived from these rows so no code names a fault by itself.
;;;;
;;;; This file is no plan search's: models and presenters that declare or read rows load XSPE_CORE_ERRATA
;;;; (src/files.cmake).

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(deferrata register-erratum *errata* all-errata find-erratum model-errata
            erratum-p erratum-name erratum-models erratum-steppings erratum-revisions
            erratum-driver erratum-firmware erratum-kernel erratum-blame erratum-issue
            erratum-worst erratum-what erratum-source erratum-test erratum-needs-card
            erratum-lifts erratum-effect
            erratum-safe-interactive-p
            erratum-refusal-row erratum-refusal-text when-erratum-refused
            erratum-price erratum-price-baseline model-price-with-errata
            erratum-substitute-p erratum-wait-cycles erratum-flush-p
            errata-markdown-table))

  (defparameter *errata-blames*
    '(:chip :driver :firmware :ours :unknown :untried)
    "the closed set of :blame values for DEFERRATA")

  (defparameter *errata-worsts*
    '(:slow :wrong-result :lost-channel :hung-card :hung-desktop :unknown)
    "the closed set of :worst severity values for DEFERRATA")

  (defparameter *errata-keys*
    '(:model :models :steppings :revisions :driver :firmware :kernel
      :blame :issue :worst :what :source :test :needs-card :lifts :effect)
    "the closed set of keyword attributes accepted by DEFERRATA")

  (defstruct (erratum (:conc-name erratum-))
    name models steppings revisions driver firmware kernel
    blame issue worst what source test needs-card lifts effect)

  (defvar *errata* nil "every registered erratum row, in load order (reverse of push)")

  (defun errata-nonempty-string-p (x)
    (and (stringp x) (> (length x) 0)))

  (defun errata-string-or-list-p (x &optional allow-all)
    (or (null x)
        (and allow-all (eq x :all))
        (errata-nonempty-string-p x)
        (and (consp x) (every #'errata-nonempty-string-p x))))

  (defun errata-plist-p (x)
    (and (listp x) (evenp (length x))
         (loop for (k v) on x by #'cddr always (keywordp k))))

  (defun errata-check-keys (who plist allowed)
    (unless (errata-plist-p plist)
      (error "deferrata ~A: ~A must be a keyword plist, got ~S" who who plist))
    (loop for (k v) on plist by #'cddr do
      (unless (member k allowed)
        (error "deferrata ~A: unknown key ~S (allowed: ~S)" who k allowed))))

  (defun errata-check-run-source (name args)
    (unless (errata-plist-p args)
      (error "deferrata ~A: (:run ...) source takes keyword pairs, got ~S" name args))
    (loop for (k v) on args by #'cddr do
      (unless (member k '(:date :card :program :kernel-msg))
        (error "deferrata ~A: (:run ...) source has no key ~S" name k)))
    (unless (errata-nonempty-string-p (getf args :date))
      (error "deferrata ~A: (:run ...) source needs a non-empty :date string" name))
    (unless (errata-nonempty-string-p (getf args :card))
      (error "deferrata ~A: (:run ...) source needs a non-empty :card string" name))
    (when (and (getf args :program) (not (errata-nonempty-string-p (getf args :program))))
      (error "deferrata ~A: (:run ...) :program must be a non-empty string" name))
    (when (and (getf args :kernel-msg) (not (errata-nonempty-string-p (getf args :kernel-msg))))
      (error "deferrata ~A: (:run ...) :kernel-msg must be a non-empty string" name)))

  (defun errata-check-source (name source blame)
    (unless (and (consp source) (keywordp (first source)))
      (error "deferrata ~A: :source must be (:doc ...), (:driver ...), (:run ...), (:both ...), or (:none ...)" name))
    (case (first source)
      ((:doc :driver)
       (unless (and (= (length source) 2) (errata-nonempty-string-p (second source)))
         (error "deferrata ~A: ~S source needs one non-empty citation string" name (first source))))
      (:run
       (errata-check-run-source name (rest source)))
      (:both
       (unless (= (length source) 3)
         (error "deferrata ~A: (:both ...) source takes a (:doc ...) and a (:run ...)" name))
       (let ((a (second source)) (b (third source)))
         (unless (and (consp a) (member (first a) '(:doc :driver)))
           (error "deferrata ~A: (:both ...) first part must be (:doc ...) or (:driver ...)" name))
         (unless (and (consp b) (eq (first b) :run))
           (error "deferrata ~A: (:both ...) second part must be (:run ...)" name))
         (errata-check-source name a blame)
         (errata-check-run-source name (rest b))))
      (:none
       (unless (eq blame :untried)
         (error "deferrata ~A: (:none ...) source is only allowed when :blame is :untried" name))
       (unless (and (= (length source) 2) (errata-nonempty-string-p (second source)))
         (error "deferrata ~A: (:none ...) source needs a non-empty reason string" name)))
      (t
       (error "deferrata ~A: unknown :source kind ~S" name (first source)))))

  (defun errata-check-lifts (name lifts)
    (unless (and (consp lifts) (errata-plist-p lifts))
      (error "deferrata ~A: :lifts must be a keyword plist (:run ... :card ... [:issue ...])" name))
    (loop for (k v) on lifts by #'cddr do
      (unless (member k '(:run :card :issue))
        (error "deferrata ~A: :lifts has no key ~S" name k)))
    (unless (errata-nonempty-string-p (getf lifts :run))
      (error "deferrata ~A: :lifts needs a non-empty :run string" name))
    (unless (errata-nonempty-string-p (getf lifts :card))
      (error "deferrata ~A: :lifts needs a non-empty :card string" name))
    (let ((iss (getf lifts :issue)))
      (when (and iss (not (or (and (integerp iss) (> iss 0)) (errata-nonempty-string-p iss))))
        (error "deferrata ~A: :lifts :issue must be a positive integer or non-empty string" name))))

  (defun errata-check-effect (name effect)
    (unless (and (consp effect) (keywordp (first effect)) (errata-plist-p (rest effect)))
      (error "deferrata ~A: :effect must be (:refuse ...), (:price ...), (:substitute ...), (:wait ...), or (:flush ...)" name))
    (let ((kind (first effect)) (args (rest effect)))
      (case kind
        (:refuse
         (loop for (k v) on args by #'cddr do
           (unless (member k '(:scope :reason))
             (error "deferrata ~A: :refuse effect has no key ~S" name k)))
         (unless (keywordp (getf args :scope))
           (error "deferrata ~A: :refuse effect needs a keyword :scope" name))
         (unless (errata-nonempty-string-p (getf args :reason))
           (error "deferrata ~A: :refuse effect needs a non-empty :reason string" name)))
        (:price
         (loop for (k v) on args by #'cddr do
           (unless (member k '(:key :cost :unit :baseline))
             (error "deferrata ~A: :price effect has no key ~S" name k)))
         (unless (keywordp (getf args :key))
           (error "deferrata ~A: :price effect needs a keyword :key" name))
         (unless (and (numberp (getf args :cost)) (>= (getf args :cost) 0))
           (error "deferrata ~A: :price effect needs a non-negative number :cost" name))
         (when (and (getf args :unit) (not (keywordp (getf args :unit))))
           (error "deferrata ~A: :price effect :unit must be a keyword" name))
         (when (and (getf args :baseline) (not (and (numberp (getf args :baseline)) (>= (getf args :baseline) 0))))
           (error "deferrata ~A: :price effect :baseline must be a non-negative number" name)))
        (:substitute
         (loop for (k v) on args by #'cddr do
           (unless (member k '(:from :to :note))
             (error "deferrata ~A: :substitute effect has no key ~S" name k)))
         (unless (keywordp (getf args :from))
           (error "deferrata ~A: :substitute effect needs a keyword :from" name))
         (unless (keywordp (getf args :to))
           (error "deferrata ~A: :substitute effect needs a keyword :to" name))
         (when (and (getf args :note) (not (errata-nonempty-string-p (getf args :note))))
           (error "deferrata ~A: :substitute effect :note must be a non-empty string" name)))
        (:wait
         (loop for (k v) on args by #'cddr do
           (unless (member k '(:kind :cycles :note))
             (error "deferrata ~A: :wait effect has no key ~S" name k)))
         (unless (keywordp (getf args :kind))
           (error "deferrata ~A: :wait effect needs a keyword :kind" name))
         (unless (and (integerp (getf args :cycles)) (>= (getf args :cycles) 0))
           (error "deferrata ~A: :wait effect needs a non-negative integer :cycles" name))
         (when (and (getf args :note) (not (errata-nonempty-string-p (getf args :note))))
           (error "deferrata ~A: :wait effect :note must be a non-empty string" name)))
        (:flush
         (loop for (k v) on args by #'cddr do
           (unless (member k '(:kind :note))
             (error "deferrata ~A: :flush effect has no key ~S" name k)))
         (unless (keywordp (getf args :kind))
           (error "deferrata ~A: :flush effect needs a keyword :kind" name))
         (when (and (getf args :note) (not (errata-nonempty-string-p (getf args :note))))
           (error "deferrata ~A: :flush effect :note must be a non-empty string" name)))
        (t
         (error "deferrata ~A: unknown :effect kind ~S" name kind)))))

  (defun erratum-equal-p (a b)
    (and (same-name-p (erratum-name a) (erratum-name b))
         (= (length (erratum-models a)) (length (erratum-models b)))
         (every #'same-name-p (erratum-models a) (erratum-models b))
         (equal (erratum-steppings a) (erratum-steppings b))
         (equal (erratum-revisions a) (erratum-revisions b))
         (equal (erratum-driver a) (erratum-driver b))
         (equal (erratum-firmware a) (erratum-firmware b))
         (equal (erratum-kernel a) (erratum-kernel b))
         (eq (erratum-blame a) (erratum-blame b))
         (equal (erratum-issue a) (erratum-issue b))
         (eq (erratum-worst a) (erratum-worst b))
         (equal (erratum-what a) (erratum-what b))
         (equal (erratum-source a) (erratum-source b))
         (equal (erratum-test a) (erratum-test b))
         (eq (not (null (erratum-needs-card a))) (not (null (erratum-needs-card b))))
         (equal (erratum-lifts a) (erratum-lifts b))
         (equal (erratum-effect a) (erratum-effect b))))

  (defun find-erratum (name &optional (errorp t))
    "the registered erratum row NAME (any package or keyword)"
    (or (find name *errata* :key #'erratum-name :test #'same-name-p)
        (and errorp (error "no erratum row ~S is registered (DEFERRATA)" name))))

  (defun all-errata ()
    "every registered erratum row in declaration order"
    (reverse *errata*))

  (defun register-erratum (name props)
    "validate and register erratum row NAME with keyword plist PROPS"
    (unless (and (symbolp name) name (not (keywordp name)))
      (error "deferrata: row name must be a non-keyword symbol, got ~S" name))
    (unless (errata-plist-p props)
      (error "deferrata ~A: body must be keyword-value pairs" name))
    (loop for (k v) on props by #'cddr do
      (unless (member k *errata-keys*)
        (error "deferrata ~A: unknown attribute ~S" name k)))
    (let* ((m1 (getf props :model))
           (ms (getf props :models))
           (models (cond ((and m1 ms) (error "deferrata ~A: give :model or :models, not both" name))
                         (m1 (list m1))
                         (t ms)))
           (steppings (getf props :steppings :all))
           (revisions (getf props :revisions :all))
           (driver (getf props :driver))
           (firmware (getf props :firmware))
           (kernel (getf props :kernel))
           (blame (getf props :blame))
           (issue (getf props :issue))
           (worst (getf props :worst))
           (what (getf props :what))
           (source (getf props :source))
           (test (getf props :test))
           (needs-card (not (null (getf props :needs-card))))
           (lifts (getf props :lifts))
           (effect (getf props :effect)))
      (unless (and (consp models)
                   (every (lambda (m) (and (symbolp m) m (not (keywordp m)))) models))
        (error "deferrata ~A: :models must be a non-empty list of model symbols" name))
      (unless (errata-string-or-list-p steppings t)
        (error "deferrata ~A: :steppings must be :all, a string, or a list of strings" name))
      (unless (errata-string-or-list-p revisions t)
        (error "deferrata ~A: :revisions must be :all, a string, or a list of strings" name))
      (unless (errata-string-or-list-p driver)
        (error "deferrata ~A: :driver must be nil, a string, or a list of strings" name))
      (unless (errata-string-or-list-p firmware)
        (error "deferrata ~A: :firmware must be nil, a string, or a list of strings" name))
      (unless (errata-string-or-list-p kernel)
        (error "deferrata ~A: :kernel must be nil, a string, or a list of strings" name))
      (unless (member blame *errata-blames*)
        (error "deferrata ~A: :blame must be one of ~S, got ~S" name *errata-blames* blame))
      (when (and issue (not (or (and (integerp issue) (> issue 0)) (errata-nonempty-string-p issue))))
        (error "deferrata ~A: :issue must be a positive integer or non-empty string" name))
      (when (and (eq blame :ours) (null issue))
        (error "deferrata ~A: :blame :ours requires :issue" name))
      (unless (member worst *errata-worsts*)
        (error "deferrata ~A: :worst must be one of ~S, got ~S" name *errata-worsts* worst))
      (unless (errata-nonempty-string-p what)
        (error "deferrata ~A: :what must be a non-empty string" name))
      (errata-check-source name source blame)
      (when (and test (not (errata-nonempty-string-p test)))
        (error "deferrata ~A: :test must be nil or a non-empty string" name))
      (errata-check-effect name effect)
      (when (or lifts (eq blame :ours) (eq blame :untried) (eq (first effect) :refuse))
        (unless lifts
          (error "deferrata ~A: :lifts is required for :refuse, :blame :ours, and :blame :untried rows" name))
        (errata-check-lifts name lifts))
      (let* ((row (make-erratum :name name :models models :steppings steppings :revisions revisions
                                :driver driver :firmware firmware :kernel kernel
                                :blame blame :issue issue :worst worst :what what
                                :source source :test test :needs-card needs-card
                                :lifts lifts :effect effect))
             (old (find-erratum name nil)))
        (when old
          (unless (erratum-equal-p old row)
            (error "deferrata ~A: duplicate row name with a different definition" name))
          (return-from register-erratum name))
        (push row *errata*)
        name)))

  (defun erratum-matches-model-p (row model)
    (and model (some (lambda (m) (same-name-p m model)) (erratum-models row))))

  (defun model-errata (model &key kind scope)
    "erratum rows applying to MODEL, optionally filtered by effect KIND (:refuse :price :substitute :wait :flush)
     and refusal SCOPE"
    (loop for row in (all-errata)
          when (and (erratum-matches-model-p row model)
                    (or (null kind) (eq (first (erratum-effect row)) kind))
                    (or (null scope)
                        (and (eq (first (erratum-effect row)) :refuse)
                             (eq (getf (rest (erratum-effect row)) :scope) scope))))
            collect row))

  (defun erratum-safe-interactive-p (row)
    "T when ROW's worst consequence does not hang a card or desktop (safe to probe on an interactive machine)"
    (let ((e (if (erratum-p row) row (find-erratum row))))
      (not (member (erratum-worst e) '(:hung-card :hung-desktop)))))

  (defun erratum-refusal-row (model scope)
    "the first :refuse erratum row for MODEL and SCOPE, or nil"
    (first (model-errata model :kind :refuse :scope scope)))

  (defun erratum-refusal-text (row &optional (prefix "present"))
    "the start-up refusal string derived from ROW, naming the row"
    (let* ((e (if (erratum-p row) row (find-erratum row)))
           (eff (erratum-effect e)))
      (unless (eq (first eff) :refuse)
        (error "erratum-refusal-text: ~A is not a :refuse row" (erratum-name e)))
      (format nil "~A: [~(~A~)] ~A" prefix (erratum-name e) (getf (rest eff) :reason))))

  (defun erratum-price (model key &optional default)
    "derived price for KEY on MODEL from its :price errata rows, or DEFAULT when none applies"
    (let ((row (find-if (lambda (e) (eq (getf (rest (erratum-effect e)) :key) key))
                        (model-errata model :kind :price))))
      (if row (getf (rest (erratum-effect row)) :cost) default)))

  (defun erratum-price-baseline (model key &optional default)
    "derived baseline cost for KEY on MODEL from its :price errata rows, or DEFAULT when none applies"
    (let ((row (find-if (lambda (e) (eq (getf (rest (erratum-effect e)) :key) key))
                        (model-errata model :kind :price))))
      (if (and row (getf (rest (erratum-effect row)) :baseline))
          (getf (rest (erratum-effect row)) :baseline)
          default)))

  (defun model-price-with-errata (model key &optional (fallback 0))
    "price for KEY on MODEL: the :price erratum row if one applies, else FALLBACK"
    (or (erratum-price model key nil) fallback))

  (defun erratum-substitute-p (model from &optional to)
    "T when MODEL has a :substitute erratum row for FROM (and TO when given)"
    (not (null (find-if (lambda (e)
                          (let ((args (rest (erratum-effect e))))
                            (and (eq (getf args :from) from)
                                 (or (null to) (eq (getf args :to) to)))))
                        (model-errata model :kind :substitute)))))

  (defun erratum-wait-cycles (model kind &optional (default 0))
    "derived wait cycles for KIND on MODEL from its :wait errata rows, or DEFAULT when none applies"
    (let ((row (find-if (lambda (e) (eq (getf (rest (erratum-effect e)) :kind) kind))
                        (model-errata model :kind :wait))))
      (if row (getf (rest (erratum-effect row)) :cycles) default)))

  (defun erratum-flush-p (model kind)
    "T when MODEL has a :flush erratum row for KIND"
    (not (null (find-if (lambda (e) (eq (getf (rest (erratum-effect e)) :kind) kind))
                        (model-errata model :kind :flush)))))

  (defun errata-md-escape (s)
    "escape pipe characters for Markdown table cells"
    (with-output-to-string (out)
      (loop for ch across s do
        (if (char= ch #\|) (write-string "\\|" out) (write-char ch out)))))

  (defun errata-format-run (args)
    (format nil "run ~A on ~A~@[ (~A)~]"
            (getf args :date) (getf args :card) (getf args :program)))

  (defun errata-format-source (src)
    (case (first src)
      (:doc (second src))
      (:driver (format nil "driver: ~A" (second src)))
      (:run (errata-format-run (rest src)))
      (:both (format nil "~A; ~A" (errata-format-source (second src)) (errata-format-run (rest (third src)))))
      (:none (format nil "none (~A)" (second src)))
      (t (format nil "~S" src))))

  (defun errata-format-effect (eff)
    (let ((args (rest eff)))
      (case (first eff)
        (:refuse (format nil "refuse `:~(~A~)`: ~A" (getf args :scope) (getf args :reason)))
        (:price (format nil "price `:~(~A~)` = ~A~@[ ~(~A~)~]~@[ (base ~A)~]"
                        (getf args :key) (getf args :cost) (getf args :unit) (getf args :baseline)))
        (:substitute (format nil "substitute `:~(~A~)` -> `:~(~A~)`~@[: ~A~]"
                             (getf args :from) (getf args :to) (getf args :note)))
        (:wait (format nil "wait `:~(~A~)` ~D cycles~@[: ~A~]"
                       (getf args :kind) (getf args :cycles) (getf args :note)))
        (:flush (format nil "flush `:~(~A~)`~@[: ~A~]" (getf args :kind) (getf args :note)))
        (t (format nil "~S" eff)))))

  (defun errata-format-test (e)
    (let ((tst (erratum-test e))
          (lifts (erratum-lifts e)))
      (with-output-to-string (out)
        (when tst
          (format out "`~A`~@[ (card)~]" tst (erratum-needs-card e)))
        (when lifts
          (when tst (write-string "; " out))
          (format out "lifts: ~A on ~A~@[ (#~A)~]"
                  (getf lifts :run) (getf lifts :card) (getf lifts :issue)))
        (when (and (null tst) (null lifts))
          (write-string "-" out)))))

  (defun errata-markdown-table (&optional (rows (all-errata)))
    "render ROWS as the canonical Markdown table (sorted by row name)"
    (let ((sorted (sort (copy-list rows) #'string<
                        :key (lambda (e) (string-downcase (symbol-name (erratum-name e)))))))
      (with-output-to-string (out)
        (format out "| Row | Models | Blame | Worst | What | Source | Consequence | Test / Lifts |~%")
        (format out "|---|---|---|---|---|---|---|---|~%")
        (dolist (e sorted)
          (format out "| `~(~A~)` | ~{`~(~A~)`~^, ~} | `~(~A~)`~@[ (#~A)~] | `~(~A~)` | ~A | ~A | ~A | ~A |~%"
                  (erratum-name e)
                  (erratum-models e)
                  (erratum-blame e)
                  (erratum-issue e)
                  (erratum-worst e)
                  (errata-md-escape (erratum-what e))
                  (errata-md-escape (errata-format-source (erratum-source e)))
                  (errata-md-escape (errata-format-effect (erratum-effect e)))
                  (errata-md-escape (errata-format-test e))))))))

(defmacro deferrata (name &rest props)
  "declare a known fault, quirk or ban row NAME for one or more chip models; see the file header"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-erratum ',name ',props)
     ',name))

(defmacro when-erratum-refused ((var model-form scope &optional (prefix "present")) &body body)
  "if MODEL-FORM has a :refuse erratum row for SCOPE at macroexpansion time, bind VAR to the derived
   refusal text (ERRATUM-REFUSAL-TEXT) and run BODY; otherwise expand to NIL"
  (let ((row (erratum-refusal-row (eval model-form) scope)))
    (if row
        `(let ((,var ,(erratum-refusal-text row prefix)))
           (declare (type string ,var))
           ,@body)
        nil)))
