;;;; equeue.lisp - libkernel's event queues (kqueue-like): user events, and the display's and the GPU's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A queue holds registered events, each identified by (ident, filter): a
;;;; user event (filter -11), VideoOut's flip and vblank (-13, ident 6 and
;;;; 7), the GPU's interrupts (-14, ident the Gnm event type: #x40 end of
;;;; pipe). Libraries trigger them with (equeue-trigger ident filter data),
;;;; on every queue that has the event; sceKernelWaitEqueue hands out the
;;;; triggered ones, as struct kevent {u64 ident; s16 filter; u16 flags;
;;;; u32 fflags; u64 data; u64 udata} (32 bytes), and clears them. A
;;;; display event's data counts its triggers in bits 15:12 (at most 15)
;;;; and keeps its argument above (the flip argument << 16); a GPU event's
;;;; data is its event type; a user event's trigger sets its user data.
;;;;
;;;; Blocking: a wait with nothing triggered goes through EQUEUE-BLOCK,
;;;; the one seam with threads: it
;;;; blocks the calling thread (thread.lisp's scheduler) until a trigger
;;;; wakes it (EQUEUE-TRIGGER) or the timeout, then SCE_KERNEL_ERROR_ETIMEDOUT.
;;;;
;;;; Names, NIDs, filters and flags as shadPS4's
;;;; src/core/libraries/kernel/equeue.{h,cpp} declare them [SHADPS4]; the
;;;; structure is FreeBSD's kevent(2).

(in-package :os.orbis)

(defconstant +eq-max+ 16)               ; queues
(defconstant +eq-events+ 16)            ; events per queue
(defconstant +eq-handle-base+ #x100)
(defconstant +filter-user+ #xFFF5)      ; -11
(defconstant +filter-video-out+ #xFFF3) ; -13
(defconstant +filter-graphics+ #xFFF2)  ; -14
(defconstant +ev-add+ 1)
(defconstant +ev-clear+ #x20)
(defconstant +kernel-etimedout+ #x8002003C)
(defconstant +kernel-ebadf+ #x80020009)
(defconstant +kernel-enoent+ #x80020002)
(defconstant +kernel-enomem+ #x8002000C)

(declaim (type (simple-array u8 (16)) *eq-used*)
         (type (simple-array u8 (256)) *ev-used* *ev-triggered*)
         (type (simple-array u64 (256)) *ev-ident* *ev-data* *ev-udata*)
         (type (simple-array u32 (256)) *ev-filter* *ev-flags* *ev-fflags*))
(defparameter *eq-used* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *ev-used* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *ev-triggered* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *ev-ident* (make-array 256 :element-type 'u64 :initial-element 0))
(defparameter *ev-data* (make-array 256 :element-type 'u64 :initial-element 0))
(defparameter *ev-udata* (make-array 256 :element-type 'u64 :initial-element 0))
(defparameter *ev-filter* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *ev-flags* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *ev-fflags* (make-array 256 :element-type 'u32 :initial-element 0))

(defun eq-index (handle)
  "the queue of HANDLE -> its index, or 16 when there is none"
  (declare (type u64 handle))
  (let ((i (- handle +eq-handle-base+)))
    (if (and (>= handle +eq-handle-base+) (< i +eq-max+) (= (aref *eq-used* i) 1)) i +eq-max+)))

(defun eq-find (q ident filter)
  "the slot of event (IDENT, FILTER) in queue Q -> its index, or 256"
  (declare (type u64 q ident filter))
  (dotimes (k +eq-events+ 256)
    (let ((s (+ (* q +eq-events+) k)))
      (when (and (= (aref *ev-used* s) 1) (= (aref *ev-ident* s) ident) (= (aref *ev-filter* s) filter))
        (return s)))))

(defun equeue-add (handle ident filter flags udata)
  "register event (IDENT, FILTER) in the queue HANDLE (again: its flags and user data replaced) -> 0 or an error"
  (declare (type u64 handle ident filter flags udata))
  (let ((q (eq-index handle)))
    (when (= q +eq-max+) (return-from equeue-add +kernel-ebadf+))
    (let ((s (eq-find q ident filter)))
      (when (= s 256)
        (dotimes (k +eq-events+)
          (let ((t2 (+ (* q +eq-events+) k)))
            (when (= (aref *ev-used* t2) 0)
              (setf (aref *ev-used* t2) 1 (aref *ev-triggered* t2) 0 (aref *ev-data* t2) 0 (aref *ev-fflags* t2) 0)
              (setq s t2)
              (return)))))
      (when (= s 256) (return-from equeue-add +kernel-enomem+))
      (setf (aref *ev-ident* s) ident (aref *ev-filter* s) filter (aref *ev-flags* s) flags
            (aref *ev-udata* s) udata)
      0)))

(defun equeue-delete (handle ident filter)
  (declare (type u64 handle ident filter))
  (let ((q (eq-index handle)))
    (if (= q +eq-max+)
        +kernel-ebadf+
        (let ((s (eq-find q ident filter)))
          (if (= s 256) +kernel-enoent+ (progn (setf (aref *ev-used* s) 0) 0))))))

(defun equeue-trigger (ident filter data)
  "trigger event (IDENT, FILTER) in every queue that has it -> the number of queues; DATA as the event's data
   (user events), or its argument with a trigger count (display and GPU events)"
  (declare (type u64 ident filter data))
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (s 256)
      (when (and (= (aref *ev-used* s) 1) (= (aref *ev-ident* s) ident) (= (aref *ev-filter* s) filter))
        (if (/= filter +filter-video-out+)
            (if (= filter +filter-user+) (setf (aref *ev-udata* s) data) (setf (aref *ev-data* s) data))
            (let ((count (if (= (aref *ev-triggered* s) 1) (min 15 (+ 1 (ldb (byte 4 12) (aref *ev-data* s)))) 1)))
              (setf (aref *ev-data* s) (logior (logand data (lognot #xF000)) (ash count 12)))))
        (setf (aref *ev-triggered* s) 1)
        ;; a thread waiting on the slot's queue runs again (its wait is made again: thread.lisp)
        (thread-wake +wait-equeue+ (+ +eq-handle-base+ (floor s +eq-events+)))
        (setq n (+ n 1))))
    n))

(defun equeue-block (handle timeout)
  "wait on queue HANDLE until an event triggers or TIMEOUT (a guest pointer to microseconds, 0: forever)
   -> 0 when the thread blocked (src/os/orbis/hle/thread.lisp: the call is made again when it is
   woken, RIP at the thunk) or something may have triggered, else ETIMEDOUT (the wait timed out,
   *TIMEOUT is 0, or the thread cannot block: a guest call from the HLE)"
  (declare (type u64 handle timeout))
  (cond ((= (thread-timed-out-p) 1)
         (setf (aref *thr-timed-out* *cur-thread*) 0)
         +kernel-etimedout+)
        ((and (/= timeout 0) (= (mem-read 32 timeout :le) 0))
         +kernel-etimedout+)
        ((= (thread-block +wait-equeue+ handle (if (= timeout 0) 0 (mem-read 32 timeout :le))) 1)
         0)
        (t +kernel-etimedout+)))

(defun equeue-collect (q ev num)
  "copy up to NUM triggered events of queue Q to EV, clearing them -> how many"
  (declare (type u64 q ev num))
  (let ((n 0))
    (declare (type u64 n))
    (dotimes (k +eq-events+)
      (let ((s (+ (* q +eq-events+) k)))
        (when (and (< n num) (= (aref *ev-used* s) 1) (= (aref *ev-triggered* s) 1))
          (let ((at (+ ev (* 32 n))))
            (mem-write 64 at (aref *ev-ident* s) :le)
            (mem-write 16 (+ at 8) (aref *ev-filter* s) :le)
            (mem-write 16 (+ at 10) (aref *ev-flags* s) :le)
            (mem-write 32 (+ at 12) (aref *ev-fflags* s) :le)
            (mem-write 64 (+ at 16) (aref *ev-data* s) :le)
            (mem-write 64 (+ at 24) (aref *ev-udata* s) :le))
          (setf (aref *ev-triggered* s) 0)
          (when (= (aref *ev-filter* s) +filter-video-out+) (setf (aref *ev-data* s) 0))
          (setq n (+ n 1)))))
    n))

;; (*eq name)
(defhle "libkernel" "sceKernelCreateEqueue" :ret :i32 :args ((out :addr) (name :addr))
  (if (= out 0)
      #x80020016
      (let ((q +eq-max+))
        (dotimes (i +eq-max+)
          (when (= (aref *eq-used* i) 0) (setq q i) (return)))
        (if (= q +eq-max+)
            +kernel-enomem+
            (progn
              (setf (aref *eq-used* q) 1)
              (dotimes (k +eq-events+) (setf (aref *ev-used* (+ (* q +eq-events+) k)) 0))
              (mem-write 64 out (+ +eq-handle-base+ q) :le)
              0)))))

(defhle "libkernel" "sceKernelDeleteEqueue" :ret :i32 :args ((eq :i64))
  (let ((q (eq-index eq)))
    (if (= q +eq-max+) +kernel-ebadf+ (progn (setf (aref *eq-used* q) 0) 0))))

;; (eq *ev num *out *timo)
(defhle "libkernel" "sceKernelWaitEqueue" :ret :i32 :args ((eq :i64) (ev :addr) (num :i32) (out :addr) (timo :addr))
  (let ((q (eq-index eq)) (nmax (sext 32 (wrap 32 num))))
    (declare (type (signed-byte 64) nmax))
    (cond ((= q +eq-max+) +kernel-ebadf+)
          ((or (= ev 0) (<= nmax 0)) #x80020016)
          (t (let ((n (equeue-collect q ev (wrap 32 nmax))) (r 0))
               (declare (type u64 n r))
               ;; blocked (r 0): the call is made again when the thread is woken, and collects then (collecting
               ;; here too would take the events from that call: a trigger while switching, the scheduler's timer)
               (when (= n 0)
                 (setq r (equeue-block eq timo)))
               (unless (= out 0) (mem-write 32 out n :le))
               (if (> n 0) 0 r))))))

(defhle "libkernel" "sceKernelAddUserEvent" :ret :i32 :args ((eq :i64) (id :i32)) (equeue-add eq id +filter-user+ +ev-add+ 0))
(defhle "libkernel" "sceKernelAddUserEventEdge" :ret :i32 :args ((eq :i64) (id :i32)) (equeue-add eq id +filter-user+ (logior +ev-add+ +ev-clear+) 0))
(defhle "libkernel" "sceKernelTriggerUserEvent" :ret :i32 :args ((eq :i64) (id :i32) (udata :addr))
  (let ((q (eq-index eq)))
    (if (= q +eq-max+)
        +kernel-ebadf+
        (let ((s (eq-find q id +filter-user+)))
          (if (= s 256)
              +kernel-enoent+
              (progn (setf (aref *ev-udata* s) udata (aref *ev-triggered* s) 1)
                     (thread-wake +wait-equeue+ eq)
                     0))))))
(defhle "libkernel" "sceKernelDeleteUserEvent" :ret :i32 :args ((eq :i64) (id :i32)) (equeue-delete eq id +filter-user+))

(defhle "libkernel" "sceKernelGetEventUserData" :ret :addr :args ((ev :addr)) (if (= ev 0) 0 (mem-read 64 (+ ev 24) :le)))
(defhle "libkernel" "sceKernelGetEventId" :ret :u64 :args ((ev :addr)) (if (= ev 0) 0 (mem-read 64 ev :le)))
(defhle "libkernel" "sceKernelGetEventFilter" :ret :i32 :args ((ev :addr)) (if (= ev 0) 0 (sext 16 (mem-read 16 (+ ev 8) :le))))
(defhle "libkernel" "sceKernelGetEventData" :ret :i64 :args ((ev :addr)) (if (= ev 0) 0 (mem-read 64 (+ ev 16) :le)))
(defhle "libkernel" "sceKernelGetEventFflags" :ret :i64 :args ((ev :addr)) (if (= ev 0) 0 (mem-read 32 (+ ev 12) :le)))
(defhle "libkernel" "sceKernelGetEventError" :ret :i32 :args ((ev :addr)) 0)
(defhle "libkernel" "sceKernelGetKqueueFromEqueue" :ret :i32 :args ((eq :i64))
  (let ((q (eq-index eq))) (if (= q +eq-max+) +kernel-ebadf+ q)))
