;;;; bus.lisp - Zeebo 32-bit little-endian memory map and A32 bus hooks (XSPE_A32_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.zeebo)

(defun bus-reset ()
  ;; Clear the active framebuffer and BREW object/stub region via mem-zero if needed;
  ;; core's sparse page table starts zero-filled on fresh runs.
  nil)

;; Watch the 32 MiB SDRAM (00000000h..01FFFFFFh) for src/rec/zeebo.lisp
(define-code-watch :base 0 :bytes #x02000000 :views (0) :stored t)
(defmacro code-store (pa) `(build-case (:interp nil) (t (code-line-check ,pa))))

;; the CPU's accesses (XSPE_A32_BUS) and ZB-READn, ZB-WRITEn. A register has 32 bits: a narrow read is its lane of them, a
;; narrow write reads the register, puts its bytes in and writes it
(defbusmap zb (:bits 32 :sizes (8 16 32) :order :le :aligned t
               :default (:read (progn (setq *unmapped-reads* (+ *unmapped-reads* 1)) 0)
                         :write (setq *unmapped-writes* (+ *unmapped-writes* 1)))
               :for ((isa.a32::arm-bus :width 32 :sizes (8 16 32 64))))
  (ram   #x00000000 #x2000000 :ram 0 :after-write (code-store a))
  (vram  #x10000000 #x0200000 :ram +vram-base+)
  (mmio  #xA0000000 #x0010000 :width 32 :part t :read (hw-mmio-read32 off) :write (hw-mmio-write32 off v)))

(defun zb-peek32 (a)
  (declare (type u32 a))
  (zb-read32 a))
