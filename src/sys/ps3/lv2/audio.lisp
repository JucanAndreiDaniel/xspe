;;;; audio.lisp - cellAudio: ports, the mixer period, block counters and tags.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The audio server runs a period every 256 samples at 48 kHz (5333 us).
;;;; Each period takes the current block of every started port (256 frames
;;;; of big-endian f32, one per channel), hands it to the host, clears it,
;;;; advances the port to its next block and stores that block's number in
;;;; the port's read index (a u64 in guest memory, which games poll). Games
;;;; write the block ahead of the read index or add to the current one with
;;;; cellAudioAddData.
;;;;
;;;; Periods are counted on the virtual clock (CLOCK-NOW, the time the
;;;; scheduler keeps and sys_time_get_system_time reads) by AUDIO-UPDATE:
;;;; every cellAudio function calls it, and the platform tick (plat.lisp)
;;;; calls it as time passes (a game polling the read index calls nothing).
;;;;
;;;; Guest memory: one HLE arena block holds the 8 port buffers (256 KiB
;;;; each, the largest port: 8 channels x 32 blocks) and the read indices
;;;; (16 bytes apart), as the PS3 lays them out in its audio shared memory.

(in-package :sys.ps3.lv2)

(defconstant cell_audio_error_already_init #x80310701)
(defconstant cell_audio_error_audiosystem #x80310702)
(defconstant cell_audio_error_not_init #x80310703)
(defconstant cell_audio_error_param #x80310704)
(defconstant cell_audio_error_port_full #x80310705)
(defconstant cell_audio_error_port_already_run #x80310706)
(defconstant cell_audio_error_port_not_open #x80310707)
(defconstant cell_audio_error_port_not_run #x80310708)
(defconstant cell_audio_error_trans_event #x80310709)
(defconstant cell_audio_error_port_open #x8031070A)
(defconstant cell_audio_error_tag_not_found #x8031070F)

(defconstant cell_audio_block_samples 256)
(defconstant cell_audio_portattr_initlevel #x1000)
(defconstant cell_audio_status_close #x1010)
(defconstant cell_audio_status_ready 1)
(defconstant cell_audio_status_run 2)

(defconstant audio-port-count 8)
(defconstant audio-port-stride #x40000)          ; 256 samples x 32 blocks x 8 channels x 4
(defconstant audio-index-offset #x200000)        ; read indices after the 8 port buffers
(defconstant audio-area-size #x201000)
(defconstant audio-period-usec-x3 16000)         ; a period is 16000/3 us
(defconstant audio-max-catch-up 32)              ; periods run at most per update

(defconstant audio-closed 0)
(defconstant audio-opened 1)
(defconstant audio-started 2)

(define-guest-struct cell-audio-port-param
  (n-channel u64) (n-block u64) (attr u64) (level u32))

(define-guest-struct cell-audio-port-config
  (read-index-addr u32) (status u32) (n-channel u64) (n-block u64) (port-size u32) (port-addr u32))

;;; ---- host interfaces ------------------------------------------------------------

;; host-audio-block and host-audio-period: the platform's audio sink,
;; declared once for every machine (src/lib/hosts.lisp)

;;; ---- state ------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 8) (8)) *audio-port-state*)
         (type (simple-array (unsigned-byte 32) (8)) *audio-port-channels* *audio-port-blocks*
               *audio-port-level* *audio-port-pos*)
         (type (simple-array (unsigned-byte 64) (8)) *audio-port-attr* *audio-port-counter*
               *audio-port-stamp*)
         (type (unsigned-byte 32) *audio-init* *audio-area*)
         (type (unsigned-byte 64) *audio-counter* *audio-start-usec*))
(defparameter *audio-port-state* (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *audio-port-channels* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *audio-port-blocks* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *audio-port-level* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *audio-port-pos* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *audio-port-attr* (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *audio-port-counter* (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *audio-port-stamp* (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *audio-init* 0)
(defparameter *audio-area* 0)
(defparameter *audio-counter* 0)       ; periods since cellAudioInit
(defparameter *audio-start-usec* 0)    ; the clock at period 0

(defun audio-reset ()
  (setq *audio-init* 0 *audio-area* 0 *audio-counter* 0 *audio-start-usec* 0)
  (dotimes (p audio-port-count)
    (setf (aref *audio-port-state* p) audio-closed)))

(defun audio-port-addr (p)
  (declare (type (unsigned-byte 32) p))
  (+ *audio-area* (* p audio-port-stride)))

(defun audio-index-addr (p)
  (declare (type (unsigned-byte 32) p))
  (+ *audio-area* audio-index-offset (* 16 p)))

(defun audio-block-bytes (p)
  "the size of one block of port P"
  (declare (type (unsigned-byte 32) p))
  (* (max 1 (aref *audio-port-channels* p)) cell_audio_block_samples 4))

(defun audio-block-addr (p)
  "the current block of port P"
  (declare (type (unsigned-byte 32) p))
  (+ (audio-port-addr p) (* (aref *audio-port-pos* p) (audio-block-bytes p))))

(defun audio-port-size (p)
  (declare (type (unsigned-byte 32) p))
  (* (aref *audio-port-blocks* p) (audio-block-bytes p)))

;;; ---- the period -------------------------------------------------------------------

(defun audio-period (now)
  "run one mixer period at the clock NOW"
  (declare (type (unsigned-byte 64) now))
  (dotimes (p audio-port-count)
    (when (= (aref *audio-port-state* p) audio-started)
      (let ((b (audio-block-addr p)))
        (when (/= (aref *audio-port-channels* p) 0)
          (host-audio-block p b (aref *audio-port-channels* p) (aref *audio-port-level* p)))
        (guest-fill b (audio-block-bytes p) 0))))
  (host-audio-period *audio-counter*)
  (setq *audio-counter* (wrap 64 (+ *audio-counter* 1)))
  (dotimes (p audio-port-count)
    (when (= (aref *audio-port-state* p) audio-started)
      (setf (aref *audio-port-counter* p) *audio-counter*
            (aref *audio-port-stamp* p) now
            (aref *audio-port-pos* p) (mod (+ (aref *audio-port-pos* p) 1) (aref *audio-port-blocks* p)))
      (mem-write 64 (audio-index-addr p) (aref *audio-port-pos* p)))))

(defun audio-period-start (k)
  "the clock at which period K begins"
  (declare (type (unsigned-byte 64) k))
  (wrap 64 (+ *audio-start-usec* (floor (* (ldb (byte 48 0) k) audio-period-usec-x3) 3))))

;; run the periods that are due by the host clock
(defun audio-update ()
  (when (/= *audio-init* 0)
    (let ((now (clock-now)) (n 0))
      (declare (type (unsigned-byte 32) n))
      (loop while (and (< n audio-max-catch-up) (>= now (audio-period-start (+ *audio-counter* 1)))) do
        (audio-period now)
        (setq n (+ n 1)))
      ;; far behind (the emulator was stopped): forget the missed periods
      (when (>= now (audio-period-start (+ *audio-counter* 1)))
        (setq *audio-start-usec*
              (wrap 64 (- now (floor (* (ldb (byte 48 0) *audio-counter*) audio-period-usec-x3) 3)))))))
  nil)

;;; ---- functions ------------------------------------------------------------------

(defhle "cellAudio" "cellAudioInit" ()
  (when (/= *audio-init* 0) (return-from hle cell_audio_error_already_init))
  (let ((a (hle-alloc audio-area-size #x10000)))
    (when (= a 0) (return-from hle cell_audio_error_audiosystem))
    (setq *audio-area* a *audio-init* 1 *audio-counter* 0 *audio-start-usec* (clock-now))
    (dotimes (p audio-port-count) (setf (aref *audio-port-state* p) audio-closed))
    cell_ok))

(defhle "cellAudio" "cellAudioQuit" ()
  (when (= *audio-init* 0) (return-from hle cell_audio_error_not_init))
  (dotimes (p audio-port-count) (setf (aref *audio-port-state* p) audio-closed))
  (arena-free *sys-arena* *audio-area*)
  (setq *audio-init* 0 *audio-area* 0)
  cell_ok)

(defhle "cellAudio" "cellAudioPortOpen" ((param u32) (port-num u32))
  (when (= *audio-init* 0) (return-from hle cell_audio_error_not_init))
  (when (or (= param 0) (= port-num 0)) (return-from hle cell_audio_error_param))
  (audio-update)
  (let ((ch (guest-ref cell-audio-port-param n-channel param))
        (nb (guest-ref cell-audio-port-param n-block param))
        (attr (guest-ref cell-audio-port-param attr param))
        (p audio-port-count))
    (unless (or (= ch 0) (= ch 2) (= ch 8)) (return-from hle cell_audio_error_param))
    (unless (or (= nb 2) (= nb 4) (= nb 8) (= nb 16) (= nb 32)) (return-from hle cell_audio_error_param))
    ;; TODO: the BGM, secondary, personal and no-route outputs (attributes)
    (dotimes (i audio-port-count)
      (when (and (= p audio-port-count) (= (aref *audio-port-state* i) audio-closed)) (setq p i)))
    (when (= p audio-port-count) (return-from hle cell_audio_error_port_full))
    (setf (aref *audio-port-state* p) audio-opened
          (aref *audio-port-channels* p) ch
          (aref *audio-port-blocks* p) nb
          (aref *audio-port-attr* p) attr
          (aref *audio-port-pos* p) 0
          (aref *audio-port-counter* p) *audio-counter*
          (aref *audio-port-stamp* p) (audio-period-start *audio-counter*)
          (aref *audio-port-level* p) (if (logtest attr cell_audio_portattr_initlevel)
                                          (guest-ref cell-audio-port-param level param)
                                          (f32-bits 1.0)))
    (guest-fill (audio-port-addr p) (audio-port-size p) 0)
    (mem-write 64 (audio-index-addr p) 0)
    (mem-write 32 port-num p)
    cell_ok))

(defun audio-port-error (p)
  "CELL_OK when P names an open port of an initialised audio system"
  (declare (type (unsigned-byte 32) p))
  (cond ((= *audio-init* 0) cell_audio_error_not_init)
        ((>= p audio-port-count) cell_audio_error_param)
        ((= (aref *audio-port-state* p) audio-closed) cell_audio_error_port_not_open)
        (t cell_ok)))

(defhle "cellAudio" "cellAudioGetPortConfig" ((port-num u32) (config u32))
  (when (= *audio-init* 0) (return-from hle cell_audio_error_not_init))
  (when (or (= config 0) (>= port-num audio-port-count)) (return-from hle cell_audio_error_param))
  (audio-update)
  (let ((p port-num))
    (guest-set cell-audio-port-config read-index-addr config (audio-index-addr p))
    (guest-set cell-audio-port-config status config
               (case (aref *audio-port-state* p)
                 (0 cell_audio_status_close)
                 (1 cell_audio_status_ready)
                 (t cell_audio_status_run)))
    (guest-set cell-audio-port-config n-channel config (aref *audio-port-channels* p))
    (guest-set cell-audio-port-config n-block config (aref *audio-port-blocks* p))
    (guest-set cell-audio-port-config port-size config (audio-port-size p))
    (guest-set cell-audio-port-config port-addr config (audio-port-addr p))
    cell_ok))

(defhle "cellAudio" "cellAudioPortStart" ((port-num u32))
  (when (= *audio-init* 0) (return-from hle cell_audio_error_not_init))
  (when (>= port-num audio-port-count) (return-from hle cell_audio_error_param))
  (audio-update)
  (case (aref *audio-port-state* port-num)
    (0 cell_audio_error_port_not_open)
    (2 cell_audio_error_port_already_run)
    (t (guest-fill (audio-port-addr port-num) (audio-port-size port-num) 0)
       (setf (aref *audio-port-state* port-num) audio-started)
       cell_ok)))

(defhle "cellAudio" "cellAudioPortStop" ((port-num u32))
  (when (= *audio-init* 0) (return-from hle cell_audio_error_not_init))
  (when (>= port-num audio-port-count) (return-from hle cell_audio_error_param))
  (audio-update)
  (if (= (aref *audio-port-state* port-num) audio-started)
      (progn (setf (aref *audio-port-state* port-num) audio-opened) cell_ok)
      cell_audio_error_port_not_run))

(defhle "cellAudio" "cellAudioPortClose" ((port-num u32))
  (let ((e (audio-port-error port-num)))
    (when (/= e cell_ok) (return-from hle e)))
  (audio-update)
  (setf (aref *audio-port-state* port-num) audio-closed)
  cell_ok)

(defhle "cellAudio" "cellAudioGetPortTimestamp" ((port-num u32) (tag u64) (stamp u32))
  (let ((e (audio-port-error port-num)))
    (when (/= e cell_ok) (return-from hle e)))
  (audio-update)
  (let ((c (aref *audio-port-counter* port-num)))
    (cond ((< c tag) cell_audio_error_tag_not_found)
          (t (when (/= stamp 0)
               (mem-write 64 stamp
                          (wrap 64 (- (aref *audio-port-stamp* port-num)
                                      (floor (* (ldb (byte 48 0) (- c tag)) audio-period-usec-x3) 3)))))
             cell_ok))))

(defhle "cellAudio" "cellAudioGetPortBlockTag" ((port-num u32) (block-no u64) (tag u32))
  (let ((e (audio-port-error port-num)))
    (when (/= e cell_ok) (return-from hle e)))
  (audio-update)
  (cond ((>= block-no (aref *audio-port-blocks* port-num)) cell_audio_error_param)
        (t (when (/= tag 0)
             (mem-write 64 tag (wrap 64 (- (+ (aref *audio-port-counter* port-num) block-no)
                                           (aref *audio-port-pos* port-num)))))
           cell_ok)))

(defhle "cellAudio" "cellAudioSetPortLevel" ((port-num u32) (level f32))
  (let ((e (audio-port-error port-num)))
    (when (/= e cell_ok) (return-from hle e)))
  ;; TODO: the PS3 ramps to the new level over a few periods; a negative level is ignored
  (when (>= level 0.0)
    (setf (aref *audio-port-level* port-num) (f32-bits level)))
  cell_ok)

(defun f32-nan-p (x)
  (declare (type single-float x))
  (/= x x))

(defun audio-volume (v)
  "VOLUME clamped to [-16, 16]; NaN becomes 0"
  (declare (type single-float v))
  (if (f32-nan-p v) 0.0 (max -16.0 (min 16.0 v))))

(defhle "cellAudio" "cellAudioAddData" ((port-num u32) (src u32) (samples u32) (volume f32))
  (when (= *audio-init* 0) (return-from hle cell_audio_error_not_init))
  (when (or (>= port-num audio-port-count) (= src 0) (/= (logand src 3) 0)
            (/= samples cell_audio_block_samples))
    (return-from hle cell_audio_error_param))
  (audio-update)
  (let ((ch (aref *audio-port-channels* port-num)))
    (when (or (= ch 0) (= (aref *audio-port-state* port-num) audio-closed)) (return-from hle cell_ok))
    (let ((dst (audio-block-addr port-num)) (v (audio-volume volume)))
      (dotimes (i (* samples ch))
        (let ((d (+ dst (* 4 i))))
          (mem-write 32 d (f32-bits (+ (bits-f32 (mem-read 32 d))
                                       (* (bits-f32 (mem-read 32 (+ src (* 4 i)))) v))))))
      cell_ok)))

(defhle-todo "cellAudio"
  "cellAudioAdd2chData" "cellAudioAdd6chData"
  "cellAudioCreateNotifyEventQueue" "cellAudioCreateNotifyEventQueueEx"
  "cellAudioSetNotifyEventQueue" "cellAudioSetNotifyEventQueueEx"
  "cellAudioRemoveNotifyEventQueue" "cellAudioRemoveNotifyEventQueueEx"
  "cellAudioMiscSetAccessoryVolume" "cellAudioSendAck"
  "cellAudioSetPersonalDevice" "cellAudioUnsetPersonalDevice")
