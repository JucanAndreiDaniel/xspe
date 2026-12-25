;;;; sys.lisp - Zilog Z80 system-mode interrupt controller (IEI/IEO daisy-chain), RETI/IACK hooks and 64K I/O.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [Z80UM] "Interrupts" & Z80 Peripheral Family Technical Manual (CTC/SIO/PIO/DMA):
;;;;   - Overridable notinline hooks Z80-RETI-HOOK (called on ED 4D RETI to clear highest-priority
;;;;     daisy-chain In-Service bit) and Z80-IRQ-ACK-HOOK (called on IM 0 / IM 2 interrupt acknowledge
;;;;     to supply the bus vector/opcode byte).
;;;;   - 8-channel priority daisy-chain interrupt controller (channel 0 = highest IEI priority):
;;;;     supports pending/in-service tracking, automatic vector selection on IACK, and RETI release.
;;;;   - 64 KiB I/O port space helpers and NMI/IRQ line control.

(in-package :isa.z80)

(declaim (notinline z80-reti-hook z80-irq-ack-hook))

(defun z80-daisy-update-irq (cpu)
  "Recompute Z80-IRQ from daisy-chain pending vs in-service priority (channel 0 highest)."
  (declare (type z80 cpu))
  (let ((pend (z80-daisy-pending cpu))
        (isr (z80-daisy-isr cpu))
        (fire 0))
    (declare (type u8 pend isr fire))
    (dotimes (ch 8)
      (let ((bit (ash 1 ch)))
        ;; Higher-priority device already in service blocks lower-priority devices (IEO = 0)
        (when (/= (logand isr bit) 0)
          (return))
        (when (/= (logand pend bit) 0)
          (setq fire 1)
          (return))))
    (setf (z80-irq cpu) fire))
  nil)

(defun z80-daisy-raise (cpu ch vec)
  "Assert daisy-chain peripheral interrupt on channel CH (0..7, 0 highest) with IM2 vector VEC."
  (declare (type z80 cpu) (type u8 ch vec))
  (let ((c (logand ch 7)))
    (setf (aref (z80-daisy-vec cpu) c) vec
          (z80-daisy-pending cpu) (logior (z80-daisy-pending cpu) (wrap 8 (ash 1 c))))
    (z80-daisy-update-irq cpu))
  nil)

(defun z80-daisy-clear (cpu ch)
  "Clear pending daisy-chain interrupt on channel CH (0..7)."
  (declare (type z80 cpu) (type u8 ch))
  (let ((c (logand ch 7)))
    (setf (z80-daisy-pending cpu) (logandc2 (z80-daisy-pending cpu) (wrap 8 (ash 1 c))))
    (z80-daisy-update-irq cpu))
  nil)

(defun z80-irq-ack-hook (cpu)
  "Interrupt Acknowledge (M1+IORQ) hook: returns bus vector/opcode byte (defaulting to Z80-IVEC or daisy-chain)."
  (declare (type z80 cpu))
  (when (/= (z80-daisy-pending cpu) 0)
    (let ((pend (z80-daisy-pending cpu))
          (isr (z80-daisy-isr cpu)))
      (declare (type u8 pend isr))
      (dotimes (ch 8)
        (let ((bit (wrap 8 (ash 1 ch))))
          (when (/= (logand isr bit) 0)
            (return))
          (when (/= (logand pend bit) 0)
            (let ((vec (aref (z80-daisy-vec cpu) ch)))
              (setf (z80-daisy-pending cpu) (logandc2 pend bit)
                    (z80-daisy-isr cpu) (logior isr bit)
                    (z80-ivec cpu) vec)
              (z80-daisy-update-irq cpu)
              (return-from z80-irq-ack-hook vec)))))))
  (z80-ivec cpu))

(defun z80-reti-hook (cpu)
  "RETI (ED 4D) bus-snoop hook: clears highest-priority in-service daisy-chain device (IEO release)."
  (declare (type z80 cpu))
  (let ((isr (z80-daisy-isr cpu)))
    (declare (type u8 isr))
    (when (/= isr 0)
      (dotimes (ch 8)
        (let ((bit (wrap 8 (ash 1 ch))))
          (when (/= (logand isr bit) 0)
            (setf (z80-daisy-isr cpu) (logandc2 isr bit))
            (z80-daisy-update-irq cpu)
            (return))))))
  nil)

;;; ---- External Interrupt Line & 64 KiB I/O Port Helpers ---------------------

(defun z80-raise-irq (cpu vec)
  "Assert external level-triggered IRQ with data-bus vector/opcode VEC."
  (declare (type z80 cpu) (type u8 vec))
  (setf (z80-ivec cpu) vec (z80-irq cpu) 1)
  nil)

(defun z80-clear-irq (cpu)
  "Deassert external IRQ line."
  (declare (type z80 cpu))
  (setf (z80-irq cpu) 0)
  nil)

(defun z80-raise-nmi (cpu)
  "Assert edge-triggered NMI line (low-to-high transition triggers vector #x0066)."
  (declare (type z80 cpu))
  (setf (z80-nmi cpu) 1)
  nil)

(defun z80-clear-nmi (cpu)
  "Deassert NMI line."
  (declare (type z80 cpu))
  (setf (z80-nmi cpu) 0)
  nil)

(defun z80-port-read (cpu port)
  "Read from CPU's built-in 64 KiB I/O port array (for standalone system-mode testing)."
  (declare (type z80 cpu) (type u16 port))
  (aref (z80-io-ram cpu) port))

(defun z80-port-write (cpu port val)
  "Write to CPU's built-in 64 KiB I/O port array (for standalone system-mode testing)."
  (declare (type z80 cpu) (type u16 port) (type u8 val))
  (setf (aref (z80-io-ram cpu) port) val)
  nil)
