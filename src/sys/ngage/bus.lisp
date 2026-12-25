;;;; bus.lisp - N-Gage 32-bit little-endian memory map and A32 bus hooks (XSPE_A32_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ngage)

(declaim (type u64 *ng-unmapped*))
(defparameter *ng-unmapped* 0)

(defun bus-reset ()
  (setq *ng-unmapped* 0)
  nil)

;; Watch the 16 MiB code region (+code-base+) for src/rec/ngage.lisp
(define-code-watch :base #x10000000 :bytes #x01000000 :views (0) :stored t)
(defmacro code-store (pa) `(build-case (:interp nil) (t (code-line-check ,pa))))

;; the CPU's accesses (XSPE_A32_BUS) and NG-READn, NG-WRITEn. A register has 32 bits: a narrow read is its lane of them, a
;; narrow write reads the register, puts its bytes in and writes it
(defbusmap ng (:bits 32 :sizes (8 16 32) :order :le :aligned t
               :default (:read (progn (setq *ng-unmapped* (+ *ng-unmapped* 1)) 0)
                         :write (setq *ng-unmapped* (+ *ng-unmapped* 1)))
               :for ((isa.a32::arm-bus :width 32 :sizes (8 16 32 64))))
  (ram    #x00000000 #x1000000 :ram 0)
  (vram   #x04000000 #x0100000 :ram +vram-base+)
  (thunks #x0F000000 #x0010000 :ram +thunk-base+)
  (code   #x10000000 #x1000000 :ram +code-base+ :after-write (code-store a))
  (mmio   #xFF000000 #x0010000 :mirror #x1000 :width 32 :part t :read (hw-read32 off) :write (hw-write32 off v)))

(defun ng-peek32 (a)
  (declare (type u32 a))
  (ng-read32 a))
