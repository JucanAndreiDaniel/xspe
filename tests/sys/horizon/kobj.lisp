;; Horizon's events and shared memory (src/sys/horizon/kernel/event.lisp,
;; shmem.lisp): an event a service keeps, its handles, WaitSynchronization
;; on it, ClearEvent and ResetSignal with their refusals, the slot freed
;; with its last reference; a shared memory's handle, MapSharedMemory and
;; UnmapSharedMemory with their refusals and the bytes copied each way (mle,
;; horizon_kobj) or the pages shared (hle, horizon_kobj_hle: hlebuild.lisp
;; first, the shm-alias switch on). The SVCs run on thread 0's registers, as
;; the A64 code calls them. Each line: the call and its result.
(in-package :sys.horizon.kernel)

(defconstant +handles+ #x06100000)   ; the handles WaitSynchronization reads
(defconstant +map+ #x10000000)       ; where the program maps the shared memory

(defun cpu0 () (aref *k-cpu* 0))
(defun x (i) (aref (a64-x (cpu0)) i))
(defun call (fn &rest args)
  "run the SVC FN with ARGS in X0.. -> X0, the result"
  (loop for a in args for i from 0 do (setf (aref (a64-x (cpu0)) i) a))
  (funcall fn (cpu0))
  (x 0))

(defun wait-on (hs timeout)
  "WaitSynchronization on the handles HS -> \"result, index\""
  (loop for h in hs for i from 0 do (ww32 (+ +handles+ (* 4 i)) h))
  (setf (aref (a64-x (cpu0)) 1) +handles+ (aref (a64-x (cpu0)) 2) (length hs) (aref (a64-x (cpu0)) 3) timeout)
  (svc-wait-synchronization (cpu0))
  (format nil "~X, index ~D" (x 0) (sext 32 (wrap 32 (x 1)))))

(kernel-reset)
(setq *thr-current* 0)

(format t "~%---- events~%")
(defparameter *e* (event-new 0))
(defparameter *h* (event-new-handle *e*))
(defparameter *h2* (event-new-handle *e*))
(format t "event ~D, handles ~X ~X, references ~D~%" *e* *h* *h2* (aref *ev-refs* *e*))
(format t "WaitSynchronization, not signaled, timeout 0: ~A~%" (wait-on (list *h*) 0))
(format t "ResetSignal, not signaled: ~X~%" (call #'svc-reset-signal *h*))
(event-signal *e*)
(format t "signaled: WaitSynchronization ~A~%" (wait-on (list *h2* *h*) 0))
(format t "ClearEvent: ~X, signaled ~S~%" (call #'svc-clear-event *h*) (event-signaled-p *e*))
(event-signal *e*)
(format t "ResetSignal, signaled: ~X, signaled ~S~%" (call #'svc-reset-signal *h2*) (event-signaled-p *e*))
(format t "ClearEvent on a thread's handle: ~X~%" (call #'svc-clear-event (aref *k-handle* 0)))
(format t "ClearEvent on no handle: ~X~%" (call #'svc-clear-event #x1234))
(format t "WaitSynchronization on no handle: ~A~%" (wait-on (list #x1234) 0))
(handle-close *h*)
(handle-close *h2*)
(format t "the handles closed: references ~D~%" (aref *ev-refs* *e*))
(event-unref *e*)
(format t "the service's reference gone: references ~D, a new event takes slot ~D~%"
        (aref *ev-refs* *e*) (event-new 1))
(let ((h (event-give 1)))
  (format t "an event for one handle, signaled: ~A, then closed: ~X~%" (wait-on (list h) 0) (handle-close h)))
;; the table that the build computes (params.lisp): a device's events at fixed slots from the boot on, which an
;; unref does not free, and a request's events after them, at most one for each handle
(format t "the table: ~D slots, the devices' ~D first; hid's first event ~D kept by hid: references ~D~%"
        event-max +ev-devices+ +ev-hid+ (aref *ev-refs* +ev-hid+))
(event-unref +ev-hid+)
(format t "an unref of a device's event: references ~D~%" (aref *ev-refs* +ev-hid+))
(let ((hs (loop for h = (event-give 0) until (= h 0) collect h)))
  (format t "the handle table full of events: ~D handles, the next event at ~D~%" (length hs) (event-new 0))
  (mapc #'handle-close hs))

(format t "~%---- shared memory~%")
(defparameter *s* (shm-new #x1800 1))      ; two pages' worth, read only for the program
(ww32 (+ (shm-at *s*) #x10) #xCAFEF00D)     ; the service writes before the map
(defparameter *sh* (shm-new-handle *s*))
(format t "shared memory ~D of ~X bytes, handle ~X, at ~X~%" *s* (aref *shm-size* *s*) *sh* (shm-at *s*))
(format t "Map at an address off a page: ~X~%" (call #'svc-map-shared-memory *sh* (+ +map+ 4) #x2000 1))
(format t "Map of size 0: ~X~%" (call #'svc-map-shared-memory *sh* +map+ 0 1))
(format t "Map of a size off a page: ~X~%" (call #'svc-map-shared-memory *sh* +map+ #x1800 1))
(format t "Map that wraps: ~X~%" (call #'svc-map-shared-memory *sh* #xFFFFFFFFFFFFF000 #x2000 1))
(format t "Map with permission W: ~X~%" (call #'svc-map-shared-memory *sh* +map+ #x2000 2))
(format t "Map with permission RW, the object's R: ~X~%" (call #'svc-map-shared-memory *sh* +map+ #x2000 3))
(format t "Map of no handle: ~X~%" (call #'svc-map-shared-memory #x1234 +map+ #x2000 1))
(format t "Map: ~X, at ~X, the word ~X~%" (call #'svc-map-shared-memory *sh* +map+ #x2000 1) (shm-at *s*)
        (wr32 (+ +map+ #x10)))
(format t "Map again: ~X~%" (call #'svc-map-shared-memory *sh* (+ +map+ #x10000) #x2000 1))
(ww32 (+ (shm-at *s*) #x14) #x12345678)    ; the service writes through the mapping
(format t "the program reads ~X~%" (wr32 (+ +map+ #x14)))
(ww32 (+ +map+ #x18) #xABCD1234)             ; the program writes: hle's backing block shows it at once
(format t "the program writes at the mapping; the backing block reads ~X~%" (wr32 (+ (shm-backing *s*) #x18)))
(format t "Unmap where it is not: ~X~%" (call #'svc-unmap-shared-memory *sh* (+ +map+ #x10000) #x2000))
(format t "Unmap: ~X, at ~X, the words ~X ~X~%" (call #'svc-unmap-shared-memory *sh* +map+ #x2000) (shm-at *s*)
        (wr32 (+ (shm-at *s*) #x10)) (wr32 (+ (shm-at *s*) #x14)))
(format t "the unmapped range reads ~X ~X (mle: the bytes copied in stay; hle: zero)~%" (wr32 (+ +map+ #x10))
        (wr32 (+ +map+ #x18)))
(format t "Map with a size of more pages (mapped as its own): ~X~%" (call #'svc-map-shared-memory *sh* +map+ #x4000 1))
(format t "references: ~D; the handle closed: ~X, ~D~%" (aref *shm-refs* *s*) (handle-close *sh*) (aref *shm-refs* *s*))
(format t "a shared memory too large: ~D~%" (shm-new (+ #x100000 1) 1))
