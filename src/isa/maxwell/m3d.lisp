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
    (if (>= m #xE00)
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

(defmethod-mx :3d load-mme-instruction-ptr #x45 (ch v i last)
  (setf (aref *mx-mme-upload* ch) v))
(defmethod-mx :3d load-mme-instruction #x46 (ch v i last)
  (setf (mx-mme-code ch (aref *mx-mme-upload* ch)) v
        (aref *mx-mme-upload* ch) (wrap 32 (+ (aref *mx-mme-upload* ch) 1))))
(defmethod-mx :3d load-mme-start-address-ptr #x47 (ch v i last)
  (setf (aref *mx-mme-start-ptr* ch) v))
(defmethod-mx :3d load-mme-start-address #x48 (ch v i last)
  (setf (mx-mme-start ch (aref *mx-mme-start-ptr* ch)) v
        (aref *mx-mme-start-ptr* ch) (wrap 32 (+ (aref *mx-mme-start-ptr* ch) 1))))
(defmethod-mx :3d shadow-ram-control #x49 (ch v i last)
  (setf (aref *mx-shadow-mode* ch) (logand v 3)))

(defmethod-mx :3d launch-dma #x6C (ch v i last)
  (mx-i2m-launch ch 0 (mx-r3d ch #x60) (mx-r3d ch #x61) (mx-r3d ch #x62) (mx-r3d ch #x63) (mx-r3d ch #x64) v))
(defmethod-mx :3d inline-data #x6D (ch v i last)
  (mx-i2m-data ch v))

(defmethod-mx :3d sync-info #xB2 (ch v i last)
  (if (logbitp 20 v)
      (maxwell-syncpt-incr (logand v #xFFFF))
      (progn (setq *mx-skipped* (+ *mx-skipped* 1))
             (when (mx-say-once 9)
               (say 0 "maxwell: SYNC_INFO 0x" (hex v 8) " without bit 20 does not increment its syncpoint")))))

(defmethod-mx :3d firmware-call-4 #x8C4 (ch v i last)
  (setf (mx-r3d ch #xD00) 1))

(defmethod-mx :3d const-buffer-data (#x8E4 16) (ch v i last)
  (mx-write32 (+ (logior (ash (logand (mx-r3d ch #x8E1) #xFF) 32) (mx-r3d ch #x8E2)) (mx-r3d ch #x8E3)) v)
  (setf (mx-r3d ch #x8E3) (wrap 32 (+ (mx-r3d ch #x8E3) 4))))

(defmethod-mx :3d macro (#xE00 512) (ch v i last)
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

(define-mx-unrun :3d
  (xfb-start-offset-0 #xE4) (xfb-start-offset-1 #xEC) (xfb-start-offset-2 #xF4) (xfb-start-offset-3 #xFC)
  (draw-texture-src-y0 #x42B) (vertex-array-instance (#x485 2)) (inline-index-4x8-index0 #x4C1)
  (zpass-pixel-count-enable #x545) (clear-report-value #x54C) (render-enable-mode #x556)
  (draw-inline-index #x57A) (inline-index-2x16-even #x57C) (draw-end #x585) (draw-begin #x586)
  (index-buffer-small (#x5F9 6)) (render-enable-override #x651) (clear-surface #x674)
  (report-semaphore-query #x6C3)
  (bind-group-0 #x904) (bind-group-1 #x90C) (bind-group-2 #x914) (bind-group-3 #x91C) (bind-group-4 #x924))

;;; ---- the shadow RAM in front of the dispatch ----------------------------------------------------------------------

(defun mx-shadowed (m)
  "a method whose write the shadow RAM tracks or replays: from 0x80 to the macros', but the data streams"
  (declare (type (unsigned-byte 32) m))
  (and (>= m #x80) (< m #xE00) (/= m #x4C1) (/= m #x57A) (/= m #x57C) (not (and (>= m #x8E4) (<= m #x8F3)))))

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
