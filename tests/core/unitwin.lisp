;;;; unitwin.lisp - two units in windows of time (src/core/sched/unit.lisp), each on a thread that the test plays, and in turns.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host's lock and threads are the test's: HOST-SCHED-SELF says whose turn it is, and where the main processor waits
;;;; (HOST-SCHED-WAIT) a unit runs the next of its windows, as its thread would meanwhile. What a unit does in a window is a list
;;;; of calls of what it leaves; what the main processor does of them is printed with the time at which it does it.

(in-package :core)

(defparameter *time* 0)
(defparameter *todo* nil "((unit call ...) ...), a window's each, the next one first")
(defparameter *done* nil)
(defparameter *lines* 0)
(defparameter *self* sched:thread-max)
(defparameter *idle* 0)
(defparameter *apart* t)
(defparameter *told-sync* nil)
(defparameter *win-interleave* nil)

(defunit left
  :isa toy :cpu *toy* :step toy-step :code (+toy-code+ #x100 :read) :memory (((+ +toy-code+ #x1000) #x200 :read :write))
  :ran *toy-ran* :pages (#x10000 #x80000) :lost (setq *toy-lost* 1)
  :clock *time* :window 100 :span left-span :idle (= *idle* 1) :apart *apart*
  :leaves ((left-line :last ((line 4) op) (push (list :line line op) *done*))
           (left-wrote :each (at 64 (* 64 600)) (progn (incf *lines*) (when (< *lines* 4) (push (list :wrote at) *done*))))
           (left-told :once ()
             (progn
               (push :told *done*)
               (when *told-sync*
                 (let ((mode *told-sync*))
                   (setq *told-sync* nil)
                   (if (eq mode :rest) (units-rest) (left-sync))))))))
(defunit right
  :isa toy :cpu *toy* :step toy-step :code (+toy-code+ #x100 :read) :memory (((+ +toy-code+ #x1000) #x200 :read :write))
  :ran *toy-ran* :pages (#x10000 #x80000) :lost (setq *toy-lost* 1)
  :clock *time* :window 250 :span right-span :idle nil
  :leaves ((right-told :once () (push :right-told *done*))))
(sched:define-unit-windows left)
(sched:define-unit-windows right)

(defun play (unit now n)
  "UNIT runs N of the time, at NOW by its own clock: what stands in *TODO* for its next window"
  (push (list unit now n) *done*)
  (let ((entry (assoc unit *todo*)))
    (when entry
      (setq *todo* (remove entry *todo* :test #'eq :count 1))
      (dolist (call (rest entry))
        (case (first call)
          (line (left-line (second call) (third call)))
          (wrote (left-wrote (second call)))
          (lines (dotimes (k (second call)) (left-wrote (* 64 k))))
          (told (left-told))
          (right (right-told)))))))
(defun left-span (n) (incf *toy-ran* n) (play :left (left-now) n))
(defun right-span (n) (play :right (right-now) n))
(sched:define-unit-window-runs)

(declaim (notinline sched:host-sched-self sched::host-sched-start sched:host-sched-wait))
(defun sched:host-sched-self () *self*)
(defun sched::host-sched-start (who) (declare (ignore who)) 0)
(defun a-window ()
  "a unit's thread runs one window, the first unit first -> did one"
  (dotimes (u 2)
    (when (sched:os-unit-ready-p u)
      (sched:os-unit-begin u)
      (setq *self* (sched:unit-who u))
      (let ((n (sched:os-unit-run u 0))) (setq *self* sched:thread-max) (sched:os-unit-end u n))
      (return t))))
(defun sched:host-sched-wait (who usec)
  (declare (ignore usec))
  (cond
    (*win-interleave*
     ;; Another thread finishes its take while a new window is queued
     (setq *win-interleave* nil
           *left-taking* 0)
     (setf (aref *left-q-from* *left-q-tail*) 0
           (aref *left-q-quota* *left-q-tail*) 100
           *left-q-tail* (logand (+ *left-q-tail* 1) (- sched::+unit-lag+ 1))
           *left-q-count* (+ *left-q-count* 1)
           *left-in-flight* 1))
    ((a-window) t)
    (t (error "~D waits for nobody" who))))

(defun told (what) (format t "~5D ~A:~{ ~S~}~@[, ~D lines~]~%" *time* what (reverse *done*) (and (> *lines* 0) *lines*)) (setq *done* nil *lines* 0))
(defun start (host turns &rest todo)
  (setq sched:*sched-host* host *left-turns* turns *right-turns* turns *todo* todo *time* 0 *left-windows* 0 *right-windows* 0)
  (left-windows-reset) (right-windows-reset)
  (left-thread-start) (right-thread-start)
  (format t "host threads ~D, turns ~D: ~D ~D~%" host turns *left-thread* *right-thread*))
(defun on (n)
  (incf *time* n)
  (when (and (left-windowed-p) (>= *time* *left-edge*)) (left-at-edge))
  (when (and (right-windowed-p) (>= *time* *right-edge*)) (right-at-edge)))

;; on threads. Nothing of a window is done before it has ended and the main processor is at an edge, and then in :LEAVES' order,
;; the last of each line's; the second unit's edges are its own
(start 1 0 '(:left (told) (line 2 1) (line 0 1) (line 2 2) (wrote 70) (wrote 127) (wrote 128)) '(:left (line 0 2)) '(:right (right)))
(on 100) (told "the first edge")
(a-window) (told "its window")
(on 100) (told "the second edge")
(left-sync) (told "a touch")
(left-line 3 1) (left-wrote 100) (left-told) (told "the main processor itself")
(on 60) (right-sync) (told "the other's")
;; more lines than are kept: each there is. As many as are kept, those
(start 1 0 '(:left (lines 513)) '(:left (lines 512)))
(on 100) (left-sync) (told "513 lines")
(on 100) (left-sync) (told "512 lines")
;; nothing to run: no window, and one that begins now is owed nothing of before
(setq *idle* 1) (on 100) (told "idle") (setq *idle* 0)
(on 30) (left-from-now) (on 100) (left-sync) (told "from now")
;; a unit that does not come along: windows join, up to four, and the main processor waits when eight are there
(start 1 0)
(dotimes (k 31) (on 100)) (told "31 windows")
(left-caught-up) (right-caught-up) (told "caught up")
(format t "windows ~D ~D~%" *left-windows* *right-windows*)
;; a run that may not have one apart, and a host that starts no thread
(setq *apart* nil) (start 1 0) (setq *apart* t)
;; in turns: at once, and with the time at the window's end
(start 0 1 '(:left (told) (line 2 1) (line 2 2) (wrote 70)))
(on 100) (told "the first edge")
(on 50) (left-sync) (left-sync) (told "a touch")
(left-caught-up) (told "caught up")
(units-rest) (told "at rest")
;; in step the machine runs them
(start 0 0) (on 100) (left-sync) (told "in step")
;; leaf calling NAME-SYNC / UNITS-REST inside NAME-EDGE (Issue #5124 #1)
(start 1 0 '(:left (told)) '(:left (line 1 3)))
(on 100) (a-window) (setq *told-sync* :sync) (on 100)
(unless (and (= *left-taking* 0) (= *left-in-flight* 0) (= *left-q-count* 0))
  (error "unitwin leaf-sync state: taking=~D flying=~D count=~D" *left-taking* *left-in-flight* *left-q-count*))
(told "leaf sync in edge")
(start 1 0 '(:left (told)) '(:left (line 2 1)))
(on 100) (a-window) (setq *told-sync* :rest) (on 100)
(unless (and (= *left-taking* 0) (= *left-in-flight* 0) (= *left-q-count* 0))
  (error "unitwin leaf-rest state: taking=~D flying=~D count=~D" *left-taking* *left-in-flight* *left-q-count*))
(told "leaf rest in edge")
;; interleaved window queued while waiting on another thread's *taking* (Issue #5124 #2)
(start 1 0 '(:left (line 3 2)))
(setq *left-in-flight* 1 *left-taking* 4 *win-interleave* t)
(left-sync)
(unless (and (= *left-taking* 0) (= *left-in-flight* 0) (= *left-q-count* 0))
  (error "unitwin interleave state: taking=~D flying=~D count=~D" *left-taking* *left-in-flight* *left-q-count*))
(told "taking interleave")
;; stopped worker: NAME-EDGE at full ring (>= +unit-lag+) drains inline without overflowing (Phee #1/#6)
(start 1 0 '(:left (line 0 1)) '(:left (line 0 2)))
(setq sched:*sched-stop* sched:sched-stop-exit)
(dotimes (k 32) (on 100))
(unless (and (<= *left-q-count* sched::+unit-lag+) (> *left-windows* 0))
  (error "unitwin stopped edge did not drain at full ring: count=~D windows=~D" *left-q-count* *left-windows*))
(left-sync) (right-sync)
(unless (and (= *left-taking* 0) (= *left-in-flight* 0) (= *left-q-count* 0) (= *left-busy* 0)
             (= *right-in-flight* 0) (= *right-q-count* 0) (= *right-busy* 0))
  (error "unitwin stopped sync state: taking=~D flying=~D count=~D busy=~D" *left-taking* *left-in-flight* *left-q-count* *left-busy*))
(setq sched:*sched-stop* sched:sched-stop-running)
(told "stopped edge drain")
