;;;; npdm.lisp - the program's metadata, main.npdm.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An NPDM (Switchbrew "NPDM"): "META", the flags at 0x0C (bit 0: 64-bit
;;;; instructions; bits 1-3: the address space type, 3 for 39 bits), the main
;;;; thread's priority at 0x0E and core at 0x0F, its stack size at 0x1C, the
;;;; name at 0x20 (16 bytes), the ACI's offset and size at 0x70 and 0x74; the
;;;; ACI, "ACI0", has the program id at 0x10. A program without one gets the
;;;; defaults of params.lisp (ScarletNX's default_npdm, after Eden's
;;;; program_metadata.cpp, GetDefault). The FAC, the SAC and the kernel
;;;; capabilities are not read yet: the HLE kernel will need the last.

(in-package :sys.horizon)

(declaim (type u8 *npdm-is64* *npdm-aspace* *npdm-prio* *npdm-core*)
         (type u32 *npdm-stack* *npdm-name*) (type u64 *npdm-title*))
(defparameter *npdm-is64* 1)
(defparameter *npdm-aspace* 3)
(defparameter *npdm-prio* 44)
(defparameter *npdm-core* 0)
(defparameter *npdm-stack* +stack-size-default+)
(defparameter *npdm-title* 0)
(defparameter *npdm-name* 0)    ; the staged NPDM's name field (16 bytes), or 0

(defun npdm-default ()
  (setq *npdm-is64* 1 *npdm-aspace* 3 *npdm-prio* 44 *npdm-core* 0 *npdm-stack* +stack-size-default+
        *npdm-title* 0 *npdm-name* 0))

(defun npdm-read (f size)
  "read the NPDM of SIZE bytes staged at F -> FMT-OK, or FMT-E-FORMAT"
  (declare (type u32 f size))
  (npdm-default)
  (if (or (< size #x80) (not (bytes= f "META")))
      fmt-e-format
      (let ((aci (f32 f #x70)) (aci-size (f32 f #x74)))
        (if (or (> (+ aci aci-size) size) (< aci-size #x18) (not (bytes= (+ f aci) "ACI0")))
            fmt-e-format
            (let ((flags (mem-read 8 (+ f #x0C))))
              (setq *npdm-is64* (logand flags 1)
                    *npdm-aspace* (logand (ash flags -1) 7)
                    *npdm-prio* (mem-read 8 (+ f #x0E))
                    *npdm-core* (mem-read 8 (+ f #x0F))
                    *npdm-stack* (f32 f #x1C)
                    *npdm-name* (+ f #x20)
                    *npdm-title* (logior (f32 f (+ aci #x10)) (ash (f32 f (+ aci #x14)) 32)))
              fmt-ok)))))
