;;;; sys.lisp - Zilog eZ80 system-mode interrupts (NMI, IM 0/1/2 ADL & Z80 modes, MADL) tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ez80)

(defparameter *fails* 0)

(defun chk (what got want)
  (unless (eql got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got #x~X want #x~X~%" what got want)))

(let ((cpu (make-ez80)))
  ;; 1. ADL IM 2: 2-byte aligned non-overlapping table entries at {I[15:0], vec & #xFE} -> {I[15:8], addr16} (#21)
  (ez80-reset cpu #x010200)
  (setf (ez80-adl cpu) 1
        (ez80-spl cpu) #x01F000
        (ez80-i cpu) #x0210        ; hi-bank = #x02, table base = #x021000
        (ez80-im cpu) 2
        (ez80-iff1 cpu) 1
        (ez80-iff2 cpu) 1)
  ;; Adjacent even vectors #x00 and #x02 occupy #x021000..#x021001 and #x021002..#x021003 without overlapping!
  (mem-write 8 #x021000 #x34)
  (mem-write 8 #x021001 #x12)       ; vec #x00 -> #x021234
  (mem-write 8 #x021002 #x78)
  (mem-write 8 #x021003 #x56)       ; vec #x02 -> #x025678
  (ez80-raise-irq cpu #x00)
  (chk "adl-im2-v0-taken" (ez80-check-irqs cpu) 1)
  (chk "adl-im2-v0-pc" (ez80-pc cpu) #x021234)
  (chk "adl-im2-v0-spl" (ez80-spl cpu) #x01EFFD)
  ;; Now check adjacent vector #x02 (and bit-0 masked #x03 -> same #x02 slot)
  (setf (ez80-pc cpu) #x010300 (ez80-iff1 cpu) 1)
  (ez80-raise-irq cpu #x03)
  (chk "adl-im2-v2-taken" (ez80-check-irqs cpu) 1)
  (chk "adl-im2-v2-pc" (ez80-pc cpu) #x025678)

  ;; 2. Z80-mode IM 2 (ADL=0, MADL=0): {MBASE, I[7:0], vec & #xFE} -> {MBASE, addr16}
  (ez80-reset cpu #x030100)
  (setf (ez80-adl cpu) 0
        (ez80-madl cpu) 0
        (ez80-mbase cpu) #x03
        (ez80-sps cpu) #xE000
        (ez80-i cpu) #x0020        ; low byte #x20 -> table at #x032000
        (ez80-im cpu) 2
        (ez80-iff1 cpu) 1)
  (mem-write 8 #x032004 #xAB)
  (mem-write 8 #x032005 #xCD)
  (ez80-raise-irq cpu #x04)
  (chk "z80-im2-taken" (ez80-check-irqs cpu) 1)
  (chk "z80-im2-pc" (ez80-pc cpu) #x03CDAB)
  (chk "z80-im2-sps" (ez80-sps cpu) #xDFFE)

  ;; 3. MADL mixed-mode IRQ from Z80 mode pushes mode marker (2 + old_ADL = 2) onto SPL and enters ADL=1
  (ez80-reset cpu #x030400)
  (setf (ez80-adl cpu) 0
        (ez80-madl cpu) 1
        (ez80-mbase cpu) #x03
        (ez80-sps cpu) #xE000
        (ez80-spl cpu) #x01F000
        (ez80-im cpu) 1
        (ez80-iff1 cpu) 1)
  (ez80-raise-irq cpu #xFF)
  (chk "madl-im1-taken" (ez80-check-irqs cpu) 1)
  (chk "madl-entered-adl" (ez80-adl cpu) 1)
  (chk "madl-marker" (mem-read 8 (ez80-spl cpu) :le) 2)
  (chk "madl-im1-pc" (ez80-pc cpu) #x000038)

  ;; 4. IM 0: RST #xDF -> #x0018 succeeds; non-RST opcode #x21 sets +exc-illegal+ without pushing PC (#34)
  (ez80-reset cpu #x010400)
  (setf (ez80-adl cpu) 1 (ez80-spl cpu) #x01F000 (ez80-im cpu) 0 (ez80-iff1 cpu) 1)
  (ez80-raise-irq cpu #xDF)
  (chk "im0-rst-taken" (ez80-check-irqs cpu) 1)
  (chk "im0-rst-pc" (ez80-pc cpu) #x000018)

  (ez80-reset cpu #x010400)
  (setf (ez80-adl cpu) 1 (ez80-spl cpu) #x01F000 (ez80-im cpu) 0 (ez80-iff1 cpu) 1)
  (ez80-raise-irq cpu #x21)
  (ez80-check-irqs cpu)
  (chk "im0-non-rst-exc" (ez80-exc cpu) +exc-illegal+)
  (chk "im0-non-rst-no-push" (ez80-spl cpu) #x01F000)

  ;; 5. Rising-edge NMI jumps to #x000066 once while held high
  (ez80-reset cpu #x010500)
  (setf (ez80-adl cpu) 1 (ez80-spl cpu) #x01F000 (ez80-iff1 cpu) 1)
  (ez80-raise-nmi cpu)
  (chk "nmi-edge-taken" (ez80-check-irqs cpu) 1)
  (chk "nmi-pc" (ez80-pc cpu) #x000066)
  (chk "nmi-iff2-saved" (ez80-iff2 cpu) 1)
  (chk "nmi-iff1-cleared" (ez80-iff1 cpu) 0)
  (chk "nmi-held-no-retrigger" (ez80-check-irqs cpu) 0))

(format t "ez80_sys: ~D failures~%" *fails*)
(when (/= *fails* 0) (error "ez80_sys failed"))
