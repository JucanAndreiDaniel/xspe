;;;; i8259.lisp - an 8259A programmable interrupt controller: ICW1-ICW4, OCW1-OCW3, IRR, ISR, IMR, the priorities.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One chip, from [8259A] (the 8259A datasheet, 231468-003): its two
;;;; addresses (A0 0 and 1), the initialization sequence (ICW1, ICW2, ICW3
;;;; when cascaded, ICW4 when ICW1 asks for it) and the operation command
;;;; words after it (OCW1 the mask, OCW2 the end of interrupt and rotations,
;;;; OCW3 the register read and poll). A machine cascades two of them: the
;;;; master's IR2 is the slave's INT (I8259-PENDING >= 0), and the machine
;;;; acknowledges both (the PC's, src/sys/q35).
;;;;
;;;; An input is edge triggered (a rising edge sets its IRR bit, an
;;;; acknowledge clears it) or, with ICW1's LTIM or its bit in LEVEL-MASK
;;;; (the ELCR of a PC chipset, [ICH9] 13.1.15), level triggered (its IRR
;;;; bit is the line). Not described: the special fully nested mode, the
;;;; special mask mode, the 8080/8085 mode's call bytes (an x86 machine uses
;;;; ICW4's uPM) and buffered mode: each is said once when asked for.

(in-package :dev.irq.i8259)

(defconstant +rf-sfnm+ 0)
(defconstant +rf-smm+ 1)
(defconstant +rf-8080+ 2)

(defstruct (i8259 (:include dev) (:conc-name i8259-))
  (irr 0 :type u8)
  (isr 0 :type u8)
  (imr 0 :type u8)
  (lines 0 :type u8)          ; the inputs' levels
  (level-mask 0 :type u8)     ; inputs level triggered whatever ICW1 says (a chipset's ELCR)
  (base 0 :type u8)           ; ICW2: the vector of IR0
  (lowest 7 :type u8)         ; the input of the lowest priority (rotation)
  (icw 0 :type u8)            ; the initialization word expected next: 0 none, 2, 3, 4
  (icw1 0 :type u8)
  (icw4 0 :type u8)
  (read-isr 0 :type u8)       ; OCW3: a read at A0 0 gives ISR (1) or IRR (0)
  (poll 0 :type u8)           ; OCW3's poll: the next read at A0 0 is the poll word
  (rotate-aeoi 0 :type u8)
  (slave-p 0 :type u8))       ; 1: the machine's slave (for its log)

(defun i8259-reset (c)
  (declare (type i8259 c))
  (setf (i8259-irr c) 0 (i8259-isr c) 0 (i8259-imr c) 0 (i8259-lines c) 0 (i8259-base c) 0 (i8259-lowest c) 7
        (i8259-icw c) 0 (i8259-icw1 c) 0 (i8259-icw4 c) 0 (i8259-read-isr c) 0 (i8259-poll c) 0
        (i8259-rotate-aeoi c) 0)
  nil)

(defun level-p (c n)
  (declare (type i8259 c) (type u32 n))
  (or (logbitp 3 (i8259-icw1 c)) (logbitp n (i8259-level-mask c))))

(defun i8259-set-line (c n level)
  "input IRn's line at LEVEL (0, 1)"
  (declare (type i8259 c) (type u32 n level))
  (let ((bit (ash 1 n)))
    (declare (type u32 bit))
    (if (= level 1)
        (progn
          (when (or (level-p c n) (= (logand (i8259-lines c) bit) 0))
            (setf (i8259-irr c) (logior (i8259-irr c) bit)))
          (setf (i8259-lines c) (logior (i8259-lines c) bit)))
        (progn
          (when (level-p c n) (setf (i8259-irr c) (logand (i8259-irr c) (wrap 8 (lognot bit)))))
          (setf (i8259-lines c) (logand (i8259-lines c) (wrap 8 (lognot bit)))))))
  nil)

(defun highest (c bits)
  "the input of the highest priority among BITS, or 8 for none"
  (declare (type i8259 c) (type u32 bits))
  (let ((r 8))
    (declare (type u32 r))
    (dotimes (k 8)
      (let ((n (logand (+ (i8259-lowest c) 1 k) 7)))
        (when (and (= r 8) (logbitp n bits)) (setq r n))))
    r))

(defun prio (c n)
  "input N's place in the priority order: 0 the highest"
  (declare (type i8259 c) (type u32 n))
  (logand (- n (i8259-lowest c) 1) 7))

(defun i8259-pending (c)
  "the input whose request the chip would give the CPU now (INT high), or -1"
  (declare (type i8259 c))
  (let ((req (highest c (logand (i8259-irr c) (wrap 8 (lognot (i8259-imr c))))))
        (svc (highest c (i8259-isr c))))
    (declare (type u32 req svc))
    (cond ((or (= req 8) (/= (i8259-icw c) 0)) -1)
          ((or (= svc 8) (< (prio c req) (prio c svc))) req)
          (t -1))))

(defun i8259-ack (c n)
  "the CPU's acknowledge of input N (from I8259-PENDING) -> its vector; IRR cleared for an edge input, ISR set
   unless the end of interrupt is automatic"
  (declare (type i8259 c) (type u32 n))
  (let ((bit (ash 1 n)))
    (declare (type u32 bit))
    (unless (level-p c n) (setf (i8259-irr c) (logand (i8259-irr c) (wrap 8 (lognot bit)))))
    (if (logbitp 1 (i8259-icw4 c))
        (when (= (i8259-rotate-aeoi c) 1) (setf (i8259-lowest c) n))
        (setf (i8259-isr c) (logior (i8259-isr c) bit))))
  (logior (logand (i8259-base c) #xF8) n))

(defun eoi (c n rotate)
  (declare (type i8259 c) (type u32 n rotate))
  (when (< n 8)
    (setf (i8259-isr c) (logand (i8259-isr c) (wrap 8 (lognot (ash 1 n)))))
    (when (= rotate 1) (setf (i8259-lowest c) n)))
  nil)

;;; ---- the command words ----------------------------------------------------------------------------

(defun icw1 (c v)
  "ICW1: the sequence starts; the edge detection, IMR and ISR start over ([8259A], \"Initialization\")"
  (declare (type i8259 c) (type u8 v))
  (setf (i8259-icw1 c) v (i8259-icw c) 2 (i8259-imr c) 0 (i8259-isr c) 0 (i8259-irr c) 0 (i8259-lowest c) 7
        (i8259-read-isr c) 0 (i8259-poll c) 0 (i8259-lines c) 0)
  (unless (logbitp 0 v) (setf (i8259-icw4 c) 0))
  nil)

(defun ocw2 (c v)
  "the end of interrupt and the rotations: bits 7..5 the operation, 2..0 the input"
  (declare (type i8259 c) (type u8 v))
  (let ((op (ash v -5)) (l (logand v 7)))
    (declare (type u32 op l))
    (case op
      (1 (eoi c (highest c (i8259-isr c)) 0))
      (3 (eoi c l 0))
      (5 (eoi c (highest c (i8259-isr c)) 1))
      (7 (eoi c l 1))
      (4 (setf (i8259-rotate-aeoi c) 1))
      (0 (setf (i8259-rotate-aeoi c) 0))
      (6 (setf (i8259-lowest c) l))
      (otherwise nil)))
  nil)

(defun ocw3 (c v)
  "the register read, the poll, the special mask mode"
  (declare (type i8259 c) (type u8 v))
  (when (logbitp 1 v) (setf (i8259-read-isr c) (logand v 1)))
  (when (logbitp 2 v) (setf (i8259-poll c) 1))
  (when (logbitp 6 v) (dev-refuse c +rf-smm+ "i8259: the special mask mode (OCW3 " (hex v 2) ") is not described"))
  nil)

(defun i8259-poll-word (c)
  "bit 7 a request, bits 2:0 its input; the read acknowledges it ([8259A], \"The Poll Command\")"
  (declare (type i8259 c))
  (setf (i8259-poll c) 0)
  (let ((n (i8259-pending c)))
    (declare (type (signed-byte 32) n))
    (if (< n 0) 0 (progn (i8259-ack c n) (logior #x80 n)))))

;;; ---- the two addresses ----------------------------------------------------------------------------

(defdevice i8259 :size 2 :width 8 :state (i8259 c :declared t))
;; A0 0: a command word by the bits 4 and 3 of the value; a read gives the poll word once after OCW3 asked
(defdevreg i8259 command 0 :access :wo :keep 0
  :write ((cond ((logbitp 4 v) (icw1 c v))
                ((logbitp 3 v) (ocw3 c v))
                (t (ocw2 c v)))))
(defdevreg i8259 poll-at-0 0 :access :ro :when (= (i8259-poll c) 1) :read (i8259-poll-word c) :read-acts t)
(defdevreg i8259 isr 0 :access :ro :when (= (i8259-read-isr c) 1))
(defdevreg i8259 irr 0 :access :ro)
;; A0 1: the initialization words that are due, else OCW1, the mask
(defdevreg i8259 base 1 :access :wo :when (= (i8259-icw c) 2)
  :write ((setf (i8259-icw c) (cond ((not (logbitp 1 (i8259-icw1 c))) 3) ((logbitp 0 (i8259-icw1 c)) 4) (t 0)))))
(defdevreg i8259 icw3 1 :access :wo :keep 0 :when (= (i8259-icw c) 3)
  :write ((setf (i8259-icw c) (if (logbitp 0 (i8259-icw1 c)) 4 0))))
(defdevreg i8259 icw4 1 :access :wo :when (= (i8259-icw c) 4)
  :write ((setf (i8259-icw c) 0)
          (unless (logbitp 0 v) (dev-refuse c +rf-8080+ "i8259: the 8080/8085 mode (ICW4 " (hex v 2) ") is not described"))
          (when (logbitp 4 v) (dev-refuse c +rf-sfnm+ "i8259: the special fully nested mode (ICW4 " (hex v 2) ") is not described"))))
(defdevreg i8259 poll-at-1 1 :access :ro :when (= (i8259-poll c) 1) :read (i8259-poll-word c) :read-acts t)
(defdevreg i8259 imr 1)
(define-device-access i8259)
