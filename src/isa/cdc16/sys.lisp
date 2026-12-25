;;;; sys.lisp - CDC 1700 / Cyber 18 system mode: 16-level interrupt controller, A/Q I/O channels, Cyber 18 ports, and halt/status.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C1700RM] ch. 4 (16-level priority interrupt system, mask register M,
;;;;     vectors 0100 + 4*line, return word OVF<<15 | P) and ch. 5 (A/Q I/O channel,
;;;;     16 equipment stations in Q[15:12], Reply/Reject protocol).
;;;;   - [CY18HR] table 4-12 (SIO, SPS, DMI, EMS, ECC, page & bounds registers)
;;;;     *(unverified exact station-to-IRQ bit mapping and micro-sequence status bits)*.

(in-package :isa.cdc16)

;;; ---- 16-Level Priority Interrupt Controller ([C1700RM] ch. 4) --------------

(defun cdc16-raise-irq (cpu line)
  "Assert interrupt request LINE (0..15) into IRQ-PEND."
  (declare (type cdc16 cpu) (type (unsigned-byte 8) line))
  (setf (cdc16-irq-pend cpu) (logior (cdc16-irq-pend cpu) (wrap 16 (ash 1 (logand line 15)))))
  nil)

(defun cdc16-clear-irq (cpu line)
  "Deassert interrupt request LINE (0..15) in IRQ-PEND."
  (declare (type cdc16 cpu) (type (unsigned-byte 8) line))
  (setf (cdc16-irq-pend cpu)
        (logand (cdc16-irq-pend cpu) (logxor #xFFFF (wrap 16 (ash 1 (logand line 15))))))
  nil)

(defun cdc16-poll-irq (cpu)
  "Poll highest-priority pending enabled interrupt (IEN=1 and (IRQ-PEND & M) != 0).
On delivery: saves (OVF<<15 | P) at 0100 + 4*line, clears OVF/IEN/IENP, jumps to 0101 + 4*line.
Returns 1 if delivered, 0 otherwise."
  (declare (type cdc16 cpu))
  (when (= (cdc16-ien cpu) 0)
    (return-from cdc16-poll-irq (the (unsigned-byte 8) 0)))
  (let ((active (logand (cdc16-irq-pend cpu) (aref (cdc16-m cpu) 0))))
    (declare (type (unsigned-byte 32) active))
    (when (= active 0)
      (return-from cdc16-poll-irq (the (unsigned-byte 8) 0)))
    (let ((line 0))
      (declare (type (unsigned-byte 8) line))
      (dotimes (i 16)
        (when (/= (logand active (ash 1 i)) 0)
          (setq line i)
          (return)))
      (let ((vec (+ #x100 (* 4 line))))
        (declare (type (unsigned-byte 32) vec))
        (mem-write 16 (* 2 vec)
                   (wrap 16 (logior (ash (cdc16-ovf cpu) 15) (logand (cdc16-pc cpu) #x7FFF)))
                   :be)
        (cdc16-clear-irq cpu line)
        (setf (cdc16-ovf cpu) 0
              (cdc16-ien cpu) 0
              (cdc16-ienp cpu) 0
              (cdc16-pmode cpu) 0
              (cdc16-pc cpu) (wrap 15 (+ vec 1))
              (cdc16-npc cpu) (wrap 15 (+ vec 1)))
        (the (unsigned-byte 8) 1)))))

;;; ---- 16-Station A/Q I/O Channel Controller ([C1700RM] ch. 5) ---------------

(defun cdc16-dev-attach (cpu station present)
  "Mark A/Q I/O equipment STATION (0..15) as present (PRESENT=1) or absent (0)."
  (declare (type cdc16 cpu) (type (unsigned-byte 8) station present))
  (let ((st (logand station 15)))
    (setf (aref (cdc16-io-ready cpu) st)
          (if (/= present 0)
              (logior (aref (cdc16-io-ready cpu) st) +io-present+ +io-out-rdy+)
              0)))
  nil)

(defun cdc16-dev-put (cpu station word)
  "External device puts 16-bit WORD onto STATION (0..15) input register and asserts input-ready + IRQ."
  (declare (type cdc16 cpu) (type (unsigned-byte 8) station) (type (unsigned-byte 16) word))
  (let ((st (logand station 15)))
    (setf (aref (cdc16-io-data cpu) st) word
          (aref (cdc16-io-ready cpu) st) (logior (aref (cdc16-io-ready cpu) st) +io-present+ +io-in-rdy+))
    (cdc16-raise-irq cpu st))
  nil)

(defun cdc16-dev-get (cpu station)
  "External device reads last 16-bit output word from STATION (0..15) and sets output-ready."
  (declare (type cdc16 cpu) (type (unsigned-byte 8) station))
  (let* ((st (logand station 15))
         (w (aref (cdc16-io-data cpu) st)))
    (setf (aref (cdc16-io-ready cpu) st) (logior (aref (cdc16-io-ready cpu) st) +io-out-rdy+))
    (the (unsigned-byte 16) w)))

(defun cdc16-dev-set-status (cpu station status)
  "Set 16-bit status register of equipment STATION (0..15)."
  (declare (type cdc16 cpu) (type (unsigned-byte 8) station) (type (unsigned-byte 16) status))
  (setf (aref (cdc16-io-status cpu) (logand station 15)) status)
  nil)

(defun cdc16-sys-io-in (cpu q)
  "System-mode INP on A/Q channel: station = Q[15:12]. Returns 16-bit word or +io-reject+."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) q))
  (let* ((st (logand (ash q -12) 15))
         (rdy (aref (cdc16-io-ready cpu) st)))
    (declare (type (unsigned-byte 8) st rdy))
    (setf (aref (cdc16-io-func cpu) st) (wrap 16 q))
    (cond
      ((= (logand rdy +io-present+) 0) (the (unsigned-byte 32) +io-reject+))
      ;; Sub-function bit 11 set reads station status register directly *(unverified)*
      ((/= (logand q #x0800) 0) (the (unsigned-byte 32) (aref (cdc16-io-status cpu) st)))
      ((/= (logand rdy +io-in-rdy+) 0)
       (setf (aref (cdc16-io-ready cpu) st) (logand rdy (logxor #xFF +io-in-rdy+)))
       (the (unsigned-byte 32) (aref (cdc16-io-data cpu) st)))
      (t (the (unsigned-byte 32) +io-reject+)))))

(defun cdc16-sys-io-out (cpu q a)
  "System-mode OUT on A/Q channel: station = Q[15:12]. Returns 0 on Reply, +io-reject+ on Reject."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) q a))
  (let* ((st (logand (ash q -12) 15))
         (rdy (aref (cdc16-io-ready cpu) st)))
    (declare (type (unsigned-byte 8) st rdy))
    (setf (aref (cdc16-io-func cpu) st) (wrap 16 q))
    (if (= (logand rdy +io-present+) 0)
        (the (unsigned-byte 32) +io-reject+)
        (progn
          (setf (aref (cdc16-io-data cpu) st) (wrap 16 a)
                (aref (cdc16-io-ready cpu) st) (logand rdy (logxor #xFF +io-out-rdy+)))
          (the (unsigned-byte 32) 0)))))

;;; ---- Cyber 18 Privileged Port / Micro-Control Instructions ([CY18HR]) ------

(defun cdc16-sys-sio (cpu)
  "Cyber 18 SIO (Start I/O on port selected by Q[15:12], parameter in A)."
  (declare (type cdc16 cpu))
  (let ((q (aref (cdc16-r cpu) 1))
        (a (aref (cdc16-r cpu) 0)))
    (cdc16-sys-io-out cpu q a))
  nil)

(defun cdc16-sys-sps (cpu)
  "Cyber 18 SPS (Sense Port Status of port Q[15:12] into A)."
  (declare (type cdc16 cpu))
  (let ((st (logand (ash (aref (cdc16-r cpu) 1) -12) 15)))
    (setf (aref (cdc16-r cpu) 0) (aref (cdc16-io-status cpu) st)))
  nil)

(defun cdc16-sys-dmi (cpu)
  "Cyber 18 DMI (Disable Micro Interrupts)."
  (declare (type cdc16 cpu))
  (setf (cdc16-micro-ien cpu) 0)
  nil)

(defun cdc16-sys-ems (cpu)
  "Cyber 18 EMS (Enter Micro Sequence: latch A into micro-seq and update status)."
  (declare (type cdc16 cpu))
  (setf (cdc16-micro-seq cpu) (wrap 16 (aref (cdc16-r cpu) 0)))
  nil)

;;; ---- Halt/Status Snapshot & System Reset -----------------------------------

(defun cdc16-status-word (cpu)
  "Compose 16-bit processor Halt/Status word: bit0=stopped, bit1=ovf, bit2=pfault, bit3=ien, bits5:4=pmode, bit6=micro-ien."
  (declare (type cdc16 cpu))
  (let ((s (logior (if (/= (cdc16-stop cpu) +stop-run+) 1 0)
                   (ash (logand (cdc16-ovf cpu) 1) 1)
                   (ash (logand (cdc16-pfault cpu) 1) 2)
                   (ash (logand (cdc16-ien cpu) 1) 3)
                   (ash (logand (cdc16-pmode cpu) 3) 4)
                   (ash (logand (cdc16-micro-ien cpu) 1) 6))))
    (setf (cdc16-status cpu) s)
    (the (unsigned-byte 16) s)))

(defun cdc16-reset-sys (cpu p)
  "Reset CDC 1700 / Cyber 18 CPU into full system mode at 15-bit word address P."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) p))
  (setf (aref (cdc16-r cpu) 0) 0
        (aref (cdc16-r cpu) 1) 0
        (aref (cdc16-m cpu) 0) 0
        (cdc16-lub cpu) 0
        (cdc16-llb cpu) 0
        (cdc16-pmode cpu) 0
        (cdc16-pc cpu) (wrap 15 p)
        (cdc16-npc cpu) (wrap 15 p)
        (cdc16-ovf cpu) 0
        (cdc16-ien cpu) 0
        (cdc16-ienp cpu) 0
        (cdc16-pfault cpu) 0
        (cdc16-stop cpu) +stop-run+
        (cdc16-exc cpu) 0
        (cdc16-refused cpu) 0
        (cdc16-sys-mode cpu) 1
        (cdc16-irq-pend cpu) 0
        (cdc16-prot-irq cpu) 1
        (cdc16-status cpu) 0
        (cdc16-ecc-stat cpu) 0
        (cdc16-micro-ien cpu) 1
        (cdc16-micro-seq cpu) 0)
  (dotimes (i 4) (setf (aref (cdc16-x cpu) i) 0))
  (dotimes (i 64) (setf (aref (cdc16-page cpu) i) 0))
  (dotimes (i +cdc16-max-stations+)
    (setf (aref (cdc16-io-data cpu) i) 0
          (aref (cdc16-io-status cpu) i) 0
          (aref (cdc16-io-ready cpu) i) 0
          (aref (cdc16-io-func cpu) i) 0))
  nil)
