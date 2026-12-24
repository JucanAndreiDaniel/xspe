;;;; uart.lisp - a 16550 UART: the divisor latch, IER, IIR and FCR, LCR, MCR with loopback, LSR, MSR, the scratch register.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PC16550D] (National Semiconductor's PC16550D datasheet): eight
;;;; registers at offsets 0-7, the divisor latch at 0 and 1 while LCR's
;;;; DLAB (bit 7) is set. A byte written to THR is sent at once: the machine
;;;; takes it (UART-TAKE-SENT) and writes it to its console, and THR and the
;;;; shift register are empty again (LSR's THRE and TEMT always set). The
;;;; received data comes from the machine (UART-RECEIVE) into a FIFO of 16.
;;;;
;;;; The interrupt (UART-LINE: its INTR, with MCR's OUT2 gating it as a PC
;;;; does) has IIR's priorities: receiver line status (not raised: no error
;;;; is modelled), received data available, THR empty (cleared by an IIR
;;;; read that reports it, or a THR write), modem status. Loopback (MCR bit 4)
;;;; sends THR back to the receiver and MCR's outputs to MSR's inputs.

(in-package :dev.io.uart)

(defstruct (uart (:include dev) (:conc-name uart-))
  (ier 0 :type u8) (lcr 0 :type u8) (mcr 0 :type u8) (scr 0 :type u8) (fcr 0 :type u8)
  (dll 0 :type u8) (dlm 0 :type u8)
  (thri 0 :type u8)           ; 1: the THR-empty interrupt is pending
  (sent 0 :type u32)          ; the byte sent + 256, 0 for none (the machine takes it)
  (rx (make-array 16 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16)))
  (rxn 0 :type u32) (rxh 0 :type u32)
  (chars 0 :type u64))        ; bytes sent

(defun uart-receive (u b)
  "byte B arrives on the receive line -> 1, or 0 when the FIFO is full (the byte is lost: an overrun)"
  (declare (type uart u) (type u32 b))
  (if (>= (uart-rxn u) 16)
      0
      (progn (setf (aref (uart-rx u) (logand (+ (uart-rxh u) (uart-rxn u)) 15)) (wrap 8 b)
                   (uart-rxn u) (+ (uart-rxn u) 1))
             1)))

(defun uart-take-sent (u)
  "the byte last sent -> it + 256, or 0 when none is waiting"
  (declare (type uart u))
  (prog1 (uart-sent u) (setf (uart-sent u) 0)))

(defun iir (u)
  "IIR's interrupt identification: 1 none, 4 received data, 2 THR empty, 0 modem status"
  (declare (type uart u))
  (cond ((and (logbitp 0 (uart-ier u)) (> (uart-rxn u) 0)) 4)
        ((and (logbitp 1 (uart-ier u)) (= (uart-thri u) 1)) 2)
        (t 1)))

(defun uart-line (u)
  "INTR as the PC's board gates it by OUT2 (MCR bit 3)"
  (declare (type uart u))
  (if (and (/= (iir u) 1) (logbitp 3 (uart-mcr u))) 1 0))

(defun msr (u)
  "MSR: in loopback the outputs DTR, RTS, OUT1, OUT2 as DSR, CTS, RI, DCD; else CTS, DSR and DCD set"
  (declare (type uart u))
  (if (logbitp 4 (uart-mcr u))
      (let ((m (uart-mcr u)))
        (declare (type u32 m))
        (logior (ash (logand m 1) 5) (ash (logand m 2) 3) (ash (logand m 4) 4) (ash (logand m 8) 4)))
      #xB0))

;;; ---- the registers --------------------------------------------------------------------------------

(defun uart-rx-take (u)
  "the oldest byte of the receive FIFO, or 0 when it is empty"
  (declare (type uart u))
  (if (= (uart-rxn u) 0)
      0
      (prog1 (aref (uart-rx u) (uart-rxh u))
        (setf (uart-rxh u) (logand (+ (uart-rxh u) 1) 15) (uart-rxn u) (- (uart-rxn u) 1)))))

(defun uart-iir-take (u)
  "IIR as a read gives it: one that reports THR empty clears that interrupt"
  (declare (type uart u))
  (let ((id (iir u)))
    (declare (type u32 id))
    (when (= id 2) (setf (uart-thri u) 0))
    (logior id (if (logbitp 0 (uart-fcr u)) #xC0 0))))

(defun uart-send (u b)
  "B written to THR: sent, or looped back to the receiver"
  (declare (type uart u) (type u8 b))
  (if (logbitp 4 (uart-mcr u))
      (uart-receive u b)
      (setf (uart-sent u) (+ b 256) (uart-chars u) (+ (uart-chars u) 1)))
  (setf (uart-thri u) 1)
  nil)

(defdevice uart :size 8 :width 8 :state (uart u :declared t))
;; 0 and 1: the divisor latch while DLAB is set
(defdevreg uart dll 0 :reset 12 :when (logbitp 7 (uart-lcr u)))
(defdevreg uart rbr 0 :access :ro :read (uart-rx-take u) :read-acts t)
(defdevreg uart thr 0 :access :wo :keep 0 :write ((uart-send u v)))
(defdevreg uart dlm 1 :reset 0 :when (logbitp 7 (uart-lcr u)))
;; enabling the THR-empty interrupt with THR empty raises it ([PC16550D], IER)
(defdevreg uart ier 1 :reset 0 :keep #x0F
  :write ((when (and (logbitp 1 v) (not (logbitp 1 old))) (setf (uart-thri u) 1))))
(defdevreg uart iir 2 :access :ro :read (uart-iir-take u) :read-acts t)
(defdevreg uart fcr 2 :access :wo :reset 0
  :write ((when (logbitp 1 v) (setf (uart-rxn u) 0 (uart-rxh u) 0))))
(defdevreg uart lcr 3 :reset 0)
(defdevreg uart mcr 4 :reset 0 :keep #x1F)
(defdevreg uart lsr 5 :access :ro :read (logior #x60 (if (> (uart-rxn u) 0) 1 0)))
(defdevreg uart msr 6 :access :ro :read (msr u))
(defdevreg uart scr 7 :reset 0)
(define-device-access uart)

(defun uart-reset (u)
  (declare (type uart u))
  (uart-registers-reset u)
  (setf (uart-thri u) 0 (uart-sent u) 0 (uart-rxn u) 0 (uart-rxh u) 0)
  nil)
