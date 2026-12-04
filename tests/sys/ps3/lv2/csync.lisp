;; cellSync's mutex: the two counters of its word, the order of the
;; lockers, a lock that waits by making its call again.

(in-package :sys.ps3.lv2)

(hle-reset)
(defparameter *m* #x00400000)

(defun as-thread (slot) (setq *thr-current* slot) (thr-cpu slot))
(defun retrying (slot mutex)
  "is thread SLOT waiting to make its call on MUTEX again?"
  (and (= (aref *thr-state* slot) thread-waiting) (= (aref *thr-wait* slot) wait-retry)
       (= (aref *thr-wobj* slot) mutex)))

(let ((sy (hle-module "cellSync")) (mutex (+ *m* #x100)))
  (dotimes (s 4)
    (setf (aref *thr-state* s) thread-ready (ppu-pc (thr-cpu s)) #x10000 (ppu-lr (thr-cpu s)) #x20000))
  (call (as-thread 0) sy (nid "cellSyncMutexInitialize") 0)
  (check "initialize: no mutex" (r3 (thr-cpu 0)) cell_sync_error_null_pointer)
  (call (as-thread 0) sy (nid "cellSyncMutexInitialize") (+ mutex 2))
  (check "initialize: not at a word" (r3 (thr-cpu 0)) cell_sync_error_align)
  (mem-write 32 mutex #xDEADBEEF)
  (call (as-thread 0) sy (nid "cellSyncMutexInitialize") mutex)
  (check "initialize" (list (r3 (thr-cpu 0)) (mem-read 32 mutex)) (list cell_ok 0))
  (call (as-thread 0) sy (nid "cellSyncMutexLock") 0)
  (check "lock: no mutex" (r3 (thr-cpu 0)) cell_sync_error_null_pointer)
  (call (as-thread 0) sy (nid "cellSyncMutexTryLock") (+ mutex 1))
  (check "trylock: not at a word" (r3 (thr-cpu 0)) cell_sync_error_align)
  (call (as-thread 0) sy (nid "cellSyncMutexUnlock") 0)
  (check "unlock: no mutex" (r3 (thr-cpu 0)) cell_sync_error_null_pointer)

  ;; rel in the high half, acq in the low one
  (call (as-thread 0) sy (nid "cellSyncMutexTryLock") mutex)
  (check "trylock" (list (r3 (thr-cpu 0)) (hexs (mem-read 32 mutex))) (list cell_ok "00000001"))
  (call (as-thread 1) sy (nid "cellSyncMutexTryLock") mutex)
  (check "trylock held" (list (r3 (thr-cpu 1)) (hexs (mem-read 32 mutex))) (list cell_sync_error_busy "00000001"))
  (call (as-thread 0) sy (nid "cellSyncMutexUnlock") mutex)
  (check "unlock" (list (r3 (thr-cpu 0)) (hexs (mem-read 32 mutex))) (list cell_ok "00010001"))
  (call (as-thread 0) sy (nid "cellSyncMutexLock") mutex)
  (check "lock" (list (r3 (thr-cpu 0)) (hexs (mem-read 32 mutex)) (aref *thr-state* 0))
         (list cell_ok "00010002" thread-ready))

  ;; held: threads 1 and 2 take their tickets and wait, r3 (the mutex)
  ;; left alone for the call they make again
  (call (as-thread 1) sy (nid "cellSyncMutexLock") mutex)
  (check "lock held: a ticket, and the call again"
         (list (hexs (mem-read 32 mutex)) (retrying 1 mutex) (ldb (byte 32 0) (aref (ppu-gpr (thr-cpu 1)) 3))
               (ppu-npc (thr-cpu 1)))
         (list "00010003" t mutex #x10000))
  (call (as-thread 2) sy (nid "cellSyncMutexLock") mutex)
  (check "a second waiter" (list (hexs (mem-read 32 mutex)) (retrying 2 mutex)) (list "00010004" t))
  (call (as-thread 3) sy (nid "cellSyncMutexTryLock") mutex)
  (check "trylock with waiters" (list (r3 (thr-cpu 3)) (hexs (mem-read 32 mutex))) (list cell_sync_error_busy "00010004"))
  ;; a waiter that runs again before an unlock takes no second ticket
  (setf (aref *thr-state* 1) thread-ready)
  (call (as-thread 1) sy (nid "cellSyncMutexLock") mutex)
  (check "the call again: the same ticket" (list (hexs (mem-read 32 mutex)) (retrying 1 mutex)) (list "00010004" t))

  ;; the unlock wakes the waiters; the mutex goes to the first ticket
  (call (as-thread 0) sy (nid "cellSyncMutexUnlock") mutex)
  (check "unlock wakes the waiters"
         (list (r3 (thr-cpu 0)) (hexs (mem-read 32 mutex)) (aref *thr-state* 1) (aref *thr-state* 2))
         (list cell_ok "00020004" thread-ready thread-ready))
  (call (as-thread 2) sy (nid "cellSyncMutexLock") mutex)
  (check "the later ticket waits on" (list (hexs (mem-read 32 mutex)) (retrying 2 mutex)) (list "00020004" t))
  (call (as-thread 1) sy (nid "cellSyncMutexLock") mutex)
  (check "the first ticket holds the mutex" (list (r3 (thr-cpu 1)) (aref *thr-state* 1)) (list cell_ok thread-ready))
  (call (as-thread 1) sy (nid "cellSyncMutexUnlock") mutex)
  (call (as-thread 2) sy (nid "cellSyncMutexLock") mutex)
  (check "then the second" (list (r3 (thr-cpu 2)) (hexs (mem-read 32 mutex))) (list cell_ok "00030004"))

  ;; an unlock that the HLE does not see (an SPU's, the game's own code):
  ;; the waiter finds it when it makes its call again
  (call (as-thread 3) sy (nid "cellSyncMutexLock") mutex)
  (check "a waiter" (list (hexs (mem-read 32 mutex)) (retrying 3 mutex)) (list "00030005" t))
  (mem-write 16 mutex 4)
  (setf (aref *thr-state* 3) thread-ready)
  (call (as-thread 3) sy (nid "cellSyncMutexLock") mutex)
  (check "an unlock from outside the HLE" (r3 (thr-cpu 3)) cell_ok)

  ;; the counters wrap at 16 bits
  (mem-write 32 mutex #xFFFFFFFF)
  (call (as-thread 0) sy (nid "cellSyncMutexLock") mutex)
  (check "acq wraps" (list (r3 (thr-cpu 0)) (hexs (mem-read 32 mutex))) (list cell_ok "FFFF0000"))
  (call (as-thread 0) sy (nid "cellSyncMutexUnlock") mutex)
  (check "rel wraps" (hexs (mem-read 32 mutex)) "00000000"))
