;;;; xfer.lisp - the GS's transfers: host to local (HWREG), local to host, local to local.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GSUM] "Data Transfer": BITBLTBUF names the source and destination
;;;; buffers (base, width, format), TRXPOS the rectangles' corners, TRXREG
;;;; their size; a write to TRXDIR starts the transfer. Host to local
;;;; (XDIR 0): the data comes through HWREG (64 bits at a time: from the
;;;; GIF's IMAGE mode, gif.lisp), pixels packed in it from the low bits up
;;;; (24-bit pixels across the 64-bit boundaries), left to right, top to
;;;; bottom; the transfer ends after the last pixel. Local to host (1):
;;;; GS-XFER-READ gives the next 64 bits (the machine moves them through
;;;; the GIF to the EE). Local to local (2) copies at once, in the order
;;;; TRXPOS.DIR gives (0 from the upper left, 1 lower left, 2 upper right,
;;;; 3 lower right), each pixel's stored bits as they are.

(in-package :isa.gs)

(defun gs-xfer-start (g xdir)
  "TRXDIR: activate a transfer"
  (declare (type gsm g) (type (unsigned-byte 8) xdir))
  (setf (gsm-xfer-dir g) xdir (gsm-xfer-x g) 0 (gsm-xfer-y g) 0 (gsm-xfer-acc g) 0 (gsm-xfer-bits g) 0)
  (setf (gsm-xfers g) (wrap 64 (+ (gsm-xfers g) 1)))
  (when (= xdir 2)
    (gs-xfer-local g)
    (setf (gsm-xfer-dir g) 3))
  nil)

(defun gs-xfer-local (g)
  (declare (type gsm g))
  (let* ((bb (greg bitbltbuf)) (pos (greg trxpos)) (reg (greg trxreg))
         (sbp (gsf bb 0 14)) (sbw (gsf bb 16 6)) (spsm (gsf bb 24 6))
         (dbp (gsf bb 32 14)) (dbw (gsf bb 48 6)) (dpsm (gsf bb 56 6))
         (sx (gsf pos 0 11)) (sy (gsf pos 16 11)) (dx (gsf pos 32 11)) (dy (gsf pos 48 11)) (dir (gsf pos 59 2))
         (w (gsf reg 0 12)) (h (gsf reg 32 12)))
    (dotimes (j h)
      (let ((y (if (logbitp 0 dir) (- h 1 j) j)))
        (dotimes (i w)
          (let ((x (if (logbitp 1 dir) (- w 1 i) i)))
            (gs-write-pixel g dpsm dbp dbw (logand (+ dx x) 2047) (logand (+ dy y) 2047)
                            (gs-read-pixel g spsm sbp sbw (logand (+ sx x) 2047) (logand (+ sy y) 2047))))))))
  nil)

(defun gs-xfer-advance (g w h)
  "move to the next pixel of a W x H rectangle; the transfer ends after the last"
  (declare (type gsm g) (type (unsigned-byte 32) w h))
  (setf (gsm-xfer-x g) (+ (gsm-xfer-x g) 1))
  (when (>= (gsm-xfer-x g) w)
    (setf (gsm-xfer-x g) 0 (gsm-xfer-y g) (+ (gsm-xfer-y g) 1))
    (when (>= (gsm-xfer-y g) h)
      (setf (gsm-xfer-dir g) 3)))
  nil)

(defun gs-hwreg (g value)
  "HWREG: 64 bits of a host to local transfer"
  (declare (type gsm g) (type (unsigned-byte 64) value))
  (unless (= (gsm-xfer-dir g) 0)
    (return-from gs-hwreg nil))
  (let* ((bb (greg bitbltbuf)) (pos (greg trxpos)) (reg (greg trxreg))
         (dbp (gsf bb 32 14)) (dbw (gsf bb 48 6)) (dpsm (gsf bb 56 6))
         (dx (gsf pos 32 11)) (dy (gsf pos 48 11)) (w (gsf reg 0 12)) (h (gsf reg 32 12))
         (bits (gs-psm-bits dpsm)) (mask (- (ash 1 bits) 1))
         (acc (logior (gsm-xfer-acc g) (ash value (gsm-xfer-bits g))))
         (have (+ (gsm-xfer-bits g) 64)))
    (declare (type (unsigned-byte 128) acc) (type (unsigned-byte 8) have))
    (when (or (= w 0) (= h 0))
      (setf (gsm-xfer-dir g) 3)
      (return-from gs-hwreg nil))
    (loop while (and (>= have bits) (= (gsm-xfer-dir g) 0)) do
      (gs-write-pixel g dpsm dbp dbw (logand (+ dx (gsm-xfer-x g)) 2047) (logand (+ dy (gsm-xfer-y g)) 2047)
                      (logand acc mask))
      (setq acc (ash acc (- bits)) have (- have bits))
      (gs-xfer-advance g w h))
    (setf (gsm-xfer-acc g) (if (= (gsm-xfer-dir g) 0) (ldb (byte 64 0) acc) 0)
          (gsm-xfer-bits g) (if (= (gsm-xfer-dir g) 0) have 0)))
  nil)

(defun gs-xfer-read (g)
  "the next 64 bits of a local to host transfer (0 when none is active)"
  (declare (type gsm g))
  (unless (= (gsm-xfer-dir g) 1)
    (return-from gs-xfer-read 0))
  (let* ((bb (greg bitbltbuf)) (pos (greg trxpos)) (reg (greg trxreg))
         (sbp (gsf bb 0 14)) (sbw (gsf bb 16 6)) (spsm (gsf bb 24 6))
         (sx (gsf pos 0 11)) (sy (gsf pos 16 11)) (w (gsf reg 0 12)) (h (gsf reg 32 12))
         (bits (gs-psm-bits spsm))
         (acc (gsm-xfer-acc g)) (have (gsm-xfer-bits g)))
    (declare (type (unsigned-byte 128) acc) (type (unsigned-byte 8) have))
    (loop while (and (< have 64) (= (gsm-xfer-dir g) 1)) do
      (setq acc (logior acc (ash (gs-read-pixel g spsm sbp sbw (logand (+ sx (gsm-xfer-x g)) 2047)
                                                (logand (+ sy (gsm-xfer-y g)) 2047))
                                 have))
            have (+ have bits))
      (gs-xfer-advance g w h))
    (let ((out (ldb (byte 64 0) acc)))
      (setf (gsm-xfer-acc g) (if (> have 64) (ldb (byte 64 64) acc) 0)
            (gsm-xfer-bits g) (if (> have 64) (- have 64) 0))
      out)))
