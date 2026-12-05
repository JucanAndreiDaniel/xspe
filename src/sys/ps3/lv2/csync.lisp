;;;; csync.lisp - cellSync (libsync): the mutex.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A CellSyncMutex is one word of the game's memory, two u16 counters: at
;;;; 0 the locks released (rel), at 2 the locks asked for (acq). A lock
;;;; takes the next ticket (acq, which it advances) and holds the mutex once
;;;; rel reaches its ticket: the lockers get it in the order they asked. An
;;;; unlock advances rel. A trylock takes its ticket only when nobody holds
;;;; or waits (rel = acq). The layout, the checks and the codes follow
;;;; RPCS3's Modules/cellSync.h and cellSync.cpp [RPCS3] (facts only).
;;;;
;;;; libsync runs in the game's process, on the PPU and, with its own code,
;;;; on the SPUs: both sides change the word with their reservations. So
;;;; each change here is a compare-and-swap of the whole word in the stripe
;;;; of its 128-byte line (core's line-locked), atomic with a stwcx. and
;;;; with an SPU's putllc of the line.
;;;;
;;;; libsync's lock spins until its turn comes. Here the thread takes its
;;;; ticket, then waits by making the call again (hle-retry); an unlock
;;;; through the HLE wakes the waiters at once, one from an SPU is seen at
;;;; the next retry.
;;;;
;;;; cellSync's LF queue, as SPURS uses it, is in spurs.lisp.

(in-package :sys.ps3.lv2)

(defconstant cell_sync_error_busy #x8041010A)

;; a thread between the two steps of a lock: the mutex it has a ticket of
;; (0: none) and the ticket
(declaim (type (simple-array (unsigned-byte 32) (64)) *csync-lock-mutex*)
         (type (simple-array (unsigned-byte 16) (64)) *csync-lock-ticket*))
(defparameter *csync-lock-mutex* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *csync-lock-ticket* (make-array 64 :element-type '(unsigned-byte 16) :initial-element 0))

(defun csync-reset ()
  (dotimes (i ppu-thread-max)
    (setf (aref *csync-lock-mutex* i) 0 (aref *csync-lock-ticket* i) 0)))

(defun csync-cas (ea old new)
  "the word at EA is OLD: it becomes NEW -> T; else nothing is written"
  (declare (type (unsigned-byte 32) ea old new))
  (let ((ok (= (line-locked ea (mem-cas 32 ea old new)) 1)))
    (when ok (line-stored ea))
    ok))

(defun csync-mutex-error (mutex)
  (declare (type (unsigned-byte 32) mutex))
  (cond ((= mutex 0) cell_sync_error_null_pointer)
        ((/= (logand mutex 3) 0) cell_sync_error_align)
        (t cell_ok)))

(defmacro csync-rel (word) `(ldb (byte 16 16) ,word))
(defmacro csync-acq (word) `(ldb (byte 16 0) ,word))

(defun csync-mutex-ticket (mutex)
  "take the next ticket of MUTEX: acq advances -> its value before"
  (declare (type (unsigned-byte 32) mutex))
  (loop
    (let ((w (mem-read 32 mutex)))
      (when (csync-cas mutex w (logior (ash (csync-rel w) 16) (wrap 16 (+ (csync-acq w) 1))))
        (return (csync-acq w))))))

(defhle "cellSync" "cellSyncMutexInitialize" ((mutex u32))
  (let ((e (csync-mutex-error mutex)))
    (when (= e cell_ok)
      (loop (when (csync-cas mutex (mem-read 32 mutex) 0) (return))))
    e))

(defhle "cellSync" "cellSyncMutexLock" ((mutex u32))
  (let ((e (csync-mutex-error mutex)) (me *thr-current*))
    (cond ((/= e cell_ok) e)
          (t ;; the first call takes the ticket; a call made again has it
             (when (/= (aref *csync-lock-mutex* me) mutex)
               (setf (aref *csync-lock-ticket* me) (csync-mutex-ticket mutex)
                     (aref *csync-lock-mutex* me) mutex))
             (cond ((= (csync-rel (mem-read 32 mutex)) (aref *csync-lock-ticket* me))
                    (setf (aref *csync-lock-mutex* me) 0)
                    cell_ok)
                   (t (hle-retry cpu mutex)))))))

(defhle "cellSync" "cellSyncMutexTryLock" ((mutex u32))
  (let ((e (csync-mutex-error mutex)))
    (if (/= e cell_ok)
        e
        (loop
          (let ((w (mem-read 32 mutex)))
            (cond ((/= (csync-rel w) (csync-acq w)) (return cell_sync_error_busy))
                  ((csync-cas mutex w (logior (ash (csync-rel w) 16) (wrap 16 (+ (csync-acq w) 1))))
                   (return cell_ok))))))))

(defhle "cellSync" "cellSyncMutexUnlock" ((mutex u32))
  (let ((e (csync-mutex-error mutex)))
    (when (= e cell_ok)
      (loop
        (let ((w (mem-read 32 mutex)))
          (when (csync-cas mutex w (logior (ash (wrap 16 (+ (csync-rel w) 1)) 16) (csync-acq w)))
            (return))))
      (hle-retry-wake mutex))
    e))

(defhle-todo "cellSync"
  "cellSyncBarrierInitialize" "cellSyncBarrierNotify" "cellSyncBarrierTryNotify" "cellSyncBarrierWait"
  "cellSyncBarrierTryWait"
  "cellSyncRwmInitialize" "cellSyncRwmRead" "cellSyncRwmTryRead" "cellSyncRwmWrite" "cellSyncRwmTryWrite"
  "cellSyncQueueInitialize" "cellSyncQueuePush" "cellSyncQueueTryPush" "cellSyncQueuePop" "cellSyncQueueTryPop"
  "cellSyncQueuePeek" "cellSyncQueueTryPeek" "cellSyncQueueSize" "cellSyncQueueClear"
  "cellSyncLFQueueInitialize" "cellSyncLFQueueGetEntrySize" "cellSyncLFQueueSize" "cellSyncLFQueueClear"
  "cellSyncLFQueueGetDirection" "cellSyncLFQueueDepth" "_cellSyncLFQueueGetSignalAddress"
  "_cellSyncLFQueueGetPushPointer" "_cellSyncLFQueueGetPushPointer2" "_cellSyncLFQueueCompletePushPointer"
  "_cellSyncLFQueueCompletePushPointer2" "_cellSyncLFQueuePushBody" "_cellSyncLFQueueGetPopPointer"
  "_cellSyncLFQueueGetPopPointer2" "_cellSyncLFQueueCompletePopPointer2" "_cellSyncLFQueuePopBody"
  "_cellSyncLFQueueAttachLv2EventQueue" "_cellSyncLFQueueDetachLv2EventQueue")
