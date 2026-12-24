;;;; load.lisp - the PS2's loader: CD/DVD images (2048 or 2352-byte sectors), cdrom0: paths, SYSTEM.CNF's BOOT2, ELF32 executables.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A PS2 disc is ISO 9660 (src/lib/iso.lisp). An image is a plain one of
;;;; 2048-byte sectors (a DVD's .iso) or a raw CD image of 2352-byte
;;;; sectors (a .bin: CD-ROM XA mode 2 form 1 keeps the data at byte 24,
;;;; mode 1 at 16 [ECMA130]); the loader tells them apart by where the
;;;; primary volume descriptor's "CD001" is. SYSTEM.CNF's BOOT2 line names
;;;; the executable, as the PS2's boot ROM reads it ("BOOT2 =
;;;; cdrom0:\SCPS_110.32;1" [PS2TEK] "SYSTEM.CNF"); it is an ELF32
;;;; little-endian MIPS executable whose PT_LOAD segments are copied to
;;;; their addresses (the bss zeroed). Paths of the IOP's cdrom0: device
;;;; are the disc's, with '\' separators and a ";1" version.

(in-package :sys.ps2)

(declaim (type (unsigned-byte 32) *ldr-buf* *disc-type*))
(defparameter *ldr-buf* 0)             ; a 4 KiB staging buffer
(defparameter *disc-type* 0)           ; 0 none, #x12 PS2 CD, #x14 PS2 DVD (sceCdGetDiskType)

(defun disc-probe (h raw skip)
  "is there a primary volume descriptor at sector 16 with RAW-byte sectors, data at SKIP"
  (declare (type s32 h) (type (unsigned-byte 32) raw skip))
  (and (= (host-file-read h (+ (* 16 raw) skip) *ldr-buf* 8) 8)
       (= (mem-read 8 *ldr-buf*) 1) (bytes= (+ *ldr-buf* 1) "CD001")))

(defun disc-probe-chd (stride skip)
  "is there a primary volume descriptor at sector 16 of the open CHD with STRIDE-byte sectors, data at SKIP"
  (declare (type (unsigned-byte 32) stride skip))
  (and (= (chd-read-bytes (+ (* (the u64 16) stride) skip) *ldr-buf* 8) 0)
       (= (mem-read 8 *ldr-buf*) 1) (bytes= (+ *ldr-buf* 1) "CD001")))

(defun disc-open-chd (h)
  "open a PS2 CD or DVD MAME CHD image on host file H -> 0 or an error"
  (declare (type s32 h))
  (let ((r (chd-open-handle h)))
    (unless (= r 0) (return-from disc-open-chd r)))
  (cond
    ((and (= *chd-is-cd* 0) (= *chd-unitbytes* 2048) (disc-probe-chd 2048 0))
     (setq *disc-type* #x14)
     (iso-attach-chd h (wrap 32 (floor *chd-logicalbytes* 2048)) 2048 0))
    ((disc-probe-chd +chd-cd-frame+ 24)
     (setq *disc-type* #x12)
     (iso-attach-chd h (wrap 32 (floor *chd-logicalbytes* +chd-cd-frame+)) +chd-cd-frame+ 24))
    ((disc-probe-chd +chd-cd-frame+ 16)
     (setq *disc-type* #x12)
     (iso-attach-chd h (wrap 32 (floor *chd-logicalbytes* +chd-cd-frame+)) +chd-cd-frame+ 16))
    ((disc-probe-chd +chd-cd-frame+ 0)
     (setq *disc-type* #x12)
     (iso-attach-chd h (wrap 32 (floor *chd-logicalbytes* +chd-cd-frame+)) +chd-cd-frame+ 0))
    ((disc-probe-chd 2048 0)
     (setq *disc-type* #x14)
     (iso-attach-chd h (wrap 32 (floor *chd-logicalbytes* 2048)) 2048 0))
    (t (return-from disc-open-chd fmt-e-format)))
  (iso-read-volume))

(defun disc-open (h)
  "take the host file H as the disc (.chd, .iso or raw .bin) -> 0, or an error when it is not an image"
  (declare (type s32 h))
  (when (chd-probe-handle h)
    (return-from disc-open (disc-open-chd h)))
  (cond ((disc-probe h 2048 0) (setq *iso-raw-size* 2048 *iso-raw-skip* 0 *disc-type* #x14))
        ((disc-probe h 2352 24) (setq *iso-raw-size* 2352 *iso-raw-skip* 24 *disc-type* #x12))
        ((disc-probe h 2352 16) (setq *iso-raw-size* 2352 *iso-raw-skip* 16 *disc-type* #x12))
        (t (return-from disc-open fmt-e-format)))
  (iso-attach h)
  (iso-read-volume))
