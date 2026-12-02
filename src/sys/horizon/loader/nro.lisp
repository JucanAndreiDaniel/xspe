;;;; nro.lisp - an NRO placed in the wide space.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An NRO (Switchbrew "NRO"): its image is the file's first bytes, text from
;;;; 0, read only data and data after it, uncompressed. The header is at 0x10
;;;; of the text (the text's first 0x10 bytes are code: a branch, then the
;;;; MOD0 offset at 4): "NRO0", the image size at 0x18, the flags at 0x1C
;;;; (bit 1: compressed, which no loader of the console reads either), each
;;;; segment's offset and size at 0x20 + 8 i, the BSS size at 0x38, the
;;;; module id at 0x40. The segments must cover the image one after another
;;;; (ScarletNX's loader.c, decode_nro). The assets after the image (icon,
;;;; NACP, RomFS) are not mapped.

(in-package :sys.horizon)

(defun nro-load (f size name namelen)
  "place the NRO of SIZE bytes staged at F as the next module -> its index, or
   a negative FMT-E- code"
  (declare (type u32 f size) (type u64 name namelen))
  (if (or (< size #x80) (not (bytes= (+ f #x10) "NRO0")))
      fmt-e-format
      (let ((image (f32 f #x18))
            (text (f32 f #x20)) (text-size (f32 f #x24))
            (ro (f32 f #x28)) (ro-size (f32 f #x2C))
            (data (f32 f #x30)) (data-size (f32 f #x34)))
        (cond ((logbitp 1 (f32 f #x1C)) fmt-e-unsupported)
              ((or (< image #x80) (> image size) (/= text 0) (< text-size #x80) (/= ro text-size)
                   (/= (+ ro ro-size) data) (/= (+ data data-size) image))
               fmt-e-format)
              (t
               (let ((m (module-add +mod-nro+ name namelen image (f32 f #x38))))
                 (if (< m 0)
                     fmt-e-space
                     (let ((base (aref *mod-base* m)))
                       (dotimes (k image) (ww8 (+ base k) (mem-read 8 (+ f k))))
                       (setf (aref *mod-text* m) text (aref *mod-text-size* m) text-size
                             (aref *mod-ro* m) ro (aref *mod-ro-size* m) ro-size
                             (aref *mod-data* m) data (aref *mod-data-size* m) data-size)
                       m))))))))
