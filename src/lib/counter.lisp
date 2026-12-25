;;;; counter.lisp - declarative runtime counters: declared once with name, unit, reason, and cost (#4376).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A counter is declared once via (defcounter NAME :group G :unit U :reason R :cost C ...).
;;;; Out of that single declaration come:
;;;;   - end-of-run summary lines (COUNTER-SAY-SUMMARY)
;;;;   - periodic --stats lines (COUNTER-SAY-STATS)
;;;;   - --help entries (COUNTER-HELP-TEXT / COUNTER-SAY-HELP)
;;;;   - a one-line-per-run tool table (COUNTER-SAY-TABLE: name=val:unit or name=off:unit)
;;;;   - compile-time raiser/sink auditing (AUDIT-COUNTERS / CHECK-COUNTERS)
;;;;
;;;; Zero-cost when off: when *COUNTERS-ACTIVE* is 0 (or the counter's slot is off),
;;;; COUNTER-INC / COUNTER-ADD / COUNTER-SET skip both the increment and any delta
;;;; expression; when compiled with *COUNTERS-COMPILE-ENABLED* = NIL or an inactive :WHEN
;;;; gate, they expand to NIL (0 instructions).

(in-package :lib)

(define-host-setting "COUNTERS" "SPEC"
  "enable declared counters: all, group (rec-exit, wait, idle-job, gpu-bytes), or comma-separated names (default: off)")

(defconstant +counter-max+ 64)

(declaim (type u8 *counters-active*)
         (type (simple-array (unsigned-byte 8) (64)) *counter-on*)
         (type (simple-array (unsigned-byte 64) (64)) *counter-values*))

(defparameter *counters-active* 0
  "0 = all counters off (zero-cost fast path); 1 = at least one counter enabled.")
(defparameter *counter-on*
  (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
  "per-slot runtime enable flag (0 = off, 1 = on).")
(defparameter *counter-values*
  (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
  "per-slot 64-bit unsigned counter accumulators (zero runtime consing).")

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (counter-desc (:conc-name cdesc-))
    id        ; dense integer slot 0 .. +counter-max+-1
    key       ; keyword identifier (e.g. :rec.exit.fallback)
    name      ; lowercase canonical string (e.g. "rec.exit.fallback")
    group     ; keyword group (e.g. :rec-exit, :wait, :idle-job, :gpu-bytes)
    unit      ; lowercase unit string (e.g. "exits", "waits", "ns", "jobs", "bytes")
    reason    ; non-empty string explaining why this counter exists
    cost      ; non-empty string stating what turning it on costs
    shown     ; list of output sinks displaying this counter (e.g. (:summary :stats :table))
    when)     ; optional gate: nil, (:package PKG), or host-setting :when predicate

  (defvar *counters* nil "declared counters in declaration order (list of COUNTER-DESC)")
  (defvar *counter-raisers* (make-hash-table :test 'eq)
    "counter keyword -> list of registered raiser site tags")
  (defvar *counters-compile-enabled* t
    "when NIL, COUNTER-INC/ADD/SET expand to NIL (0 emitted instructions)")

  (defun counter-key (name)
    (cond ((keywordp name) name)
          ((symbolp name) (intern (string-upcase (symbol-name name)) :keyword))
          ((stringp name) (intern (string-upcase name) :keyword))
          (t (error "defcounter: invalid counter name ~S" name))))

  (defun counter-name-string (name)
    (string-downcase (symbol-name (counter-key name))))

  (defun find-counter (name &optional (errorp t))
    (let* ((k (counter-key name))
           (c (find k *counters* :key #'cdesc-key :test #'eq)))
      (or c (when errorp (error "unknown declared counter ~S" name)))))

  (defun counter-active-in-build-p (c)
    (let ((w (cdesc-when c)))
      (cond ((null w) t)
            ((and (consp w) (eq (car w) :package))
             (not (null (find-package (second w)))))
            ((and (consp w) (eq (car w) :bound))
             (let* ((pkg (find-package (second w)))
                    (sym (and pkg (find-symbol (third w) pkg))))
               (and sym (boundp sym) t)))
            (t (core::host-setting-active-p w)))))

  (defun active-counters ()
    "declared counters active in the current build model, in declaration order"
    (remove-if-not #'counter-active-in-build-p *counters*))

  (defun register-counter (name &key group unit reason cost (shown '(:summary :stats :table)) when)
    "Validate and register a declared counter in *COUNTERS*."
    (let* ((key (counter-key name))
           (cname (counter-name-string key))
           (ustr (cond ((stringp unit) (string-downcase unit))
                       ((symbolp unit) (string-downcase (symbol-name unit)))
                       (t "")))
           (existing (find key *counters* :key #'cdesc-key :test #'eq)))
      (unless (keywordp group)
        (error "defcounter ~A: :group must be a keyword, got ~S" cname group))
      (unless (plusp (length ustr))
        (error "defcounter ~A: :unit must be non-empty" cname))
      (unless (and (stringp reason) (plusp (length reason)))
        (error "defcounter ~A: :reason must be a non-empty string" cname))
      (unless (and (stringp cost) (plusp (length cost)))
        (error "defcounter ~A: :cost must be a non-empty string" cname))
      (unless (and (listp shown) (every #'keywordp shown))
        (error "defcounter ~A: :shown must be a list of sink keywords, got ~S" cname shown))
      (if existing
          (progn
            (unless (and (eq (cdesc-group existing) group)
                         (string= (cdesc-unit existing) ustr)
                         (string= (cdesc-reason existing) reason)
                         (string= (cdesc-cost existing) cost)
                         (equal (cdesc-shown existing) shown)
                         (equal (cdesc-when existing) when))
              (error "defcounter ~A: conflicting redeclaration" cname))
            existing)
          (let ((id (length *counters*)))
            (when (>= id +counter-max+)
              (error "defcounter ~A: exceeds +counter-max+ (~D)" cname +counter-max+))
            (let ((desc (make-counter-desc :id id :key key :name cname :group group
                                           :unit ustr :reason reason :cost cost
                                           :shown shown :when when)))
              (setq *counters* (append *counters* (list desc)))
              desc)))))

  (defun register-counter-raiser (name &optional (site :call))
    (let ((c (find-counter name t)))
      (pushnew site (gethash (cdesc-key c) *counter-raisers*) :test #'equal)
      c))

  (defun scan-form-counter-raisers (form site)
    "Walk FORM and register every literal (counter-inc/add/set NAME ...) call under SITE."
    (when (consp form)
      (let ((head (car form)))
        (cond
          ((eq head 'quote) nil)
          ((and (symbolp head)
                (member (symbol-name head) '("COUNTER-INC" "COUNTER-ADD" "COUNTER-SET") :test #'string=)
                (consp (cdr form))
                (or (keywordp (second form)) (stringp (second form))))
           (register-counter-raiser (second form) site)
           (dolist (sub (cddr form)) (scan-form-counter-raisers sub site)))
          (t (dolist (sub form) (scan-form-counter-raisers sub site)))))))

  (defun audit-counters (&key (counters (active-counters))
                              (raisers *counter-raisers*)
                              (sinks '(:summary :stats :table)))
    "Audit declared counters and return (values unraised unshown):
       UNRAISED: declared counters with zero registered raiser sites.
       UNSHOWN:  declared counters that are raised but have no active display sink in SINKS."
    (let ((unraised nil) (unshown nil))
      (dolist (c counters)
        (let* ((k (cdesc-key c))
               (raised (not (null (gethash k raisers))))
               (displayed (some (lambda (s) (member s sinks :test #'eq)) (cdesc-shown c))))
          (unless raised
            (push k unraised))
          (when (and raised (not displayed))
            (push k unshown))))
      (values (nreverse unraised) (nreverse unshown))))

  (defun check-counters (&key (counters (active-counters))
                              (raisers *counter-raisers*)
                              (sinks '(:summary :stats :table)))
    "Signal an error if any declared counter is never raised or is raised but never shown."
    (multiple-value-bind (unraised unshown)
        (audit-counters :counters counters :raisers raisers :sinks sinks)
      (when (or unraised unshown)
        (error "counter audit failed:~@[ unraised=~{~(~A~)~^, ~}~]~@[ unshown=~{~(~A~)~^, ~}~]"
               unraised unshown))
      t))

  (defun counter-help-text (&optional (counters (active-counters)))
    "Generate --help lines for all active declared counters directly from DEFCOUNTER."
    (if (null counters)
        ""
        (with-output-to-string (out)
          (format out "declared counters (--counters SPEC or --stats N):~%")
          (dolist (c counters)
            (format out "  ~22A [~A, ~(~A~)] ~A (cost: ~A)~%"
                    (cdesc-name c) (cdesc-unit c) (cdesc-group c)
                    (cdesc-reason c) (cdesc-cost c))))))

  (defun counter-schema-text (&optional (counters (active-counters)))
    "Generate machine-readable TSV schema rows for tools: name<TAB>group<TAB>unit<TAB>cost<TAB>reason."
    (with-output-to-string (out)
      (format out "counters-schema: name~Cgroup~Cunit~Ccost~Creason~%" #\Tab #\Tab #\Tab #\Tab)
      (dolist (c counters)
        (format out "  ~A~C~(~A~)~C~A~C~A~C~A~%"
                (cdesc-name c) #\Tab (cdesc-group c) #\Tab (cdesc-unit c)
                #\Tab (cdesc-cost c) #\Tab (cdesc-reason c))))))

(defmacro defcounter (name &key group unit reason cost (shown '(:summary :stats :table)) when)
  "Declare runtime counter NAME once with :GROUP, :UNIT, :REASON, and :COST."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-counter ',name :group ',group :unit ',unit :reason ,reason :cost ,cost
                       :shown ',shown :when ',when)))

(defmacro with-counter-raisers (site &body body)
  "Record actual (counter-inc/add/set ...) forms inside BODY under SITE at load/compile time."
  (dolist (f body) (scan-form-counter-raisers f site))
  `(progn ,@body))

(defmacro counter-add (name delta &optional (site :add))
  "Add DELTA to declared counter NAME. Records a raiser site at compile time;
   zero-cost (does not evaluate DELTA) when counters or NAME's slot are off."
  (let ((c (register-counter-raiser name site)))
    (if (and *counters-compile-enabled* (counter-active-in-build-p c))
        (let ((id (cdesc-id c)))
          `(when (/= *counters-active* 0)
             (when (/= (aref *counter-on* ,id) 0)
               (setf (aref *counter-values* ,id)
                     (wrap 64 (+ (aref *counter-values* ,id) (wrap 64 ,delta)))))))
        nil)))

(defmacro counter-inc (name &optional (site :inc))
  "Increment declared counter NAME by 1 (zero-cost when off)."
  `(counter-add ,name 1 ,site))

(defmacro counter-set (name value &optional (site :set))
  "Set declared counter NAME to VALUE (zero-cost when off)."
  (let ((c (register-counter-raiser name site)))
    (if (and *counters-compile-enabled* (counter-active-in-build-p c))
        (let ((id (cdesc-id c)))
          `(when (/= *counters-active* 0)
             (when (/= (aref *counter-on* ,id) 0)
               (setf (aref *counter-values* ,id) (wrap 64 ,value)))))
        nil)))

(defmacro counter-value (name)
  "Read the current 64-bit value of declared counter NAME."
  (let ((c (find-counter name t)))
    `(aref *counter-values* ,(cdesc-id c))))

(defmacro counter-on-p (name)
  "Return 1 when counters are active and declared counter NAME is enabled, else 0."
  (let ((c (find-counter name t)))
    `(if (and (/= *counters-active* 0) (/= (aref *counter-on* ,(cdesc-id c)) 0)) 1 0)))

(defun counter-reset ()
  "Zero all counter values without changing which counters are enabled."
  (dotimes (i +counter-max+)
    (setf (aref *counter-values* i) 0))
  nil)

(defun counter-disable-all ()
  "Turn off all declared counters (zero-cost fast path)."
  (setq *counters-active* 0)
  (dotimes (i +counter-max+)
    (setf (aref *counter-on* i) 0))
  nil)

(defun counter-enable-slot (slot on)
  "Enable (ON=1) or disable (ON=0) counter SLOT, updating *COUNTERS-ACTIVE*."
  (declare (type u32 slot) (type u8 on))
  (when (< slot +counter-max+)
    (setf (aref *counter-on* slot) (if (/= on 0) 1 0))
    (if (/= on 0)
        (setq *counters-active* 1)
        (let ((any 0))
          (declare (type u8 any))
          (dotimes (i +counter-max+)
            (when (/= (aref *counter-on* i) 0) (setq any 1)))
          (setq *counters-active* any))))
  nil)

(defun counter-enable-all (on)
  "Enable (ON=1) or disable (ON=0) all declared counter slots."
  (declare (type u8 on))
  (if (/= on 0)
      (progn
        (setq *counters-active* 1)
        (dotimes (i +counter-max+)
          (setf (aref *counter-on* i) 1)))
      (counter-disable-all))
  nil)

(defun counter-lower-byte (b)
  "Fold ASCII uppercase byte B to lowercase."
  (declare (type s32 b))
  (if (and (>= b 65) (<= b 90)) (+ b 32) b))

(defmacro counter-setting-token-eq (name start end lit)
  "Compare bytes [START, END) of host setting NAME against ASCII literal LIT (case-insensitive)."
  (let ((n (length lit)))
    `(if (/= (wrap 32 (- ,end ,start)) ,n)
         0
         (if (and ,@(loop for k from 0 below n
                          for c = (char-code (char-downcase (char lit k)))
                          collect `(= (counter-lower-byte (host-setting-byte ,name (+ ,start ,k))) ,c)))
             1
             0))))

(defun counter-write-setting-slice (name start end)
  "Write bytes [START, END) of host setting NAME to console output."
  (declare (type string name) (type u32 start end))
  (let ((k start))
    (declare (type u32 k))
    (loop while (< k end) do
      (let ((b (host-setting-byte name k)))
        (declare (type s32 b))
        (when (< b 0) (return))
        (host-write-char (wrap 8 b)))
      (setq k (+ k 1))))
  nil)

(defun prof-parse-stats-setting ()
  "Parse host setting STATS as a non-negative decimal integer (0 if unset, 0, or non-numeric)."
  (if (= (host-setting-given "STATS") 0)
      0
      (let ((val 0) (k 0) (digits 0))
        (declare (type u32 val k digits))
        (loop
          (let ((b (host-setting-byte "STATS" k)))
            (declare (type s32 b))
            (when (< b 0) (return))
            (when (or (< b 48) (> b 57) (>= k 10))
              (return-from prof-parse-stats-setting 0))
            (let ((d (logand (wrap 32 (- b 48)) 15)))
              (declare (type u32 d))
              (setq val (wrap 32 (+ (wrap 32 (* val 10)) d))
                    digits (wrap 32 (+ digits 1))
                    k (wrap 32 (+ k 1))))))
        (if (> digits 0) val 0))))

;;; ============================================================================
;;; Initial 4 Bottleneck Counter Groups (#4376) — only counters with live raisers
;;;   1. :rec-exit  - exits from recompiled code by reason (synced from src/rec)
;;;   2. :wait      - waits by what they wait for (GPU fence + rec lock)
;;;   3. :idle-job  - jobs that had nothing to do (skipped GPU dispatches)
;;;   4. :gpu-bytes - bytes copied between the CPU and a card (GPU uploads)
;;; ============================================================================

(defcounter :rec.exit.fallback
  :group :rec-exit :unit "exits"
  :reason "block exited to interpreter for an uncovered or fallback instruction"
  :cost "1 u64 sync per report (~1 ns)"
  :when (:bound :rec "*REC-FALLBACK*"))

(defcounter :rec.exit.reset
  :group :rec-exit :unit "exits"
  :reason "code cache reset dropped compiled blocks (region, table, or local store full)"
  :cost "1 u64 sync per report (~1 ns)"
  :when (:bound :rec "*REC-RESETS*"))

(defcounter :wait.gpu.fence
  :group :wait :unit "waits"
  :reason "host waited on a GPU fence or frame completion"
  :cost "1 u64 add per GPU wait (~1 ns)")

(defcounter :wait.gpu.fence.ns
  :group :wait :unit "ns"
  :reason "nanoseconds spent waiting on a GPU fence or frame completion"
  :cost "1 clock read + u64 add per GPU wait (~15 ns)")

(defcounter :wait.rec.lock
  :group :wait :unit "waits"
  :reason "translator waited for another thread holding the recompiler lock"
  :cost "1 u64 sync per report (~1 ns)"
  :when (:bound :rec "*REC-LOCK-WAITS*"))

(defcounter :job.idle.dispatch
  :group :idle-job :unit "jobs"
  :reason "GPU dispatch skipped because its command or draw batch had no work"
  :cost "1 u64 add per skipped dispatch (~1 ns)")

(defcounter :gpu.bytes.upload
  :group :gpu-bytes :unit "bytes"
  :reason "bytes uploaded from CPU memory to the GPU card (textures, buffers)"
  :cost "1 u64 add per upload (~1 ns)")

;;; ============================================================================
;;; Declarative Code Generation: --help, Summary, --stats, Tool Table, Init
;;; ============================================================================

;; May be regenerated by DEFINE-MACHINE-OPTIONS after machine-specific/rec counters load.
(declaim (notinline counter-sync-hook counter-init counter-say-summary
                    counter-say-stats counter-say-table counter-say-help))

(defmacro define-counter-printers ()
  "Generate static-subset C99-lowerable COUNTER-SYNC-HOOK, COUNTER-INIT, COUNTER-SAY-SUMMARY,
   COUNTER-SAY-STATS, COUNTER-SAY-TABLE (one line per run), and COUNTER-SAY-HELP from all
   active DEFCOUNTERs."
  (let* ((cs (active-counters))
         (groups (remove-duplicates (mapcar #'cdesc-group cs) :test #'eq :from-end t))
         (summary-cs (remove-if-not (lambda (c) (member :summary (cdesc-shown c) :test #'eq)) cs))
         (stats-cs (remove-if-not (lambda (c) (member :stats (cdesc-shown c) :test #'eq)) cs))
         (table-cs (remove-if-not (lambda (c) (member :table (cdesc-shown c) :test #'eq)) cs))
         (help-str (counter-help-text cs))
         (rec-pkg (find-package :rec))
         (rec-fb (and rec-pkg (find-symbol "*REC-FALLBACK*" rec-pkg)))
         (rec-rs (and rec-pkg (find-symbol "*REC-RESETS*" rec-pkg)))
         (rec-lw (and rec-pkg (find-symbol "*REC-LOCK-WAITS*" rec-pkg)))
         (sync-body
           (when (and rec-fb (boundp rec-fb) rec-rs (boundp rec-rs) rec-lw (boundp rec-lw))
             `((when (/= *counters-active* 0)
                 (counter-set :rec.exit.fallback ,rec-fb :counter-sync-hook)
                 (counter-set :rec.exit.reset ,rec-rs :counter-sync-hook)
                 (counter-set :wait.rec.lock ,rec-lw :counter-sync-hook))))))
    (when sync-body
      (dolist (f sync-body) (scan-form-counter-raisers f :counter-sync-hook)))
    `(progn
       (defun counter-sync-hook ()
         "Refresh monotonic totals owned by external subsystems (e.g. src/rec) before reporting."
         ,@sync-body
         nil)

       (defun counter-say-help ()
         "Write the --help declared-counters section generated from DEFCOUNTER."
         ,@(when (plusp (length help-str))
             `((host-write-string ,help-str)))
         nil)

       (defun counter-init ()
         "Read COUNTERS (--counters) and STATS (--stats) settings and enable matching slots.
          Returns 0 on success, or -1 after refusing an unknown token in COUNTERS."
         (counter-disable-all)
         (cond
           ((/= (host-setting-given "COUNTERS") 0)
            (let ((pos 0))
              (declare (type u32 pos))
              (loop
                (let ((b0 (host-setting-byte "COUNTERS" pos)))
                  (declare (type s32 b0))
                  (when (< b0 0) (return))
                  (if (= b0 44)
                      (setq pos (+ pos 1))
                      (let ((end pos))
                        (declare (type u32 end))
                        (loop
                          (let ((bk (host-setting-byte "COUNTERS" end)))
                            (declare (type s32 bk))
                            (when (or (< bk 0) (= bk 44)) (return))
                            (setq end (+ end 1))))
                        (cond
                          ((or (= (counter-setting-token-eq "COUNTERS" pos end "off") 1)
                               (= (counter-setting-token-eq "COUNTERS" pos end "0") 1))
                           (counter-disable-all))
                          ((or (= (counter-setting-token-eq "COUNTERS" pos end "all") 1)
                               (= (counter-setting-token-eq "COUNTERS" pos end "1") 1))
                           ,@(loop for c in cs collect `(counter-enable-slot ,(cdesc-id c) 1)))
                          ,@(loop for g in groups
                                  for gstr = (string-downcase (symbol-name g))
                                  collect `((= (counter-setting-token-eq "COUNTERS" pos end ,gstr) 1)
                                            ,@(loop for c in cs
                                                    when (eq (cdesc-group c) g)
                                                      collect `(counter-enable-slot ,(cdesc-id c) 1))))
                          ,@(loop for c in cs
                                  collect `((= (counter-setting-token-eq "COUNTERS" pos end ,(cdesc-name c)) 1)
                                            (counter-enable-slot ,(cdesc-id c) 1)))
                          (t
                           (counter-disable-all)
                           (host-console-error 1)
                           (host-write-string "kit: --counters: unknown counter or group '")
                           (counter-write-setting-slice "COUNTERS" pos end)
                           (host-write-string "'; kit --help lists the declared counters")
                           (host-newline)
                           (host-console-error 0)
                           (return-from counter-init -1)))
                        (setq pos end)))))))
           ((> (prof-parse-stats-setting) 0)
            ,@(loop for c in cs collect `(counter-enable-slot ,(cdesc-id c) 1))))
         0)

       (defun counter-say-summary ()
         "Emit end-of-run declared counter lines (name, value, unit, reason, cost) when active."
         (when (/= *counters-active* 0)
           (counter-sync-hook)
           ,@(loop for c in summary-cs
                   collect `(when (/= (aref *counter-on* ,(cdesc-id c)) 0)
                              (host-write-string ,(format nil "counter: ~A = " (cdesc-name c)))
                              (host-write-udec (aref *counter-values* ,(cdesc-id c)))
                              (host-write-string ,(format nil " ~A (~A; cost: ~A)"
                                                          (cdesc-unit c) (cdesc-reason c) (cdesc-cost c)))
                              (host-newline))))
         nil)

       (defun counter-say-stats ()
         "Emit periodic --stats declared counter lines (name, value, unit, reason, cost) when active."
         (when (/= *counters-active* 0)
           (counter-sync-hook)
           ,@(loop for c in stats-cs
                   collect `(when (/= (aref *counter-on* ,(cdesc-id c)) 0)
                              (host-write-string ,(format nil "stats: ~A = " (cdesc-name c)))
                              (host-write-udec (aref *counter-values* ,(cdesc-id c)))
                              (host-write-string ,(format nil " ~A (~A; cost: ~A)"
                                                          (cdesc-unit c) (cdesc-reason c) (cdesc-cost c)))
                              (host-newline))))
         nil)

       (defun counter-say-table ()
         "Emit a single machine-readable line per run for tools: name=val:unit (or name=off:unit)."
         (when (/= *counters-active* 0)
           (counter-sync-hook)
           (host-write-string "counters-table:")
           ,@(loop for c in table-cs
                   collect `(progn
                              (host-write-string ,(format nil " ~A=" (cdesc-name c)))
                              (if (/= (aref *counter-on* ,(cdesc-id c)) 0)
                                  (host-write-udec (aref *counter-values* ,(cdesc-id c)))
                                  (host-write-string "off"))
                              (host-write-string ,(format nil ":~A" (cdesc-unit c)))))
           (host-newline))
         nil))))

(define-counter-printers)
