;;;; sys.lisp - MC6809/HD6309 interrupt/trap delivery, MD native/FIRQ modes, DIVD/DIVQ and HD6309 registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Motorola MC6809 Datasheet & Hitachi HD6309 Technical Reference Manual:
;;;;   - Vectors (#xFFF0..#xFFFE):
;;;;       #xFFFE RESET, #xFFFC NMI, #xFFFA SWI, #xFFF8 IRQ, #xFFF6 FIRQ,
;;;;       #xFFF4 SWI2, #xFFF2 SWI3, #xFFF0 HD6309 TRAP (illegal op / DIV0).
;;;;   - Stack frames:
;;;;       MC6809 full (E=1, 12 bytes):  PC, U, Y, X, DP, B, A, CC
;;;;       HD6309 native (E=1, MD.NM=1, 14 bytes): PC, U, Y, X, DP, F, E, B, A, CC
;;;;       Fast FIRQ (E=0, MD.FM=0, 3 bytes): PC, CC
;;;;   - HD6309 MD register: NM (bit 0) selects native 14-byte stack frame; FM (bit 1) makes FIRQ push
;;;;     the full frame (E=1); IL (bit 6) and DZ (bit 7) latch #xFFF0 trap causes (read/cleared by BITMD).

(in-package :isa.m6809)

;;; ---- HD6309 16-bit W (E:F) and 32-bit Q (D:W) Accessors --------------------

(defun m6809-w (cpu)
  "Read HD6309 16-bit accumulator W = (E << 8) | F."
  (declare (type m6809 cpu))
  (logior (ash (m6809-e cpu) 8) (m6809-f cpu)))

(defun m6809-set-w (cpu val)
  "Write HD6309 16-bit accumulator W = (E << 8) | F."
  (declare (type m6809 cpu) (type u16 val))
  (setf (m6809-e cpu) (bit-field val 8 8)
        (m6809-f cpu) (bit-field val 0 8))
  val)

(defun m6809-q (cpu)
  "Read HD6309 32-bit accumulator Q = (D << 16) | W."
  (declare (type m6809 cpu))
  (logior (ash (m6809-d cpu) 16) (m6809-w cpu)))

(defun m6809-set-q (cpu val)
  "Write HD6309 32-bit accumulator Q = (D << 16) | W."
  (declare (type m6809 cpu) (type u32 val))
  (m6809-set-d cpu (bit-field val 16 16))
  (m6809-set-w cpu (bit-field val 0 16))
  val)

;;; ---- Interrupt & Trap Stack Frame Helpers ----------------------------------

(defsemantics m6809 m6809-push-entire ()
  "Set E flag and push entire register state onto S (12 bytes in MC6809 mode, 14 bytes with E/F in HD6309 MD.NM=1)."
  (set-reg cc (logior (reg cc) +cc-e+))
  (m6809-pushs16 cpu (m6809-pc cpu))
  (m6809-pushs16 cpu (reg u))
  (m6809-pushs16 cpu (reg y))
  (m6809-pushs16 cpu (reg x))
  (m6809-pushs8  cpu (reg dp))
  (when (/= (logand (m6809-md cpu) +md-nm+) 0)
    (m6809-pushs8 cpu (reg f))
    (m6809-pushs8 cpu (reg e)))
  (m6809-pushs8  cpu (reg b))
  (m6809-pushs8  cpu (reg a))
  (m6809-pushs8  cpu (reg cc))
  nil)

(defun m6809-take-nmi (cpu)
  (declare (type m6809 cpu))
  (if (= (m6809-cwai cpu) 1)
      (setf (m6809-cwai cpu) 0)
      (m6809-push-entire cpu))
  (setf (m6809-sync cpu) 0
        (m6809-cc cpu) (logior (m6809-cc cpu) +cc-i+ +cc-f+)
        (m6809-pc cpu) (m6809-rd16 +vec-nmi+))
  (m6809-add-cycles cpu 19)
  nil)

(defun m6809-take-firq (cpu)
  "Take FIRQ (#xFFF6): fast frame (E=0, PC+CC) when MD.FM=0, or entire frame (E=1) when HD6309 MD.FM=1."
  (declare (type m6809 cpu))
  (cond
    ((= (m6809-cwai cpu) 1)
     (setf (m6809-cwai cpu) 0))
    ((/= (logand (m6809-md cpu) +md-fm+) 0)
     (m6809-push-entire cpu))
    (t
     (setf (m6809-cc cpu) (logand (m6809-cc cpu) (logxor #xFF +cc-e+)))
     (m6809-pushs16 cpu (m6809-pc cpu))
     (m6809-pushs8  cpu (m6809-cc cpu))))
  (setf (m6809-sync cpu) 0
        (m6809-cc cpu) (logior (m6809-cc cpu) +cc-i+ +cc-f+)
        (m6809-pc cpu) (m6809-rd16 +vec-firq+))
  (m6809-add-cycles cpu (if (/= (logand (m6809-md cpu) +md-fm+) 0) 19 10))
  nil)

(defun m6809-take-irq (cpu)
  (declare (type m6809 cpu))
  (if (= (m6809-cwai cpu) 1)
      (setf (m6809-cwai cpu) 0)
      (m6809-push-entire cpu))
  (setf (m6809-sync cpu) 0
        (m6809-cc cpu) (logior (m6809-cc cpu) +cc-i+)
        (m6809-pc cpu) (m6809-rd16 +vec-irq+))
  (m6809-add-cycles cpu 19)
  nil)

(defun m6809-take-trap (cpu md-bit)
  "Take HD6309 TRAP (#xFFF0): latch MD-BIT (+md-il+ or +md-dz+), push full frame, mask I/F, jump to #xFFF0."
  (declare (type m6809 cpu) (type u8 md-bit))
  (setf (m6809-md cpu) (logior (m6809-md cpu) md-bit)
        (m6809-cwai cpu) 0
        (m6809-sync cpu) 0)
  (m6809-push-entire cpu)
  (setf (m6809-cc cpu) (logior (m6809-cc cpu) +cc-i+ +cc-f+)
        (m6809-pc cpu) (m6809-rd16 +vec-trap+))
  (m6809-add-cycles cpu 19)
  nil)

(defun m6809-check-irqs (cpu)
  "Service pending NMI/FIRQ/IRQ; returns 1 if an interrupt was taken or CPU stays halted."
  (declare (type m6809 cpu))
  (let* ((nmi-now (m6809-nmi cpu))
         (nmi-edge (if (and (/= nmi-now 0) (= (m6809-nmilast cpu) 0) (= (m6809-nmi-armed cpu) 1)) 1 0))
         (any-int (if (or (= nmi-edge 1) (/= (m6809-firq cpu) 0) (/= (m6809-irq cpu) 0)) 1 0)))
    (declare (type u8 nmi-now nmi-edge any-int))
    (setf (m6809-nmilast cpu) nmi-now)
    (when (and (= (m6809-sync cpu) 1) (= any-int 1))
      (setf (m6809-sync cpu) 0))
    (cond
      ((= nmi-edge 1)
       (m6809-take-nmi cpu)
       1)
      ((and (/= (m6809-firq cpu) 0) (= (logand (m6809-cc cpu) +cc-f+) 0))
       (m6809-take-firq cpu)
       1)
      ((and (/= (m6809-irq cpu) 0) (= (logand (m6809-cc cpu) +cc-i+) 0))
       (m6809-take-irq cpu)
       1)
      ((or (= (m6809-cwai cpu) 1) (= (m6809-sync cpu) 1))
       (m6809-add-cycles cpu 2)
       1)
      (t 0))))

;;; ---- HD6309 Signed Division with DIV0 Trap (#xFFF0) ------------------------

(defun m6809-divd (cpu divisor)
  "HD6309 DIVD: signed 16-bit D / 8-bit DIVISOR -> B = quotient, A = remainder; traps to #xFFF0 on 0."
  (declare (type m6809 cpu) (type u8 divisor))
  (when (= divisor 0)
    (m6809-take-trap cpu +md-dz+)
    (return-from m6809-divd nil))
  (let* ((num (sext 16 (m6809-d cpu)))
         (den (sext 8 divisor))
         (q (truncate num den))
         (r (- num (* q den))))
    (declare (type s32 num den q r))
    (cond
      ((or (< q -256) (> q 255))
       ;; Unrecoverable signed overflow: set V, leave D unchanged
       (setf (m6809-cc cpu) (logior (m6809-cc cpu) +cc-v+)))
      (t
       (let ((qb (wrap 8 q))
             (rb (wrap 8 r))
             (ov (if (or (< q -128) (> q 127)) +cc-v+ 0)))
         (declare (type u8 qb rb ov))
         (setf (m6809-b cpu) qb
               (m6809-a cpu) rb
               (m6809-cc cpu)
               (logior (logandc2 (m6809-cc cpu) (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+))
                       (if (/= (logand qb #x80) 0) +cc-n+ 0)
                       (if (= qb 0) +cc-z+ 0)
                       ov
                       (logand qb 1)))))))
  nil)

(defun m6809-divq (cpu divisor)
  "HD6309 DIVQ: signed 32-bit Q / 16-bit DIVISOR -> W = quotient, D = remainder; traps to #xFFF0 on 0."
  (declare (type m6809 cpu) (type u16 divisor))
  (when (= divisor 0)
    (m6809-take-trap cpu +md-dz+)
    (return-from m6809-divq nil))
  (let* ((num (sext 32 (m6809-q cpu)))
         (den (sext 16 divisor))
         (q (truncate num den))
         (r (- num (* q den))))
    (declare (type s64 num den q r))
    (cond
      ((or (< q -65536) (> q 65535))
       (setf (m6809-cc cpu) (logior (m6809-cc cpu) +cc-v+)))
      (t
       (let ((qw (wrap 16 q))
             (rw (wrap 16 r))
             (ov (if (or (< q -32768) (> q 32767)) +cc-v+ 0)))
         (declare (type u16 qw rw) (type u8 ov))
         (m6809-set-w cpu qw)
         (m6809-set-d cpu rw)
         (setf (m6809-cc cpu)
               (logior (logandc2 (m6809-cc cpu) (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+))
                       (if (/= (logand qw #x8000) 0) +cc-n+ 0)
                       (if (= qw 0) +cc-z+ 0)
                       ov
                       (logand qw 1)))))))
  nil)

;;; ---- External Interrupt Line Helpers ---------------------------------------

(defun m6809-raise-irq (cpu)  (declare (type m6809 cpu)) (setf (m6809-irq cpu) 1) nil)
(defun m6809-clear-irq (cpu)  (declare (type m6809 cpu)) (setf (m6809-irq cpu) 0) nil)
(defun m6809-raise-firq (cpu) (declare (type m6809 cpu)) (setf (m6809-firq cpu) 1) nil)
(defun m6809-clear-firq (cpu) (declare (type m6809 cpu)) (setf (m6809-firq cpu) 0) nil)
(defun m6809-raise-nmi (cpu)  (declare (type m6809 cpu)) (setf (m6809-nmi cpu) 1) nil)
(defun m6809-clear-nmi (cpu)  (declare (type m6809 cpu)) (setf (m6809-nmi cpu) 0) nil)
