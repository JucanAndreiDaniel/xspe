;;;; pthrex.lisp - libkernel's other pthread calls: attributes kept, cancellation, cleanup handlers, semaphores.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The rest of the thread calls of thread.lisp's objects, each as a function giving the errno (0 done)
;;;; and its sce form (#x80020000 + errno), the POSIX ones where a game imports them by their plain
;;;; name (src/sys/ps5/hle/kpthr.lisp gives the PS5's second names). The blocks they read and set:
;;;;   a thread attribute (attr-new): solo scheduling at 48, the scope at 52 (PROCESS 0, SYSTEM 2);
;;;;   a mutex: the priority ceiling at 12, spin loops at 16, yield loops at 20;
;;;;   a mutex attribute: the type at 0, protocol at 4, priority ceiling at 8, process-shared at 12;
;;;;   a condition attribute: the clock at 0 (REALTIME 0, VIRTUAL 1, PROF 2, MONOTONIC 4), shared at 4;
;;;;   a read-write lock attribute: the type at 0, process-shared at 4 (PRIVATE 0, SHARED 1).
;;;; Cancellation is deferred: a request is acted on at scePthreadTestcancel / pthread_testcancel only
;;;; (the thread ends with PTHREAD_CANCELED, 1), not in a blocking call. Cleanup handlers (FreeBSD's
;;;; struct pthread_cleanup: routine, argument, on-heap int, the one before) are kept per thread and
;;;; run by a pop that asks it. The sce semaphores (scePthreadSem*) are sem_t's (thread.lisp's blocks).
;;;; As [KYTYPS5] src/kernel/pthread.cpp and semaphore.cpp, [ANYPS5] core/libs/prx/libkernel/Pthread
;;;; (Posix/*.cpp, src/Thread.cpp, src/Cond.cpp, src/Mutex.cpp: the checks and codes).

(in-package :os.orbis)

(declaim (type (simple-array u8 (192)) *thr-cancel* *thr-cancel-off* *thr-cancel-async*)
         (type (simple-array u64 (192)) *thr-cleanup*))
(defparameter *thr-cancel* (make-array 192 :element-type 'u8 :initial-element 0))
(defparameter *thr-cancel-off* (make-array 192 :element-type 'u8 :initial-element 0))
(defparameter *thr-cancel-async* (make-array 192 :element-type 'u8 :initial-element 0))
(defparameter *thr-cleanup* (make-array 192 :element-type 'u64 :initial-element 0))
(defparameter *pt-concurrency* 0)
(declaim (type u64 *pt-concurrency*))

(defmacro pt-sce (e) `(let ((v ,e)) (if (= v 0) 0 (+ #x80020000 v))))

(defun pt-thread (h)
  "the live thread of handle H -> its index, or +max-threads+"
  (declare (type u64 h))
  (let ((i (thread-of-handle h)))
    (if (or (>= i *thr-count*) (= (aref *thr-state* i) +thr-free+) (= (aref *thr-state* i) +thr-exited+))
        +max-threads+
        i)))

;;; ---- attribute fields -----------------------------------------------------------------------------

(defun pt-field-get (a off out)
  "the u32 at OFF of the block *A to *OUT -> 0, EINVAL"
  (declare (type u64 a off out))
  (let ((o (attr-obj a)))
    (if (or (= o 0) (= out 0)) 22 (progn (mem-write 32 out (mem-read 32 (+ o off) :le) :le) 0))))
(defun pt-field-set (a off v ok)
  "the u32 at OFF of the block *A to V when OK -> 0, EINVAL"
  (declare (type u64 a off v))
  (let ((o (attr-obj a)))
    (if (or (= o 0) (not ok)) 22 (progn (mem-write 32 (+ o off) v :le) 0))))
(defun pshared-ok (v) (declare (type u64 v)) (<= (wrap 32 v) 1))

(defpthread ("scePthreadAttrGetsolosched" nil) (a out) (pt-field-get a 48 out))
(defpthread ("scePthreadAttrSetsolosched" nil) (a v) (pt-field-set a 48 v t))
(defun pt-attr-getscope (a out) (declare (type u64 a out)) (pt-field-get a 52 out))
(defun pt-attr-setscope (a v) (declare (type u64 a v)) (pt-field-set a 52 v (or (= v 0) (= v 2))))

(defpthread ("scePthreadCondattrGetclock" "pthread_condattr_getclock") (a out) (pt-field-get a 0 out))
(defpthread ("scePthreadCondattrSetclock" "pthread_condattr_setclock") (a v)
  (pt-field-set a 0 v (or (<= v 2) (= v 4))))
(defpthread ("scePthreadCondattrGetpshared" "pthread_condattr_getpshared") (a out) (pt-field-get a 4 out))
(defpthread ("scePthreadCondattrSetpshared" "pthread_condattr_setpshared") (a v) (pt-field-set a 4 v (pshared-ok v)))

(defpthread ("scePthreadMutexattrGetprotocol" "pthread_mutexattr_getprotocol") (a out) (pt-field-get a 4 out))
(defpthread ("scePthreadMutexattrGetprioceiling" "pthread_mutexattr_getprioceiling") (a out) (pt-field-get a 8 out))
(defpthread ("scePthreadMutexattrSetprioceiling" "pthread_mutexattr_setprioceiling") (a v) (pt-field-set a 8 v t))
(defpthread ("scePthreadMutexattrGetpshared" "pthread_mutexattr_getpshared") (a out) (pt-field-get a 12 out))
(defpthread ("scePthreadMutexattrSetpshared" "pthread_mutexattr_setpshared") (a v) (pt-field-set a 12 v (pshared-ok v)))
;; the kind is the type; getkind takes the attribute itself (not its address) and gives the kind
(defpthread ("scePthreadMutexattrSetkind" "pthread_mutexattr_setkind_np") (a v) (pt-field-set a 0 v (<= (wrap 32 v) 4)))
(defhle "libkernel" "scePthreadMutexattrGetkind" :ret :i32 :args ((o :addr)) (if (= o 0) (+ #x80020000 22) (mem-read 32 o :le)))
(defun pt-mutexattr-getkind (o) (declare (type u64 o)) (if (= o 0) (progn (set-errno 22) #xFFFFFFFF) (mem-read 32 o :le)))

(defpthread ("scePthreadRwlockattrGettype" "pthread_rwlockattr_gettype_np") (a out) (pt-field-get a 0 out))
(defpthread ("scePthreadRwlockattrSettype" "pthread_rwlockattr_settype_np") (a v) (pt-field-set a 0 v t))
(defpthread ("scePthreadRwlockattrGetpshared" "pthread_rwlockattr_getpshared") (a out) (pt-field-get a 4 out))
(defpthread ("scePthreadRwlockattrSetpshared" "pthread_rwlockattr_setpshared") (a v) (pt-field-set a 4 v (pshared-ok v)))

;;; ---- mutex fields -------------------------------------------------------------------------------

(defun pt-mutex-get (m off out)
  (declare (type u64 m off out))
  (cond ((= m 0) 22) ((= out 0) 14) (t (mem-write 32 out (mem-read 32 (+ (mutex-obj m) off) :le) :le) 0)))
(defun pt-mutex-set (m off v)
  (declare (type u64 m off v))
  (if (= m 0) 22 (progn (mem-write 32 (+ (mutex-obj m) off) v :le) 0)))
(defpthread ("scePthreadMutexGetprioceiling" "pthread_mutex_getprioceiling") (m out) (pt-mutex-get m 12 out))
;; (mutex ceiling *old)
(defpthread ("scePthreadMutexSetprioceiling" "pthread_mutex_setprioceiling") (m v old)
  (if (= m 0) 22 (progn (when (/= old 0) (pt-mutex-get m 12 old)) (pt-mutex-set m 12 v))))
(defpthread ("scePthreadMutexGetspinloops" "pthread_mutex_getspinloops_np") (m out) (pt-mutex-get m 16 out))
(defpthread ("scePthreadMutexSetspinloops" "pthread_mutex_setspinloops_np") (m v) (pt-mutex-set m 16 v))
(defpthread ("scePthreadMutexGetyieldloops" "pthread_mutex_getyieldloops_np") (m out) (pt-mutex-get m 20 out))
(defpthread ("scePthreadMutexSetyieldloops" "pthread_mutex_setyieldloops_np") (m v) (pt-mutex-set m 20 v))

;;; ---- condition signalled to one thread ----------------------------------------------------------

(defun pt-cond-signalto (c h)
  "wake thread H if it waits on the condition at C -> 0, EINVAL, ESRCH"
  (declare (type u64 c h))
  (let ((i (pt-thread h)) (o (if (= c 0) 0 (cond-obj c))))
    (cond ((= c 0) 22)
          ((= i +max-threads+) 3)
          (t (when (and (= (aref *thr-state* i) +thr-blocked+) (= (aref *thr-wait-kind* i) +wait-cond+)
                        (= (aref *thr-wait-obj* i) o))
               (setf (aref *thr-state* i) +thr-run+ (aref *thr-wake-at* i) 0))
             0))))
(defpthread ("scePthreadCondSignalto" "pthread_cond_signalto_np") (c h) (pt-cond-signalto c h))

;;; ---- cancellation -------------------------------------------------------------------------------

(defpthread ("scePthreadCancel" "pthread_cancel") (h)
  (let ((i (pt-thread h))) (if (= i +max-threads+) 3 (progn (setf (aref *thr-cancel* i) 1) 0))))
(defpthread ("scePthreadSetcancelstate" "pthread_setcancelstate") (state old)
  (if (> (wrap 32 state) 1)
      22
      (progn (when (/= old 0) (mem-write 32 old (aref *thr-cancel-off* *cur-thread*) :le))
             (setf (aref *thr-cancel-off* *cur-thread*) (wrap 8 state))
             0)))
(defpthread ("scePthreadSetcanceltype" "pthread_setcanceltype") (type old)
  (if (not (or (= (wrap 32 type) 0) (= (wrap 32 type) 2)))
      22
      (progn (when (/= old 0) (mem-write 32 old (* 2 (aref *thr-cancel-async* *cur-thread*)) :le))
             (setf (aref *thr-cancel-async* *cur-thread*) (if (= type 2) 1 0))
             0)))
(defun pt-testcancel ()
  "end the current thread (PTHREAD_CANCELED) when a cancel waits for it and it is not disabled"
  (if (and (= (aref *thr-cancel* *cur-thread*) 1) (= (aref *thr-cancel-off* *cur-thread*) 0))
      (progn (setf (aref *thr-cancel* *cur-thread*) 0) (thread-exit 1))
      0))
(defhle "libkernel" "scePthreadTestcancel" :ret :void :args () (pt-testcancel))
(defhle "libkernel" "pthread_testcancel" :ret :void :args () (pt-testcancel))

;;; ---- cleanup handlers ---------------------------------------------------------------------------

(defun pt-cleanup-push (routine arg info heap)
  "push the handler block INFO (ROUTINE ARG) on the current thread's list"
  (declare (type u64 routine arg info heap))
  (when (/= info 0)
    (mem-write 64 info routine :le) (mem-write 64 (+ info 8) arg :le)
    (mem-write 32 (+ info 16) heap :le) (mem-write 64 (+ info 24) (aref *thr-cleanup* *cur-thread*) :le)
    (setf (aref *thr-cleanup* *cur-thread*) info))
  0)
(defun pt-cleanup-pop (execute)
  "pop the current thread's last handler, calling it when EXECUTE"
  (declare (type u64 execute))
  (let ((h (aref *thr-cleanup* *cur-thread*)))
    (when (/= h 0)
      (setf (aref *thr-cleanup* *cur-thread*) (mem-read 64 (+ h 24) :le))
      (when (/= (wrap 32 execute) 0) (guest-call (mem-read 64 h :le) (mem-read 64 (+ h 8) :le) 0 0 0))
      (when (= (mem-read 32 (+ h 16) :le) 1) (heap-free h)))
    0))

;;; ---- the sce semaphores -------------------------------------------------------------------------

(defun psem-obj (s) (declare (type u64 s)) (if (= s 0) 0 (mem-read 64 s :le)))
;; (sem flag value name): FLAG must be 0
(defhle "libkernel" "scePthreadSemInit" :ret :i32 :args ((s :addr) (flag :i32) (v :u32) (name :addr))
  (cond ((or (= s 0) (/= (wrap 32 flag) 0)) (+ #x80020000 22))
        (t (mem-write 64 s (sema-new (wrap 32 v) #x7FFFFFFF) :le) 0)))
(defhle "libkernel" "scePthreadSemDestroy" :ret :i32 :args ((s :addr))
  (if (= (psem-obj s) 0) (+ #x80020000 22) (progn (mem-write 64 s 0 :le) 0)))
(defhle "libkernel" "scePthreadSemWait" :ret :i32 :args ((s :addr))
  (let ((o (psem-obj s))) (if (= o 0) (+ #x80020000 22) (pt-sce (sema-wait o 1 0 0)))))
(defhle "libkernel" "scePthreadSemTrywait" :ret :i32 :args ((s :addr))
  (let ((o (psem-obj s))) (if (= o 0) (+ #x80020000 22) (pt-sce (let ((e (sema-wait o 1 0 1))) (if (= e 16) 35 e))))))
;; (sem usec)
(defhle "libkernel" "scePthreadSemTimedwait" :ret :i32 :args ((s :addr) (usec :u32))
  (let ((o (psem-obj s))) (if (= o 0) (+ #x80020000 22) (pt-sce (sema-wait o 1 (max 1 (wrap 32 usec)) 0)))))
(defhle "libkernel" "scePthreadSemPost" :ret :i32 :args ((s :addr))
  (let ((o (psem-obj s))) (if (= o 0) (+ #x80020000 22) (sema-signal o 1))))
(defhle "libkernel" "scePthreadSemGetvalue" :ret :i32 :args ((s :addr) (out :addr))
  (let ((o (psem-obj s)))
    (if (or (= o 0) (= out 0)) (+ #x80020000 22) (progn (mem-write 32 out (mem-read 32 o :le) :le) 0))))

;;; ---- the rest for kpthr.lisp --------------------------------------------------------------------

(defun pt-timedjoin (h out ts)
  "pthread_timedjoin_np: join H, or ETIMEDOUT when TS (absolute) passes first"
  (declare (type u64 h out ts))
  (let ((t1 (thread-of-handle h)))
    (cond ((= ts 0) 22)
          ((>= (mem-read 64 (+ ts 8) :le) 1000000000) 22)
          ((or (>= t1 *thr-count*) (= (aref *thr-state* t1) +thr-free+)) 3)
          ((= t1 *cur-thread*) 11)
          ((= (aref *thr-state* t1) +thr-exited+)
           (unless (= out 0) (mem-write 64 out (aref *thr-ret* t1) :le))
           (setf (aref *thr-state* t1) +thr-free+)
           0)
          ((= (thread-timed-out-p) 1) (setf (aref *thr-timed-out* *cur-thread*) 0) 60)
          (t (let* ((now (guest-usec)) (at (timespec-usec ts)))
               (cond ((<= at now) 60)
                     ((= (thread-block +wait-join+ h (- at now)) 1) 0)
                     (t 60)))))))
(defun pt-kill (h sig)
  (declare (type u64 h sig))
  (cond ((= (pt-thread h) +max-threads+) 3)
        ((> (wrap 32 sig) 128) 22)
        ((= (wrap 32 sig) 0) 0)
        (t (say 1 "kernel: pthread_kill of signal " (udec (wrap 32 sig)) ": not delivered (no signals)") 0)))
(defun pt-cpuclockid (h out)
  (declare (type u64 h out))
  (let ((i (pt-thread h)))
    (cond ((= h 0) 22) ((= out 0) 14) ((= i +max-threads+) 3)
          (t (mem-write 32 out (logior #x80000000 i) :le) 0))))

;;; ---- scePthread barriers and extended calls -------------------------------------------------------

(defconstant +wait-sce-barrier+ 25)

(defun pthrex-obj (p) (declare (type u64 p)) (if (= p 0) 0 (mem-read 64 p :le)))
(defun pthrex-block (p size)
  "allocate a zeroed block of SIZE bytes at *P -> 0, EINVAL, ENOMEM"
  (declare (type u64 p size))
  (if (= p 0)
      22
      (let ((b (heap-alloc size 16)))
        (if (= b 0) 12 (progn (guest-zero (wrap 32 b) size) (mem-write 64 p b :le) 0)))))
(defun pthrex-unblock (p)
  "free the block at *P -> 0, EINVAL"
  (declare (type u64 p))
  (let ((b (pthrex-obj p))) (if (= b 0) 22 (progn (mem-write 64 p 0 :le) (heap-free b) 0))))

(defhle "libkernel" "scePthreadBarrierattrInit" :ret :i32 :args ((a :addr))
  (pt-sce (pthrex-block a 16)))
(defhle "libkernel" "scePthreadBarrierattrDestroy" :ret :i32 :args ((a :addr))
  (pt-sce (pthrex-unblock a)))
(defhle "libkernel" "scePthreadBarrierattrGetpshared" :ret :i32 :args ((a :addr) (out :addr))
  (let ((o (pthrex-obj a))) (if (or (= o 0) (= out 0)) (pt-sce 22) (progn (mem-write 32 out 0 :le) 0))))
(defhle "libkernel" "scePthreadBarrierattrSetpshared" :ret :i32 :args ((a :addr) (v :i32))
  (let ((o (pthrex-obj a))) (if (or (= o 0) (/= (wrap 32 v) 0)) (pt-sce 22) 0)))
;; (*barrier *attr count name): SCE_PTHREAD_BARRIER_SERIAL_THREAD (-1, #xFFFFFFFF) for serial thread
(defhle "libkernel" "scePthreadBarrierInit" :ret :i32 :args ((b :addr) (a :addr) (n :u32) (name :addr))
  (cond ((or (= b 0) (= (wrap 32 n) 0) (> (wrap 32 n) #x7FFFFFFF)) (pt-sce 22))
        (t (let ((e (pthrex-block b 16)))
             (when (= e 0) (mem-write 32 (pthrex-obj b) (wrap 32 n) :le))
             (pt-sce e)))))
(defhle "libkernel" "scePthreadBarrierDestroy" :ret :i32 :args ((b :addr))
  (let ((o (pthrex-obj b)))
    (cond ((= o 0) (pt-sce 22))
          ((/= (mem-read 32 (+ o 4) :le) 0) (pt-sce 16))
          (t (pt-sce (pthrex-unblock b))))))
(defhle "libkernel" "scePthreadBarrierWait" :ret :i32 :args ((b :addr))
  (let ((o (pthrex-obj b)))
    (cond ((= o 0) (pt-sce 22))
          ((= (thread-phase) 1) (set-thread-phase 0) 0)
          (t (let ((n (+ 1 (mem-read 32 (+ o 4) :le))))
               (if (>= n (mem-read 32 o :le))
                   (progn (mem-write 32 (+ o 4) 0 :le)
                          (mem-write 32 (+ o 8) (wrap 32 (+ 1 (mem-read 32 (+ o 8) :le))) :le)
                          (thread-wake +wait-sce-barrier+ o)
                          #xFFFFFFFF)
                   (progn (mem-write 32 (+ o 4) n :le)
                          (set-thread-phase 1)
                          (when (= (thread-block +wait-sce-barrier+ o 0) 0) (set-thread-phase 0))
                          0)))))))

;; additional scePthread / pthread attribute, lifecycle, mutex, and suspension calls
(defhle "libkernel" "scePthreadAttrGetscope" :ret :i32 :args ((a :addr) (out :addr))
  (pt-sce (pt-attr-getscope a out)))
(defhle "libkernel" "scePthreadAttrSetscope" :ret :i32 :args ((a :addr) (v :i32))
  (pt-sce (pt-attr-setscope a v)))
(defhle "libkernel" "scePthreadAttrSetcreatesuspend" :ret :i32 :args ((a :addr))
  (if (= (attr-obj a) 0) (pt-sce 22) 0))
(defhle "libkernel" "pthread_attr_setcreatesuspend_np" :ret :i32 :args ((a :addr))
  (if (= (attr-obj a) 0) 22 0))
(defhle "libkernel" "pthread_attr_getsolosched_np" :ret :i32 :args ((a :addr) (out :addr))
  (pt-field-get a 48 out))
(defhle "libkernel" "scePthreadAtfork" :ret :i32 :args ((prepare :addr) (parent :addr) (child :addr)) 0)
(defhle "libkernel" "scePthreadGetconcurrency" :ret :i32 :args () *pt-concurrency*)
(defhle "libkernel" "scePthreadSetconcurrency" :ret :i32 :args ((n :i32))
  (if (logbitp 31 n) (pt-sce 22) (progn (setq *pt-concurrency* (wrap 32 n)) 0)))
(defhle "libkernel" "scePthreadGetcpuclockid" :ret :i32 :args ((h :addr) (out :addr))
  (pt-sce (pt-cpuclockid h out)))
(defhle "libkernel" "scePthreadTimedjoin" :ret :i32 :args ((h :addr) (out :addr) (usec :u32))
  (let ((t1 (thread-of-handle h)))
    (pt-sce (cond ((or (>= t1 *thr-count*) (= (aref *thr-state* t1) +thr-free+)) 3)
                  ((= t1 *cur-thread*) 11)
                  ((= (aref *thr-state* t1) +thr-exited+)
                   (unless (= out 0) (mem-write 64 out (aref *thr-ret* t1) :le))
                   (setf (aref *thr-state* t1) +thr-free+)
                   0)
                  ((= (thread-timed-out-p) 1) (setf (aref *thr-timed-out* *cur-thread*) 0) 60)
                  ((= (wrap 32 usec) 0) 60)
                  ((= (thread-block +wait-join+ h (wrap 32 usec)) 1) 0)
                  (t 60)))))
(defhle "libkernel" "scePthreadMain" :ret :i32 :args () (if (= *cur-thread* 0) 1 0))
(defhle "libkernel" "pthread_main_np" :ret :i32 :args () (if (= *cur-thread* 0) 1 0))
(defhle "libkernel" "scePthreadSingle" :ret :i32 :args () 0)
(defhle "libkernel" "pthread_single_np" :ret :i32 :args () 0)
(defhle "libkernel" "scePthreadMulti" :ret :i32 :args () 0)
(defhle "libkernel" "pthread_multi_np" :ret :i32 :args () 0)
(defhle "libkernel" "scePthreadMutexIsowned" :ret :i32 :args ((m :addr))
  (let ((o (if (= m 0) 0 (mem-read 64 m :le)))) (if (< o 4) 0 (b2i (= (mem-read 32 o :le) (+ *cur-thread* 1))))))
(defhle "libkernel" "scePthreadMutexInitForInternalLibc" :ret :i32 :args ((m :addr) (attr :addr) (name :addr))
  (pt-sce (mutex-init m attr)))
(defhle "libkernel" "scePthreadMutexattrInitForInternalLibc" :ret :i32 :args ((a :addr))
  (let ((p (heap-alloc 16 16))) (guest-zero (wrap 32 p) 16) (mem-write 32 p 1 :le) (mem-write 64 a p :le) 0))
(defhle "libkernel" "scePthreadMutexattrGetgen" :ret :i32 :args ((a :addr) (out :addr))
  (if (or (= (attr-obj a) 0) (= out 0)) (pt-sce 22) (progn (mem-write 32 out 0 :le) 0)))
(defhle "libkernel" "scePthreadMutexattrSetgen" :ret :i32 :args ((a :addr) (gen :i32))
  (if (= (attr-obj a) 0) (pt-sce 22) 0))
(defhle "libkernel" "pthread_mutexattr_getgen_np" :ret :i32 :args ((a :addr) (out :addr))
  (if (or (= (attr-obj a) 0) (= out 0)) 22 (progn (mem-write 32 out 0 :le) 0)))
(defhle "libkernel" "pthread_mutexattr_setgen_np" :ret :i32 :args ((a :addr) (gen :i32))
  (if (= (attr-obj a) 0) 22 0))
(defhle "libkernel" "scePthreadSetName" :ret :i32 :args ((h :addr) (name :addr))
  (let ((i (thread-live h)))
    (if (>= i +max-threads+) (pt-sce 22) (progn (unless (= name 0) (thread-name-set i name)) 0))))
(defhle "libkernel" "pthread_set_defaultstacksize_np" :ret :i32 :args ((size :usize)) 0)
(defhle "libkernel" "scePthreadSetBesteffort" :ret :i32 :args ((h :addr) (prio :i32) (policy :i32))
  (let ((i (thread-live h))) (if (>= i +max-threads+) (pt-sce 3) 0)))
(defhle "libkernel" "pthread_getstack_np" :ret :i32 :args ((h :addr) (addr :addr) (size :addr))
  (let ((t1 (thread-of-handle h)))
    (cond ((>= t1 *thr-count*) 3)
          (t (unless (= addr 0) (mem-write 64 addr (if (= t1 0) +stack-base+ (aref *thr-stack* t1)) :le))
             (unless (= size 0) (mem-write 64 size (if (= t1 0) +main-stack-size+ (aref *thr-stacksize* t1)) :le))
             0))))
(defhle "libkernel" "scePthreadSuspend" :ret :i32 :args ((h :addr))
  (if (= (pt-thread h) +max-threads+) (pt-sce 3) 0))
(defhle "libkernel" "scePthreadResume" :ret :i32 :args ((h :addr))
  (if (= (pt-thread h) +max-threads+) (pt-sce 3) 0))
(defhle "libkernel" "scePthreadSuspendAll" :ret :i32 :args () 0)
(defhle "libkernel" "scePthreadResumeAll" :ret :i32 :args () 0)
(defhle "libkernel" "pthread_suspend_np" :ret :i32 :args ((h :addr))
  (if (= (pt-thread h) +max-threads+) 3 0))
(defhle "libkernel" "pthread_resume_np" :ret :i32 :args ((h :addr))
  (if (= (pt-thread h) +max-threads+) 3 0))
(defhle "libkernel" "pthread_suspend_all_np" :ret :void :args () 0)
(defhle "libkernel" "pthread_resume_all_np" :ret :void :args () 0)
