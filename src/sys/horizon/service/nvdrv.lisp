;;;; nvdrv.lisp - nvdrv: the nvhost devices' fds, syncpoints and their events, the GPU channels' submissions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/services/nvdrv.c, nvdrv.h,
;;;; nvdrv_ctrl.h, nvdrv_ctrl_gpu.h and nvdrv_gpu.h ([SCARLETNX]); see
;;;; nvmem.lisp for Eden's files and copyright lines, which are this file's
;;;; too.
;;;;
;;;; The interface is nvdrv.swipc's (a copy of ScarletNX's, here;
;;;; src/sys/horizon/ipc/gen/ifaces.lisp): nvdrv, nvdrv:a, nvdrv:s and
;;;; nvdrv:t serve the same commands.
;;;;
;;;;   * Open: an fd (1 to 255) for /dev/nvmap, nvhost-as-gpu, nvhost-ctrl,
;;;;     nvhost-ctrl-gpu or nvhost-gpu; any other path opens all the same,
;;;;     and its ioctls are answered with success (said once each). Close
;;;;     of an fd that is not open, as an ioctl on one, answers 8.
;;;;   * Ioctl, Ioctl2 (a second input) and Ioctl3 (a second output): the
;;;;     argument through the scratch buffer (nvmem.lisp). Its size is the
;;;;     one the ioctl number gives, else the larger buffer's; as-gpu and a
;;;;     GPU channel read up to the input's size past it.
;;;;   * Syncpoints: 256 counters, each with the value it has reached and
;;;;     the value submissions have promised it will reach (the maximum).
;;;;     A GPU channel takes one on its first use, the lowest free from 20
;;;;     to 127: NVIDIA's stream library sizes its tables for 128 ids, and
;;;;     an id past them writes into the program's heap (ScarletNX's
;;;;     lesson). None free is fatal there; here it is said and the channel
;;;;     gets none. A value is reached when the counter is at it or past it
;;;;     across the 32-bit wrap.
;;;;   * nvhost-ctrl: each fd has 64 event slots, each a kernel event once
;;;;     registered (or asked for with QueryEvent). EVENT_WAIT_ASYNC arms a
;;;;     slot for a syncpoint's value and answers Timeout with the event
;;;;     value naming the slot (1 << 28 | the id's 12 bits << 16 | slot);
;;;;     each increment signals and disarms the armed slots whose value is
;;;;     reached. CLEAR_WAIT, UNREGISTER and KILL disarm and clear.
;;;;   * nvhost-ctrl-gpu: what the Tegra X1's GM20B reports.
;;;;   * nvhost-gpu: SUBMIT_GPFIFO (the entries after the header) and
;;;;     SUBMIT_GPFIFO_EX (the entries in Ioctl2's second input) queue a
;;;;     job on the channel (src/isa/maxwell/puller.lisp): a fence wait
;;;;     first with FENCE_WAIT, the host's 2 increments after the entries
;;;;     with FENCE_INCREMENT. The fence answered promises every increment:
;;;;     the host's, and with INCREMENT_VALUE the fence value's, which the
;;;;     entries make themselves. The queue then runs, before the reply.
;;;;
;;;; The GPU runs on the calling thread: at each submission, at each
;;;; increment the CPU makes, and at each services tick (a wait that a
;;;; CPU write ends, or the 2 s that end any wait).
;;;;
;;;; Not done: a wait that blocks. SYNCPT_WAIT, SYNCPT_WAITEX and
;;;; EVENT_WAIT with a timeout block the thread in ScarletNX until the
;;;; value or the time comes; here the GPU runs first, and a value still
;;;; not reached is answered Timeout at once (counted, said once). An IPC
;;;; request has no way yet to wait in the kernel and be answered later.
;;;; The Ounce's devices (nvhost-tsg-gpu, the GPU channel's open and user
;;;; syncpoint) and the host1x channels (nvhost-nvdec, nvhost-vic) are
;;;; not here: they open as other paths.

(in-package :sys.horizon.service)

(defconstant nv-fds 256)
(defconstant dev-none 0)
(defconstant dev-nvmap 1)
(defconstant dev-as 2)
(defconstant dev-ctrl 3)
(defconstant dev-ctrlgpu 4)
(defconstant dev-gpu 5)
(defconstant dev-other 6)
(defconstant nv-slots 64)               ; a ctrl fd's event slots
(defconstant nv-chev 4)                 ; a channel's events, ids 1 to 3
(defconstant syncpt-ids 256)
(defconstant syncpt-first 20)
(defconstant syncpt-n 128)
(defconstant no-syncpt #xFFFFFFFF)

(declaim (type (simple-array u8 (256)) *nvf-dev*)
         (type (simple-array u32 (256)) *nvf-syncpt*)
         (type (simple-array u64 (256)) *nvf-user* *nvev-armed*)
         (type (simple-array u32 (1024)) *nvf-ev*)
         (type (simple-array u32 (16384)) *nvev-ev* *nvev-id* *nvev-thresh*)
         (type (simple-array u32 (256)) *sp-val* *sp-max*)
         (type (simple-array u8 (256)) *sp-used*)
         (type u64 *nv-short-waits*))
(defparameter *nvf-dev* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *nvf-syncpt* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *nvf-user* (make-array 256 :element-type 'u64 :initial-element 0))
(defparameter *nvf-ev* (make-array 1024 :element-type 'u32 :initial-element 0))      ; a channel's events, + 1
(defparameter *nvev-ev* (make-array 16384 :element-type 'u32 :initial-element 0))    ; a ctrl slot's event, + 1
(defparameter *nvev-id* (make-array 16384 :element-type 'u32 :initial-element 0))
(defparameter *nvev-thresh* (make-array 16384 :element-type 'u32 :initial-element 0))
(defparameter *nvev-armed* (make-array 256 :element-type 'u64 :initial-element 0))
(defparameter *sp-val* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *sp-max* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *sp-used* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *nv-short-waits* 0)       ; blocking waits answered Timeout at once

(defmacro nvev (fd slot) `(+ (* ,fd nv-slots) (logand ,slot 63)))

;;; ---- syncpoints (ScarletNX's syncpt_*) ------------------------------------------------------------------------

(defun syncpt-read (id) (declare (type u32 id)) (if (< id syncpt-ids) (aref *sp-val* id) 0))
(defun syncpt-reached-p (id thresh)
  (declare (type u32 id thresh))
  (not (logbitp 31 (wrap 32 (- (syncpt-read id) thresh)))))

(defun nv-events-check ()
  "the armed slots whose value is reached: signaled and disarmed"
  (dotimes (fd nv-fds)
    (when (/= (aref *nvev-armed* fd) 0)
      (dotimes (s nv-slots)
        (when (and (logbitp s (aref *nvev-armed* fd))
                   (syncpt-reached-p (aref *nvev-id* (nvev fd s)) (aref *nvev-thresh* (nvev fd s))))
          (setf (aref *nvev-armed* fd) (logand (aref *nvev-armed* fd) (lognot (ash 1 s))))
          (when (/= (aref *nvev-ev* (nvev fd s)) 0) (event-signal (- (aref *nvev-ev* (nvev fd s)) 1)))))))
  nil)

(defun syncpt-bump (id n)
  "syncpoint ID moves by N -> T, or NIL for none"
  (declare (type u32 id n))
  (if (or (>= id syncpt-ids) (= n 0))
      nil
      (let ((v (wrap 32 (+ (aref *sp-val* id) n))))
        (declare (type u32 v))
        (setf (aref *sp-val* id) v)
        (when (logbitp 31 (wrap 32 (- (aref *sp-max* id) v)))         ; the CPU promises nothing first
          (setf (aref *sp-max* id) v))
        t)))

(defun syncpt-promise (id n)
  "the promised maximum raised by N, from at least the value -> what a fence handed back now will reach"
  (declare (type u32 id n))
  (if (>= id syncpt-ids)
      0
      (progn (when (logbitp 31 (wrap 32 (- (aref *sp-max* id) (aref *sp-val* id))))
               (setf (aref *sp-max* id) (aref *sp-val* id)))
             (setf (aref *sp-max* id) (wrap 32 (+ (aref *sp-max* id) n))))))

(defun syncpt-alloc ()
  "the lowest free id from 20 to 127, its maximum its value -> the id, or 0 when none is free (said once)"
  (let ((id 0))
    (declare (type u32 id))
    (dotimes (k (- syncpt-n syncpt-first))
      (when (and (= id 0) (= (aref *sp-used* (+ k syncpt-first)) 0)) (setq id (+ k syncpt-first))))
    (if (= id 0)
        (when (nv-say-once 4)
          (say 0 "nvdrv: all " (udec (- syncpt-n syncpt-first)) " syncpoints are in use (NVIDIA's stream library has "
               "room for " (udec syncpt-n) " ids): a GPU channel gets none"))
        (setf (aref *sp-used* id) 1 (aref *sp-max* id) (aref *sp-val* id)))
    id))

(defun syncpt-free (id) (declare (type u32 id)) (when (< id syncpt-n) (setf (aref *sp-used* id) 0)) nil)

;;; ---- the GPU (src/isa/maxwell) on the system's syncpoints and clock -----------------------------------------

(defun gpu-ticks-of-ns (ns)
  "384 ticks every 625 ns (ScarletNX's snx_gpu_ticks_of_ns), with no overflow of the product"
  (declare (type u64 ns))
  (+ (* (floor ns 625) 384) (floor (* (mod ns 625) 384) 625)))

(defun gpu-ticks () "the GPU's timestamp at the virtual clock" (gpu-ticks-of-ns (* (clock-now) 1000)))

(defun nv-gpu-run ()
  "the channels' queue runs now"
  (setq *maxwell-ticks* (gpu-ticks))
  (maxwell-run (clock-now))
  nil)

(defun maxwell-syncpt-read (id) (declare (type u32 id)) (syncpt-read id))
(defun maxwell-syncpt-incr (id)
  (declare (type u32 id))
  (when (syncpt-bump id 1)
    (nv-events-check)
    (maxwell-run (clock-now)))
  nil)

;;; ---- /dev/nvhost-ctrl -------------------------------------------------------------------------------------------

(defun nvev-get (fd slot)
  "the kernel event of ctrl fd FD's SLOT, made on first use -> its slot + 1, or 0 when the kernel has none free"
  (declare (type u32 fd slot))
  (let ((i (nvev fd slot)))
    (declare (type u32 i))
    (when (= (aref *nvev-ev* i) 0)
      (let ((e (event-new 0)))
        (declare (type u32 e))
        (if (= e event-max)
            (when (nv-say-once 5) (say 0 "nvdrv: the kernel has no event free for an nvhost-ctrl slot"))
            (setf (aref *nvev-ev* i) (+ e 1)))))
    (aref *nvev-ev* i)))

(defun nvev-disarm (fd slot)
  "the slot disarmed and its event cleared: the wait was cancelled"
  (declare (type u32 fd slot))
  (let ((i (nvev fd slot)))
    (declare (type u32 i))
    (when (/= (aref *nvev-ev* i) 0)
      (setf (aref *nvev-armed* fd) (logand (aref *nvev-armed* fd) (lognot (ash 1 (logand slot 63)))))
      (event-clear (- (aref *nvev-ev* i) 1))))
  nil)

(defun nv-short-wait ()
  "a wait that would block: answered Timeout, counted, said once"
  (setq *nv-short-waits* (+ *nv-short-waits* 1))
  (when (nv-say-once 6)
    (say 0 "nvdrv: a syncpoint wait with a timeout is answered Timeout at once: the kit cannot block an IPC request"))
  nv-timeout)

(defun ctrl-event-wait (fd async)
  (declare (type u32 fd) (type u8 async))
  (let ((id (d32 0)) (thresh (d32 4)) (slot (logand (d32 12) 63)) (timeout (d32 8)))
    (declare (type u32 id thresh slot timeout))
    (when (and (/= timeout 0) (not (syncpt-reached-p id thresh))) (nv-gpu-run))
    (cond ((syncpt-reached-p id thresh) (sd32 12 (syncpt-read id)) nv-ok)
          ((= timeout 0) nv-timeout)
          ((= async 0) (nv-short-wait))
          (t (let ((i (nvev fd slot)))
               (declare (type u32 i))
               (when (/= (aref *nvev-ev* i) 0)
                 (event-clear (- (aref *nvev-ev* i) 1))
                 (setf (aref *nvev-id* i) id (aref *nvev-thresh* i) thresh
                       (aref *nvev-armed* fd) (logior (aref *nvev-armed* fd) (ash 1 slot)))))
             (nv-events-check)
             (sd32 12 (logior (ash 1 28) (ash (logand id #xFFF) 16) slot))
             nv-timeout))))

(defun ctrl-takes-syncpt-p (c)
  (declare (type u32 c))
  (or (and (>= c #x14) (<= c #x1A) (/= c #x17) (/= c #x18)) (= c #x1D) (= c #x1E)))

(defun ioctl-ctrl (fd cmd n)
  (declare (type u32 fd cmd n))
  (let ((c (nv-ioctl-cmd cmd)) (id (d32 0)))
    (declare (type u32 c id))
    (if (and (ctrl-takes-syncpt-p c) (>= id syncpt-ids))
        nv-bad-parameter
        (case c
          (#x14 (sd32 4 (syncpt-read id)) nv-ok)                           ; SYNCPT_READ
          (#x15 (maxwell-syncpt-incr id) nv-ok)                             ; SYNCPT_INCR
          ((#x16 #x19)                                                      ; SYNCPT_WAIT, WAITEX
           (when (and (/= (d32 8) 0) (not (syncpt-reached-p id (d32 4)))) (nv-gpu-run))
           (let ((r (cond ((syncpt-reached-p id (d32 4)) nv-ok) ((= (d32 8) 0) nv-timeout) (t (nv-short-wait)))))
             (declare (type u32 r))
             (when (>= n 16) (sd32 12 (syncpt-read id)))
             r))
          (#x1A (sd32 4 (aref *sp-max* id)) nv-ok)                          ; SYNCPT_READ_MAX
          (#x1B nv-config-var-not-found)                                    ; GET_CONFIG: a production console's
          (#x1C (nvev-disarm fd id) nv-ok)                                  ; EVENT_CLEAR_WAIT
          (#x1D (ctrl-event-wait fd 0))
          (#x1E (ctrl-event-wait fd 1))
          (#x1F (if (= (nvev-get fd (logand id 63)) 0) nv-insufficient-memory nv-ok))   ; EVENT_REGISTER
          (#x20 (nvev-disarm fd id) nv-ok)                                  ; EVENT_UNREGISTER
          (#x21 (let ((mask (d64 0)))                                       ; EVENT_KILL
                  (declare (type u64 mask))
                  (dotimes (s nv-slots) (when (logbitp s mask) (nvev-disarm fd s))))
                nv-ok)
          (otherwise (nv-unknown-ioctl cmd))))))

;;; ---- /dev/nvhost-ctrl-gpu: the GM20B (Eden's nvhost_ctrl_gpu.h, the NVGPU_GPU_* constants of Linux nvgpu) -------

(defun ctrlgpu-characteristics (at)
  "IoctlGpuCharacteristics, 0xA0 bytes at AT"
  (declare (type u32 at))
  (dotimes (i #xA0) (sd8 (+ at i) 0))
  (sd32 at #x120) (sd32 (+ at 4) #xB) (sd32 (+ at 8) #xA1) (sd32 (+ at 12) 1)       ; GM200, GM20B, A1, one GPC
  (sd64 (+ at 16) #x40000)                                                          ; 256 KiB of L2, no video memory
  (sd32 (+ at 32) 2) (sd32 (+ at 36) #x20) (sd32 (+ at 40) #x20000) (sd32 (+ at 44) #x20000)   ; TPCs, AXI, pages
  (sd32 (+ at 48) #x1B) (sd32 (+ at 52) #x30000) (sd32 (+ at 56) 1)                 ; PDE coverage, 64K|128K, GPCs
  (sd32 (+ at 60) #x503) (sd32 (+ at 64) #x503) (sd32 (+ at 68) #x80) (sd32 (+ at 72) +gmmu-va-bits+)
  (sd64 (+ at 80) #x55)
  (sd32 (+ at 88) +class-fermi-twod-a+) (sd32 (+ at 92) +class-maxwell-b+) (sd32 (+ at 96) +class-kepler-compute-b+)
  (sd32 (+ at 100) #xB06F) (sd32 (+ at 104) +class-kepler-inline-to-memory-b+)
  (sd32 (+ at 108) +class-maxwell-dma-copy-a+)
  (sd32 (+ at 112) 1) (sd32 (+ at 120) 2) (sd32 (+ at 124) 1) (sd32 (+ at 132) 1) (sd32 (+ at 136) #x21D70)
  (sd64 (+ at 144) #x6230326D67)                                                    ; "gm20b"
  nil)

(defun ioctl-ctrlgpu (cmd)
  (declare (type u32 cmd))
  (case (nv-ioctl-cmd cmd)
    (1 (sd32 0 1) nv-ok)                                                    ; ZCULL_GET_CTX_SIZE
    (2 (sd32 0 #x20) (sd32 4 #x20) (sd32 8 #x400) (sd32 12 #x800) (sd32 16 #x20)   ; ZCULL_GET_INFO
       (sd32 20 #x20) (sd32 24 #xC0) (sd32 28 #x20) (sd32 32 #x40) (sd32 36 #x10)
       nv-ok)
    ((3 4) nv-ok)                                                           ; ZBC_SET_TABLE, ZBC_QUERY_TABLE
    (5 (ctrlgpu-characteristics 16) (sd64 0 #xA0) (setq *nv-x-off* 16 *nv-x-len* #xA0) nv-ok)
    (6 (sd32 16 3) (setq *nv-x-off* 16 *nv-x-len* 4) nv-ok)                 ; GET_TPC_MASKS
    (#x13 (sd32 0 2) (sd32 4 0)                                             ; NUM_VSMS, then {gpc, tpc} of each SM
          (sd32 #x100 #x01000000) (setq *nv-x-off* #x100 *nv-x-len* 4) nv-ok)
    (#x14 (if (= (nv-ioctl-dir cmd) 3)                                      ; VSMS_MAPPING, in its own buffer
              (progn (sd32 0 #x01000000) (setq *nv-x-off* 0 *nv-x-len* 4))
              (progn (sd32 0 7) (sd32 4 1)))                                ; ZBC_GET_ACTIVE_SLOT_MASK
          nv-ok)
    (#x15 (sd32 0 100) nv-ok)                                               ; PMU_GET_GPU_LOAD
    (#x1C (sd64 0 (gpu-ticks)) nv-ok)                                       ; GET_GPU_TIME
    (otherwise (nv-unknown-ioctl cmd))))

;;; ---- /dev/nvhost-gpu: a GPU channel ---------------------------------------------------------------------------

(defun gpu-channel-syncpt (fd)
  "the channel's syncpoint, taken on first use"
  (declare (type u32 fd))
  (when (= (aref *nvf-syncpt* fd) 0) (setf (aref *nvf-syncpt* fd) (syncpt-alloc)))
  (aref *nvf-syncpt* fd))

(defun gpu-submit (fd cmd n extra extra-size)
  "SUBMIT_GPFIFO (the entries after the 24-byte header) or SUBMIT_GPFIFO_EX (in EXTRA, guest memory)"
  (declare (type u32 fd cmd n) (type u64 extra extra-size))
  (let* ((num (d32 8)) (flags (d32 12)) (fid (d32 16)) (fval (d32 20)) (ex (= (nv-ioctl-cmd cmd) #x1B))
         (room (if ex (floor extra-size 8) (if (> n 24) (floor (- n 24) 8) 0)))
         (sp (gpu-channel-syncpt fd))
         (host (if (logbitp 1 flags) 2 0))
         (incs (+ host (if (logbitp 8 flags) fval 0)))
         (wait-id (if (and (logbitp 0 flags) (/= fid no-syncpt)) fid no-syncpt)))
    (declare (type u32 num flags fid fval room sp host incs wait-id))
    (when (> num room)
      (when (nv-say-once 7) (say 0 "nvdrv: SUBMIT_GPFIFO of " (udec num) " entries in a buffer of " (udec room)))
      (setq num room))
    (if (= sp 0)
        nv-insufficient-memory
        (let ((promised (syncpt-promise sp incs)))
          (declare (type u32 promised))
          (when (= (maxwell-submit-begin sp num host wait-id fval) 1)
            (dotimes (i num) (maxwell-submit-entry (if ex (wr64 (+ extra (* 8 i))) (d64 (+ 24 (* 8 i))))))
            (nv-gpu-run))
          (sd32 16 sp)
          (sd32 20 promised)
          nv-ok))))

(defun ioctl-gpu (fd cmd n extra extra-size)
  (declare (type u32 fd cmd n) (type u64 extra extra-size))
  (case (nv-ioctl-cmd cmd)
    ((1 3 #xA #xB #xC #xD #x17 #x1D) nv-ok)                                ; channel set-up nothing here reads
    ((8 #x1B) (gpu-submit fd cmd n extra extra-size))
    (9 (sd64 8 (d32 0)) nv-ok)                                              ; ALLOC_OBJ_CTX: the class names the object
    (#x14 (setf (aref *nvf-user* fd) (d64 0)) nv-ok)                        ; SET_USER_DATA
    (#x15 (sd64 0 (aref *nvf-user* fd)) nv-ok)                              ; GET_USER_DATA
    (#x16 (dotimes (i n) (sd8 i 0)) nv-ok)                                  ; GET_ERROR_NOTIFICATION: none
    (#x1A (let ((sp (gpu-channel-syncpt fd)))                               ; ALLOC_GPFIFO_EX2: the fence as it stands
            (declare (type u32 sp))
            (sd32 12 sp) (sd32 16 (syncpt-read sp)))
          nv-ok)
    (otherwise (nv-unknown-ioctl cmd))))

;;; ---- the fds and the commands ----------------------------------------------------------------------------------

(defun nv-path-byte (path size i)
  "byte I of the guest's path at PATH, SIZE bytes: 0 past them"
  (declare (type u64 path size i))
  (if (< i size) (wr8 (+ path i)) 0))

;; (nv-path-is path size "literal"): the guest's path is the literal, then a NUL (or its end)
(defmacro nv-path-is (path size s)
  `(and ,@(loop for c across s for i from 0 collect `(= (nv-path-byte ,path ,size ,i) ,(char-code c)))
        (= (nv-path-byte ,path ,size ,(length s)) 0)))

(defun nv-open-dev (path size)
  (declare (type u64 path size))
  (cond ((= path 0) dev-other)
        ((nv-path-is path size "/dev/nvmap") dev-nvmap)
        ((nv-path-is path size "/dev/nvhost-as-gpu") dev-as)
        ((nv-path-is path size "/dev/nvhost-ctrl") dev-ctrl)
        ((nv-path-is path size "/dev/nvhost-ctrl-gpu") dev-ctrlgpu)
        ((nv-path-is path size "/dev/nvhost-gpu") dev-gpu)
        (t dev-other)))

(defun nv-close (fd)
  "fd FD's channel (its queue run first), its syncpoint and its events go"
  (declare (type u32 fd))
  (when (and (= (aref *nvf-dev* fd) dev-gpu) (/= (aref *nvf-syncpt* fd) 0))
    (nv-gpu-run)
    (maxwell-channel-close (aref *nvf-syncpt* fd))
    (syncpt-free (aref *nvf-syncpt* fd)))
  (dotimes (k nv-chev)
    (let ((e (aref *nvf-ev* (+ (* fd nv-chev) k))))
      (declare (type u32 e))
      (when (/= e 0) (event-unref (- e 1)))
      (setf (aref *nvf-ev* (+ (* fd nv-chev) k)) 0)))
  (dotimes (s nv-slots)
    (let ((e (aref *nvev-ev* (nvev fd s))))
      (declare (type u32 e))
      (when (/= e 0) (event-unref (- e 1)))
      (setf (aref *nvev-ev* (nvev fd s)) 0)))
  (setf (aref *nvev-armed* fd) 0 (aref *nvf-dev* fd) dev-none (aref *nvf-syncpt* fd) 0 (aref *nvf-user* fd) 0)
  nil)

(defun nv-ioctl (fd cmd in in-size out out-size extra extra-size extra-out)
  "an ioctl on FD -> its NvResult"
  (declare (type u32 fd cmd) (type u64 in in-size out out-size extra extra-size) (type u8 extra-out))
  (if (or (>= fd nv-fds) (= (aref *nvf-dev* fd) dev-none))
      nv-invalid-state
      (let* ((dev (aref *nvf-dev* fd))
             (nin (min in-size nv-scratch)) (nout (min out-size nv-scratch))
             (n (nv-ioctl-length cmd)) (r nv-ok))
        (declare (type u8 dev) (type u64 nin nout) (type u32 n r))
        (when (= n 0) (setq n (min (max in-size out-size) nv-scratch)))
        (when (or (= dev dev-as) (= dev dev-gpu)) (setq n (min (max n in-size) nv-scratch)))
        ;; the scratch zeroed as far as a handler reads or writes it (ScarletNX zeroes the whole of it)
        (dotimes (i (min (max n nout #x200) nv-scratch)) (setf (aref *nv-d* i) 0))
        (when (/= in 0) (dotimes (i nin) (setf (aref *nv-d* i) (wr8 (+ in i)))))
        (setq *nv-x-off* 0 *nv-x-len* 0)
        (setq r (cond ((= dev dev-nvmap) (ioctl-nvmap cmd))
                      ((= dev dev-as) (ioctl-as cmd n))
                      ((= dev dev-ctrl) (ioctl-ctrl fd cmd n))
                      ((= dev dev-ctrlgpu) (ioctl-ctrlgpu cmd))
                      ((= dev dev-gpu)
                       (ioctl-gpu fd cmd n (if (= extra-out 0) extra 0) (if (= extra-out 0) extra-size 0)))
                      (t (nv-unknown-ioctl cmd))))
        (when (/= out 0) (dotimes (i nout) (ww8 (+ out i) (aref *nv-d* i))))
        (when (and (= extra-out 1) (/= extra 0) (or (= dev dev-as) (= dev dev-ctrlgpu) (= dev dev-gpu)))
          (dotimes (i (min extra-size *nv-x-len*)) (ww8 (+ extra i) (d8 (+ *nv-x-off* i)))))
        r)))

(defservice nvdrv "nns::nvdrv::INvDrvServices"
  (open
   (let ((slot 0))
     (declare (type u32 slot))
     (dotimes (k (- nv-fds 1))
       (when (and (= slot 0) (= (aref *nvf-dev* (+ k 1)) dev-none)) (setq slot (+ k 1))))
     (if (= slot 0)
         (setq fd #xFFFFFFFF error nv-file-operation-failed)
         (progn (nv-close slot)
                (setf (aref *nvf-dev* slot) (nv-open-dev path path-size))
                (setq fd slot error nv-ok))))
   rc-ok)
  (ioctl (setq error (nv-ioctl fd request in in-size out out-size 0 0 0)) rc-ok)
  (ioctl2 (setq error (nv-ioctl fd request in in-size out out-size inline-in inline-in-size 0)) rc-ok)
  (ioctl3 (setq error (nv-ioctl fd request in in-size out out-size inline-out inline-out-size 1)) rc-ok)
  (close
   (if (and (< fd nv-fds) (/= (aref *nvf-dev* fd) dev-none))
       (progn (nv-close fd) (setq error nv-ok))
       (setq error nv-invalid-state))
   rc-ok)
  ;; a ctrl fd's ids name its event slots, another device's ids 1 to 3 its own events
  (query-event
   (let ((dev (if (< fd nv-fds) (aref *nvf-dev* fd) dev-none)) (e 0))
     (declare (type u8 dev) (type u32 e))
     (cond ((= dev dev-none) (setq error nv-invalid-state event 0) rc-ok)
           (t
            (cond ((and (/= dev dev-ctrl) (>= event-id 1) (< event-id nv-chev))
                   (let ((i (+ (* fd nv-chev) event-id)))
                     (declare (type u32 i))
                     (when (= (aref *nvf-ev* i) 0)
                       (let ((k (event-new 0)))
                         (declare (type u32 k))
                         (unless (= k event-max) (setf (aref *nvf-ev* i) (+ k 1)))))
                     (setq e (aref *nvf-ev* i))))
                  ((and (= dev dev-ctrl) (or (< event-id nv-slots) (= (ash event-id -28) 1)))
                   (setq e (nvev-get fd (logand event-id 63)))))
            (setq event (if (= e 0) (event-give 0) (event-new-handle (- e 1))) error nv-ok)
            (if (= event 0) rc-out-of-handles rc-ok))))))

(defun nvdrv-reset ()
  (dotimes (fd nv-fds) (setf (aref *nvf-dev* fd) dev-none (aref *nvf-syncpt* fd) 0 (aref *nvev-armed* fd) 0))
  (dotimes (i (* nv-fds nv-chev)) (setf (aref *nvf-ev* i) 0))
  (dotimes (i (* nv-fds nv-slots)) (setf (aref *nvev-ev* i) 0))
  (dotimes (i syncpt-ids) (setf (aref *sp-val* i) 0 (aref *sp-max* i) 0 (aref *sp-used* i) 0))
  (setq *nv-said* 0 *nv-short-waits* 0)
  (maxwell-reset)
  (nvmem-reset)
  nil)

(defun nvdrv-tick (now)
  "the GPU looks again at its waits: a CPU write, or the 2 s that end any wait"
  (declare (type u64 now) (ignorable now))
  (nv-gpu-run)
  nil)
