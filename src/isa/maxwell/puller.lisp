;;;; puller.lisp - the GPU's channels: GPFIFO submissions queued, their pushbuffers decoded, each method to its place.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/gpu/gpu.c (pb_decode, method_call,
;;;; puller_method, process_semaphore_trigger, process_fence_action, gpu_park,
;;;; park_over, run_job, job_end; [SCARLETNX]), which is ported from Eden
;;;; (src/video_core/dma_pusher.cpp, src/video_core/engines/puller.cpp):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2025 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2021 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: 2022 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2019 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018 yuzu Emulator Project
;;;; (Eden's code is GPL-2.0-or-later.)
;;;;
;;;; A channel (+CHANNELS+ of them, by number: nvdrv gives a GPU channel its
;;;; syncpoint's id, which is below 128) has the decode state of its
;;;; pushbuffer (the header whose data words are still owed: a count can
;;;; run past the end of an entry into the next), the class bound to each
;;;; of its 8 subchannels, the puller's registers, and a wait (a park).
;;;;
;;;; A submission (maxwell-submit-begin, then maxwell-submit-entry for each
;;;; GPFIFO entry) queues a job: the entries, the syncpoint increments the
;;;; host adds at its end, and a fence it waits for first (a syncpoint id
;;;; and value, or +NO-SYNCPT+). (maxwell-run now) runs the queue in its
;;;; order: a job runs when its channel has no earlier job and no wait that
;;;; holds. A job runs its entries' words (read through the GPU's address
;;;; space, mmu.lisp) until its end or a wait. The run goes on, pass after
;;;; pass, while a job ends or a stream moves. NOW is the virtual time in
;;;; microseconds.
;;;;
;;;; Each word that is a method call goes to the puller (a method below
;;;; +PULLER-METHODS+) or to the engine bound to its subchannel:
;;;; (maxwell-method ch sub class method value last). The engines are not
;;;; described yet: this file's MAXWELL-METHOD counts each such call
;;;; (*MX-UNRUN*) and names each class once. A consumer defines it again
;;;; (src/isa/maxwell/README.md).
;;;;
;;;; The puller's methods: BIND_OBJECT binds the class (bits 15:0) to the
;;;; subchannel. SEMAPHORED runs its operation on the semaphore at the
;;;; address SEMAPHOREA/B hold with SEMAPHOREC's payload: ACQ (equal) and
;;;; ACQ_GEQ (a wrapping compare) wait; RELEASE writes the payload (4
;;;; bytes), or 16 bytes (the payload, 0, the GPU's timestamp
;;;; *MAXWELL-TICKS*); ACQ_AND and REDUCTION are not done (counted, said
;;;; once), as in ScarletNX. SYNCPOINTB increments its syncpoint, or waits
;;;; for it to reach SYNCPOINTA (a wrapping compare). The syncpoints are the
;;;; system's: MAXWELL-SYNCPT-READ and MAXWELL-SYNCPT-INCR, defined again by
;;;; it (src/sys/horizon/service/nvdrv.lisp).
;;;;
;;;; A wait that nothing ends: the console raises an interrupt; here, as in
;;;; ScarletNX, the stream goes on after 2 seconds (of virtual time),
;;;; counted (*MX-TIMEOUTS*) and said once. A word of an entry whose page
;;;; is not mapped reads as 0 (counted, *MX-UNMAPPED*, said once).
;;;;
;;;; Not done: ScarletNX fetches an entry's words at the submission, up to
;;;; the first entry with SYNC; here each word is read when the stream
;;;; reaches it, as if each entry had SYNC (a parked stream sees the CPU's
;;;; writes after its submission). A channel starts with no class bound to
;;;; any subchannel, as the hardware does; ScarletNX binds NVN's five
;;;; classes at the start.

(in-package :isa.maxwell)

(defconstant +channels+ 128)
(defconstant +jobs+ 256)                ; ScarletNX's QUEUE_ROOM
(defconstant +job-entries+ 32768)       ; the queued jobs' GPFIFO entries
(defconstant +syncpt-ids+ 256)          ; ScarletNX's SYNCPT_IDS: a wait for an id past them does not wait
(defconstant +no-syncpt+ #xFFFFFFFF)
(defconstant +park-semaphore+ 1)
(defconstant +park-syncpoint+ 2)
(defconstant +park-fence+ 3)
(defconstant +wait-limit-us+ 2000000)   ; ScarletNX's WAIT_LIMIT_NS

(declaim (type (simple-array (unsigned-byte 8) (128)) *mx-pb-mode* *mx-pb-sub* *mx-park* *mx-park-geq* *mx-held*)
         (type (simple-array (unsigned-byte 32) (128)) *mx-pb-method* *mx-pb-count* *mx-park-val*)
         (type (simple-array (unsigned-byte 64) (128)) *mx-park-addr* *mx-park-end*)
         (type (simple-array (unsigned-byte 32) (1024)) *mx-sub*)
         (type (simple-array (unsigned-byte 32) (8192)) *mx-puller*)
         (type (simple-array (unsigned-byte 32) (256)) *job-chan* *job-first* *job-n* *job-incs* *job-wait-id*
               *job-wait-val* *job-entry* *job-word*)
         (type (simple-array (unsigned-byte 8) (256)) *job-started*)
         (type (simple-array (unsigned-byte 64) (32768)) *mx-ent*)
         (type (simple-array (unsigned-byte 32) (8)) *mx-said-class*)
         (type (unsigned-byte 32) *mx-njobs* *mx-nent* *mx-nsaid* *mx-said*)
         (type (unsigned-byte 8) *mx-running* *mx-again*)
         (type (unsigned-byte 64) *maxwell-ticks* *mx-methods* *mx-unrun* *mx-jobs* *mx-unmapped* *mx-timeouts*
               *mx-skipped* *mx-words*))
(defparameter *mx-pb-mode* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *mx-pb-sub* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *mx-pb-method* (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *mx-pb-count* (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *mx-sub* (make-array 1024 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *mx-puller* (make-array 8192 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *mx-park* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *mx-park-geq* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *mx-park-val* (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *mx-park-addr* (make-array 128 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *mx-park-end* (make-array 128 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *mx-held* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *job-chan* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-first* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-n* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-incs* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-wait-id* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-wait-val* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-entry* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-word* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *job-started* (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *mx-ent* (make-array 32768 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *mx-said-class* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *mx-njobs* 0)
(defparameter *mx-nent* 0)
(defparameter *mx-nsaid* 0)
(defparameter *mx-said* 0)              ; bit i: message i said (the 8 below)
(defparameter *mx-running* 0)
(defparameter *mx-again* 0)
(defparameter *maxwell-ticks* 0)        ; the GPU's timestamp: the system sets it before a run
(defparameter *mx-methods* 0)           ; method calls decoded
(defparameter *mx-unrun* 0)             ; of them, to an engine not described
(defparameter *mx-jobs* 0)              ; jobs that ended
(defparameter *mx-unmapped* 0)          ; words read or written at a GPU page not mapped
(defparameter *mx-timeouts* 0)          ; waits that nothing ended
(defparameter *mx-skipped* 0)           ; semaphore operations not done, old-mode headers
(defparameter *mx-words* 0)             ; words the streams read

(defmacro mx-sub-class (ch sub) `(aref *mx-sub* (+ (* ,ch 8) ,sub)))
(defmacro mx-puller (ch m) `(aref *mx-puller* (+ (* ,ch 64) ,m)))
(defmacro mx-parked (ch) `(aref *mx-park* ,ch))

(defun mx-say-once (bit)
  "T the first time message BIT comes"
  (declare (type (unsigned-byte 8) bit))
  (if (logbitp bit *mx-said*) nil (progn (setq *mx-said* (logior *mx-said* (ash 1 bit))) t)))

;;; ---- the system's hooks --------------------------------------------------------------------------------------

(declaim (notinline maxwell-method maxwell-syncpt-read maxwell-syncpt-incr))

(defun maxwell-method (ch sub class method value last)
  "a method call for the engine of CLASS: none is described yet, so it is counted and its class named once"
  (declare (type (unsigned-byte 32) ch sub class method value) (type (unsigned-byte 8) last)
           (ignorable ch sub method value last))
  (setq *mx-unrun* (+ *mx-unrun* 1))
  (let ((seen nil))
    (dotimes (i *mx-nsaid*) (when (= (aref *mx-said-class* i) class) (setq seen t)))
    (unless (or seen (>= *mx-nsaid* 8))
      (setf (aref *mx-said-class* *mx-nsaid*) class)
      (setq *mx-nsaid* (+ *mx-nsaid* 1))
      (say 1 "maxwell: no engine of class 0x" (hex class 4) " is described yet: its methods are counted")))
  nil)

(defun maxwell-syncpt-read (id)
  "syncpoint ID's value: the system defines it again"
  (declare (type (unsigned-byte 32) id) (ignorable id))
  (when (mx-say-once 0) (say 0 "maxwell: no syncpoints in this build: each reads 0"))
  0)

(defun maxwell-syncpt-incr (id)
  "syncpoint ID moves by one: the system defines it again"
  (declare (type (unsigned-byte 32) id) (ignorable id))
  (when (mx-say-once 0) (say 0 "maxwell: no syncpoints in this build: each reads 0"))
  nil)

;;; ---- memory through the GPU's address space ------------------------------------------------------------------

(defun mx-unmapped (gva)
  (declare (type (unsigned-byte 64) gva))
  (setq *mx-unmapped* (+ *mx-unmapped* 1))
  (when (mx-say-once 1) (say 0 "maxwell: an access at GPU address 0x" (hex gva 10) ", which is not mapped"))
  nil)

(defun mx-read32 (gva)
  (declare (type (unsigned-byte 64) gva))
  (let ((cpu (gmmu-translate gva)))
    (declare (type (unsigned-byte 64) cpu))
    (if (= cpu 0) (progn (mx-unmapped gva) 0) (wmem-read 32 (ldb (byte 39 0) cpu)))))

(defun mx-write32 (gva v)
  (declare (type (unsigned-byte 64) gva) (type (unsigned-byte 32) v))
  (let ((cpu (gmmu-translate gva)))
    (declare (type (unsigned-byte 64) cpu))
    (if (= cpu 0) (mx-unmapped gva) (wmem-write 32 (ldb (byte 39 0) cpu) v)))
  nil)

;;; ---- channels ------------------------------------------------------------------------------------------------

(defun mx-channel-reset (ch)
  (declare (type (unsigned-byte 32) ch))
  (setf (aref *mx-pb-mode* ch) 0 (aref *mx-pb-sub* ch) 0 (aref *mx-pb-method* ch) 0 (aref *mx-pb-count* ch) 0
        (aref *mx-park* ch) 0)
  (dotimes (i +subchannels+) (setf (mx-sub-class ch i) 0))
  (dotimes (i +puller-methods+) (setf (mx-puller ch i) 0))
  nil)

(defun maxwell-reset ()
  "every channel as at power on, no job queued, nothing mapped"
  (dotimes (ch +channels+) (mx-channel-reset ch))
  (gmmu-reset)
  (setq *mx-njobs* 0 *mx-nent* 0 *mx-nsaid* 0 *mx-said* 0 *mx-running* 0 *mx-again* 0 *mx-methods* 0
        *mx-unrun* 0 *mx-jobs* 0 *mx-unmapped* 0 *mx-timeouts* 0 *mx-skipped* 0 *mx-words* 0)
  nil)

;;; ---- waits (ScarletNX's gpu_park, park_met, park_over) --------------------------------------------------------

(defun mx-park-met (ch)
  (declare (type (unsigned-byte 32) ch))
  (let ((val (aref *mx-park-val* ch)))
    (declare (type (unsigned-byte 32) val))
    (if (= (aref *mx-park* ch) +park-semaphore+)
        (let ((cur (mx-read32 (aref *mx-park-addr* ch))))
          (declare (type (unsigned-byte 32) cur))
          (if (= (aref *mx-park-geq* ch) 1) (not (logbitp 31 (wrap 32 (- cur val)))) (= cur val)))
        (not (logbitp 31 (wrap 32 (- (maxwell-syncpt-read (wrap 32 (aref *mx-park-addr* ch))) val)))))))

(defun mx-park (ch kind addr val geq now)
  "channel CH waits for KIND at ADDR (a semaphore's GPU address, a syncpoint's id) to be or reach VAL; a wait
   already met is none"
  (declare (type (unsigned-byte 32) ch val) (type (unsigned-byte 8) kind geq) (type (unsigned-byte 64) addr now))
  (if (and (/= kind +park-semaphore+) (>= addr +syncpt-ids+))
      (when (mx-say-once 2)
        (say 0 "maxwell: a wait for syncpoint " (udec addr) ", past the " (udec +syncpt-ids+)
             " there are, does not wait"))
      (progn
        (setf (aref *mx-park* ch) kind (aref *mx-park-addr* ch) addr (aref *mx-park-val* ch) val
              (aref *mx-park-geq* ch) geq)
        (if (mx-park-met ch)
            (setf (aref *mx-park* ch) 0)
            (setf (aref *mx-park-end* ch) (+ now +wait-limit-us+)))))
  nil)

(defun mx-park-over (ch now)
  "T when channel CH's wait is over: met, or timed out (said once, counted)"
  (declare (type (unsigned-byte 32) ch) (type (unsigned-byte 64) now))
  (cond ((mx-park-met ch) (setf (aref *mx-park* ch) 0) t)
        ((>= now (aref *mx-park-end* ch))
         (setq *mx-timeouts* (+ *mx-timeouts* 1))
         (when (mx-say-once 3)
           (say 0 "maxwell: channel " (udec ch) " waited 2 s for a value that did not come ("
                (udec (aref *mx-park-val* ch)) "), and goes on"))
         (setf (aref *mx-park* ch) 0)
         t)
        (t nil)))

;;; ---- the puller's methods (Eden's CallPullerMethod) -----------------------------------------------------------

(defun mx-semaphore (ch v now)
  "SEMAPHORED: the operation V on the semaphore of SEMAPHOREA/B with SEMAPHOREC's payload"
  (declare (type (unsigned-byte 32) ch v) (type (unsigned-byte 64) now))
  (let ((a (logior (ash (logand (mx-puller ch +p-semaphore-a+) #xFF) 32) (mx-puller ch +p-semaphore-b+)))
        (payload (mx-puller ch +p-semaphore-c+)))
    (declare (type (unsigned-byte 64) a) (type (unsigned-byte 32) payload))
    (case (logand v #x1F)
      (1 (mx-park ch +park-semaphore+ a payload 0 now))         ; ACQUIRE
      (4 (mx-park ch +park-semaphore+ a payload 1 now))         ; ACQ_GEQ
      (2                                                        ; RELEASE
       (mx-write32 a payload)
       (unless (logbitp 24 v)            ; 16 bytes: the payload, 0, the timestamp
         (mx-write32 (+ a 4) 0)
         (mx-write32 (+ a 8) (ldb (byte 32 0) *maxwell-ticks*))
         (mx-write32 (+ a 12) (ldb (byte 32 32) *maxwell-ticks*))))
      ((8 #x10)                                                 ; ACQ_AND, REDUCTION
       (setq *mx-skipped* (+ *mx-skipped* 1))
       (when (mx-say-once 4)
         (say 0 "maxwell: semaphore operation 0x" (hex (logand v #x1F) 2) " is not done: the stream goes on")))
      (otherwise
       (setq *mx-skipped* (+ *mx-skipped* 1))
       (when (mx-say-once 5) (say 0 "maxwell: semaphore operation 0x" (hex v 8) " is unknown")))))
  nil)

(defun mx-puller-method (ch sub m v now)
  (declare (type (unsigned-byte 32) ch sub m v) (type (unsigned-byte 64) now))
  (setf (mx-puller ch m) v)
  (cond ((= m +p-bind-object+) (setf (mx-sub-class ch sub) (logand v #xFFFF)))
        ((= m +p-semaphore-d+) (mx-semaphore ch v now))
        ((= m +p-syncpoint-b+)
         (if (syncpointb-increment-p v)
             (maxwell-syncpt-incr (syncpointb-id v))
             (mx-park ch +park-syncpoint+ (syncpointb-id v) (mx-puller ch +p-syncpoint-a+) 1 now))))
  nil)

;;; ---- the pushbuffer (Eden's DmaPusher) -------------------------------------------------------------------------

(defun mx-word (ch w now)
  "word W of channel CH's stream: a header starts owing words, or (inline) is a call; a data word is a call"
  (declare (type (unsigned-byte 32) ch w) (type (unsigned-byte 64) now))
  (let ((sub 0) (m 0) (v w) (last 0) (call nil))
    (declare (type (unsigned-byte 32) sub m v) (type (unsigned-byte 8) last))
    (if (> (aref *mx-pb-count* ch) 0)
        (let ((mode (aref *mx-pb-mode* ch)))
          (setq sub (aref *mx-pb-sub* ch) m (aref *mx-pb-method* ch) call t
                last (if (= (aref *mx-pb-count* ch) 1) 1 0))
          (setf (aref *mx-pb-count* ch) (- (aref *mx-pb-count* ch) 1))
          (cond ((= mode +pb-increasing+) (setf (aref *mx-pb-method* ch) (+ m 1)))
                ((= mode +pb-increase-once+)
                 (setf (aref *mx-pb-method* ch) (+ m 1) (aref *mx-pb-mode* ch) +pb-non-increasing+))))
        (let ((mode (pb-header-mode w)))
          (setq sub (pb-header-subchannel w) m (pb-header-method w))
          (cond ((or (= mode +pb-increasing+) (= mode +pb-non-increasing+) (= mode +pb-increase-once+))
                 (setf (aref *mx-pb-mode* ch) mode (aref *mx-pb-sub* ch) sub (aref *mx-pb-method* ch) m
                       (aref *mx-pb-count* ch) (pb-header-count w)))
                ((= mode +pb-inline+) (setq v (pb-header-count w) last 1 call t))
                ((/= w 0)
                 (setq *mx-skipped* (+ *mx-skipped* 1))
                 (when (mx-say-once 6)
                   (say 0 "maxwell: a pushbuffer header 0x" (hex w 8) " of an old mode is skipped"))))))
    (when call
      (setq *mx-methods* (+ *mx-methods* 1))
      (if (< m +puller-methods+)
          (mx-puller-method ch sub m v now)
          (maxwell-method ch sub (mx-sub-class ch sub) m v last))))
  nil)

;;; ---- the queue ---------------------------------------------------------------------------------------------------

(defun maxwell-submit-begin (ch n incs wait-id wait-val)
  "a job of N entries on channel CH, INCS host increments of syncpoint CH at its end, a wait first for syncpoint
   WAIT-ID (+NO-SYNCPT+: none) to reach WAIT-VAL -> 1, or 0 when the queue has no room (said once)"
  (declare (type (unsigned-byte 32) ch n incs wait-id wait-val))
  (if (or (>= ch +channels+) (>= *mx-njobs* +jobs+) (> (+ *mx-nent* n) +job-entries+))
      (progn (when (mx-say-once 7)
               (say 0 "maxwell: a submission of " (udec n) " entries on channel " (udec ch)
                    " is refused: the queue has no room (" (udec *mx-njobs*) " jobs waiting)"))
             0)
      (let ((j *mx-njobs*))
        (declare (type (unsigned-byte 32) j))
        (setf (aref *job-chan* j) ch (aref *job-first* j) *mx-nent* (aref *job-n* j) 0 (aref *job-incs* j) incs
              (aref *job-wait-id* j) wait-id (aref *job-wait-val* j) wait-val (aref *job-entry* j) 0
              (aref *job-word* j) 0 (aref *job-started* j) 0)
        (setq *mx-njobs* (+ j 1))
        1)))

(defun maxwell-submit-entry (e)
  "GPFIFO entry E of the job maxwell-submit-begin queued last"
  (declare (type (unsigned-byte 64) e))
  (let ((j (- *mx-njobs* 1)))
    (declare (type (unsigned-byte 32) j))
    (setf (aref *mx-ent* *mx-nent*) e (aref *job-n* j) (+ (aref *job-n* j) 1))
    (setq *mx-nent* (+ *mx-nent* 1)))
  nil)

(defun mx-job-drop (k)
  "job K out of the queue, its entries out of the pool"
  (declare (type (unsigned-byte 32) k))
  (let ((first (aref *job-first* k)) (n (aref *job-n* k)))
    (declare (type (unsigned-byte 32) first n))
    (dotimes (i (- *mx-nent* (+ first n)))
      (setf (aref *mx-ent* (+ first i)) (aref *mx-ent* (+ first n i))))
    (setq *mx-nent* (- *mx-nent* n))
    (dotimes (i (- *mx-njobs* (+ k 1)))
      (let ((a (+ k i)) (b (+ k i 1)))
        (declare (type (unsigned-byte 32) a b))
        (setf (aref *job-chan* a) (aref *job-chan* b)
              (aref *job-first* a) (if (> (aref *job-first* b) first) (- (aref *job-first* b) n) (aref *job-first* b))
              (aref *job-n* a) (aref *job-n* b) (aref *job-incs* a) (aref *job-incs* b)
              (aref *job-wait-id* a) (aref *job-wait-id* b) (aref *job-wait-val* a) (aref *job-wait-val* b)
              (aref *job-entry* a) (aref *job-entry* b) (aref *job-word* a) (aref *job-word* b)
              (aref *job-started* a) (aref *job-started* b))))
    (setq *mx-njobs* (- *mx-njobs* 1)))
  nil)

(defun mx-run-entries (k now)
  "job K's entries' words, from where it stopped, until their end (-> T) or a wait of its channel (-> NIL)"
  (declare (type (unsigned-byte 32) k) (type (unsigned-byte 64) now))
  (let ((ch (aref *job-chan* k)))
    (declare (type (unsigned-byte 32) ch))
    (loop
      (when (>= (aref *job-entry* k) (aref *job-n* k)) (return-from mx-run-entries t))
      (let* ((e (aref *mx-ent* (+ (aref *job-first* k) (aref *job-entry* k))))
             (len (gpfifo-size e)) (at (gpfifo-addr e)))
        (declare (type (unsigned-byte 64) e at) (type (unsigned-byte 32) len))
        (loop
          (when (>= (aref *job-word* k) len) (return))
          (let ((w (mx-read32 (+ at (* 4 (aref *job-word* k))))))
            (declare (type (unsigned-byte 32) w))
            (setf (aref *job-word* k) (+ (aref *job-word* k) 1))
            (setq *mx-words* (+ *mx-words* 1))
            (mx-word ch w now)
            (when (/= (aref *mx-park* ch) 0) (return-from mx-run-entries nil))))
        (setf (aref *job-entry* k) (+ (aref *job-entry* k) 1) (aref *job-word* k) 0)))))

(defun mx-run-job (k now)
  "job K runs until its end (-> T: its increments made) or a wait of its channel (-> NIL)"
  (declare (type (unsigned-byte 32) k) (type (unsigned-byte 64) now))
  (let ((ch (aref *job-chan* k)))
    (declare (type (unsigned-byte 32) ch))
    (when (= (aref *job-started* k) 0)
      (setf (aref *job-started* k) 1)
      (unless (= (aref *job-wait-id* k) +no-syncpt+)    ; the fence first, as nvgpu puts a syncpoint wait first
        (mx-park ch +park-fence+ (aref *job-wait-id* k) (aref *job-wait-val* k) 1 now)))
    (if (and (= (aref *mx-park* ch) 0) (mx-run-entries k now))
        (progn (dotimes (i (aref *job-incs* k)) (maxwell-syncpt-incr ch))
               (setq *mx-jobs* (+ *mx-jobs* 1))
               t)
        nil)))

(defun maxwell-run (now)
  "the queue runs (see the header) -> nil. A call while it runs (a syncpoint the run moved) makes it look again"
  (declare (type (unsigned-byte 64) now))
  (if (= *mx-running* 1)
      (setq *mx-again* 1)
      (progn
        (setq *mx-running* 1)
        (loop
          (let ((words *mx-words*) (jobs *mx-njobs*) (k 0))
            (declare (type (unsigned-byte 64) words) (type (unsigned-byte 32) jobs k))
            (setq *mx-again* 0)
            (dotimes (ch +channels+) (setf (aref *mx-held* ch) 0))
            (loop
              (when (>= k *mx-njobs*) (return))
              (let ((ch (aref *job-chan* k)))
                (declare (type (unsigned-byte 32) ch))
                (cond ((= (aref *mx-held* ch) 1) (setq k (+ k 1)))
                      ((and (/= (aref *mx-park* ch) 0) (not (mx-park-over ch now)))
                       (setf (aref *mx-held* ch) 1)
                       (setq k (+ k 1)))
                      ((mx-run-job k now) (mx-job-drop k))
                      (t (setf (aref *mx-held* ch) 1) (setq k (+ k 1))))))
            (when (and (= words *mx-words*) (= jobs *mx-njobs*) (= *mx-again* 0)) (return))))
        (setq *mx-running* 0)))
  nil)

(defun maxwell-channel-close (ch)
  "channel CH closes: its jobs still queued go (counted, said once), its state is reset"
  (declare (type (unsigned-byte 32) ch))
  (when (< ch +channels+)
    (let ((k 0))
      (declare (type (unsigned-byte 32) k))
      (loop
        (when (>= k *mx-njobs*) (return))
        (if (= (aref *job-chan* k) ch)
            (progn (setq *mx-skipped* (+ *mx-skipped* 1))
                   (when (mx-say-once 8)
                     (say 0 "maxwell: channel " (udec ch) " closed with a job still waiting: it goes"))
                   (mx-job-drop k))
            (setq k (+ k 1)))))
    (mx-channel-reset ch))
  nil)
