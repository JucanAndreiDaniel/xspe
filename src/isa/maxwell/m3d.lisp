;;;; m3d.lisp - the 3D engine (MAXWELL_B, 0xB197): the macro unit's upload and calls, the shadow RAM, uploads.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/gpu/maxwell/engines.c (maxwell3d_method,
;;;; method_acts, macro_call, shadow_ram, shadowed), mme.c (mme_upload,
;;;; mme_bind, mme_out, mme_reg, mme_run), maxwell3d.c (r3d_const_upload)
;;;; and maxwell_3d_regs.h ([SCARLETNX]), which are ported from Eden
;;;; (src/video_core/engines/maxwell_3d.cpp and maxwell_3d.h,
;;;; src/video_core/macro.cpp):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2022 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2020 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018 yuzu Emulator Project
;;;; (Eden's code is GPL-2.0-or-later.)
;;;;
;;;; What this file describes of the 3D engine:
;;;;
;;;;   * the macro code's upload: 0x45 sets where the next code word goes,
;;;;     0x46 is a code word; 0x47 sets the start slot, 0x48 is a macro's
;;;;     start address (both pointers move by one after each word)
;;;;   * the macro calls, methods 0xE00 to 0xFFF: an even method starts a
;;;;     call of macro (method - 0xE00) / 2, and each word up to the last
;;;;     of its command header's data is a parameter; the call runs at the
;;;;     last (src/isa/mme). A macro's send goes to this engine as a method
;;;;     call (a send to 0xE00 or above only sets that register, as
;;;;     Ryujinx's interpreter does: no call starts inside a call); a
;;;;     macro's read reads this engine's register
;;;;   * the shadow RAM (0x49, its mode in bits 1:0): with mode 0 or 1 a
;;;;     write of a register from 0x80 up also goes to the shadow RAM, with
;;;;     mode 2 it does not, with mode 3 the shadow RAM's value replaces the
;;;;     value written. The inline index and constant buffer data methods
;;;;     are not shadowed
;;;;   * the upload block (0x60 to 0x6D, upload.lisp)
;;;;   * SYNC_INFO (0xB2): with bit 20 (the ROP's writes done), an
;;;;     increment of the syncpoint in bits 15:0; without it, nothing
;;;;     (counted, said once), as ScarletNX does
;;;;   * the constant buffer's data (0x8E4 to 0x8F3): each word goes to the
;;;;     buffer's address (0x8E1, 0x8E2) plus its offset (0x8E3), and the
;;;;     offset moves by 4. ScarletNX holds the words of a batch and writes
;;;;     them together; the bytes are the same
;;;;   * FIRMWARE_CALL_4 (0x8C4): the scratch register 0xD00 becomes 1
;;;;
;;;; The barriers and cache invalidations (0x44, 0x87, 0x369, 0x378, 0x3DD,
;;;; 0x3DF, 0x4A2, 0x509, 0x50A) order the GPU's work: every method call
;;;; here is done before the next, so they only store their value. The
;;;; methods that draw, clear, report or bind (DEFINE-MX-UNRUN below) come
;;;; with the 3D state.
;;;;
;;;; Not done yet: the register defaults a channel starts from (ScarletNX's
;;;; reset_3d: Eden's InitializeRegisterDefaults and ScarletNX's own), with
;;;; the 3D state's registers. A macro that a method stops (a report
;;;; acquire that waits) goes on from there in ScarletNX; no method here
;;;; waits yet, so each macro runs to its end.

(in-package :isa.maxwell)

;;; ---- the macro unit, and what a macro reaches -------------------------------------------------------------------

(declaim (type mme *mx-mme*) (type (unsigned-byte 32) *mx-mme-ch* *mx-mme-next* *mx-mme-n*)
         (type (unsigned-byte 64) *mx-macros*))
(defparameter *mx-mme* (make-mme))      ; the unit: one call runs at a time
(defparameter *mx-mme-ch* 0)            ; the channel of the call that runs
(defparameter *mx-mme-next* 0)          ; its next parameter
(defparameter *mx-mme-n* 0)             ; its parameters
(defparameter *mx-macros* 0)            ; the calls run

(defun mme-fetch (pc)
  (declare (type (unsigned-byte 32) pc))
  (mx-mme-code *mx-mme-ch* pc))

(defun mme-param ()
  (if (< *mx-mme-next* *mx-mme-n*)
      (prog1 (mx-mme-param *mx-mme-ch* *mx-mme-next*) (setq *mx-mme-next* (+ *mx-mme-next* 1)))
      0))

(defun mme-send (method value)
  (declare (type (unsigned-byte 32) method value))
  (let ((m (logand method #xFFF)))
    (declare (type (unsigned-byte 32) m))
    (if (>= m (mxr :3d call-mme-macro))
        (setf (mx-r3d *mx-mme-ch* m) value)
        (mx-3d-method *mx-mme-ch* m value 1)))
  nil)

(defun mme-read (method)
  (declare (type (unsigned-byte 32) method))
  (mx-r3d *mx-mme-ch* (logand method #xFFF)))

(defun mx-macro-run (ch index n)
  "macro INDEX of channel CH over its N parameters"
  (declare (type (unsigned-byte 32) ch index n))
  (setq *mx-mme-ch* ch *mx-mme-next* 1 *mx-mme-n* n *mx-macros* (+ *mx-macros* 1))
  (mme-start *mx-mme* (mx-mme-start ch index) (if (> n 0) (mx-mme-param ch 0) 0))
  (mme-run *mx-mme*)
  nil)

;;; ---- the methods ------------------------------------------------------------------------------------------------

(defmethod-mx :3d load-mme-instruction-ram-pointer (ch v i last)
  (setf (aref *mx-mme-upload* ch) v))
(defmethod-mx :3d load-mme-instruction-ram (ch v i last)
  (setf (mx-mme-code ch (aref *mx-mme-upload* ch)) v
        (aref *mx-mme-upload* ch) (wrap 32 (+ (aref *mx-mme-upload* ch) 1))))
(defmethod-mx :3d load-mme-start-address-ram-pointer (ch v i last)
  (setf (aref *mx-mme-start-ptr* ch) v))
(defmethod-mx :3d load-mme-start-address-ram (ch v i last)
  (setf (mx-mme-start ch (aref *mx-mme-start-ptr* ch)) v
        (aref *mx-mme-start-ptr* ch) (wrap 32 (+ (aref *mx-mme-start-ptr* ch) 1))))
(defmethod-mx :3d set-mme-shadow-ram-control (ch v i last)
  (setf (aref *mx-shadow-mode* ch) (mxf :3d set-mme-shadow-ram-control mode v)))

(defmethod-mx :3d launch-dma (ch v i last)
  (mx-i2m-launch ch 0 (reg-3d ch line-length-in) (reg-3d ch line-count) (reg-3d ch offset-out-upper)
                 (reg-3d ch offset-out) (reg-3d ch pitch-out) v))
(defmethod-mx :3d load-inline-data (ch v i last)
  (mx-i2m-data ch v))

(defmethod-mx :3d increment-sync-point (ch v i last)
  (if (mx-is :3d increment-sync-point condition rop-writes-done v)
      (maxwell-syncpt-incr (mxf :3d increment-sync-point index v))
      (progn (setq *mx-skipped* (+ *mx-skipped* 1))
             (when (mx-say-once 9)
               (say 0 "maxwell: SYNC_INFO 0x" (hex v 8) " without bit 20 does not increment its syncpoint")))))

(defmethod-mx :3d set-falcon04 (ch v i last)
  (setf (reg-3d ch set-mme-shadow-scratch 0) 1))

(defmethod-mx :3d (load-constant-buffer 16) (ch v i last)
  (mx-write32 (+ (logior (ash (mxf :3d set-constant-buffer-selector-b address-upper
                                   (reg-3d ch set-constant-buffer-selector-b))
                              32)
                         (reg-3d ch set-constant-buffer-selector-c))
                 (reg-3d ch load-constant-buffer-offset))
               v)
  (setf (reg-3d ch load-constant-buffer-offset) (wrap 32 (+ (reg-3d ch load-constant-buffer-offset) 4))))

(defmethod-mx :3d (call-mme-macro 512) (ch v i last)
  (when (= (aref *mx-mme-collecting* ch) 0)
    (setf (aref *mx-mme-collecting* ch) 1 (aref *mx-mme-index* ch) (ash i -1) (aref *mx-mme-np* ch) 0))
  (if (< (aref *mx-mme-np* ch) +mme-params+)
      (setf (mx-mme-param ch (aref *mx-mme-np* ch)) v (aref *mx-mme-np* ch) (+ (aref *mx-mme-np* ch) 1))
      (progn (setq *mx-skipped* (+ *mx-skipped* 1))
             (when (mx-say-once 10)
               (say 0 "maxwell: a macro call's parameters past " (udec +mme-params+) " are dropped"))))
  (when (= last 1)
    (setf (aref *mx-mme-collecting* ch) 0)
    (mx-macro-run ch (aref *mx-mme-index* ch) (aref *mx-mme-np* ch))))

;; Methods that MAXWELL_B's header leaves as holes, which Eden's Maxwell3D::Regs and ScarletNX's
;; maxwell_3d_regs.h ([SCARLETNX]) name: DRAW_TEXTURE's 12 registers (the destination's x, y, width and height
;; in 20.12, du and dv in 32.32 with the low word first, the texture and the sampler, the source's x and y in
;; 20.12; the last starts the draw) and two cache operations that only order work (ScarletNX names 0x3DD
;; INVALIDATE_TEXTURE_DATA_CACHE; the header's method of that name is 0x4CE)
(define-mx-extra :3d
  (draw-texture-dst-x0 #x420 () ((v 31 0))) (draw-texture-dst-y0 #x421 () ((v 31 0)))
  (draw-texture-dst-width #x422 () ((v 31 0))) (draw-texture-dst-height #x423 () ((v 31 0)))
  (draw-texture-dx-du-frac #x424 () ((v 31 0))) (draw-texture-dx-du-int #x425 () ((v 31 0)))
  (draw-texture-dy-dv-frac #x426 () ((v 31 0))) (draw-texture-dy-dv-int #x427 () ((v 31 0)))
  (draw-texture-src-sampler #x428 () ((index 11 0))) (draw-texture-src-texture #x429 () ((index 19 0)))
  (draw-texture-src-x0 #x42A () ((v 31 0))) (draw-texture-src-y0 #x42B () ((v 31 0)))
  (texture-data-cache-3dd #x3DD () ((v 31 0))) (tiled-cache-barrier #x3DF () ((v 31 0))))

(define-mx-unrun :3d
  (set-stream-out-buffer-load-write-pointer 1 0) (set-stream-out-buffer-load-write-pointer 1 1)
  (set-stream-out-buffer-load-write-pointer 1 2) (set-stream-out-buffer-load-write-pointer 1 3)
  draw-texture-src-y0 (draw-vertex-array-begin-end-instance-first 2) draw-inline-index4x8
  set-zpass-pixel-count clear-report-value set-render-enable-c draw-inline-index draw-inline-index2x16
  end begin (draw-index-buffer32-begin-end-instance-first 6) set-render-enable-override clear-surface
  set-report-semaphore-d
  (bind-group-constant-buffer 1 0) (bind-group-constant-buffer 1 1) (bind-group-constant-buffer 1 2)
  (bind-group-constant-buffer 1 3) (bind-group-constant-buffer 1 4))

;;; ---- the shadow RAM in front of the dispatch ----------------------------------------------------------------------

(defun mx-shadowed (m)
  "a method whose write the shadow RAM tracks or replays: from 0x80 to the macros', but the data streams"
  (declare (type (unsigned-byte 32) m))
  (and (>= m #x80) (< m (mxr :3d call-mme-macro)) (/= m (mxr :3d draw-inline-index4x8))
       (/= m (mxr :3d draw-inline-index)) (/= m (mxr :3d draw-inline-index2x16))
       (not (and (>= m (mxr :3d load-constant-buffer 0)) (<= m (mxr :3d load-constant-buffer 15))))))

(defun mx-3d-method (ch m v last)
  "a 3D engine method of channel CH: the shadow RAM's part, then the store and the method's body"
  (declare (type (unsigned-byte 32) ch m v) (type (unsigned-byte 8) last))
  (let ((m (logand m #xFFF)) (v v))
    (declare (type (unsigned-byte 32) m v))
    (when (mx-shadowed m)
      (let ((mode (aref *mx-shadow-mode* ch)))
        (declare (type (unsigned-byte 8) mode))
        (cond ((= mode 3) (setq v (mx-r3d-shadow ch m)))
              ((<= mode 1) (setf (mx-r3d-shadow ch m) v)))))
    (mx-3d-dispatch ch m v last))
  nil)
