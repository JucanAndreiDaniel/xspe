;;;; exc.lisp - AVR interrupt vector table, priority/pending delivery, SEI delay and MCU reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AVRISAM] & ATmega/XMEGA datasheets:
;;;;   - Interrupt vectors 1..63 are prioritised by lowest vector number first
;;;;     (vector 0 is Reset).
;;;;   - Vector word address = base + vector * vec-stride, where base is
;;;;     boot-base when MCUCR.IVSEL=1 and 0 otherwise, and vec-stride is 2
;;;;     words (4 bytes, JMP table) on >8 KiB flash devices or 1 word (RJMP).
;;;;   - Interrupts are delivered before instruction fetch iff SREG.I = 1,
;;;;     sei-delay = 0 (enforcing the 1-instruction delay after SEI/BSET 7,
;;;;     OUT SREG 0->1, and RETI), and irq-pending != 0.
;;;;   - Delivery wakes CPU from SLEEP, clears SREG.I, clears the vector's
;;;;     pending bit, pushes current PC onto the stack, and jumps to the vector.

(in-package :isa.avr)

(defun avr-raise-irq (cpu vec)
  "Assert pending interrupt vector VEC (1..63)."
  (declare (type avr cpu) (type (unsigned-byte 8) vec))
  (when (and (>= vec 1) (<= vec 63))
    (setf (avr-irq-pending cpu) (logior (avr-irq-pending cpu) (wrap 64 (ash 1 vec)))))
  0)

(defun avr-clear-irq (cpu vec)
  "Clear pending interrupt vector VEC (1..63)."
  (declare (type avr cpu) (type (unsigned-byte 8) vec))
  (when (and (>= vec 1) (<= vec 63))
    (setf (avr-irq-pending cpu) (logandc2 (avr-irq-pending cpu) (wrap 64 (ash 1 vec)))))
  0)

(defun avr-highest-pending-irq (cpu)
  "Return the lowest-numbered (highest-priority) pending interrupt vector 1..63, or 0 if none."
  (declare (type avr cpu))
  (let ((mask (logandc2 (avr-irq-pending cpu) 1))
        (found 0))
    (declare (type (unsigned-byte 64) mask) (type (unsigned-byte 8) found))
    (when (/= mask 0)
      (let ((i 1))
        (declare (type (unsigned-byte 8) i))
        (loop while (and (<= i 63) (= found 0))
              do (when (/= (logand mask (wrap 64 (ash 1 i))) 0)
                   (setq found i))
                 (setq i (+ i 1)))))
    found))

(defun avr-irq-vector-addr (cpu vec)
  "Compute flash word address of interrupt vector VEC, honouring MCUCR.IVSEL and vec-stride."
  (declare (type avr cpu) (type (unsigned-byte 8) vec))
  (let ((base (if (/= (logand (avr-mcucr cpu) +mcucr-ivsel+) 0)
                  (avr-boot-base cpu)
                  0)))
    (declare (type (unsigned-byte 32) base))
    (wrap 22 (+ base (* vec (avr-vec-stride cpu))))))

(defun avr-irq-deliverable-p (cpu)
  "Return 1 if a pending interrupt can be serviced before the next instruction, else 0."
  (declare (type avr cpu))
  (if (and (= (avr-sei-delay cpu) 0)
           (= (bit-at (avr-sreg cpu) 7) 1)
           (/= (logandc2 (avr-irq-pending cpu) 1) 0))
      1
      0))

(defun avr-deliver-irq (cpu)
  "Service the highest-priority pending AVR interrupt -> vector number (or 0 if none)."
  (declare (type avr cpu))
  (let ((vec (avr-highest-pending-irq cpu)))
    (declare (type (unsigned-byte 8) vec))
    (when (/= vec 0)
      (let ((target (avr-irq-vector-addr cpu vec)))
        (declare (type (unsigned-byte 32) target))
        (setf (avr-sleeping cpu) 0
              (avr-irq-pending cpu) (logandc2 (avr-irq-pending cpu) (wrap 64 (ash 1 vec)))
              (avr-sreg cpu) (logandc2 (avr-sreg cpu) #x80))
        (avr-push-pc cpu (avr-pc cpu))
        (setf (avr-pc cpu) target
              (avr-npc cpu) target)))
    vec))

(defun avr-reset (cpu pc sp)
  "Architectural AVR MCU reset: clear registers, SREG, I/O, pending IRQs and set PC/SP."
  (declare (type avr cpu) (type (unsigned-byte 32) pc) (type (unsigned-byte 16) sp))
  (dotimes (i 32) (setf (aref (avr-r cpu) i) 0))
  (dotimes (i 64) (setf (aref (avr-io cpu) i) 0))
  (dotimes (i 416) (setf (aref (avr-io-ext cpu) i) 0))
  (dotimes (i 256) (setf (aref (avr-spm-buf cpu) i) #xFF))
  (setf (avr-sreg cpu) 0
        (avr-sp cpu) sp
        (avr-rampd cpu) 0 (avr-rampx cpu) 0 (avr-rampy cpu) 0
        (avr-rampz cpu) 0 (avr-eind cpu) 0
        (avr-mcucr cpu) 0 (avr-ivce-cnt cpu) 0
        (avr-smcr cpu) 0 (avr-spmcsr cpu) 0
        (avr-eear cpu) 0 (avr-eedr cpu) 0 (avr-eecr cpu) 0 (avr-eempe-cnt cpu) 0
        (avr-irq-pending cpu) 0
        (avr-sei-delay cpu) 0
        (avr-sleeping cpu) 0
        (avr-pc cpu) pc
        (avr-npc cpu) pc
        (avr-exc cpu) 0
        (avr-wdr-count cpu) 0)
  0)

(defun avr-sys-start (cpu pc sp boot-base vec-stride)
  "Reset AVR into MCU system mode with stack pointer SP, bootloader base and vector stride."
  (declare (type avr cpu)
           (type (unsigned-byte 32) pc boot-base)
           (type (unsigned-byte 16) sp)
           (type (unsigned-byte 8) vec-stride))
  (avr-reset cpu pc sp)
  (setf (avr-boot-base cpu) boot-base
        (avr-vec-stride cpu) vec-stride
        (avr-sys-mode cpu) 1)
  0)
