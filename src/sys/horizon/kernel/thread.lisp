;;;; thread.lisp - Horizon's threads on the thread machinery: handles, the policy, the thread SVCs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A thread is a slot of the machinery's table (src/sched/table.lisp): its
;;;; state, priority (0 the highest, 63 the lowest), core and core mask and
;;;; the record of a wait. The kernel keeps beside it its A64 registers
;;;; (*K-CPU*), entry, argument, stack, TLS, ideal core and handle. A handle
;;;; is (serial << 15) | index into the handle table, its serial never 0;
;;;; 0xFFFF8000 is the calling thread's pseudo-handle. A handle names a
;;;; thread, an IPC session, an event (event.lisp) or a shared memory
;;;; (shmem.lisp): its kind. The IPC area (src/sys/horizon/ipc)
;;;; frees a session when its handle closes (handle-closed). A thread that exits
;;;; is a zombie while a handle names it: its handle is signaled, which
;;;; WaitSynchronization sees (sync.lisp); CloseHandle then frees its slot.
;;;;
;;;; The policy the machinery calls (src/sched/hooks.lisp):
;;;;
;;;;   * os-pick: the four cores in turn, and for a core the ready thread of
;;;;     highest priority whose core mask has the core, the least recently
;;;;     run among equals (the deterministic mode; in the host mode the
;;;;     host's scheduler runs every ready thread).
;;;;   * os-call: an SVC. The interpreter stops on it with the pc on the SVC
;;;;     (src/isa/a64/ldst.lisp); the kernel reads the number, steps past it
;;;;     and runs its handler (dispatch.lisp).
;;;;   * os-set-result: a wait's result in W0 (not for a sleep: SleepThread
;;;;     returns nothing); os-timeout: TimedOut (0xEA01) for each kind, but
;;;;     a parked request, which comes again marked late (request-park).
;;;;
;;;; Facts: Switchbrew "SVC" and "Error codes" (module 1, the kernel:
;;;; description << 9 | 1); ScarletNX's svc.c and sync.c, which port Eden's
;;;; kernel ([SCARLETNX], [EDEN]): the checks and their order, the default
;;;; core and priority mask before an NPDM says (cores 0-3, priorities
;;;; 4-63).

(in-package :sys.horizon.kernel)

;;; ---- results -------------------------------------------------------------------------------

(defconstant rc-ok 0)
(defconstant rc-invalid-size #xCA01)           ; 101
(defconstant rc-invalid-address #xCC01)        ; 102
(defconstant rc-out-of-resource #xCE01)        ; 103
(defconstant rc-out-of-handles #xD201)         ; 105
(defconstant rc-invalid-current-memory #xD401) ; 106
(defconstant rc-invalid-new-memory-permission #xD801) ; 108
(defconstant rc-invalid-priority #xE001)       ; 112
(defconstant rc-invalid-core-id #xE201)        ; 113
(defconstant rc-invalid-handle #xE401)         ; 114
(defconstant rc-invalid-pointer #xE601)        ; 115
(defconstant rc-invalid-combination #xE801)    ; 116
(defconstant rc-timed-out #xEA01)              ; 117
(defconstant rc-out-of-range #xEE01)           ; 119
(defconstant rc-invalid-enum-value #xF001)     ; 120
(defconstant rc-not-found #xF201)              ; 121
(defconstant rc-session-closed #xF601)         ; 123
(defconstant rc-invalid-state #xFA01)          ; 125
(defconstant rc-message-too-large #x20801)     ; 260

;;; ---- the process's limits ------------------------------------------------------------------

(defconstant +cores+ 4)
(defconstant +core-mask+ #xF)                  ; the cores a thread may use
(defconstant +prio-mask+ #xFFFFFFFFFFFFFFF0)   ; the priorities it may have: 4-63
(defconstant +pseudo-thread+ #xFFFF8000)       ; the calling thread
(defconstant +tls-size+ #x200)                 ; a thread's TLS block (Switchbrew "Thread Local Storage")

(defun prio-ok (prio)
  (declare (type (signed-byte 32) prio))
  (and (>= prio 0) (< prio 64) (logbitp prio +prio-mask+)))

;; a nanosecond timeout as the machinery's microseconds: 0 (no deadline)
;; for a negative one, at least 1 for a positive one
(defun ns-usec (ns)
  (declare (type (signed-byte 64) ns))
  (if (<= ns 0) 0 (floor (+ ns 999) 1000)))

;;; ---- the kernel's arrays by slot -------------------------------------------------------------

;; what a waiting thread waits for (the machinery's *THR-WAIT*) and on what (*THR-WOBJ*)
(defconstant wait-sleep 1)       ; SleepThread: the deadline
(defconstant wait-lock 2)        ; a mutex word WOBJ to be handed to it; WARG1 its tag
(defconstant wait-cv 3)          ; a condition variable's key WOBJ; WARG0 the mutex, WARG1 the tag
(defconstant wait-addr 4)        ; WaitForAddress on the word WOBJ
(defconstant wait-sync 5)        ; WaitSynchronization: WARG0 the handles, WARG1 how many
(defconstant wait-request 6)     ; an IPC request parked (request-park): WOBJ a word of its service's

(declaim (type (simple-array a64 (64)) *k-cpu*)
         (type (simple-array (unsigned-byte 64) (64)) *k-entry* *k-arg* *k-stack* *k-tls*)
         (type (simple-array (unsigned-byte 32) (64)) *k-handle*)
         (type (simple-array (signed-byte 32) (64)) *k-ideal*)
         (type (simple-array (unsigned-byte 8) (64)) *k-closed* *k-main*)
         (type (simple-array (unsigned-byte 8) (64)) *k-late*)
         (type (unsigned-byte 8) *k-exit* *k-turn* *k-parked*))
(defparameter *k-cpu* (let ((v (make-array 64))) (dotimes (i 64 v) (setf (aref v i) (make-a64)))))
(defparameter *k-entry* (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *k-arg* (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *k-stack* (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *k-tls* (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *k-handle* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *k-ideal* (make-array 64 :element-type '(signed-byte 32) :initial-element 0))
(defparameter *k-closed* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *k-main* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *k-exit* 0)        ; 1: the process asked to end (ExitProcess)
(defparameter *k-turn* 0)        ; the core the next pick looks at first
(defparameter *k-late* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)) ; 1: its parked request is late
(defparameter *k-parked* 0)      ; 1: the SVC that runs now parked its request (request-park)

;;; ---- handles ---------------------------------------------------------------------------------

(defconstant handle-max 128)
(defconstant handle-thread 0)    ; the kinds of object a handle names: a thread slot
(defconstant handle-session 1)   ; an IPC session (src/sys/horizon/ipc/object.lisp)
(defconstant handle-none #xFFFFFFFF)   ; handle-object's answer when the handle names no object of the kind
(declaim (type (simple-array (unsigned-byte 8) (128)) *h-used* *h-kind*)
         (type (simple-array (unsigned-byte 32) (128)) *h-slot*)   ; an event's index passes 255
         (type (simple-array (unsigned-byte 16) (128)) *h-serial*)
         (type (unsigned-byte 16) *h-next*))
(defparameter *h-used* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *h-slot* (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *h-kind* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *h-serial* (make-array 128 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *h-next* 1)

(defun handle-new-kind (kind index)
  "a handle to the object INDEX of KIND -> the handle, or 0 when the table is full"
  (declare (type (unsigned-byte 32) kind index))
  (dotimes (i handle-max 0)
    (when (= (aref *h-used* i) 0)
      (setf (aref *h-used* i) 1 (aref *h-slot* i) index (aref *h-kind* i) kind (aref *h-serial* i) *h-next*)
      (setq *h-next* (if (>= *h-next* #x7FFF) 1 (+ *h-next* 1)))
      (return (logior (ash (aref *h-serial* i) 15) i)))))

(defun handle-new (slot)
  "a handle to thread SLOT -> the handle, or 0 when the table is full"
  (declare (type (unsigned-byte 32) slot))
  (handle-new-kind handle-thread slot))

(defun handle-index (h)
  "the table index handle H names, or HANDLE-MAX"
  (declare (type (unsigned-byte 32) h))
  (let ((i (logand h #x7FFF)))
    (if (and (< i handle-max) (= (aref *h-used* i) 1) (= (aref *h-serial* i) (ash h -15)))
        i
        handle-max)))

(defun handle-object (h kind)
  "the index of the object of KIND handle H names, or HANDLE-NONE (no such
   handle, or one of another kind)"
  (declare (type (unsigned-byte 32) h kind))
  (let ((i (handle-index h)))
    (if (or (= i handle-max) (/= (aref *h-kind* i) kind)) handle-none (aref *h-slot* i))))

(defun thread-handle (h)
  "the slot of the thread handle H names (the pseudo-handle: the caller), or THREAD-MAX"
  (declare (type (unsigned-byte 32) h))
  (if (= h +pseudo-thread+)
      *thr-current*
      (let ((i (handle-object h handle-thread)))
        (if (= i handle-none) thread-max i))))

(defun thread-object (h)
  "as thread-handle, but a pseudo-handle names no object to wait on"
  (declare (type (unsigned-byte 32) h))
  (if (= h +pseudo-thread+) thread-max (thread-handle h)))

;;; ---- life and death --------------------------------------------------------------------------

(defun free-slot ()
  (dotimes (i thread-max thread-max)
    (when (= (aref *thr-state* i) thread-free) (return i))))

(defun thread-new (entry arg stack prio core)
  "a thread, not started, with a handle -> its slot, or THREAD-MAX when no
   slot or handle is left"
  (declare (type (unsigned-byte 64) entry arg stack) (type (signed-byte 32) prio core))
  (let ((slot (free-slot)))
    (if (= slot thread-max)
        thread-max
        (let ((h (handle-new slot)))
          (if (= h 0)
              thread-max
              (progn
                (setf (aref *thr-state* slot) thread-created (aref *thr-fresh* slot) 0
                      (aref *thr-wait* slot) wait-none (aref *thr-prio* slot) prio
                      (aref *thr-core* slot) core (aref *thr-mask* slot) (ash 1 core)
                      (aref *thr-stamp* slot) 0
                      (aref *k-entry* slot) entry (aref *k-arg* slot) arg (aref *k-stack* slot) stack
                      (aref *k-tls* slot) (+ +tls-base+ (* slot +tls-size+))
                      (aref *k-handle* slot) h (aref *k-ideal* slot) core
                      (aref *k-closed* slot) 0 (aref *k-main* slot) 0)
                slot))))))

(defun thread-start (slot)
  "SLOT runs: its registers are set when it first does"
  (declare (type (unsigned-byte 32) slot))
  (setf (aref *thr-state* slot) thread-ready (aref *thr-fresh* slot) 1)
  (when (< (aref *thr-prio* slot) (aref *thr-prio* *thr-current*))
    (setq *sched-switch* 1)))

(defun thread-exit (slot)
  "SLOT ends: a zombie while a handle names it, its handle signaled"
  (declare (type (unsigned-byte 32) slot))
  (setf (aref *thr-state* slot) (if (= (aref *k-closed* slot) 1) thread-free thread-zombie)
        (aref *thr-wait* slot) wait-none)
  (sync-thread-exited slot)
  (when (= slot *thr-current*) (setq *sched-switch* 1)))

;;; ---- a request that waits in the kernel ------------------------------------------------------
;;;
;;; A service whose answer must wait for an event of its own (nvdrv's blocking syncpoint waits, in
;;; an mle build) parks the request, as the console's server holds its reply: (request-park obj
;;; timeout) blocks the calling thread with the kind WAIT-REQUEST on OBJ, a word of the service's,
;;; for at most TIMEOUT microseconds (0: no deadline), and puts its pc back on the SVC. *K-PARKED* is
;;; then 1, and the IPC area writes no reply. Whoever ends the wait calls (request-resume slot) (each
;;; parked request: do-parked-requests); a deadline that passes does the same, and marks the thread
;;; late (os-timeout). The thread then runs the SVC again: the request comes once more, and the
;;; service answers it now, (request-late-p) telling whether its time ran out. The mark lives until
;;; an SVC of the thread ends with no new park (os-call).

(defun request-park (obj timeout)
  "the calling thread's request waits for OBJ, at most TIMEOUT microseconds (0: no deadline); its SVC runs again"
  (declare (type (unsigned-byte 64) obj timeout))
  (let ((cpu (aref *k-cpu* *thr-current*)))
    (setf (a64-pc cpu) (wrap 64 (- (a64-pc cpu) 4)))
    (sched-block *thr-current* wait-request obj timeout)
    (setq *k-parked* 1)
    nil))

(defun request-late-p ()
  "T when the calling thread's parked request came again because its time ran out"
  (= (aref *k-late* *thr-current*) 1))

(defun request-resume (slot)
  "the request parked by thread SLOT comes again"
  (declare (type (unsigned-byte 32) slot))
  (sched-resume slot))

;; (do-parked-requests (slot obj) body...): BODY for each thread SLOT whose request is parked on OBJ
(defmacro do-parked-requests ((slot obj) &body body)
  `(dotimes (,slot thread-max)
     (when (and (= (aref *thr-state* ,slot) thread-waiting) (= (aref *thr-wait* ,slot) wait-request))
       (let ((,obj (aref *thr-wobj* ,slot)))
         (declare (type (unsigned-byte 64) ,obj))
         ,@body))))

;;; ---- the boot --------------------------------------------------------------------------------

(defun kernel-reset ()
  (sched-threads-reset)
  (sched-reset)
  (clock-reset)
  (dotimes (i handle-max)
    (setf (aref *h-used* i) 0 (aref *h-slot* i) 0 (aref *h-kind* i) 0 (aref *h-serial* i) 0))
  (dotimes (i thread-max)
    (setf (aref *k-entry* i) 0 (aref *k-arg* i) 0 (aref *k-stack* i) 0 (aref *k-tls* i) 0
          (aref *k-handle* i) 0 (aref *k-ideal* i) 0 (aref *k-closed* i) 0 (aref *k-main* i) 0 (aref *k-late* i) 0))
  (event-reset)
  (shm-reset)
  (setq *h-next* 1 *k-exit* 0 *k-turn* 0 *k-parked* 0))

(defun kernel-boot (entry arg stack prio core)
  "the process's main thread, ready at ENTRY with ARG in X0, its handle in
   X1 and its stack pointer at STACK (the NPDM's priority and core) -> its
   handle, or 0"
  (declare (type (unsigned-byte 64) entry arg stack) (type (signed-byte 32) prio core))
  (let ((slot (thread-new entry arg stack prio core)))
    (if (= slot thread-max)
        0
        (progn
          (setf (aref *k-main* slot) 1)
          (setq *thr-current* slot)
          (thread-start slot)
          (aref *k-handle* slot)))))

(defun kernel-run (max)
  "run the process's threads for at most MAX instructions -> the number run
   (*SCHED-STOP* says why the run stopped)"
  (declare (type (unsigned-byte 64) max))
  (sched-loop max))

;;; ---- the machinery's hooks -------------------------------------------------------------------

(defun os-setup (slot)
  "the registers a thread starts with: X0 its argument (the main thread's X1
   its handle), SP its stack, PC its entry, TPIDRRO_EL0 its TLS"
  (declare (type (unsigned-byte 32) slot))
  (let ((cpu (aref *k-cpu* slot)))
    (dotimes (i 32) (setf (aref (a64-x cpu) i) 0))
    (setf (aref (a64-x cpu) 0) (aref *k-arg* slot)
          (aref (a64-x cpu) 31) (aref *k-stack* slot)
          (a64-pc cpu) (aref *k-entry* slot) (a64-npc cpu) (aref *k-entry* slot)
          (a64-nzcv cpu) 0 (a64-exc cpu) 0 (a64-excl-on cpu) 0
          (a64-tpidr cpu) 0 (a64-tpidrro cpu) (aref *k-tls* slot))
    (when (= (aref *k-main* slot) 1)
      (setf (aref (a64-x cpu) 1) (aref *k-handle* slot)))
    nil))

(defun os-call-p (slot)
  (declare (type (unsigned-byte 32) slot))
  (= (a64-exc (aref *k-cpu* slot)) +exc-syscall+))

;; an SVC of +HOOK-TRAP+ or above is no SVC of Horizon's: the nn hooks'
;; trap at a hooked function's entry (src/sys/horizon/nn/hook.lisp, which
;; defines this again) -> 0, or 2 when nothing answers it
(defconstant +hook-trap+ #x8000)
(declaim (notinline hook-trap))
(defun hook-trap (cpu n)
  (declare (type a64 cpu) (type (unsigned-byte 32) n) (ignorable cpu n))
  2)

;; the nn hooks put in the program's modules at its boot (boot.lisp): none here; in a build with the hle
;; switch, src/sys/horizon/nn/dispatch.lisp defines this again
(declaim (notinline hook-install))
(defun hook-install () nil)

(defun os-call (slot)
  "the SVC thread SLOT stopped on -> 0, or the SCHED-STOP- code that ends the run"
  (declare (type (unsigned-byte 32) slot))
  (let* ((cpu (aref *k-cpu* slot)) (pc (a64-pc cpu)) (n (ldb (byte 16 5) (wr32 pc))))
    (setf (a64-exc cpu) 0 (a64-pc cpu) (wrap 64 (+ pc 4)))
    (setq *k-parked* 0)
    (let ((r (if (>= n +hook-trap+) (hook-trap cpu n) (svc-dispatch cpu n))))
      ;; a parked request's mark ends with the SVC that answered it
      (when (= *k-parked* 0) (setf (aref *k-late* slot) 0))
      (cond ((= *k-exit* 1) sched-stop-exit)
            ((= r 1) sched-stop-syscall-todo)
            ((= r 2) sched-stop-syscall-unknown)
            (t 0)))))

(defun os-step (slot max)
  "run A64 code of SLOT up to an exception or MAX instructions -> how many"
  (declare (type (unsigned-byte 32) slot) (type (unsigned-byte 64) max))
  (let* ((cpu (aref *k-cpu* slot)) (n (a64-run cpu 0 (min max #xFFFFFFFF))))
    ;; a jump to 0 (a thread that returned from its entry) stops a64-run at once
    (when (and (= n 0) (= (a64-exc cpu) 0))
      (setf (a64-exc cpu) +exc-illegal+))
    n))

(defun os-fault-p (slot)
  (declare (type (unsigned-byte 32) slot))
  (let ((e (a64-exc (aref *k-cpu* slot))))
    (and (/= e 0) (/= e +exc-syscall+))))

(defun os-set-result (slot result)
  "a wait ends with RESULT: in W0, unless the SVC returns nothing (SleepThread)"
  (declare (type (unsigned-byte 32) slot result))
  (unless (= (aref *thr-wait* slot) wait-sleep)
    (setf (aref (a64-x (aref *k-cpu* slot)) 0) result))
  nil)

(defun os-timeout (slot)
  "the deadline of the wait of SLOT has passed: TimedOut (a sleep ends)"
  (declare (type (unsigned-byte 32) slot))
  (let ((kind (aref *thr-wait* slot)))
    (cond ((= kind wait-sleep) (sched-wake slot rc-ok))
          ((= kind wait-sync)
           (setf (aref (a64-x (aref *k-cpu* slot)) 1) #xFFFFFFFF)
           (sched-wake slot rc-timed-out))
          ((= kind wait-request)
           (setf (aref *k-late* slot) 1)
           (request-resume slot))
          (t (sched-wake slot rc-timed-out)))))

(defun os-pick ()
  "the next core's best ready thread (see the header), or THREAD-MAX"
  (let ((found thread-max))
    (declare (type (unsigned-byte 32) found))
    (dotimes (k +cores+)
      (let ((c (mod (+ *k-turn* k) +cores+)) (best thread-max))
        (declare (type (unsigned-byte 32) best))
        (dotimes (i thread-max)
          (when (and (= (aref *thr-state* i) thread-ready) (logbitp c (aref *thr-mask* i))
                     (or (= best thread-max) (sched-runs-before i best)))
            (setq best i)))
        (when (and (= found thread-max) (< best thread-max))
          (setf (aref *thr-core* best) c)
          (setq *k-turn* (mod (+ c 1) +cores+) found best))))
    found))

(defun os-exit-p () (= *k-exit* 1))

;;; ---- the thread SVCs -------------------------------------------------------------------------

;; svcCreateThread: a core of the process's (-2 its default), a priority it may use, then the thread
(defsvc create-thread
  (let ((core (if (= core-id -2) *npdm-core* core-id)))
    (declare (type (signed-byte 32) core))
    (cond ((or (< core 0) (>= core +cores+) (not (logbitp core +core-mask+))) rc-invalid-core-id)
          ((not (prio-ok priority)) rc-invalid-priority)
          (t (let ((slot (thread-new func arg stack-bottom priority core)))
               (if (= slot thread-max)
                   rc-out-of-resource
                   (progn (setq out-handle (aref *k-handle* slot)) rc-ok)))))))

;; svcStartThread: a thread that was created and not started
(defsvc start-thread
  (let ((slot (thread-handle thread-handle)))
    (cond ((= slot thread-max) rc-invalid-handle)
          ((/= (aref *thr-state* slot) thread-created) rc-invalid-state)
          (t (thread-start slot) rc-ok))))

(defsvc exit-thread
  (thread-exit *thr-current*))

;; svcSleepThread: a sleep, or one of the three yields (0, -1, -2): here
;; each ends the slice, and the pick runs the least recently run thread
(defsvc sleep-thread
  (cond ((> ns 0) (sched-block *thr-current* wait-sleep 0 (ns-usec ns)))
        ((or (= ns 0) (= ns -1) (= ns -2)) (setq *sched-switch* 1))))

(defsvc get-thread-priority
  (let ((slot (thread-handle thread-handle)))
    (if (= slot thread-max)
        rc-invalid-handle
        (progn (setq out-priority (aref *thr-prio* slot)) rc-ok))))

(defsvc set-thread-priority
  (let ((slot (thread-handle thread-handle)))
    (cond ((not (prio-ok priority)) rc-invalid-priority)
          ((= slot thread-max) rc-invalid-handle)
          (t (setf (aref *thr-prio* slot) priority)
             (setq *sched-switch* 1)               ; the order of the ready threads may change
             rc-ok))))

(defsvc get-thread-core-mask
  (let ((slot (thread-handle thread-handle)))
    (if (= slot thread-max)
        rc-invalid-handle
        (progn (setq out-core-id (aref *k-ideal* slot) out-affinity-mask (aref *thr-mask* slot)) rc-ok))))

;; svcSetThreadCoreMask: core -2 is the process's default core alone, -3
;; keeps the ideal core, -1 has none (ScarletNX's set_thread_core_mask)
(defsvc set-thread-core-mask
  (let ((core core-id) (mask affinity-mask) (r rc-ok))
    (declare (type (signed-byte 32) core) (type (unsigned-byte 64) mask) (type (unsigned-byte 32) r))
    (if (= core -2)
        (setq core *npdm-core* mask (ash 1 *npdm-core*))
        (cond ((/= (logior mask +core-mask+) +core-mask+) (setq r rc-invalid-core-id))
              ((= mask 0) (setq r rc-invalid-combination))
              ((and (>= core 0) (< core +cores+)) (unless (logbitp core mask) (setq r rc-invalid-combination)))
              ((and (/= core -3) (/= core -1)) (setq r rc-invalid-core-id))))
    (if (/= r rc-ok)
        r
        (let ((slot (thread-handle thread-handle)))
          (cond ((= slot thread-max) rc-invalid-handle)
                (t (when (= core -3) (setq core (aref *k-ideal* slot)))
                   (if (and (>= core 0) (not (logbitp core mask)))
                       rc-invalid-combination
                       (progn (setf (aref *k-ideal* slot) core (aref *thr-mask* slot) mask)
                              (setq *sched-switch* 1)
                              rc-ok))))))))

;; another kind's object, its handle closed: the area of that kind defines
;; it again (src/sys/horizon/ipc/object.lisp, a session)
(declaim (notinline handle-closed))
(defun handle-closed (kind index)
  (declare (type (unsigned-byte 32) kind index) (ignorable kind index))
  nil)

(defun handle-close (h)
  "close handle H -> the result. A thread that exited is forgotten with its
   last handle; another kind's object goes to handle-closed"
  (declare (type (unsigned-byte 32) h))
  (let ((i (if (= h +pseudo-thread+) handle-max (handle-index h))))
    (if (= i handle-max)
        rc-invalid-handle
        (let ((slot (aref *h-slot* i)) (kind (aref *h-kind* i)))
          (setf (aref *h-used* i) 0)
          (cond ((= kind handle-event) (event-unref slot))
                ((= kind handle-shmem) (shm-unref slot))
                ((/= kind handle-thread) (handle-closed kind slot))
                ((= (aref *thr-state* slot) thread-zombie) (setf (aref *thr-state* slot) thread-free))
                (t (setf (aref *k-closed* slot) 1)))
          rc-ok))))

;; svcCloseHandle
(defsvc close-handle
  (handle-close handle))

(defsvc exit-process
  (setq *k-exit* 1)
  (sched-kill-all))
