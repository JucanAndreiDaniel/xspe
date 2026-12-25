;;;; counters.lisp - declarative runtime counters: single declaration -> summary, --stats,
;;;;                 --help, one-line tool table, zero-cost-when-off, and unraised/unshown audit (#4376).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :run)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *print-pretty* nil)

  (defun assert-ctr (cond msg &rest args)
    (unless cond
      (error "run_counters FAILED: ~?" msg args))))

;;; ============================================================================
;;; 1. Built-in counters pass the unraised/unshown audit cleanly (no dummy wrappers)
;;; ============================================================================

(eval-when (:compile-toplevel :load-toplevel :execute)
  (multiple-value-bind (unraised unshown) (audit-counters)
    (assert-ctr (null unraised) "built-in counters have unraised entries: ~S" unraised)
    (assert-ctr (null unshown) "built-in counters have unshown entries: ~S" unshown)
    (assert-ctr (check-counters) "check-counters must succeed on built-in counters"))
  (let ((names (mapcar #'lib::cdesc-name (active-counters)))
        (groups (remove-duplicates (mapcar #'lib::cdesc-group (active-counters)))))
    (dolist (g '(:wait :idle-job :gpu-bytes))
      (assert-ctr (member g groups :test #'eq) "missing required GPU/host group ~S" g))
    (format t "builtin-counters (no-rec): ~D active across ~D groups, audit=OK~%"
            (length names) (length groups))))

;;; ============================================================================
;;; 2. Zero-cost when off: values stay 0 and delta expressions are not evaluated
;;; ============================================================================

(defparameter *side-effect-hits* 0)
(defparameter *wait-body-ran* 0)
(defun bump-side-effect (x)
  (declare (type u64 x))
  (setq *side-effect-hits* (+ *side-effect-hits* 1))
  x)

(counter-disable-all)
(counter-reset)
(prof-reset)
(setq *prof-enabled* 0)
(counter-add :gpu.bytes.upload (bump-side-effect 4096) :test-off-check)
(prof-record-upload 8192)
(prof-record-wait 0 9000)
(prof-record-dispatch-skip 1)
(present::maybe-prof-upload 16384)
(present::maybe-prof-dispatch-skip 2)
(present::maybe-prof-wait 0 (setq *wait-body-ran* (+ *wait-body-ran* 1)))
(assert-ctr (= *side-effect-hits* 0) "counter-add must not evaluate delta when counters are off")
(assert-ctr (= *wait-body-ran* 1) "maybe-prof-wait must still evaluate wrapped form when off")
(assert-ctr (= (counter-value :gpu.bytes.upload) 0) "upload bytes must stay 0 when off")
(assert-ctr (= (counter-value :wait.gpu.fence) 0) "gpu waits must stay 0 when off")
(assert-ctr (= (counter-value :wait.gpu.fence.ns) 0) "gpu wait ns must stay 0 when off")
(assert-ctr (= (counter-value :job.idle.dispatch) 0) "idle dispatches must stay 0 when off")
(assert-ctr (= *prof-uploads* 0) "prof uploads must stay 0 when prof is off")
(assert-ctr (= *prof-waits* 0) "prof waits must stay 0 when prof is off")
(let ((silent (with-output-to-string (*standard-output*)
                (counter-say-summary)
                (counter-say-stats)
                (counter-say-table))))
  (assert-ctr (= (length silent) 0) "off counters must print nothing, got ~S" silent))
(format t "off-path: side-effects=~D output-bytes=0 OK~%" *side-effect-hits*)

;;; ============================================================================
;;; 3. --counters WITHOUT --stats (*prof-enabled* = 0): prof-record-* AND presenter
;;;    macros still record GPU/wait/idle counters while leaving prof totals at 0
;;; ============================================================================

(setf (gethash "COUNTERS" *ref-host-settings*) "gpu-bytes,wait,idle-job")
(remhash "STATS" *ref-host-settings*)
(assert-ctr (= (counter-init) 0) "valid --counters spec must return 0")
(counter-reset)
(prof-reset)
(setq *prof-enabled* 0)
(prof-record-upload 32768)
(prof-record-wait 1 2500000)
(prof-record-dispatch-skip 2)
(present::maybe-prof-upload (bump-side-effect 1024))
(present::maybe-prof-dispatch-skip 3)
(present::maybe-prof-wait 0 (setq *wait-body-ran* (+ *wait-body-ran* 1)))
(assert-ctr (= *side-effect-hits* 1) "enabled upload counter evaluates delta once")
(assert-ctr (= *wait-body-ran* 2) "maybe-prof-wait evaluates wrapped form when counters active")
(assert-ctr (= *prof-enabled* 0) "*prof-enabled* must remain 0 without --stats")
(assert-ctr (= *prof-uploads* 0) "*prof-uploads* must remain 0 without --stats")
(assert-ctr (= *prof-waits* 0) "*prof-waits* must remain 0 without --stats")
(assert-ctr (= (counter-value :gpu.bytes.upload) 33792) "upload bytes must accumulate with *prof-enabled*=0")
(assert-ctr (= (counter-value :wait.gpu.fence) 2) "gpu fence waits must accumulate via prof-record-wait and maybe-prof-wait")
(assert-ctr (>= (counter-value :wait.gpu.fence.ns) 2500000) "gpu fence wait ns must accumulate with *prof-enabled*=0")
(assert-ctr (= (counter-value :job.idle.dispatch) 2) "idle dispatches must accumulate via prof-record-dispatch-skip and maybe-prof-dispatch-skip")
(format t "counters-without-stats: upload=~D waits=~D idle-disp=~D prof-uploads=~D OK~%"
        (counter-value :gpu.bytes.upload) (counter-value :wait.gpu.fence)
        (counter-value :job.idle.dispatch) *prof-uploads*)

;;; ============================================================================
;;; 4. Unknown --counters tokens are refused, and STATS parsing agrees with prof-init
;;; ============================================================================

(dolist (bad '("bogus" "rec_exit" "wait,bogus"))
  (setf (gethash "COUNTERS" *ref-host-settings*) bad)
  (remhash "STATS" *ref-host-settings*)
  (let* ((rc 0)
         (msg (with-output-to-string (*error-output*)
                (let ((*standard-output* *error-output*))
                  (setq rc (counter-init))))))
    (assert-ctr (= rc -1) "unknown --counters ~S must return -1, got ~D" bad rc)
    (assert-ctr (= *counters-active* 0) "failed counter-init must leave counters disabled")
    (assert-ctr (search "unknown counter or group" msg) "error message missing for ~S: ~S" bad msg)
    (assert-ctr (search (if (string= bad "wait,bogus") "bogus" bad) msg)
                "error message must name bad token for ~S: ~S" bad msg)))

(remhash "COUNTERS" *ref-host-settings*)
(dolist (case '(("060" 60 1) ("0" 0 0) ("1abc" 0 0) ("" 0 0)))
  (destructuring-bind (raw want-n want-on) case
    (setf (gethash "STATS" *ref-host-settings*) raw)
    (setq *prof-inited* 0 *prof-enabled* 0)
    (assert-ctr (= (prof-parse-stats-setting) want-n)
                "prof-parse-stats-setting(~S) expected ~D, got ~D" raw want-n (prof-parse-stats-setting))
    (prof-init)
    (assert-ctr (= (counter-init) 0) "counter-init with STATS=~S must return 0" raw)
    (assert-ctr (= *prof-enabled* want-n) "prof-init(STATS=~S) expected ~D, got ~D" raw want-n *prof-enabled*)
    (assert-ctr (= *counters-active* want-on) "counter-init(STATS=~S) expected active=~D, got ~D"
                raw want-on *counters-active*)))
(format t "validation+stats-parse: unknown-refused=OK stats-agree=OK~%")

;;; ============================================================================
;;; 5. Recompiler counters (:rec) + periodic --stats sync hook (not frozen after tick 1)
;;; ============================================================================

(defpackage :rec
  (:use :cl)
  (:export #:*rec-fallback* #:*rec-resets* #:*rec-lock-waits*))
(defparameter rec:*rec-fallback* 10)
(defparameter rec:*rec-resets* 2)
(defparameter rec:*rec-lock-waits* 4)

(define-counter-printers)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (multiple-value-bind (unraised unshown) (audit-counters)
    (assert-ctr (null unraised) "all-4-groups counters have unraised entries: ~S" unraised)
    (assert-ctr (null unshown) "all-4-groups counters have unshown entries: ~S" unshown)
    (assert-ctr (check-counters) "check-counters must succeed with :rec loaded"))
  (let ((names (mapcar #'lib::cdesc-name (active-counters)))
        (groups (remove-duplicates (mapcar #'lib::cdesc-group (active-counters)))))
    (dolist (g '(:rec-exit :wait :idle-job :gpu-bytes))
      (assert-ctr (member g groups :test #'eq) "missing required bottleneck group ~S" g))
    (format t "builtin-counters (with-rec): ~D active across ~D groups, audit=OK~%"
            (length names) (length groups))))

(setf (gethash "COUNTERS" *ref-host-settings*) "rec-exit,wait.rec.lock,gpu.bytes.upload")
(remhash "STATS" *ref-host-settings*)
(assert-ctr (= (counter-init) 0) "rec-exit + wait.rec.lock + gpu.bytes.upload must succeed")
(counter-reset)
(assert-ctr (= (counter-on-p :rec.exit.fallback) 1) "rec-exit group must enable rec.exit.fallback")
(assert-ctr (= (counter-on-p :rec.exit.reset) 1) "rec-exit group must enable rec.exit.reset")
(assert-ctr (= (counter-on-p :wait.rec.lock) 1) "explicit name must enable wait.rec.lock")
(assert-ctr (= (counter-on-p :gpu.bytes.upload) 1) "explicit name must enable gpu.bytes.upload")
(assert-ctr (= (counter-on-p :wait.gpu.fence) 0) "unlisted wait.gpu.fence must stay off")
(assert-ctr (= (counter-on-p :job.idle.dispatch) 0) "unlisted job.idle.dispatch must stay off")

(prof-record-upload 65536)
(format t "=== periodic stats tick 1 ===~%")
(counter-say-stats)
(assert-ctr (= (counter-value :rec.exit.fallback) 10) "tick 1 must sync *rec-fallback*=10")
(assert-ctr (= (counter-value :rec.exit.reset) 2) "tick 1 must sync *rec-resets*=2")
(assert-ctr (= (counter-value :wait.rec.lock) 4) "tick 1 must sync *rec-lock-waits*=4")

;; Advance monotonic :rec totals before tick 2 and verify sync does not freeze at tick 1
(setq rec:*rec-fallback* 25
      rec:*rec-resets* 5
      rec:*rec-lock-waits* 9)
(format t "=== periodic stats tick 2 ===~%")
(counter-say-stats)
(assert-ctr (= (counter-value :rec.exit.fallback) 25) "tick 2 must refresh *rec-fallback*=25")
(assert-ctr (= (counter-value :rec.exit.reset) 5) "tick 2 must refresh *rec-resets*=5")
(assert-ctr (= (counter-value :wait.rec.lock) 9) "tick 2 must refresh *rec-lock-waits*=9")

(format t "=== selective summary ===~%")
(counter-say-summary)
(format t "=== selective table (one line) ===~%")
(counter-say-table)

;; Verify table line marks off counters explicitly as "=off:<unit>" and active ones as "=<val>:<unit>"
(let ((tbl (with-output-to-string (*standard-output*) (counter-say-table))))
  (assert-ctr (= (count #\Newline tbl) 1) "tool table must be exactly one line per run")
  (assert-ctr (search "rec.exit.fallback=25:exits" tbl) "table must contain rec.exit.fallback=25:exits")
  (assert-ctr (search "rec.exit.reset=5:exits" tbl) "table must contain rec.exit.reset=5:exits")
  (assert-ctr (search "wait.rec.lock=9:waits" tbl) "table must contain wait.rec.lock=9:waits")
  (assert-ctr (search "gpu.bytes.upload=65536:bytes" tbl) "table must contain gpu.bytes.upload=65536:bytes")
  (assert-ctr (search "wait.gpu.fence=off:waits" tbl) "table must mark off wait counter explicitly as off")
  (assert-ctr (search "job.idle.dispatch=off:jobs" tbl) "table must mark off idle counter explicitly as off"))

;;; ============================================================================
;;; 6. --help entries and schema table come directly out of DEFCOUNTER
;;; ============================================================================

(let ((help (with-output-to-string (*standard-output*) (counter-say-help)))
      (schema (counter-schema-text)))
  (dolist (want '("declared counters (--counters SPEC or --stats N):"
                  "rec.exit.fallback" "[exits, rec-exit]" "cost:"
                  "wait.gpu.fence" "[waits, wait]"
                  "wait.rec.lock" "[waits, wait]"
                  "job.idle.dispatch" "[jobs, idle-job]"
                  "gpu.bytes.upload" "[bytes, gpu-bytes]"))
    (assert-ctr (search want help) "--help missing ~S" want))
  (assert-ctr (search "counters-schema:" schema) "schema header missing")
  (assert-ctr (search "gpu.bytes.upload" schema) "schema missing gpu.bytes.upload")
  (format t "help+schema: OK (~D lines in help)~%" (count #\Newline help)))

;;; ============================================================================
;;; 7. Done-when audit (#4376): detect an unraised counter AND a raised-but-unshown counter
;;; ============================================================================

(defcounter :test.orphan.unraised
  :group :idle-job :unit "events"
  :reason "intentional test counter that nobody raises"
  :cost "1 u64 add (~1 ns)")

(defcounter :test.hidden.unshown
  :group :idle-job :unit "events"
  :reason "intentional test counter that is raised but never shown"
  :cost "1 u64 add (~1 ns)"
  :shown nil)

(with-counter-raisers :test-hidden-site
  (defun raise-hidden-test-counter ()
    (counter-inc :test.hidden.unshown :test-hidden-site)
    nil))
(raise-hidden-test-counter)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (multiple-value-bind (unraised unshown) (audit-counters)
    (format t "audit-catches: unraised=~(~{~A~^,~}~) unshown=~(~{~A~^,~}~)~%" unraised unshown)
    (assert-ctr (equal unraised '(:test.orphan.unraised))
                "audit-counters must catch :test.orphan.unraised, got ~S" unraised)
    (assert-ctr (equal unshown '(:test.hidden.unshown))
                "audit-counters must catch :test.hidden.unshown, got ~S" unshown)))

(format t "ALL DECLARED COUNTER CHECKS PASSED~%")

;; Final refusal check: CHECK-COUNTERS signals an error naming both faulty counters
(eval-when (:compile-toplevel :load-toplevel :execute)
  (check-counters))
