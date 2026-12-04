;;;; iopcnt.lisp - the IOP's six root counters at 1F801100h and 1F801480h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PS2TEK] "IOP Timers": the PS1's three 16-bit counters at 1F801100h +
;;;; 10h*N and three 32-bit ones at 1F801480h + 10h*(N-3), a COUNT, a MODE
;;;; and a TARGET each, on the interrupt lines 4, 5, 6, 14, 15 and 16
;;;; ([PS2SDK] timrman.c's table of timers). The clock: with MODE.8 ("use
;;;; external signal") timer 0 counts the pixel clock (13.5 MHz) and timers
;;;; 1 and 3 the hblanks; else the system clock (36.864 MHz), divided by 8
;;;; for timer 2 with MODE.9, and by 8, 16 or 256 for timers 4 and 5 with
;;;; MODE.13-14. An hblank is 858 pixel clocks (NTSC, the machine's mode;
;;;; [PS2SDK] timrman.h), so the pixel clock makes 375 counts in 1024 IOP
;;;; cycles and the hblank 375 in 878592.
;;;;
;;;; A counter reaching TARGET sets MODE.11 and, with MODE.3 (zero return),
;;;; restarts at 0 after it (TARGET + 1 counts a period, as the PS1's,
;;;; sys/ps1/rcnt.lisp and [PSXSPX] "Timers"); reaching its top (FFFFh,
;;;; FFFFFFFFh) sets MODE.12 and wraps. Either raises the counter's line
;;;; when its enable (MODE.4, MODE.5) and MODE.10 are set; then, without
;;;; MODE.6 (repeat), MODE.10 falls, and with MODE.6 and MODE.7 (LEVL) it
;;;; toggles, so the line comes every second time. Writing MODE sets the
;;;; count to 0 and MODE.10; reading it clears MODE.11-12; writing TARGET
;;;; without MODE.7 sets MODE.10; writing COUNT sets it.
;;;;
;;;; The counters are not stepped: each keeps the IOP cycle it was brought
;;;; up to, and a read, a write or its event (the cycle its count reaches
;;;; the value whose interrupt is enabled) adds the counts since then.
;;;; Not modelled: the gates (MODE.0-2), said once; the hblanks count at
;;;; their mean rate, not at the GS's hblank.

(in-package :sys.ps2)

(defconstant +icnt-never+ #xFFFFFFFFFFFFFFFF)

(declaim (type (simple-array (unsigned-byte 32) (6)) *icnt-count* *icnt-mode* *icnt-target*)
         (type (simple-array (unsigned-byte 64) (6)) *icnt-last* *icnt-frac* *icnt-event*)
         (type (unsigned-byte 64) *icnt-next*)
         (type (unsigned-byte 32) *icnt-gate-said*))
(defparameter *icnt-count* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *icnt-mode* (make-array 6 :element-type '(unsigned-byte 32) :initial-element #x400))
(defparameter *icnt-target* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *icnt-last* (make-array 6 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *icnt-frac* (make-array 6 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *icnt-event* (make-array 6 :element-type '(unsigned-byte 64) :initial-element +icnt-never+))
(defparameter *icnt-next* +icnt-never+)  ; the first counter's event
(defparameter *icnt-gate-said* 0)

(defun icnt-line (i)
  "counter I's interrupt line"
  (declare (type (unsigned-byte 32) i))
  (case i (0 4) (1 5) (2 6) (3 14) (4 15) (t 16)))

(defun icnt-addr (i)
  "counter I's COUNT register"
  (declare (type (unsigned-byte 32) i))
  (if (< i 3) (+ #x1F801100 (* 16 i)) (+ #x1F801480 (* 16 (- i 3)))))

(defun icnt-top (i)
  (declare (type (unsigned-byte 32) i))
  (if (< i 3) #xFFFF #xFFFFFFFF))

(defun icnt-ext-p (i)
  "counter I counts the pixel clock or the hblanks"
  (declare (type (unsigned-byte 32) i))
  (and (logbitp 8 (aref *icnt-mode* i)) (or (= i 0) (= i 1) (= i 3))))

(defun icnt-num (i)
  "the counts counter I makes in ICNT-DEN IOP cycles"
  (declare (type (unsigned-byte 32) i))
  (if (icnt-ext-p i) 375 1))

(defun icnt-den (i)
  (declare (type (unsigned-byte 32) i))
  (let ((m (aref *icnt-mode* i)))
    (cond ((icnt-ext-p i) (if (= i 0) 1024 878592))
          ((= i 2) (if (logbitp 9 m) 8 1))
          ((>= i 4) (case (ldb (byte 2 13) m) (0 1) (1 8) (2 16) (t 256)))
          (t 1))))

(defun icnt-irq (i)
  "counter I's interrupt condition happened"
  (declare (type (unsigned-byte 32) i))
  (let ((m (aref *icnt-mode* i)))
    (when (logbitp 10 m)
      (iop-intc-raise (icnt-line i)))
    (cond ((not (logbitp 6 m)) (setf (aref *icnt-mode* i) (logand (aref *icnt-mode* i) (lognot #x400))))
          ((logbitp 7 m) (setf (aref *icnt-mode* i) (logxor (aref *icnt-mode* i) #x400)))))
  nil)

(defun icnt-reach-target (i)
  "the next count at counter I's target past its count, on the count's line unwrapped"
  (declare (type (unsigned-byte 32) i))
  (let ((c (aref *icnt-count* i)) (tg (aref *icnt-target* i)))
    (cond ((< c tg) tg)
          ((and (logbitp 3 (aref *icnt-mode* i)) (= c tg)) (+ tg tg 1))  ; from 0 after the reset
          (t (+ tg (icnt-top i) 1)))))                                    ; after the wrap

(defun icnt-reach-top (i)
  "the next count at counter I's top past its count, or never: a zero-return count below its target never gets there"
  (declare (type (unsigned-byte 32) i))
  (let ((c (aref *icnt-count* i)) (tg (aref *icnt-target* i)) (top (icnt-top i)))
    (cond ((and (logbitp 3 (aref *icnt-mode* i)) (<= c tg) (< tg top)) +icnt-never+)
          ((< c top) top)
          (t (+ top top 1)))))

(defun icnt-advance (i n)
  "N counts of counter I"
  (declare (type (unsigned-byte 32) i) (type (unsigned-byte 64) n))
  (unless (= n 0)
    (let* ((m (aref *icnt-mode* i)) (c (aref *icnt-count* i)) (tg (aref *icnt-target* i)) (top (icnt-top i))
           (zret (logbitp 3 m)) (end (+ c n)) (rc (icnt-reach-target i)) (ro (icnt-reach-top i)))
      (declare (type (unsigned-byte 64) end rc ro))
      (when (>= end rc)
        (setf (aref *icnt-mode* i) (logior (aref *icnt-mode* i) #x800))
        (when (logbitp 4 m) (icnt-irq i)))
      (when (>= end ro)
        (setf (aref *icnt-mode* i) (logior (aref *icnt-mode* i) #x1000))
        (when (logbitp 5 m) (icnt-irq i)))
      (setf (aref *icnt-count* i)
            (cond ((and zret (<= c tg)) (mod end (+ tg 1)))
                  ((and zret (>= end rc)) (mod (- end top 1) (+ tg 1)))       ; wrapped, then from 0 to the target
                  (t (logand end top))))))
  nil)

(defun icnt-sync (i)
  "bring counter I up to the IOP's clock"
  (declare (type (unsigned-byte 32) i))
  (let* ((den (icnt-den i)) (f (+ (aref *icnt-frac* i) (* (- *iop-cycles* (aref *icnt-last* i)) (icnt-num i)))))
    (declare (type (unsigned-byte 64) f))
    (setf (aref *icnt-last* i) *iop-cycles* (aref *icnt-frac* i) (mod f den))
    (icnt-advance i (floor f den)))
  nil)

(defun icnt-next-update ()
  (let ((w +icnt-never+))
    (declare (type (unsigned-byte 64) w))
    (dotimes (i 6) (setq w (min w (aref *icnt-event* i))))
    (setq *icnt-next* w))
  nil)

(defun icnt-schedule (i)
  "counter I's event, from its state just brought up to the clock"
  (declare (type (unsigned-byte 32) i))
  (let* ((m (aref *icnt-mode* i)) (c (aref *icnt-count* i)) (ro (icnt-reach-top i))
         (to-cmp (if (logbitp 4 m) (- (icnt-reach-target i) c) +icnt-never+))
         (to-top (if (and (logbitp 5 m) (/= ro +icnt-never+)) (- ro c) +icnt-never+))
         (n (min to-cmp to-top)))
    (declare (type (unsigned-byte 64) ro to-cmp to-top n))
    (setf (aref *icnt-event* i)
          (if (or (= n +icnt-never+) (and (not (logbitp 6 m)) (not (logbitp 10 m))))
              +icnt-never+
              (+ *iop-cycles* (ceiling (- (* n (icnt-den i)) (aref *icnt-frac* i)) (icnt-num i))))))
  (icnt-next-update)
  nil)

(defun icnt-due ()
  "the counters whose event came: brought up to the clock, their lines raised"
  (dotimes (i 6)
    (when (<= (aref *icnt-event* i) *iop-cycles*)
      (icnt-sync i)
      (icnt-schedule i)))
  nil)

(defun icnt-index (p)
  "the counter of the register at physical P, or 6"
  (declare (type (unsigned-byte 32) p))
  (cond ((and (>= p #x1F801100) (< p #x1F801130)) (ash (- p #x1F801100) -4))
        ((and (>= p #x1F801480) (< p #x1F8014B0)) (+ 3 (ash (- p #x1F801480) -4)))
        (t 6)))

(defun icnt-read (i r)
  "counter I's register R (0 COUNT, 4 MODE, 8 TARGET)"
  (declare (type (unsigned-byte 32) i r))
  (icnt-sync i)
  (case r
    (0 (aref *icnt-count* i))
    (4 (let ((m (aref *icnt-mode* i)))
         (setf (aref *icnt-mode* i) (logand m (lognot #x1800)))
         m))
    (8 (aref *icnt-target* i))
    (t 0)))

(defun icnt-write (i r v)
  (declare (type (unsigned-byte 32) i r v))
  (icnt-sync i)
  (case r
    (0 (setf (aref *icnt-count* i) (logand v (icnt-top i))))
    (4 (when (and (logbitp 0 v) (not (logbitp i *icnt-gate-said*)))
         (setq *icnt-gate-said* (logior *icnt-gate-said* (ash 1 i)))
         (say 0 "iop: counter " (udec i) "'s gate (MODE " (hex v 4) ") is not modelled: it counts as if open (said once)"))
       (setf (aref *icnt-mode* i) (logior (logand v #x63FF) #x400)
             (aref *icnt-count* i) 0 (aref *icnt-frac* i) 0))
    (8 (setf (aref *icnt-target* i) (logand v (icnt-top i)))
       (unless (logbitp 7 (aref *icnt-mode* i))
         (setf (aref *icnt-mode* i) (logior (aref *icnt-mode* i) #x400)))))
  (icnt-schedule i)
  nil)

(defun icnt-reset ()
  (dotimes (i 6)
    (setf (aref *icnt-count* i) 0 (aref *icnt-mode* i) #x400 (aref *icnt-target* i) 0
          (aref *icnt-last* i) *iop-cycles* (aref *icnt-frac* i) 0 (aref *icnt-event* i) +icnt-never+))
  (setq *icnt-next* +icnt-never+ *icnt-gate-said* 0)
  nil)
