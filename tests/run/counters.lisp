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
;;; 1. Built-in 4 bottleneck groups pass the unraised/unshown audit cleanly
;;; ============================================================================

(eval-when (:compile-toplevel :load-toplevel :execute)
  (multiple-value-bind (unraised unshown) (audit-counters)
    (assert-ctr (null unraised) "built-in counters have unraised entries: ~S" unraised)
    (assert-ctr (null unshown) "built-in counters have unshown entries: ~S" unshown)
    (assert-ctr (check-counters) "check-counters must succeed on built-in counters"))
  (let ((names (mapcar #'lib::cdesc-name (active-counters)))
        (groups (remove-duplicates (mapcar #'lib::cdesc-group (active-counters)))))
    (dolist (g '(:rec-exit :wait :idle-job :gpu-bytes))
      (assert-ctr (member g groups :test #'eq) "missing required bottleneck group ~S" g))
    (format t "builtin-counters: ~D active across ~D groups, audit=OK~%"
            (length names) (length groups))))

;;; ============================================================================
;;; 2. Zero-cost when off: values stay 0 and delta expressions are not evaluated
;;; ============================================================================

(defparameter *side-effect-hits* 0)
(defun bump-side-effect (x)
  (declare (type u64 x))
  (setq *side-effect-hits* (+ *side-effect-hits* 1))
  x)

(counter-disable-all)
(counter-reset)
(counter-add :gpu.bytes.upload (bump-side-effect 4096) :test-off-check)
(counter-rec-exit-fallback 5)
(counter-wait-gpu 9000)
(counter-job-idle-worker 3)
(assert-ctr (= *side-effect-hits* 0) "counter-add must not evaluate delta when counters are off")
(assert-ctr (= (counter-value :gpu.bytes.upload) 0) "upload bytes must stay 0 when off")
(assert-ctr (= (counter-value :rec.exit.fallback) 0) "fallback exits must stay 0 when off")
(assert-ctr (= (counter-value :wait.gpu.fence) 0) "gpu waits must stay 0 when off")
(assert-ctr (= (counter-value :job.idle.worker) 0) "idle worker jobs must stay 0 when off")
(let ((silent (with-output-to-string (*standard-output*)
                (counter-say-summary)
                (counter-say-stats)
                (counter-say-table))))
  (assert-ctr (= (length silent) 0) "off counters must print nothing, got ~S" silent))
(format t "off-path: side-effects=~D output-bytes=0 OK~%" *side-effect-hits*)

;;; ============================================================================
;;; 3. Selective enabling via KIT_COUNTERS (group + name) -> summary, --stats,
;;;    one-line tool table (off counters explicitly say "off", never silent 0)
;;; ============================================================================

(setf (gethash "COUNTERS" *ref-host-settings*) "rec-exit,gpu.bytes.upload")
(remhash "STATS" *ref-host-settings*)
(counter-init)
(counter-reset)
(assert-ctr (= (counter-on-p :rec.exit.fallback) 1) "rec-exit group must enable rec.exit.fallback")
(assert-ctr (= (counter-on-p :rec.exit.reset) 1) "rec-exit group must enable rec.exit.reset")
(assert-ctr (= (counter-on-p :gpu.bytes.upload) 1) "explicit name must enable gpu.bytes.upload")
(assert-ctr (= (counter-on-p :gpu.bytes.readback) 0) "unlisted gpu.bytes.readback must stay off")
(assert-ctr (= (counter-on-p :wait.gpu.fence) 0) "unlisted wait.gpu.fence must stay off")

(counter-rec-exit-fallback 12)
(counter-rec-exit-branch 4)
(counter-gpu-upload (bump-side-effect 65536))
(counter-gpu-readback 8192) ; off -> stays 0
(assert-ctr (= *side-effect-hits* 1) "enabled counter evaluates delta once")
(assert-ctr (= (counter-value :gpu.bytes.readback) 0) "disabled slot stays 0")

(format t "=== selective summary ===~%")
(counter-say-summary)
(format t "=== selective stats ===~%")
(counter-say-stats)
(format t "=== selective table (one line) ===~%")
(counter-say-table)

;; Verify table line marks off counters explicitly as "=off:<unit>" and active ones as "=<val>:<unit>"
(let ((tbl (with-output-to-string (*standard-output*) (counter-say-table))))
  (assert-ctr (= (count #\Newline tbl) 1) "tool table must be exactly one line per run")
  (assert-ctr (search "rec.exit.fallback=12:exits" tbl) "table must contain rec.exit.fallback=12:exits")
  (assert-ctr (search "gpu.bytes.upload=65536:bytes" tbl) "table must contain gpu.bytes.upload=65536:bytes")
  (assert-ctr (search "gpu.bytes.readback=off:bytes" tbl) "table must mark off counter explicitly as off")
  (assert-ctr (search "wait.gpu.fence=off:waits" tbl) "table must mark off wait counter explicitly as off"))

;;; ============================================================================
;;; 4. --stats N (KIT_STATS) enables all declared counters and wires prof.lisp
;;; ============================================================================

(remhash "COUNTERS" *ref-host-settings*)
(setf (gethash "STATS" *ref-host-settings*) "60")
(counter-init)
(counter-reset)
(prof-reset)
(prof-enable 60)
(prof-record-upload 32768)
(prof-record-wait 1 2500000)
(prof-record-dispatch-skip 2)
(assert-ctr (= (counter-value :gpu.bytes.upload) 32768) "prof-record-upload raises gpu.bytes.upload")
(assert-ctr (= (counter-value :wait.gpu.fence) 1) "prof-record-wait raises wait.gpu.fence")
(assert-ctr (= (counter-value :wait.gpu.fence.ns) 2500000) "prof-record-wait raises wait.gpu.fence.ns")
(assert-ctr (= (counter-value :job.idle.dispatch) 1) "prof-record-dispatch-skip raises job.idle.dispatch")
(format t "stats-bridge: upload=~D waits=~D wait-ns=~D idle-disp=~D OK~%"
        (counter-value :gpu.bytes.upload) (counter-value :wait.gpu.fence)
        (counter-value :wait.gpu.fence.ns) (counter-value :job.idle.dispatch))

;;; ============================================================================
;;; 5. --help entries and schema table come directly out of DEFCOUNTER
;;; ============================================================================

(let ((help (with-output-to-string (*standard-output*) (counter-say-help)))
      (schema (counter-schema-text)))
  (dolist (want '("declared counters (--counters SPEC or --stats N):"
                  "rec.exit.fallback" "[exits, rec-exit]" "cost:"
                  "wait.gpu.fence" "[waits, wait]"
                  "job.idle.dispatch" "[jobs, idle-job]"
                  "gpu.bytes.upload" "[bytes, gpu-bytes]"))
    (assert-ctr (search want help) "--help missing ~S" want))
  (assert-ctr (search "counters-schema:" schema) "schema header missing")
  (assert-ctr (search "gpu.bytes.upload" schema) "schema missing gpu.bytes.upload")
  (format t "help+schema: OK (~D lines in help)~%" (count #\Newline help)))

;;; ============================================================================
;;; 6. Done-when audit (#4376): detect an unraised counter AND a raised-but-unshown counter
;;; ============================================================================

;; Declare one counter that nobody raises, and one counter raised with :shown nil
(defcounter :test.orphan.unraised
  :group :idle-job :unit "events"
  :reason "intentional test counter that nobody raises"
  :cost "1 u64 add (~1 ns)")

(defcounter :test.hidden.unshown
  :group :idle-job :unit "events"
  :reason "intentional test counter that is raised but never shown"
  :cost "1 u64 add (~1 ns)"
  :shown nil)

(defcounter-raiser raise-hidden-test-counter :test.hidden.unshown)
(raise-hidden-test-counter 1)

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
