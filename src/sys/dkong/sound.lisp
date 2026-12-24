;;;; sound.lisp - TKG4 Intel 8035 (MCS-48) sound MCU subsystem: ROM, BUS latch & 8-bit P1 DAC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.dkong)

(defun dk-sound-power-on ()
  (mcs48-reset *mcu* #x3F) ; Intel 8035 has 64 B internal RAM
  (setq *mcu-insns* 0 *mcu-accum* 0 *sound-latch* 0 *dac-out* #x80)
  nil)

(defun dk-sound-latch (val)
  "latch sound command from Z80 into i8255 Port A and assert 8035 /INT"
  (declare (type u8 val))
  (setq *sound-latch* val)
  (ppi-set-in 0 val)
  (setf (mcs48-irq *mcu*) (if (/= val 0) 1 0))
  nil)

(defun dk-sound-advance (z80-cycles)
  "catch up Intel 8035 MCU at 400 kHz machine cycles relative to 3.072 MHz Z80"
  (declare (type u32 z80-cycles))
  (when (> *srom-size* 0)
    (setq *mcu-accum* (+ *mcu-accum* (* (the u64 z80-cycles) +mcu-hz+)))
    (let ((cpu *mcu*))
      (declare (type mcs48 cpu))
      (loop while (>= *mcu-accum* +cpu-hz+) do
        (let ((c0 (mcs48-cycles cpu)))
          (declare (type u64 c0))
          (mcs48-step cpu)
          (setq *mcu-insns* (wrap 64 (+ *mcu-insns* 1)))
          (let ((dt (max 1 (the u32 (- (mcs48-cycles cpu) c0)))))
            (declare (type u32 dt))
            (let ((cost (* (the u64 dt) +cpu-hz+)))
              (declare (type u64 cost))
              (if (>= *mcu-accum* cost)
                  (setq *mcu-accum* (- *mcu-accum* cost))
                  (setq *mcu-accum* 0))))))))
  nil)

;;; ---- MCS-48 Harvard bus (src/isa/mcs48/bus.lisp): three spaces ----------------------------------

(defbusmap isa.mcs48::mcs48-rom (:bits 12 :sizes (8) :access :ro :open 0)
  (rom #x000 #x1000 :rom +srom+ :wraps *srom-size* :when (> *srom-size* 0)))

;; every external address is the sound command latch
(defbusmap isa.mcs48::mcs48-xram (:bits 8 :sizes (8) :open #xFF)
  (latch #x00 #x100 :value *sound-latch* :access :ro))

;; port 1 drives the 8-bit R-2R audio DAC
(defbusmap isa.mcs48::mcs48-io (:bits 8 :sizes (8) :open #xFF)
  (latch 0 1 :value *sound-latch* :access :ro)
  (dac   1 1 :value *dac-out*)
  (p2    2 1 :read (mcs48-p2 *mcu*)))
