;;;; unit.lisp - a machine's units (DEFUNIT, core/unit.lisp): windowed processors and queued item streams, planned by CORE:CONCPLAN.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine declares its units once with DEFUNIT (src/core/unit.lisp):
;;;;   1. Windowed ISA units (:isa, :span, :clock, :window): small processors beside the main one running in windows
;;;;      of guest time (DEFINE-UNIT-WINDOWS).
;;;;   2. Stream units (:body, :items, :batch, :arity): non-ISA work queues (GPU draw/raster, audio mix, DMA) running
;;;;      queued host-function items in bounded batches (DEFINE-UNIT-STREAM).
;;;;
;;;; Both kinds consult CORE:CONCPLAN (SCHED-CONC-UNIT-WANT-THREAD-P, OS-UNIT-ROLE, SCHED-CONC-SYNC-SPIN-BUDGET,
;;;; SCHED-CONC-OBSERVE-WAIT) at start and syncpoints:
;;;;   * On builds without :threads-host, stream push expands directly to BODY and sync to NIL (zero overhead).
;;;;   * Under --deterministic, 1-core, threadless, or micro-work hosts, concplan resolves to +CC-EXEC-FIBER+
;;;;     (inline/turns, zero worker threads spawned).
;;;;   * On multi-core / 2-SMT hosts when parallelism pays, each unit spawns its worker thread pinned by its
;;;;     declared :ROLE (:compute / :latency / :io-wait) and drains at NAME-SYNC / NAME-THREAD-REST.
;;;;
;;;; What the unit changes of the main processor's state stands in its declaration (:LEAVES), each with the FORM that does it on
;;;; the main processor's thread. On the unit's thread it waits for the edge or syncpoint, by its KIND:
;;;;
;;;;   (NAME :last ((KEY N) VALUE) FORM)   the last VALUE (1 to 255) for each KEY below N
;;;;   (NAME :each (AT BYTES END) FORM)    each line of BYTES that an AT lies in, once; every line below END when they were
;;;;                                       more than +UNIT-LEFT-LINES+
;;;;   (NAME :once () FORM)                once, however often
;;;;
;;;; in the order of the declaration. Everywhere else (NAME ...) is FORM at once.
;;;;
;;;; DEFINE-UNIT-WINDOWS (for windowed ISA units) and DEFINE-UNIT-STREAM (for stream units) declare each unit's
;;;; state and macros before callers; DEFINE-UNIT-RUNS (alias DEFINE-UNIT-WINDOW-RUNS) generates all worker hooks
;;;; (OS-UNIT-READY-P, OS-UNIT-BEGIN, OS-UNIT-RUN, OS-UNIT-END, OS-UNIT-ROLE) and NAME-THREAD-START / sync helpers.

(in-package :sched)

(defconstant +unit-lag+ 8 "windows that a unit may be behind before the main processor waits, a power of two")
(defconstant +unit-left-lines+ 512 "lines that windows leave one by one")
(defconstant +unit-joined+ 4 "windows that one still waiting may grow to: fewer wakes, and no first window later")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun unit-number (name) (position name (units-scheduled)))
  (defun unit-threaded-form (name)
    "T in a run that has the unit on its own thread; nil in a build without them"
    (and (member :threads-host (core::build-features)) `(= ,(unit-symbol name "*~A-THREAD*") 1)))
  (defun unit-defer-form (name)
    "T on the unit's own worker thread or while running its body/span inline on the calling thread
     (each host thread only ever reads/writes its own slot in *NAME-INLINE*, so this is race-free)"
    (let ((threaded (unit-threaded-form name)))
      (and threaded
           `(and ,threaded
                 (or (= (host-sched-self) (unit-who ,(unit-number name)))
                     (= (aref ,(unit-symbol name "*~A-INLINE*") (host-sched-self)) 1))))))
  (defun unit-worker-active-form ()
    "T under sched_lock when unit workers can make progress (neither stopped nor world-stopped)"
    '(and (= *sched-stop* sched-stop-running) (= *sched-world-stop* 0)))

  (defun unit-wait-form (uid waiters test &optional taking)
    "Under sched_lock: wait while TEST holds on the calling host thread's own slot (working for
     thread-max, guest host threads, and unit worker threads), coordinating with *SCHED-UNLOCKED* /
     *SCHED-WORLD-STOP* when a non-main thread (/= thread-max) waits inside an unlocked slice without
     owning TAKING, using CORE:CONCPLAN's bounded spin-before-sleep budget when priced, and feeding the
     observed wait duration into unit UID's disjoint EWMA wait-kind slot (16..31)."
    (let ((w-me (gensym "ME"))
          (w-rel (gensym "REL"))
          (w-kind (gensym "WK"))
          (w-t0 (gensym "T0"))
          (w-t1 (gensym "T1"))
          (w-dt (gensym "DT"))
          (w-bud (gensym "BUD"))
          (w-mhz (gensym "MHZ"))
          (w-left (gensym "LEFT"))
          (w-way (gensym "WAY"))
          (w-sl (gensym "SL")))
      `(let ((,w-me (host-sched-self))
             (,w-rel 0))
         (declare (type (unsigned-byte 32) ,w-me) (type (unsigned-byte 8) ,w-rel))
         ;; Any non-main thread (/= thread-max: guest host thread or unit worker, both counted in
         ;; *sched-unlocked*) entering from an unlocked slice must mark itself at a safe point
         ;; (*sched-unlocked* - 1) before waiting or yielding to a stop-the-world owner — unless it
         ;; currently owns *NAME-TAKING* (parking while owning *NAME-TAKING* would deadlock the
         ;; stop-the-world owner waiting in units-rest / NAME-WAIT).
         (when (and (/= ,w-me thread-max)
                    (> *sched-unlocked* 0)
                    (not (and (= *sched-world-stop* 1) (= *sched-world-who* ,w-me)))
                    ,@(when taking `((/= ,taking (+ ,w-me 1))))
                    (or ,test (= *sched-world-stop* 1)))
           (setq ,w-rel 1)
           (sched-host-relocked))
         (when ,test
           (let* ((,w-kind (sched-conc-unit-wait-kind ,uid))
                  (,w-t0 (host-sched-usec))
                  (,w-bud (sched-conc-sync-spin-budget ,w-kind))
                  (,w-mhz (wait-price (guest-timeout) :mhz)))
             (declare (type (unsigned-byte 8) ,w-kind)
                      (type (unsigned-byte 32) ,w-mhz)
                      (type (unsigned-byte 64) ,w-t0 ,w-bud))
             (when (and (> ,w-bud 0) (> ,w-mhz 0))
               (let ((,w-left ,w-bud)
                     (,w-way (if (> (ccrt-mwait-turn-ns *sched-conc-table*) 0)
                                 wait-way-spin-mwaitx
                                 wait-way-spin-pause)))
                 (declare (type (unsigned-byte 64) ,w-left) (type (unsigned-byte 8) ,w-way))
                 (loop while (and (> ,w-left 0) ,test) do
                   (let ((,w-sl (min ,w-left 1000)))
                     (declare (type (unsigned-byte 64) ,w-sl))
                     (sched-lock-leave)
                     (host-wait-run ,w-sl ,w-way ,w-mhz)
                     (sched-lock-enter +sched-lc-unit-sync+)
                     (setq ,w-left (- ,w-left ,w-sl))))
                 (unless ,test
                   (setq *sched-conc-spin-hits* (+ *sched-conc-spin-hits* 1)))))
             (when ,test
               (setq ,waiters (+ ,waiters 1))
               (loop while ,test do (sched-lock-wait ,w-me 0 +sched-lc-unit-sync+))
               (setq ,waiters (- ,waiters 1)))
             (let* ((,w-t1 (host-sched-usec))
                    (,w-dt (min (if (> ,w-t1 ,w-t0) (- ,w-t1 ,w-t0) 1) #xFFFFFFFF)))
               (declare (type (unsigned-byte 64) ,w-t1 ,w-dt))
               (sched-conc-observe-wait ,w-kind (* ,w-dt 1000) 1))))
         (when (= ,w-rel 1)
           (loop while (= *sched-world-stop* 1) do (sched-lock-wait ,w-me 0 +sched-lc-unit-sync+))
           (setq *sched-unlocked* (+ *sched-unlocked* 1))))))

  (defun unit-left-var (unit left stage &optional (what ""))
    "a variable of LEFT: at STAGE own the unit's in its window, done of the windows that ended, taken the main processor's copy"
    (intern (format nil "*~A-~A~A*" (symbol-name (first left)) (symbol-name stage) what) (unit-get unit :package)))

  (defun unit-left-vars (unit)
    "((variable type value) ...) for all that UNIT leaves"
    (loop for left in (unit-get unit :leaves)
          append (loop for stage in '(own done taken)
                       append (ecase (second left)
                                (:last (let ((n (second (first (third left)))))
                                         `((,(unit-left-var unit left stage) (simple-array (unsigned-byte 8) (,n)) (make-array ,n :element-type '(unsigned-byte 8) :initial-element 0)))))
                                (:each `((,(unit-left-var unit left stage) (simple-array (unsigned-byte 32) (,+unit-left-lines+))
                                          (make-array ,+unit-left-lines+ :element-type '(unsigned-byte 32) :initial-element 0))
                                         (,(unit-left-var unit left stage "-N") (unsigned-byte 32) 0)
                                         (,(unit-left-var unit left stage "-FULL") (unsigned-byte 8) 0)))
                                (:once `((,(unit-left-var unit left stage) (unsigned-byte 8) 0)))))))

  (defun unit-left-args (left)
    "its arguments, ((name type) ...)"
    (let ((args (third left)))
      (ecase (second left)
        (:last `((,(first (first args)) (unsigned-byte 8)) (,(second args) (unsigned-byte 8))))
        (:each `((,(first args) (unsigned-byte 32))))
        (:once nil))))

  (defun unit-left-do (left values)
    "its FORM, for VALUES"
    (let ((args (unit-left-args left)))
      (if args
          `(let ,(loop for (name) in args for v in values collect (list name v))
             (declare ,@(loop for (name type) in args collect `(type ,type ,name)))
             ,(fourth left))
          (fourth left))))

  (defun unit-left-stage (unit left)
    "the function that has LEFT wait on UNIT's thread, by its body"
    (let ((own (unit-left-var unit left 'own)) (n (unit-left-var unit left 'own "-N")) (full (unit-left-var unit left 'own "-FULL")) (names (mapcar #'first (unit-left-args left))))
      (ecase (second left)
        (:last `((setf (aref ,own ,(first names)) ,(second names))))
        (:each `((let ((line (logand ,(first names) ,(- #x100000000 (second (third left))))))
                   (declare (type (unsigned-byte 32) line))
                   (unless (and (> ,n 0) (= (aref ,own (- ,n 1)) line))
                     (if (< ,n +unit-left-lines+)
                         (setf (aref ,own ,n) line ,n (+ ,n 1))
                         (setq ,full 1))))))
        (:once `((setq ,own 1))))))

  (defun unit-left-function (unit left) (intern (format nil "~A-WAITS" (symbol-name (first left))) (unit-get unit :package)))

  (defun unit-left-ended (unit left pending)
    "the lock held, a window ended: what waited goes to that of the windows before"
    (flet ((v (stage &optional (what "")) (unit-left-var unit left stage what)))
      (ecase (second left)
        (:last `(dotimes (k ,(second (first (third left))))
                  (let ((value (aref ,(v 'own) k)))
                    (declare (type (unsigned-byte 8) value))
                    (unless (= value 0) (setf (aref ,(v 'done) k) value (aref ,(v 'own) k) 0 ,pending 1)))))
        (:each `(progn
                  (when (= ,(v 'own "-FULL") 1) (setq ,(v 'done "-FULL") 1 ,(v 'own "-FULL") 0 ,(v 'own "-N") 0 ,pending 1))
                  (when (> ,(v 'own "-N") 0)
                    (setq ,pending 1)
                    (when (= ,(v 'done "-FULL") 0)
                      (dotimes (k ,(v 'own "-N"))
                        (let ((line (aref ,(v 'own) k)) (n ,(v 'done "-N")))
                          (declare (type (unsigned-byte 32) line n))
                          (unless (and (> n 0) (= (aref ,(v 'done) (- n 1)) line))
                            (if (< n +unit-left-lines+)
                                (setf (aref ,(v 'done) n) line ,(v 'done "-N") (+ n 1))
                                (setq ,(v 'done "-FULL") 1))))))
                    (setq ,(v 'own "-N") 0))))
        (:once `(when (= ,(v 'own) 1) (setq ,(v 'done) 1 ,(v 'own) 0 ,pending 1))))))

  (defun unit-left-taken (unit left)
    "the lock held: what the windows left, to the main processor's copy"
    (flet ((v (stage &optional (what "")) (unit-left-var unit left stage what)))
      (ecase (second left)
        (:last `(dotimes (k ,(second (first (third left)))) (setf (aref ,(v 'taken) k) (aref ,(v 'done) k) (aref ,(v 'done) k) 0)))
        (:each `(progn
                  (setq ,(v 'taken "-FULL") ,(v 'done "-FULL") ,(v 'taken "-N") ,(v 'done "-N"))
                  (when (= ,(v 'done "-FULL") 0) (dotimes (k ,(v 'done "-N")) (setf (aref ,(v 'taken) k) (aref ,(v 'done) k))))
                  (setq ,(v 'done "-FULL") 0 ,(v 'done "-N") 0)))
        (:once `(setq ,(v 'taken) ,(v 'done) ,(v 'done) 0)))))

  (defun unit-left-done (unit left)
    "on the main processor's thread, no lock held: the FORMs of its copy"
    (flet ((v (&optional (what "")) (unit-left-var unit left 'taken what)))
      (ecase (second left)
        (:last `(dotimes (k ,(second (first (third left))))
                  (let ((value (aref ,(v) k)))
                    (declare (type (unsigned-byte 8) value))
                    (unless (= value 0)
                      (setf (aref ,(v) k) 0)
                      ,(unit-left-do left '(k value))))))
        (:each (destructuring-bind (bytes end) (rest (third left))
                 (let ((shift (- (integer-length bytes) 1)))
                   `(progn
                      (if (= ,(v "-FULL") 1)
                          (dotimes (k (ash ,end ,(- shift))) ,(unit-left-do left `((ash k ,shift))))
                          (dotimes (k ,(v "-N")) ,(unit-left-do left `((aref ,(v) k)))))
                      (setq ,(v "-N") 0 ,(v "-FULL") 0)))))
        (:once `(when (= ,(v) 1) (setq ,(v) 0) ,(unit-left-do left nil)))))))

(defmacro define-unit-windows (name)
  "see the header"
  (unless (and (eq (unit-kind name) :isa) (unit-get name :span))
    (error "define-unit-windows: unit ~A is not a windowed :isa unit" name))
  (flet ((s (fmt) (unit-symbol name fmt)))
    (let* ((u8 '(unsigned-byte 8)) (u32 '(unsigned-byte 32)) (u64 '(unsigned-byte 64))
           (times `(make-array ,+unit-lag+ :element-type '(unsigned-byte 64) :initial-element 0))
           (window (s "+~A-WINDOW+")) (thread (s "*~A-THREAD*")) (given (s "*~A-GIVEN*")) (edge (s "*~A-EDGE*"))
           (vars `((,thread ,u8 0) (,(s "*~A-TURNS*") ,u8 0) (,(s "*~A-IN-FLIGHT*") ,u8 0) (,(s "*~A-WINDOWS*") ,u64 0)
                   ;; the time up to which the unit was given its windows, and the one it runs: from when, and how much
                   (,edge ,u64 ,window) (,given ,u64 0) (,(s "*~A-FROM*") ,u64 0) (,(s "*~A-QUOTA*") ,u64 0)
                   ;; the machinery's lock guards these: active turn, per-thread inline flags, waiting callers, serialized :leaves take (host-sched-self + 1), pending leaves, queued windows
                   (,(s "*~A-BUSY*") ,u8 0)
                   (,(s "*~A-INLINE*") (simple-array ,u8 (,(+ thread-max 1 unit-max))) (make-array ,(+ thread-max 1 unit-max) :element-type '(unsigned-byte 8) :initial-element 0))
                   (,(s "*~A-WAITERS*") ,u32 0) (,(s "*~A-TAKING*") ,u32 0) (,(s "*~A-PENDING*") ,u8 0)
                   (,(s "*~A-Q-HEAD*") ,u8 0) (,(s "*~A-Q-TAIL*") ,u8 0) (,(s "*~A-Q-COUNT*") ,u8 0)
                   (,(s "*~A-Q-FROM*") (simple-array ,u64 (,+unit-lag+)) ,times) (,(s "*~A-Q-QUOTA*") (simple-array ,u64 (,+unit-lag+)) ,times)
                   ,@(unit-left-vars name)))
           (threaded (unit-threaded-form name)) (defer (unit-defer-form name)))
      `(progn
         (defconstant ,window ,(unit-get name :window))
         (declaim ,@(loop for (var type) in vars collect `(type ,type ,var)))
         ,@(loop for (var nil value) in vars collect `(defparameter ,var ,value))
         (define-run-variables ,@(mapcar #'first vars))
         (defun ,(s "~A-WINDOWS-RESET") ()
           ,@(when threaded `((sched-lock-enter +sched-lc-unit-sync+)))
           ,@(loop for (var type value) in vars
                   unless (member var (list thread (s "*~A-TURNS*") (s "*~A-WINDOWS*")))
                     collect (if (eq (first type) 'simple-array) `(dotimes (k ,(first (third type))) (setf (aref ,var k) 0)) `(setq ,var ,value)))
           ,@(when threaded `((sched-lock-leave)))
           nil)
         (defmacro ,(s "~A-THREADED-P") () ',threaded)
         (defmacro ,(s "~A-WINDOWED-P") () '(/= ,thread 0))
         (defmacro ,(s "~A-SIDE-P") () ',defer)
         (defmacro ,(s "~A-NOW") () ',(if defer `(if ,defer ,(s "*~A-FROM*") ,(unit-get name :clock)) (unit-get name :clock)))
         (defmacro ,(s "~A-FROM-NOW") () '(setq ,given ,(unit-get name :clock) ,edge (+ ,(unit-get name :clock) ,window)))
         (defmacro ,(s "~A-THREAD-REST") () ',(and threaded `(when ,threaded (,(s "~A-WAIT")))))
         (defmacro ,(s "~A-SYNC") () '(when (/= ,thread 0) (if ,threaded (,(s "~A-WAIT")) (,(s "~A-TURN")))))
         (defmacro ,(s "~A-AT-EDGE") () '(if ,threaded (,(s "~A-EDGE")) (,(s "~A-TURN"))))
         (defmacro ,(s "~A-CAUGHT-UP") () '(when (/= ,thread 0) (if ,threaded (progn (,(s "~A-EDGE")) (,(s "~A-WAIT"))) (,(s "~A-TURN")))))
         ,@(loop for left in (unit-get name :leaves)
                 for args = (unit-left-args left)
                 for given = (subseq '(one two) 0 (length args))
                 collect `(defun ,(unit-left-function name left) ,(mapcar #'first args)
                            (declare ,@(loop for (arg type) in args collect `(type ,type ,arg)))
                            ,@(unit-left-stage name left)
                            nil)
                 collect `(defmacro ,(first left) ,given
                            (unit-left-call ',name ',(first left) (list ,@given))))))))

(defmacro define-unit-stream (name)
  "declare state and macros for a :STREAM unit NAME (DEFUNIT :body ...), in its package"
  (unless (eq (unit-kind name) :stream)
    (error "define-unit-stream: unit ~A is not a :stream unit" name))
  (flet ((s (fmt) (unit-symbol name fmt)))
    (let* ((u8 '(unsigned-byte 8)) (u32 '(unsigned-byte 32)) (u64 '(unsigned-byte 64))
           (cap (unit-get name :items))
           (batch (unit-get name :batch))
           (arity (unit-get name :arity))
           (body (unit-get name :body))
           (threaded (unit-threaded-form name))
           (defer (unit-defer-form name))
           (thread (s "*~A-THREAD*")) (flying (s "*~A-IN-FLIGHT*")) (taking (s "*~A-TAKING*"))
           (submitted (s "*~A-SUBMITTED*")) (completed (s "*~A-COMPLETED*")) (syncs (s "*~A-SYNCS*"))
           (params (loop for k below arity collect (intern (format nil "A~D" k) (unit-get name :package))))
           (q-arrs (when threaded
                     (loop for k below arity
                           collect `(,(s (format nil "*~~A-Q-A~D*" k)) (simple-array ,u64 (,cap))
                                     (make-array ,cap :element-type '(unsigned-byte 64) :initial-element 0)))))
           (b-arrs (when threaded
                     (loop for k below arity
                           collect `(,(s (format nil "*~~A-B-A~D*" k)) (simple-array ,u64 (,batch))
                                     (make-array ,batch :element-type '(unsigned-byte 64) :initial-element 0)))))
           (vars `((,thread ,u8 0) (,flying ,u8 0) (,submitted ,u64 0) (,completed ,u64 0) (,syncs ,u64 0)
                   ,@(when threaded
                       `((,(s "*~A-BUSY*") ,u8 0)
                         (,(s "*~A-INLINE*") (simple-array ,u8 (,(+ thread-max 1 unit-max))) (make-array ,(+ thread-max 1 unit-max) :element-type '(unsigned-byte 8) :initial-element 0))
                         (,(s "*~A-WAITERS*") ,u32 0) (,taking ,u32 0)
                         (,(s "*~A-PENDING*") ,u8 0)
                         (,(s "*~A-Q-HEAD*") ,u32 0) (,(s "*~A-Q-TAIL*") ,u32 0) (,(s "*~A-Q-COUNT*") ,u32 0)
                         (,(s "*~A-B-N*") ,u32 0)
                         ,@q-arrs ,@b-arrs
                         ,@(unit-left-vars name))))))
      `(progn
         (defconstant ,(s "+~A-ITEMS+") ,cap)
         (defconstant ,(s "+~A-BATCH+") ,batch)
         (declaim ,@(loop for (var type) in vars collect `(type ,type ,var)))
         ,@(loop for (var nil value) in vars collect `(defparameter ,var ,value))
         (define-run-variables ,@(mapcar #'first vars))
         (defun ,(s "~A-STREAM-RESET") ()
           "the machine's reset, after NAME-SYNC"
           ,@(when threaded `((sched-lock-enter +sched-lc-unit-sync+)))
           ,@(loop for (var type value) in vars
                   unless (eq var thread)
                     collect (if (eq (first type) 'simple-array)
                                 `(dotimes (k ,(first (third type))) (setf (aref ,var k) 0))
                                 `(setq ,var ,value)))
           ,@(when threaded `((sched-lock-leave)))
           nil)
         (defmacro ,(s "~A-THREADED-P") () ',threaded)
         (defmacro ,(s "~A-SIDE-P") () ',defer)
         (defmacro ,(s "~A-THREAD-REST") () ',(and threaded `(when ,threaded (,(s "~A-WAIT")))))
         (defmacro ,(s "~A-SYNC") () ',(and threaded `(when ,threaded (,(s "~A-WAIT")))))
         (defmacro ,(s "~A-PUSH") ,params
           ,(if threaded
                `(list 'if ',threaded
                       (list ',(s "~A-ENQUEUE") ,@params)
                       (list 'progn
                             (list 'setq ',submitted (list '+ ',submitted 1) ',completed (list '+ ',completed 1))
                             (list ',body ,@params)
                             nil))
                `(list 'progn
                       (list 'setq ',submitted (list '+ ',submitted 1) ',completed (list '+ ',completed 1))
                       (list ',body ,@params)
                       nil)))
         ,@(loop for left in (unit-get name :leaves)
                 for args = (unit-left-args left)
                 for given = (subseq '(one two) 0 (length args))
                 append (if threaded
                            `((defun ,(unit-left-function name left) ,(mapcar #'first args)
                                (declare ,@(loop for (arg type) in args collect `(type ,type ,arg)))
                                ,@(unit-left-stage name left)
                                nil)
                              (defmacro ,(first left) ,given
                                (unit-left-call ',name ',(first left) (list ,@given))))
                            `((defmacro ,(first left) ,given
                                (unit-left-call ',name ',(first left) (list ,@given))))))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun unit-left-call (unit name values)
    "(NAME VALUES) as it is written: at once, or staged on UNIT's worker thread / inline drain"
    (let ((left (assoc name (unit-get unit :leaves))) (defer (unit-defer-form unit)))
      (if defer
          `(if ,defer (,(unit-left-function unit left) ,@values) ,(unit-left-do left values))
          (unit-left-do left values))))

  (defun unit-window-functions (name)
    "the main processor's side for a windowed ISA unit"
    (flet ((s (fmt) (unit-symbol name fmt)))
      (let ((clock (unit-get name :clock)) (idle (unit-get name :idle)) (leaves (unit-get name :leaves)) (window (s "+~A-WINDOW+"))
            (thread (s "*~A-THREAD*")) (turns (s "*~A-TURNS*")) (flying (s "*~A-IN-FLIGHT*")) (windows (s "*~A-WINDOWS*")) (edge (s "*~A-EDGE*")) (given (s "*~A-GIVEN*"))
            (busy (s "*~A-BUSY*")) (inline (s "*~A-INLINE*"))
            (waiters (s "*~A-WAITERS*")) (taking (s "*~A-TAKING*")) (pending (s "*~A-PENDING*"))
            (head (s "*~A-Q-HEAD*")) (tail (s "*~A-Q-TAIL*")) (count (s "*~A-Q-COUNT*")) (q-from (s "*~A-Q-FROM*")) (q-quota (s "*~A-Q-QUOTA*"))
            (ufrom (s "*~A-FROM*")) (uquota (s "*~A-QUOTA*"))
            (defer (unit-defer-form name))
            (active-w (unit-worker-active-form))
            (ntasks (+ 1 (length (units-scheduled))))
            (work-ns (or (unit-get name :work-ns) 50000))
            (switches (or (unit-get name :switches) 1))
            (uid (unit-number name)))
        `((defun ,(s "~A-DRAIN-LOCKED") ()
            "the lock held: what the windows that ended left, to the main processor's copy -> 1 if any"
            (if (= ,pending 0)
                0
                (progn ,@(loop for l in leaves collect (unit-left-taken name l)) (setq ,pending 0) 1)))
          (defun ,(s "~A-TAKE") () ,@(loop for l in leaves collect (unit-left-done name l)) nil)
          (defun ,(s "~A-DRAIN-INLINE-LOCKED") ()
            "the lock held, worker parked (stopped or world-stopped): wait for any active turn to end,
             then drain queued windows inline with *NAME-BUSY*=1 and *NAME-INLINE*[tid]=1 so :LEAVES stage
             into *DONE* in FIFO order without overflowing the ring or racing with a woken worker"
            (let ((tid (host-sched-self)))
              (declare (type (unsigned-byte 32) tid))
              ,(unit-wait-form uid waiters `(or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)) taking)
              (loop while (and (> ,count 0) (not ,active-w)) do
                (if (or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0))
                    ,(unit-wait-form uid waiters `(or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)) taking)
                    (progn
                      (let ((f (aref ,q-from ,head))
                            (q (aref ,q-quota ,head)))
                        (declare (type (unsigned-byte 64) f q))
                        (setq ,head (logand (+ ,head 1) (- +unit-lag+ 1))
                              ,count (- ,count 1)
                              ,ufrom f
                              ,uquota q
                              ,busy 1)
                        (setf (aref ,inline tid) 1)
                        (sched-lock-leave)
                        (,(unit-get name :span) (wrap 32 q))
                        (sched-lock-enter +sched-lc-unit-sync+)
                        (setf (aref ,inline tid) 0)
                        ,@(loop for l in leaves collect (unit-left-ended name l pending))
                        (setq ,windows (+ ,windows 1)
                              ,busy 0)
                        (when (> ,waiters 0) (sched-lock-broadcast)))
                      ,(unit-wait-form uid waiters `(or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)) taking))))
              (when (and (> ,count 0) ,active-w) (sched-unit-wake ,uid)))
            nil)
          (defun ,(s "~A-WAIT") ()
            "the main processor's thread: all windows end, and what they left is done (no-op from the unit's own thread)"
            (when ,(if defer `(not ,defer) t)
              (let ((has 0) (me (+ (host-sched-self) 1)))
                (declare (type (unsigned-byte 8) has) (type (unsigned-byte 32) me))
                (sched-lock-enter +sched-lc-unit-sync+)
                (if (and (= ,flying 0) (= ,taking 0))
                    (sched-lock-leave)
                    (progn
                      (loop while (or (> ,count 0) (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)
                                      (and (/= ,taking 0) (/= ,taking me))) do
                        (if ,active-w
                            ,(unit-wait-form uid waiters
                               `(or (and ,active-w (or (> ,count 0) (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)))
                                    (and (/= ,taking 0) (/= ,taking me)))
                               taking)
                            (progn
                              (when (or (> ,count 0) (/= ,busy 0) (/= (aref *unit-running* ,uid) 0))
                                (,(s "~A-DRAIN-INLINE-LOCKED")))
                              (when (and (/= ,taking 0) (/= ,taking me))
                                ,(unit-wait-form uid waiters `(and (/= ,taking 0) (/= ,taking me)) taking)))))
                      (if (= ,taking me)
                          (sched-lock-leave)
                          (progn
                            (setq has (,(s "~A-DRAIN-LOCKED")))
                            (if (= has 1)
                                (progn
                                  (setq ,taking me)
                                  (loop while (= has 1) do
                                    (sched-lock-leave)
                                    (,(s "~A-TAKE"))
                                    (sched-lock-enter +sched-lc-unit-sync+)
                                    (setq has (,(s "~A-DRAIN-LOCKED"))))
                                  (setq ,taking 0)
                                  (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0))
                                    (setq ,flying 0))
                                  (when (> ,waiters 0) (sched-lock-broadcast))
                                  (sched-lock-leave))
                                (progn
                                  (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0))
                                    (setq ,flying 0))
                                  (sched-lock-leave)))))))))
            nil)
          (defun ,(s "~A-EDGE") ()
            "the main processor's time reached an edge: what the windows that ended left, and the next one"
            (let* ((from ,given) (now ,clock) (has 0) (active (if (or (= now from) ,idle) 0 1)) (me (+ (host-sched-self) 1)))
              (declare (type (unsigned-byte 64) from now) (type (unsigned-byte 8) has active) (type (unsigned-byte 32) me))
              (setq ,given now ,edge (+ now ,window))
              (sched-lock-enter +sched-lc-unit-sync+)
              (if (and (= active 0) (= ,flying 0) (= ,taking 0))
                  (sched-lock-leave)
                  (progn
                    (loop while (or (and (= active 1) (>= ,count +unit-lag+))
                                    (and (/= ,pending 0) (/= ,taking 0) (/= ,taking me))) do
                      (if ,active-w
                          ,(unit-wait-form uid waiters
                             `(or (and (= active 1) ,active-w (>= ,count +unit-lag+))
                                  (and (/= ,pending 0) (/= ,taking 0) (/= ,taking me)))
                             taking)
                          (progn
                            (when (and (= active 1) (>= ,count +unit-lag+))
                              (,(s "~A-DRAIN-INLINE-LOCKED")))
                            (when (and (/= ,pending 0) (/= ,taking 0) (/= ,taking me))
                              ,(unit-wait-form uid waiters `(and (/= ,pending 0) (/= ,taking 0) (/= ,taking me)) taking)))))
                    (when (= ,taking 0)
                      (setq has (,(s "~A-DRAIN-LOCKED")))
                      (when (= has 1) (setq ,taking me)))
                    (if (= active 1)
                        (let ((quota (- now from)) (last (logand (+ ,tail (- +unit-lag+ 1)) (- +unit-lag+ 1))))
                          (declare (type (unsigned-byte 64) quota) (type (unsigned-byte 8) last))
                          ;; the last one, when it waits behind another, grows
                          (if (and (>= ,count 2) (<= (+ (aref ,q-quota last) quota) (* +unit-joined+ ,window)))
                              (setf (aref ,q-quota last) (+ (aref ,q-quota last) quota))
                              (progn
                                (setf (aref ,q-from ,tail) from (aref ,q-quota ,tail) quota)
                                (setq ,tail (logand (+ ,tail 1) (- +unit-lag+ 1)) ,count (+ ,count 1))
                                (when (and (= ,count 1) ,active-w) (sched-unit-wake ,uid))))
                          (setq ,flying 1))
                        (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0) (= ,taking 0))
                          (setq ,flying 0)))
                    (sched-lock-leave)
                    (when (= has 1)
                      (loop while (= has 1) do
                        (,(s "~A-TAKE"))
                        (sched-lock-enter +sched-lc-unit-sync+)
                        (setq has (,(s "~A-DRAIN-LOCKED")))
                        (when (= has 1) (sched-lock-leave)))
                      (setq ,taking 0)
                      (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0))
                        (setq ,flying 0))
                      (when (> ,waiters 0) (sched-lock-broadcast))
                      (sched-lock-leave)))))
            nil)
          (defun ,(s "~A-TURN") ()
            "the unit's turn on the main processor's thread: the time since its last one. None when it has had that: an event runs
             with :CLOCK at its deadline, which both may have passed"
            (let ((from ,given) (now ,clock))
              (declare (type (unsigned-byte 64) from now))
              (when (> now from)
                (setq ,given now ,edge (+ now ,window))
                (unless ,idle
                  (setq ,windows (+ ,windows 1))
                  (,(unit-get name :span) (wrap 32 (- now from))))))
            nil)
          (defun ,(s "~A-THREAD-START") ()
            "select execution mode via CORE:CONCPLAN and start the unit's host thread when threaded execution wins"
            (setq ,thread (if (= ,turns 1) 2 0) ,given ,clock ,edge (+ ,clock ,window))
            ,@(when (unit-threaded-form name)
                `((when (and (= (sched-conc-unit-want-thread-p ,ntasks ,work-ns ,switches 0) 1)
                             ,(unit-get name :apart))
                    (sched-lock-enter +sched-lc-unit-sync+)
                    (setq *sched-stop* sched-stop-running)
                    (setq ,thread (cond ((= (aref *unit-host* ,uid) 1)
                                         (sched-lock-broadcast)
                                         1)
                                        ((>= (host-sched-start (unit-who ,uid)) 0)
                                         (setf (aref *unit-host* ,uid) 1)
                                         1)
                                        (t 2)))
                    (sched-lock-leave)
                    (when (= ,thread 2)
                      (lib:say 0 ,(format nil "~(~A~): the host started no thread for it: it takes turns with the main processor" name))))))
            nil)))))

  (defun unit-stream-functions (name)
    "the main processor's side for a :STREAM unit"
    (flet ((s (fmt) (unit-symbol name fmt)))
      (let* ((threaded (unit-threaded-form name))
             (cap (unit-get name :items))
             (arity (unit-get name :arity))
             (body (unit-get name :body))
             (leaves (unit-get name :leaves))
             (thread (s "*~A-THREAD*")) (flying (s "*~A-IN-FLIGHT*"))
             (submitted (s "*~A-SUBMITTED*")) (completed (s "*~A-COMPLETED*")) (syncs (s "*~A-SYNCS*"))
             (busy (s "*~A-BUSY*")) (inline (s "*~A-INLINE*"))
             (waiters (s "*~A-WAITERS*")) (taking (s "*~A-TAKING*"))
             (pending (s "*~A-PENDING*"))
             (head (s "*~A-Q-HEAD*")) (tail (s "*~A-Q-TAIL*")) (count (s "*~A-Q-COUNT*"))
             (defer (unit-defer-form name))
             (active-w (unit-worker-active-form))
             (params (loop for k below arity collect (intern (format nil "A~D" k) (unit-get name :package))))
             (ntasks (+ 1 (length (units-scheduled))))
             (work-ns (or (unit-get name :work-ns) 50000))
             (switches (or (unit-get name :switches) 1))
             (uid (unit-number name)))
        (if (not threaded)
            `((defun ,(s "~A-THREAD-START") ()
                (setq ,thread 0)
                nil))
            `((defun ,(s "~A-DRAIN-LOCKED") ()
                "the lock held: move pending :LEAVES from worker to main processor copy -> 1 if any"
                (if (= ,pending 0)
                    0
                    (progn ,@(loop for l in leaves collect (unit-left-taken name l)) (setq ,pending 0) 1)))
              (defun ,(s "~A-TAKE") () ,@(loop for l in leaves collect (unit-left-done name l)) nil)
              (defun ,(s "~A-DRAIN-INLINE-LOCKED") ()
                "the lock held, worker parked (stopped or world-stopped): wait for any active turn to end,
                 then drain queued items inline under *NAME-BUSY*=1 and *NAME-INLINE*[tid]=1 so :LEAVES stage
                 into *DONE* in strict FIFO order after any prior worker :LEAVES"
                (let ((tid (host-sched-self)))
                  (declare (type (unsigned-byte 32) tid))
                  ,(unit-wait-form uid waiters `(or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)) taking)
                  (loop while (and (> ,count 0) (not ,active-w)) do
                    (if (or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0))
                        ,(unit-wait-form uid waiters `(or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)) taking)
                        (progn
                          (let ,(loop for p in params for k from 0
                                      collect `(,p (aref ,(s (format nil "*~~A-Q-A~D*" k)) ,head)))
                            (declare ,@(loop for p in params collect `(type (unsigned-byte 64) ,p)))
                            (setq ,head (logand (+ ,head 1) ,(- cap 1))
                                  ,count (- ,count 1)
                                  ,busy 1)
                            (setf (aref ,inline tid) 1)
                            (sched-lock-leave)
                            (,body ,@params)
                            (sched-lock-enter +sched-lc-unit-sync+)
                            (setf (aref ,inline tid) 0)
                            ,@(loop for l in leaves collect (unit-left-ended name l pending))
                            (setq ,completed (+ ,completed 1)
                                  ,busy 0)
                            (when (> ,waiters 0) (sched-lock-broadcast)))
                          ,(unit-wait-form uid waiters `(or (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)) taking))))
                  (when (and (> ,count 0) ,active-w) (sched-unit-wake ,uid)))
                nil)
              (defun ,(s "~A-WAIT") ()
                "drain all queued and in-flight stream items and apply any deferred :LEAVES on the caller thread
                 (no-op if called re-entrantly from the unit's own worker thread or inline body)"
                (unless ,defer
                  (let ((has 0) (me (+ (host-sched-self) 1)))
                    (declare (type (unsigned-byte 8) has) (type (unsigned-byte 32) me))
                    (sched-lock-enter +sched-lc-unit-sync+)
                    (if (and (= ,flying 0) (= ,taking 0))
                        (sched-lock-leave)
                        (progn
                          (loop while (or (> ,count 0) (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)
                                          (and (/= ,taking 0) (/= ,taking me))) do
                            (if ,active-w
                                ,(unit-wait-form uid waiters
                                   `(or (and ,active-w (or (> ,count 0) (/= ,busy 0) (/= (aref *unit-running* ,uid) 0)))
                                        (and (/= ,taking 0) (/= ,taking me)))
                                   taking)
                                (progn
                                  (when (or (> ,count 0) (/= ,busy 0) (/= (aref *unit-running* ,uid) 0))
                                    (,(s "~A-DRAIN-INLINE-LOCKED")))
                                  (when (and (/= ,taking 0) (/= ,taking me))
                                    ,(unit-wait-form uid waiters `(and (/= ,taking 0) (/= ,taking me)) taking)))))
                          (setq ,syncs (+ ,syncs 1))
                          (if (= ,taking me)
                              (sched-lock-leave)
                              (progn
                                (setq has (,(s "~A-DRAIN-LOCKED")))
                                (if (= has 1)
                                    (progn
                                      (setq ,taking me)
                                      (loop while (= has 1) do
                                        (sched-lock-leave)
                                        (,(s "~A-TAKE"))
                                        (sched-lock-enter +sched-lc-unit-sync+)
                                        (setq has (,(s "~A-DRAIN-LOCKED"))))
                                      (setq ,taking 0)
                                      (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0))
                                        (setq ,flying 0))
                                      (when (> ,waiters 0) (sched-lock-broadcast))
                                      (sched-lock-leave))
                                    (progn
                                      (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0))
                                        (setq ,flying 0))
                                      (sched-lock-leave)))))))))
                nil)
              (defun ,(s "~A-ENQUEUE") ,params
                "enqueue one item into the bounded DOD ring; waits under concplan sync policy only when full.
                 Never drains :LEAVES (only NAME-SYNC / UNITS-REST deliver them, keeping guest effect order
                 independent of worker speed). Rejects pushes from the unit's own worker thread or inline body."
                (declare ,@(loop for p in params collect `(type (unsigned-byte 64) ,p)))
                (when ,defer
                  (lib:say 0 ,(format nil "~(~A~): push from its own unit thread" name))
                  (sched-lock-enter +sched-lc-unit-sync+)
                  (sched-host-stop sched-stop-exception)
                  (sched-lock-leave)
                  (return-from ,(s "~A-ENQUEUE") nil))
                (let ((tid (host-sched-self)))
                  (declare (type (unsigned-byte 32) tid))
                  (sched-lock-enter +sched-lc-unit-sync+)
                  (loop
                    (when (and ,active-w (>= ,count ,cap))
                      ,(unit-wait-form uid waiters `(and ,active-w (>= ,count ,cap)) taking))
                    (when (not ,active-w)
                      (,(s "~A-DRAIN-INLINE-LOCKED")))
                    (if (not ,active-w)
                        (when (and (= ,count 0) (= ,busy 0) (= (aref *unit-running* ,uid) 0))
                          (setq ,submitted (+ ,submitted 1)
                                ,busy 1
                                ,flying 1)
                          (setf (aref ,inline tid) 1)
                          (sched-lock-leave)
                          (,body ,@params)
                          (sched-lock-enter +sched-lc-unit-sync+)
                          (setf (aref ,inline tid) 0)
                          ,@(loop for l in leaves collect (unit-left-ended name l pending))
                          (setq ,completed (+ ,completed 1)
                                ,busy 0)
                          (when (and (= ,count 0) (= (aref *unit-running* ,uid) 0) (= ,pending 0) (= ,taking 0))
                            (setq ,flying 0))
                          (when (and (> ,count 0) ,active-w) (sched-unit-wake ,uid))
                          (when (> ,waiters 0) (sched-lock-broadcast))
                          (sched-lock-leave)
                          (return))
                        (when (< ,count ,cap)
                          ,@(loop for p in params for k from 0
                                  collect `(setf (aref ,(s (format nil "*~~A-Q-A~D*" k)) ,tail) ,p))
                          (setq ,tail (logand (+ ,tail 1) ,(- cap 1))
                                ,count (+ ,count 1)
                                ,submitted (+ ,submitted 1)
                                ,flying 1)
                          (when (= ,count 1) (sched-unit-wake ,uid))
                          (sched-lock-leave)
                          (return)))))
                nil)
              (defun ,(s "~A-THREAD-START") ()
                "drain any in-flight work, select execution mode via CORE:CONCPLAN, and start worker if threaded wins"
                (,(s "~A-WAIT"))
                (let ((want (if (and (= (sched-conc-unit-want-thread-p ,ntasks ,work-ns ,switches 0) 1)
                                     ,(unit-get name :apart))
                                1 0)))
                  (declare (type (unsigned-byte 8) want))
                  (sched-lock-enter +sched-lc-unit-sync+)
                  (setq ,thread 0)
                  (when (= want 1)
                    (setq *sched-stop* sched-stop-running)
                    (setq ,thread (cond ((= (aref *unit-host* ,uid) 1)
                                         (sched-lock-broadcast)
                                         1)
                                        ((>= (host-sched-start (unit-who ,uid)) 0)
                                         (setf (aref *unit-host* ,uid) 1)
                                         1)
                                        (t 0))))
                  (sched-lock-leave))
                nil))))))

  (defun unit-window-hooks (names)
    "the machinery's hooks (hooks.lisp) across all scheduled units (windowed ISA and :STREAM)"
    (flet ((each (none f) `(case u ,@(loop for name in names for k from 0 collect `(,k ,@(funcall f (lambda (fmt) (unit-symbol name fmt)) name))) (t ,none))))
      `((defun os-unit-ready-p (u)
          (declare (type (unsigned-byte 32) u))
          (or ,@(loop for name in names for k from 0
                      collect `(and (= u ,k) (> ,(unit-symbol name "*~A-Q-COUNT*") 0) (= ,(unit-symbol name "*~A-BUSY*") 0)))))
        (defun os-unit-begin (u)
          (declare (type (unsigned-byte 32) u))
          ,(each nil (lambda (s name)
                       (if (eq (unit-kind name) :stream)
                           (let* ((cap (unit-get name :items))
                                  (batch (unit-get name :batch))
                                  (arity (unit-get name :arity))
                                  (head (funcall s "*~A-Q-HEAD*"))
                                  (count (funcall s "*~A-Q-COUNT*"))
                                  (bn (funcall s "*~A-B-N*"))
                                  (busy (funcall s "*~A-BUSY*"))
                                  (waiters (funcall s "*~A-WAITERS*")))
                             `((let ((n (if (< ,count ,batch) ,count ,batch)))
                                 (declare (type (unsigned-byte 32) n))
                                 (dotimes (i n)
                                   (let ((idx (logand (+ ,head i) ,(- cap 1))))
                                     (declare (type (unsigned-byte 32) idx))
                                     ,@(loop for k below arity
                                             collect `(setf (aref ,(funcall s (format nil "*~~A-B-A~D*" k)) i)
                                                            (aref ,(funcall s (format nil "*~~A-Q-A~D*" k)) idx)))))
                                 (setq ,head (logand (+ ,head n) ,(- cap 1))
                                       ,count (- ,count n)
                                       ,bn n
                                       ,busy 1)
                                 (when (> ,waiters 0) (sched-lock-broadcast)))))
                           `((setq ,(funcall s "*~A-FROM*") (aref ,(funcall s "*~A-Q-FROM*") ,(funcall s "*~A-Q-HEAD*"))
                                   ,(funcall s "*~A-QUOTA*") (aref ,(funcall s "*~A-Q-QUOTA*") ,(funcall s "*~A-Q-HEAD*"))
                                   ,(funcall s "*~A-BUSY*") 1)))))
          nil)
        (defun os-unit-run (u max)
          (declare (type (unsigned-byte 32) u) (type (unsigned-byte 64) max) (ignore max))
          ,(each 0 (lambda (s name)
                     (if (eq (unit-kind name) :stream)
                         (let* ((arity (unit-get name :arity))
                                (body (unit-get name :body))
                                (bn (funcall s "*~A-B-N*")))
                           `((let ((n ,bn) (done 0))
                               (declare (type (unsigned-byte 32) n) (type (unsigned-byte 64) done))
                               (dotimes (i n)
                                 (,body ,@(loop for k below arity
                                                collect `(aref ,(funcall s (format nil "*~~A-B-A~D*" k)) i))))
                               (setq done n)
                               done)))
                         `((let ((before ,(unit-get name :ran)))
                             (declare (type (unsigned-byte 64) before))
                             (,(unit-get name :span) (wrap 32 ,(funcall s "*~A-QUOTA*")))
                             (- ,(unit-get name :ran) before)))))))
        (defun os-unit-end (u n)
          (declare (type (unsigned-byte 32) u) (type (unsigned-byte 64) n) (ignore n))
          ,(each nil (lambda (s name)
                       (if (eq (unit-kind name) :stream)
                           `(,@(loop for l in (unit-get name :leaves) collect (unit-left-ended name l (funcall s "*~A-PENDING*")))
                             (setq ,(funcall s "*~A-COMPLETED*") (+ ,(funcall s "*~A-COMPLETED*") ,(funcall s "*~A-B-N*"))
                                   ,(funcall s "*~A-B-N*") 0
                                   ,(funcall s "*~A-BUSY*") 0)
                             (when (> ,(funcall s "*~A-WAITERS*") 0) (sched-lock-broadcast)))
                           `(,@(loop for l in (unit-get name :leaves) collect (unit-left-ended name l (funcall s "*~A-PENDING*")))
                             (setq ,(funcall s "*~A-Q-HEAD*") (logand (+ ,(funcall s "*~A-Q-HEAD*") 1) (- +unit-lag+ 1))
                                   ,(funcall s "*~A-Q-COUNT*") (- ,(funcall s "*~A-Q-COUNT*") 1)
                                   ,(funcall s "*~A-WINDOWS*") (+ ,(funcall s "*~A-WINDOWS*") 1)
                                   ,(funcall s "*~A-BUSY*") 0)
                             (when (> ,(funcall s "*~A-WAITERS*") 0) (sched-lock-broadcast))))))
          nil)
        (defun os-unit-role (u)
          (declare (type (unsigned-byte 32) u))
          (case u
            ,@(loop for name in names for k from 0 collect `(,k ,(unit-role-code name)))
            (t +cc-role-compute+)))))))

(defmacro define-unit-window-runs ()
  "generate scheduler hooks and per-unit runtime functions for all declared windowed and stream units"
  (let ((all (units-scheduled))
        (win (units-windowed))
        (stm (units-stream)))
    (when (> (length all) unit-max)
      (error "define-unit-runs: ~D scheduled units exceed UNIT-MAX (~D)" (length all) unit-max))
    `(progn ,@(when (member :threads-host (core::build-features)) (unit-window-hooks all))
            ,@(loop for name in win append (unit-window-functions name))
            ,@(loop for name in stm append (unit-stream-functions name)))))

(defmacro define-unit-runs ()
  "unified alias for DEFINE-UNIT-WINDOW-RUNS covering both windowed ISA and :STREAM units"
  '(define-unit-window-runs))
