;;;; rcnt.lisp - the three root counters (timers) at 1F801100h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "Timers": three 16-bit counters with a COUNT, a MODE and a
;;;; TARGET (COMP) register each, 10h apart. Clock sources: timer 0 the
;;;; system clock or the GPU's dotclock, timer 1 the system clock or
;;;; hblanks, timer 2 the system clock or it divided by 8 ("0-1 or 2-3").
;;;; A counter reaching COMP sets MODE.11 (and restarts at 0 with ZRET,
;;;; "increments up to (including) the selected target value"), reaching
;;;; FFFFh sets MODE.12 and wraps; either raises IRQ4+n when enabled
;;;; (bits 4, 5), once or repeatedly (bit 6), as a pulse or toggling INTF
;;;; (bit 7: "IRQ4/5/6 are triggered only each 2nd time"). Writing MODE
;;;; resets the counter, sets INTF and rearms a one-shot IRQ; reading it
;;;; clears bits 11-12.
;;;;
;;;; The counters are not stepped: each keeps the cycle it was last brought
;;;; up to, and a read, a write or its event (scheduled for the cycle it
;;;; reaches the value whose IRQ is enabled) adds the ticks since then.
;;;; hblank-clocked counters move at the hblank events. Synchronisation
;;;; modes: timer 2's "0 or 3 = Stop counter at current value"; timer 1's
;;;; "1 = Reset counter to 0000h at Vblank(s)"; the other modes run free
;;;; (approximate). The dotclock is the GPU clock divided by the dots per
;;;; pixel of the horizontal resolution (10, 8, 5, 4, or 7 for 368).
;;;; Left out: the 2-cycle holds at 0 after a reset or write.

(in-package :sys.ps1)

(declaim (type (simple-array (unsigned-byte 32) (3)) *rc-count* *rc-mode* *rc-target* *rc-done*)
         (type (simple-array (unsigned-byte 64) (3)) *rc-last* *rc-frac*))
(defparameter *rc-count* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *rc-mode* (make-array 3 :element-type '(unsigned-byte 32) :initial-element #x400))
(defparameter *rc-target* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *rc-done* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *rc-last* (make-array 3 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *rc-frac* (make-array 3 :element-type '(unsigned-byte 64) :initial-element 0))

(defun rc-source (i)
  "0 the system clock, 1 the system clock / 8, 2 hblanks, 3 the dotclock"
  (declare (type u8 i))
  (let ((m (aref *rc-mode* i)))
    (case i
      (0 (if (logbitp 8 m) 3 0))
      (1 (if (logbitp 8 m) 2 0))
      (t (if (logbitp 9 m) 1 0)))))

(defun rc-dot-divider ()
  (let ((m (gpu-dmode *gpu*)))
    (if (logbitp 6 m) 7 (case (logand m 3) (0 10) (1 8) (2 5) (t 4)))))

(defun rc-paused-p (i)
  "timer 2 with synchronisation mode 0 or 3: stopped"
  (declare (type u8 i))
  (let ((m (aref *rc-mode* i)))
    (and (= i 2) (logbitp 0 m) (let ((s (bit-field m 1 2))) (or (= s 0) (= s 3))))))

(defun rc-irq (i)
  "timer I's IRQ condition happened"
  (declare (type u8 i))
  (let ((m (aref *rc-mode* i)))
    (unless (and (not (logbitp 6 m)) (= (aref *rc-done* i) 1))
      (setf (aref *rc-done* i) 1)
      (if (logbitp 7 m)
          ;; toggle mode: INTF inverts; the IRQ comes when it falls
          (progn
            (setf (aref *rc-mode* i) (logxor m #x400))
            (unless (logbitp 10 (aref *rc-mode* i))
              (irq-raise (+ +irq-timer0+ i))))
          (irq-raise (+ +irq-timer0+ i)))))
  nil)

(defun rc-advance (i n)
  "N ticks of timer I"
  (declare (type u8 i) (type u64 n))
  (when (or (= n 0) (rc-paused-p i)) (return-from rc-advance nil))
  (let* ((m (aref *rc-mode* i)) (c (aref *rc-count* i)) (tg (aref *rc-target* i))
         (zret (logbitp 3 m)) (end (+ c n)))
    (declare (type u64 end))
    (cond ((or (and (< c tg) (>= end tg)) (and zret (= tg 0)))
           ;; reaches COMP
           (setf (aref *rc-mode* i) (logior (aref *rc-mode* i) #x800))
           (when (logbitp 4 m) (rc-irq i))
           (when (and (= tg #xFFFF) (not zret))
             (setf (aref *rc-mode* i) (logior (aref *rc-mode* i) #x1000))
             (when (logbitp 5 m) (rc-irq i)))
           (setf (aref *rc-count* i)
                 (if zret (mod (- end tg 1) (+ tg 1)) (wrap 16 end))))
          ((>= end #xFFFF)
           (setf (aref *rc-mode* i) (logior (aref *rc-mode* i) #x1000))
           (when (logbitp 5 m) (rc-irq i))
           (setf (aref *rc-count* i) (wrap 16 end)))
          (t (setf (aref *rc-count* i) end))))
  nil)

(defun rc-sync (i)
  "bring timer I up to *NOW*"
  (declare (type u8 i))
  (let ((dt (- *now* (aref *rc-last* i))) (src (rc-source i)))
    (declare (type u64 dt))
    (setf (aref *rc-last* i) *now*)
    (case src
      (0 (rc-advance i dt))
      (1 (let ((f (+ (aref *rc-frac* i) dt)))
           (setf (aref *rc-frac* i) (logand f 7))
           (rc-advance i (ash f -3))))
      (3 (let* ((div (* 33868800 (rc-dot-divider)))
                (f (+ (aref *rc-frac* i) (* dt (gpu-hz)))))
           (setf (aref *rc-frac* i) (mod f div))
           (rc-advance i (floor f div))))
      (t nil)))
  nil)

(defun rc-schedule (i)
  "timer I's event: the cycle its counter reaches the value whose IRQ is enabled"
  (declare (type u8 i))
  (let* ((m (aref *rc-mode* i)) (c (aref *rc-count* i)) (tg (aref *rc-target* i)) (src (rc-source i))
         (ticks (cond ((and (logbitp 4 m) (< c tg)) (- tg c))
                      ((and (logbitp 4 m) (logbitp 3 m)) (+ tg 1))  ; from 0 after the reset
                      ((logbitp 5 m) (- #x10000 c))
                      ((logbitp 4 m) (+ (- #x10000 c) tg))
                      (t 0))))
    (declare (type u64 ticks))
    (if (or (= ticks 0) (= src 2) (rc-paused-p i)
            (and (not (logbitp 6 m)) (= (aref *rc-done* i) 1)))
        (sched-at (+ ev-timer i) ev-never)
        (sched-in (+ ev-timer i)
                  (case src
                    (0 ticks)
                    (1 (- (* ticks 8) (aref *rc-frac* i)))
                    (t (max 1 (ceiling (* ticks 33868800 (rc-dot-divider)) (gpu-hz))))))))
  nil)

(defun rcnt-event (i)
  (declare (type u8 i))
  (rc-sync i)
  (rc-schedule i))

(defun rcnt-hblank ()
  (when (= (rc-source 1) 2)
    (rc-advance 1 1))
  nil)

(defun rcnt-vblank ()
  ;; timer 1, synchronisation mode 1: "Reset counter to 0000h at Vblank(s)"
  (let ((m (aref *rc-mode* 1)))
    (when (and (logbitp 0 m) (= (bit-field m 1 2) 1))
      (rc-sync 1)
      (setf (aref *rc-count* 1) 0)
      (rc-schedule 1)))
  nil)

(defun rcnt-read (a)
  "the 32-bit register at A (1F801100h-1F80112Fh)"
  (declare (type u32 a))
  (let ((i (logand (ash a -4) 3)) (r (logand a 15)))
    (if (= i 3)
        0
        (progn
          (rc-sync i)
          (case r
            (0 (aref *rc-count* i))
            (4 (let ((m (aref *rc-mode* i)))
                 (setf (aref *rc-mode* i) (logand m #xE7FF))
                 m))
            (8 (aref *rc-target* i))
            (t 0))))))

(defun rcnt-write (a v)
  (declare (type u32 a v))
  (let ((i (logand (ash a -4) 3)) (r (logand a 15)))
    (unless (= i 3)
      (rc-sync i)
      (case r
        (0 (setf (aref *rc-count* i) (wrap 16 v)))
        (4 (setf (aref *rc-mode* i) (logior (logand v #x3FF) #x400)
                 (aref *rc-count* i) 0 (aref *rc-done* i) 0 (aref *rc-frac* i) 0))
        (8 (setf (aref *rc-target* i) (wrap 16 v))))
      (rc-schedule i)))
  nil)
