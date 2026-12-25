;;;; npuds.lisp - libSceNpUniversalDataSystem: events made and posted, kept by no server; _UnlockTrophy unlocks a trophy.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The Universal Data System sends a game's events (activities, stats)
;;;; to PSN; offline they go nowhere. Each object the game makes is a block
;;;; of the C library's heap (libc.lisp) the calls check and free:
;;;;
;;;;   0  magic #x55445331     4  kind: 1 property object, 2 array, 3 event
;;;;   8  (an object) the _trophy_id integer + 1, 0 none
;;;;   12 (an event) 1 when its name is _UnlockTrophy
;;;;   16 (an event) its property object
;;;;
;;;; The properties' values are dropped, all but an integer _trophy_id,
;;;; which a posted _UnlockTrophy event gives to the trophy set of its
;;;; context's service label (trophy2.lisp); an _UnlockTrophy without it
;;;; is INVALID_ARGUMENT. Every other event is accepted and dropped. An
;;;; event's text is "{}" (its estimated size, 3, that text's with its
;;;; NUL). A context needs its registration before a post (NOT_REGISTERED).
;;;; As [KYTYPS5] src/libs/libTrophy.cpp (the functions, codes, checks and
;;;; the trophy events).

(in-package :os.orbis)

(defconstant +uds-error-invalid-argument+ #x80553102)
(defconstant +uds-error-invalid-context+ #x80553104)
(defconstant +uds-error-context-exceeds-max+ #x80553105)
(defconstant +uds-error-invalid-user+ #x8055310A)
(defconstant +uds-error-not-registered+ #x80553120)
(defconstant +uds-error-already-registered+ #x80553121)
(defconstant +uds-magic+ #x55445331)
(defconstant +uds-object+ 1)
(defconstant +uds-array+ 2)
(defconstant +uds-event+ 3)
(defconstant +uds-contexts+ 8)

(declaim (type (simple-array u64 (8)) *uds-ctx-id* *uds-ctx-label* *uds-ctx-reg*))
(defparameter *uds-ctx-id* (make-array 8 :element-type 'u64 :initial-element 0))     ; 0 free
(defparameter *uds-ctx-label* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *uds-ctx-reg* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *uds-ctx-next* 1)
(defparameter *uds-pool* 0)
(defparameter *uds-said* 0)
(declaim (type u64 *uds-ctx-next* *uds-pool* *uds-said*))

(defun uds-new (kind)
  "a new block of KIND -> its address, 0 when the heap is full"
  (declare (type u64 kind))
  (let ((p (heap-alloc 32 16)))
    (when (/= p 0)
      (guest-zero (wrap 32 p) 32)
      (mem-write 32 p +uds-magic+ :le)
      (mem-write 32 (+ p 4) kind :le))
    p))

(defun uds-is (p kind)
  "T when P is a block of KIND"
  (declare (type u64 p kind))
  (and (/= p 0) (= (mem-read 32 p :le) +uds-magic+) (= (mem-read 32 (+ p 4) :le) kind)))

(defun uds-free (p kind)
  "free block P of KIND -> 0; a NULL is nothing to free, another pointer INVALID_ARGUMENT"
  (declare (type u64 p kind))
  (cond ((= p 0) 0)
        ((not (uds-is p kind)) +uds-error-invalid-argument+)
        (t (when (= kind +uds-event+)
             (let ((o (mem-read 64 (+ p 16) :le))) (when (uds-is o +uds-object+) (mem-write 32 o 0 :le) (heap-free o))))
           (mem-write 32 p 0 :le)
           (heap-free p)
           0)))

(defun uds-key-trophy-p (key)
  "T when the string at KEY is _trophy_id"
  (declare (type u64 key))
  (and (bytes= key "_trophy_id") (= (mem-read 8 (+ key 10)) 0)))

(defun uds-set (obj key int value)
  "set property KEY of object OBJ: an integer (INT 1) VALUE, or another value (INT 0) -> 0 or the error"
  (declare (type u64 obj key int value))
  (cond ((or (not (uds-is obj +uds-object+)) (= key 0)) +uds-error-invalid-argument+)
        (t (when (uds-key-trophy-p key)
             (mem-write 32 (+ obj 8) (if (and (= int 1) (<= value #x7FFFFFFF)) (+ value 1) 0) :le))
           0)))

(defun uds-value-ptr (value out kind)
  "*OUT the given VALUE, or a new block of KIND when it is 0 -> 0 or the error"
  (declare (type u64 value out kind))
  (if (= out 0)
      0
      (let ((p (if (= value 0) (uds-new kind) value)))
        (if (= p 0) +uds-error-invalid-argument+ (progn (mem-write 64 out p :le) 0)))))

;;; ---- the library, contexts, handles ----------------------------------------------------------------

;; (*param): {size u64, poolSize u64}
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemInitialize" :ret :i32 :args ((param :addr))
  (if (= param 0)
      +uds-error-invalid-argument+
      (progn (setq *uds-pool* (mem-read 64 (+ param 8) :le)) 0)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemTerminate" :ret :i32 :args () 0)
;; (*stat): {poolSize, maxInuseSize, currentInuseSize}: the pool is not used
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemGetMemoryStat" :ret :i32 :args ((stat :addr))
  (if (= stat 0)
      +uds-error-invalid-argument+
      (progn (guest-zero (wrap 32 stat) 24) (mem-write 64 stat *uds-pool* :le) 0)))

(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemCreateHandle" :ret :i32 :args ((out :addr))
  (if (= out 0) +uds-error-invalid-argument+ (progn (mem-write 32 out 1 :le) 0)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemDestroyHandle" :ret :i32 :args ((h :i32)) 0)

(defun uds-ctx-of (ctx)
  (declare (type u64 ctx))
  (let ((r +uds-contexts+))
    (declare (type u64 r))
    (dotimes (i +uds-contexts+) (when (and (/= (wrap 32 ctx) 0) (= (aref *uds-ctx-id* i) (wrap 32 ctx))) (setq r i)))
    r))

;; (*context user serviceLabel options)
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemCreateContext" :ret :i32 :args ((out :addr) (user :i32) (label :u32) (options :u64))
  (let ((free +uds-contexts+))
    (declare (type u64 free))
    (dotimes (i +uds-contexts+) (when (and (= free +uds-contexts+) (= (aref *uds-ctx-id* i) 0)) (setq free i)))
    (cond ((or (= out 0) (/= options 0)) +uds-error-invalid-argument+)
          ((logbitp 31 user) +uds-error-invalid-user+)
          ((= free +uds-contexts+) +uds-error-context-exceeds-max+)
          (t (setf (aref *uds-ctx-id* free) *uds-ctx-next* (aref *uds-ctx-label* free) (wrap 32 label)
                   (aref *uds-ctx-reg* free) 0)
             (mem-write 32 out *uds-ctx-next* :le)
             (setq *uds-ctx-next* (+ (wrap 31 *uds-ctx-next*) 1))
             0))))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemRegisterContext" :ret :i32 :args ((ctx :i32) (h :i32) (options :u64))
  (let ((c (uds-ctx-of ctx)))
    (cond ((= c +uds-contexts+) +uds-error-invalid-context+)
          ((/= options 0) +uds-error-invalid-argument+)
          ((= (aref *uds-ctx-reg* c) 1) +uds-error-already-registered+)
          (t (setf (aref *uds-ctx-reg* c) 1) 0))))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemDestroyContext" :ret :i32 :args ((ctx :i32))
  (let ((c (uds-ctx-of ctx)))
    (if (= c +uds-contexts+) +uds-error-invalid-context+ (progn (setf (aref *uds-ctx-id* c) 0) 0))))

;;; ---- events ------------------------------------------------------------------------------------------

;; (name *properties **event **eventProperties): the event's own object, a copy of PROPERTIES'
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemCreateEvent" :ret :i32 :args ((name :addr) (prop :addr) (out :addr) (out-prop :addr))
  (if (or (= name 0) (= out 0))
      +uds-error-invalid-argument+
      (let ((e (uds-new +uds-event+)) (o (uds-new +uds-object+)))
        (if (or (= e 0) (= o 0))
            +uds-error-invalid-argument+
            (progn
              (when (uds-is prop +uds-object+) (mem-write 32 (+ o 8) (mem-read 32 (+ prop 8) :le) :le))
              (mem-write 64 (+ e 16) o :le)
              (mem-write 32 (+ e 12) (if (and (bytes= name "_UnlockTrophy") (= (mem-read 8 (+ name 13)) 0)) 1 0) :le)
              (mem-write 64 out e :le)
              (when (/= out-prop 0) (mem-write 64 out-prop o :le))
              0)))))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemDestroyEvent" :ret :i32 :args ((e :addr)) (uds-free e +uds-event+))

;; (context handle *event options)
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemPostEvent" :ret :i32 :args ((ctx :i32) (h :i32) (e :addr) (options :u64))
  (let ((c (uds-ctx-of ctx)))
    (cond ((not (uds-is e +uds-event+)) +uds-error-invalid-argument+)
          ((= c +uds-contexts+) +uds-error-invalid-context+)
          ((= (aref *uds-ctx-reg* c) 0) +uds-error-not-registered+)
          ((= (mem-read 32 (+ e 12) :le) 1)
           (let ((t1 (mem-read 32 (+ (mem-read 64 (+ e 16) :le) 8) :le)))
             (if (= t1 0)
                 +uds-error-invalid-argument+
                 (progn (trophy-unlock (aref *uds-ctx-label* c) (- t1 1)) 0))))
          (t (when (= *uds-said* 0)
               (setq *uds-said* 1)
               (say 1 "uds: events are accepted and dropped (no PSN); trophies unlock (said once)"))
             0))))

;; (*event *size)
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventEstimateSize" :ret :i32 :args ((e :addr) (size :addr))
  (if (or (not (uds-is e +uds-event+)) (= size 0))
      +uds-error-invalid-argument+
      (progn (mem-write 64 size 3 :le) 0)))
;; (*event *buffer bufferSize *stringSize)
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventToString" :ret :i32 :args ((e :addr) (buf :addr) (size :usize) (out :addr))
  (if (not (uds-is e +uds-event+))
      +uds-error-invalid-argument+
      (progn (when (/= out 0) (mem-write 64 out 3 :le))
             (when (and (/= buf 0) (> size 0))
               (cond ((>= size 3) (put-literal buf "{}") (mem-write 8 (+ buf 2) 0))
                     ((= size 2) (mem-write 8 buf 123) (mem-write 8 (+ buf 1) 0))
                     (t (mem-write 8 buf 0))))
             0)))

;;; ---- property objects and arrays ---------------------------------------------------------------------

(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemCreateEventPropertyObject" :ret :i32 :args ((out :addr))
  (if (= out 0) +uds-error-invalid-argument+ (uds-value-ptr 0 out +uds-object+)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemDestroyEventPropertyObject" :ret :i32 :args ((o :addr))
  (uds-free o +uds-object+))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemCreateEventPropertyArray" :ret :i32 :args ((out :addr))
  (if (= out 0) +uds-error-invalid-argument+ (uds-value-ptr 0 out +uds-array+)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemDestroyEventPropertyArray" :ret :i32 :args ((a :addr))
  (uds-free a +uds-array+))

;;; (object key value): integers kept for _trophy_id, the rest checked and dropped; a float or a double
;;; comes in XMM0, so its call has (object key) only
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetInt32" :ret :i32 :args ((o :addr) (key :addr) (v :i32))
  (uds-set o key (if (logbitp 31 v) 0 1) (wrap 32 v)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetUInt32" :ret :i32 :args ((o :addr) (key :addr) (v :u32))
  (uds-set o key 1 (wrap 32 v)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetInt64" :ret :i32 :args ((o :addr) (key :addr) (v :i64))
  (uds-set o key (if (logbitp 63 v) 0 1) v))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetUInt64" :ret :i32 :args ((o :addr) (key :addr) (v :u64))
  (uds-set o key 1 v))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetFloat32" :ret :i32 :args ((o :addr) (key :addr) (value :f32))
  (uds-set o key 0 0))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetFloat64" :ret :i32 :args ((o :addr) (key :addr) (value :f64))
  (uds-set o key 0 0))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetBool" :ret :i32 :args ((o :addr) (key :addr) (v :bool))
  (uds-set o key 0 0))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetString" :ret :i32 :args ((o :addr) (key :addr) (v :addr))
  (if (= v 0) +uds-error-invalid-argument+ (uds-set o key 0 0)))
;; (object key *value size)
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetBinary" :ret :i32 :args ((o :addr) (key :addr) (v :addr) (size :usize))
  (if (and (= v 0) (/= size 0)) +uds-error-invalid-argument+ (uds-set o key 0 0)))
;; (object key *value **valuePtr): *valuePtr the value given, or a new one
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetObject" :ret :i32 :args ((o :addr) (key :addr) (v :addr) (out :addr))
  (let ((e (uds-set o key 0 0))) (if (/= e 0) e (uds-value-ptr v out +uds-object+))))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyObjectSetArray" :ret :i32 :args ((o :addr) (key :addr) (v :addr) (out :addr))
  (let ((e (uds-set o key 0 0))) (if (/= e 0) e (uds-value-ptr v out +uds-array+))))

;;; (array value): checked and dropped
(defun uds-array-ok (a) (declare (type u64 a)) (if (uds-is a +uds-array+) 0 +uds-error-invalid-argument+))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetInt32" :ret :i32 :args ((a :addr) (v :i32)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetUInt32" :ret :i32 :args ((a :addr) (v :u32)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetInt64" :ret :i32 :args ((a :addr) (v :i64)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetUInt64" :ret :i32 :args ((a :addr) (v :u64)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetFloat32" :ret :i32 :args ((a :addr) (value :f32)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetFloat64" :ret :i32 :args ((a :addr) (value :f64)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetBool" :ret :i32 :args ((a :addr) (v :bool)) (uds-array-ok a))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetString" :ret :i32 :args ((a :addr) (v :addr))
  (if (= v 0) +uds-error-invalid-argument+ (uds-array-ok a)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetBinary" :ret :i32 :args ((a :addr) (v :addr) (size :usize))
  (if (and (= v 0) (/= size 0)) +uds-error-invalid-argument+ (uds-array-ok a)))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetObject" :ret :i32 :args ((a :addr) (v :addr) (out :addr))
  (let ((e (uds-array-ok a))) (if (/= e 0) e (uds-value-ptr v out +uds-object+))))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemEventPropertyArraySetArray" :ret :i32 :args ((a :addr) (v :addr) (out :addr))
  (let ((e (uds-array-ok a))) (if (/= e 0) e (uds-value-ptr v out +uds-array+))))

;; (context *SceNpUniversalDataSystemStorageStat): in, out and lost events, the largest and the current
;; use, the events held: all 0, nothing is ever sent offline ([KYTYPS5] src/libs/libTrophy.cpp,
;; NpUniversalDataSystemGetStorageStat: 7 size_t)
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemGetStorageStat" :ret :i32 :args ((ctx :i32) (stat :addr))
  (if (= stat 0) +uds-error-invalid-argument+ (progn (guest-zero (wrap 32 stat) 56) 0)))
;; (handle): no operation of a handle ever waits
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemAbortHandle" :ret :i32 :args ((h :i32)) 0)

;; internal lifecycle aliases matching the public UDS context/handle model
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemIntInitialize" :ret :i32 :args ((param :addr))
  (hle-as "sceNpUniversalDataSystemInitialize"))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemIntGetMemoryStat" :ret :i32 :args ((stat :addr))
  (hle-as "sceNpUniversalDataSystemGetMemoryStat"))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemIntCreateHandle" :ret :i32 :args ((out :addr))
  (hle-as "sceNpUniversalDataSystemCreateHandle"))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemIntCreateContext" :ret :i32 :args ((out :addr) (user :i32) (label :u32) (options :u64))
  (hle-as "sceNpUniversalDataSystemCreateContext"))
(defhle "libSceNpUniversalDataSystem" "sceNpUniversalDataSystemIntDestroyContext" :ret :i32 :args ((ctx :i32))
  (hle-as "sceNpUniversalDataSystemDestroyContext"))

;;; ---- unimplemented exports (logged once via hle-todo-call) --------------------------------------
(defhle-todo "libSceNpUniversalDataSystem"
  "sceNpUniversalDataSystemIntTerminate" :ret :i32 :args ()
  "sceNpUniversalDataSystemIntDestroyHandle" :ret :i32 :args ((h :i32))
  "sceNpUniversalDataSystemIntAbortHandle" :ret :i32 :args ((h :i32)))
