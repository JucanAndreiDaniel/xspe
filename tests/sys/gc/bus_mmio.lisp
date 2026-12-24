;;;; bus_mmio.lisp - sub-word MMIO write RMW symmetry (io32, io16) and CP_CLEAR edge cases.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.gc)

(gc-reset)

;; 32-bit IO register (SI communication buffer at 0C006480h): 16-bit and 8-bit big-endian RMW
(gc-write32 #x0C006480 #x11223344)
(gc-write16 #x0C006480 #xAABB)
(gc-write16 #x0C006482 #xCCDD)
(format t "io32-w16: ~8,'0X r16 ~4,'0X ~4,'0X~%"
        (gc-read32 #x0C006480) (gc-read16 #x0C006480) (gc-read16 #x0C006482))
(gc-write8 #x0C006480 #x12)
(gc-write8 #x0C006481 #x34)
(gc-write8 #x0C006482 #x56)
(gc-write8 #x0C006483 #x78)
(format t "io32-w8: ~8,'0X r8 ~2,'0X ~2,'0X ~2,'0X ~2,'0X~%"
        (gc-read32 #x0C006480) (gc-read8 #x0C006480) (gc-read8 #x0C006481)
        (gc-read8 #x0C006482) (gc-read8 #x0C006483))

;; 16-bit IO register (CP_CR at 0C000002h): 8-bit big-endian RMW
(gc-write16 #x0C000002 #x0000)
(gc-write8 #x0C000002 #xAB)
(gc-write8 #x0C000003 #xCD)
(format t "io16-w8: ~4,'0X r8 ~2,'0X ~2,'0X~%"
        (gc-read16 #x0C000002) (gc-read8 #x0C000002) (gc-read8 #x0C000003))

;; CP_CLEAR (0C000004h): bit 0 clears overflow (bit 0), bit 1 clears underflow (bit 1) in CP_SR
;; CP_SR is read-only to the guest (cp_fifo.lisp): the status is raised as the command processor would
(cp-set-status #x0013)
(format t "cp-sr-set: ~4,'0X" (gc-read16 #x0C000000))
(gc-write16 #x0C000004 #x0001)
(format t " clr0 ~4,'0X" (gc-read16 #x0C000000))
(gc-write16 #x0C000004 #x0002)
(format t " clr1 ~4,'0X~%" (gc-read16 #x0C000000))

;; Narrow writes beside W1C bits must not clear W1C bits in untouched lanes
;; 32-bit PI_INTSR (0C003000h): bit 8 (+int-vi+) in byte 2, bit 7 (+int-mi+) in byte 3
(setq *pi-cause* (logior +rsw-up+ +int-vi+ +int-mi+))
(gc-write8 #x0C003000 #x00)              ; high byte (bits 24..31): leaves bits 7 and 8 intact
(let ((after-hi (logand (gc-read32 #x0C003000) (logior +int-vi+ +int-mi+))))
  (gc-write8 #x0C003003 #x80)            ; low byte (bits 0..7): clears bit 7, leaves bit 8 intact
  (format t "pi-w1c-narrow: hi=~3,'0X lo=~3,'0X~%"
          after-hi (logand (gc-read32 #x0C003000) (logior +int-vi+ +int-mi+))))

;; 16-bit MI_ICR (0C00401Eh): bits 0, 2 in low byte, bit 8 in high byte
(mi-raise-irq #x0105)
(gc-write8 #x0C00401E #x01)              ; high byte: clears bit 8, leaves bits 0 and 2 intact
(format t "mi-w1c-narrow: ~4,'0X~%" (gc-read16 #x0C00401E))

;; 16-bit PE_INTERRUPT (0C00100Ah): token (bit 2), finish (bit 3) in low byte
(setf (aref *pe-regs* 5) #x000C)
(gc-write8 #x0C00100A #x00)              ; high byte: leaves bits 2 and 3 intact
(format t "pe-w1c-narrow: ~4,'0X~%" (gc-read16 #x0C00100A))

;; 16-bit DSP_CSR (0C00500Ah): aidint (bit 3), dspint (bit 7) in low byte
(setq *dspcr* (logior *dspcr* #x0088))
(gc-write8 #x0C00500A #x00)              ; high byte: leaves bits 3 and 7 intact
(format t "dsp-w1c-narrow: ~2,'0X~%" (logand (gc-read16 #x0C00500A) #x88))

(format t "unmapped: ~D~%" *gc-unmapped*)
