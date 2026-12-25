;;;; sem.lisp - the UNIVAC I's instructions: the 43 of the central computer and the input and output.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An instruction is 6 characters ([U1-M54] PDF p9): the operation, a
;;;; second digit (part of the operation, or n: a tape, a shift count, a
;;;; breakpoint), a character that the machine ignores, and the address m
;;;; in three digits. The decoder's word is the 6 codes, the first in the
;;;; high bits: "op:6 n:6 ------ m:18".
;;;;
;;;; The table is written by hand, from [U1-M54] PDF p60 to 63 and p70 to
;;;; 73, with [U1-M59]'s rules (printed p106 to 120): no source gives it as
;;;; a table that a program can read (README.md). One definsn for each first
;;;; character: where the second digit selects the operation (0nm, 1nm,
;;;; 3nm, 4nm, 5nm), the body reads n.
;;;;
;;;; Refused, with a stop that names the reason:
;;;;   - The Uniservo instructions (1n 2n 3n 4n 5n 6n 7n 8n with n not 0):
;;;;     :tape. No tape unit is described.
;;;;   - 10m, the type-in: :console. No keyboard is described.

(in-package :isa.univac1)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun u1-enc (ch)
    "the encoding string of the instructions whose first character is CH"
    (format nil "~6,'0B n:6 ------ m:18" (u1-code ch))))

;; (defu1 name ch doc body...): the instruction NAME, first character CH
(defmacro defu1 (name ch doc &body body)
  `(definsn univac1 ,name ,(u1-enc ch) (:asm ,(string ch)) (:doc ,doc)
     ,@body))

;;; ---- the bodies' words -------------------------------------------------------------------

(defmacro with-addr ((a) &body body)
  "BODY with A the address m; a character of m that is no digit stops the machine (the tank selector)"
  `(let ((,a (u1-addr m)))
     (declare (type (signed-byte 32) ,a))
     (if (< ,a 0)
         (raise :tank :address insn)
         (progn ,@body))))

(defun u1-overflow (cpu n insn)
  "an overflow ([U1-M54] PDF p63): the special cycle after this pair, or a stop when n is \"-\" or sw-ovf-stop=1"
  (declare (type univac cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 64) insn))
  (with-isa (univac1)
    (if (or (= n +cminus+) (and (/= (univac-sys-mode cpu) 0) (/= (univac-sw-ovf-stop cpu) 0)))
        (raise :overflow-stop :address insn)
        (set-reg ovf 1)))
  nil)

(defun u1-add-to-ra (cpu n insn)
  "(rA) + (rX) -> rA, with the overflow and the adder-alphabetic error"
  (declare (type univac cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 64) insn))
  (let ((r (u1-add (univac-ra cpu) (univac-ra cpu) (univac-rx cpu))))
    (declare (type (unsigned-byte 8) r))
    (cond ((= r 2) (with-isa (univac1) (raise :alpha :address insn)))
          ((= r 1) (u1-overflow cpu n insn))))
  nil)

(defun u1-cr-target (cpu)
  "CR's digits 10 to 12, the address of a transfer ([U1-M54] PDF p13), or -1"
  (declare (type univac cpu))
  (let ((cr (univac-cr cpu)))
    (u1-addr (+ (* 4096 (aref cr 9)) (* 64 (aref cr 10)) (aref cr 11)))))

(defun u1-transfer (cpu insn)
  (declare (type univac cpu) (type (unsigned-byte 64) insn))
  (let ((a (u1-cr-target cpu)))
    (declare (type (signed-byte 32) a))
    (with-isa (univac1)
      (if (< a 0) (raise :tank :address insn) (set-reg cc a))))
  nil)

(defun u1-greater-p (a b)
  "T's condition: A > B. Two words with a real sign each compare as signed numbers, the digits in the
   order of the code; otherwise the whole words compare in the order of the code ([U1-M59] printed p39 to
   40). -0 is less than +0 here, *our choice*."
  (declare (type u1word a b))
  (if (and (u1-sign-real-p (aref a 0)) (u1-sign-real-p (aref b 0)))
      (let ((na (= (aref a 0) +cminus+)) (nb (= (aref b 0) +cminus+)))
        (cond ((and (not na) nb) t)
              ((and na (not nb)) nil)
              (t (let ((k 0))
                   (declare (type (signed-byte 8) k))
                   (loop for i from 1 below 12
                         do (when (/= (aref a i) (aref b i))
                              (setq k (if (> (aref a i) (aref b i)) 1 -1))
                              (return)))
                   (if na (< k 0) (> k 0))))))
      (let ((k 0))
        (declare (type (signed-byte 8) k))
        (loop for i from 0 below 12
              do (when (/= (aref a i) (aref b i))
                   (setq k (if (> (aref a i) (aref b i)) 1 -1))
                   (return)))
        (> k 0))))

(defun u1-shift (r count right from)
  "R's positions FROM to 12 shifted COUNT places, right when RIGHT is 1, zeros in ([U1-M54] PDF p61)"
  (declare (type u1word r) (type (unsigned-byte 8) count from right))
  (dotimes (k count)
    (if (= right 1)
        (progn (loop for i from 11 above from do (setf (aref r i) (aref r (- i 1))))
               (setf (aref r from) +c0+))
        (progn (loop for i from from below 11 do (setf (aref r i) (aref r (+ i 1))))
               (setf (aref r 11) +c0+))))
  nil)

(defun u1-product (cpu n insn round)
  "rL x rX to rA and rX ([U1-M54] PDF p62, [U1-M59] printed p30): the 22 digits, rA the high 11; with
   ROUND, 5 added to rX's first digit, the carry into rA. 3 x |rL| to rF."
  (declare (type univac cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 64) insn) (type (unsigned-byte 8) round))
  (let* ((ra (univac-ra cpu)) (rx (univac-rx cpu)) (rl (univac-rl cpu))
         (l (u1-mag rl)) (x (u1-mag rx))
         (neg (not (eq (= (aref rl 0) +cminus+) (= (aref rx 0) +cminus+))))
         (a1 (floor l 1000000)) (b1 (mod l 1000000)) (a2 (floor x 1000000)) (b2 (mod x 1000000))
         (hi (* a1 a2)) (mid (+ (* a1 b2) (* b1 a2))) (lo (* b1 b2))
         (tt (+ lo (* (mod mid 100000) 1000000)))
         (low (mod tt 100000000000))
         (high (+ (* hi 10) (floor mid 100000) (floor tt 100000000000))))
    (declare (type (signed-byte 64) l x a1 b1 a2 b2 hi mid lo tt low high))
    (u1-set-mag (univac-rf cpu) 0 12 (* 3 (abs l)))
    (when (= round 1)
      (setq low (+ low 50000000000))
      (when (>= low 100000000000) (setq low (- low 100000000000) high (+ high 1))))
    (when (>= high 100000000000) (u1-overflow cpu n insn))
    (u1-set-mag ra 1 11 high)
    (u1-set-mag rx 1 11 low)
    (setf (aref ra 0) (if neg +cminus+ +c0+) (aref rx 0) (if neg +cminus+ +c0+)))
  nil)

;;; ---- transfers between memory and the registers ([U1-M54] PDF p60 to 61) ---------------------

(defu1 bring #\B "Bm: (m) to rA and rX"
  (with-addr (a) (u1-load cpu (univac-ra cpu) a) (u1-load cpu (univac-rx cpu) a)))
(defu1 load #\L "Lm: (m) to rL and rX"
  (with-addr (a) (u1-load cpu (univac-rl cpu) a) (u1-load cpu (univac-rx cpu) a)))
(defu1 fill #\F "Fm: (m) to rF"
  (with-addr (a) (u1-load cpu (univac-rf cpu) a)))
(defu1 clear #\C "Cm: (rA) to m, then decimal zeros to rA"
  (with-addr (a) (u1-store cpu (univac-ra cpu) a) (u1-zero (univac-ra cpu))))
(defu1 hold #\H "Hm: (rA) to m"
  (with-addr (a) (u1-store cpu (univac-ra cpu) a)))
(defu1 g-store #\G "Gm: (rF) to m"
  (with-addr (a) (u1-store cpu (univac-rf cpu) a)))
(defu1 j-store #\J "Jm: (rX) to m"
  (with-addr (a) (u1-store cpu (univac-rx cpu) a)))
(defu1 k-move #\K "Km: (rA) to rL, then 0 to rA; m is ignored"
  (u1-copy (univac-rl cpu) (univac-ra cpu)) (u1-zero (univac-ra cpu)))

;; V and W ([U1-M59] printed p108): rV holds an even word and an odd word. The pair of m is m and the next
;; word of its channel of ten (after a last digit 9, the channel's first word); each goes to the half of rV
;; of its own parity, so that V and W at addresses of unlike parity exchange the two words.
(defmacro with-pair ((a b) &body body)
  `(with-addr (,a)
     (let ((,b (+ (- ,a (mod ,a 10)) (mod (+ ,a 1) 10))))
       (declare (type (signed-byte 32) ,b))
       ,@body)))
(defu1 v-load #\V "Vm: (m) and the next word of its channel to rV"
  (with-pair (a b)
    (dotimes (i 12)
      (setf (aref (univac-rv cpu) (+ (* 12 (mod a 2)) i)) (u1-get cpu a i)
            (aref (univac-rv cpu) (+ (* 12 (mod b 2)) i)) (u1-get cpu b i)))))
(defu1 w-store #\W "Wm: rV to m and the next word of its channel"
  (with-pair (a b)
    (dotimes (i 12)
      (u1-put cpu a i (aref (univac-rv cpu) (+ (* 12 (mod a 2)) i)))
      (u1-put cpu b i (aref (univac-rv cpu) (+ (* 12 (mod b 2)) i))))))
;; Y and Z ignore m's last digit ([U1-M59] printed p109: "Y999 = Y990")
(defu1 y-load #\Y "Ym: the ten words of m's channel to rY"
  (with-addr (a)
    (dotimes (w 10) (dotimes (i 12) (setf (aref (univac-ry cpu) (+ (* 12 w) i)) (u1-get cpu (+ (- a (mod a 10)) w) i))))))
(defu1 z-store #\Z "Zm: rY to the ten words of m's channel"
  (with-addr (a)
    (dotimes (w 10) (dotimes (i 12) (u1-put cpu (+ (- a (mod a 10)) w) i (aref (univac-ry cpu) (+ (* 12 w) i)))))))
(defu1 record #\R "Rm: 000000U00ccc to m, ccc the address of the next pair ([U1-M59] printed p119)"
  (with-addr (a)
    (let ((c (reg cc)))
      (dotimes (i 6) (u1-put cpu a i +c0+))
      (u1-put cpu a 6 55)
      (u1-put cpu a 7 +c0+) (u1-put cpu a 8 +c0+)
      (u1-put cpu a 9 (+ 3 (floor c 100))) (u1-put cpu a 10 (+ 3 (mod (floor c 10) 10)))
      (u1-put cpu a 11 (+ 3 (mod c 10))))))
(defu1 extract #\E "Em: each character of (m) whose rF character has a low bit 0 to rA ([U1-M54] PDF p61)"
  (with-addr (a)
    (dotimes (i 12)
      (when (= (logand (aref (univac-rf cpu) i) 1) 0)
        (setf (aref (univac-ra cpu) i) (u1-get cpu a i))))))

;;; ---- shifts ([U1-M54] PDF p61, [U1-M59] printed p108) -------------------------------------

;; n, the count, is 1 to 9; ".0", ";0" and "-0" stop the machine, as a count that is no digit does
(defmacro with-count ((k) &body body)
  `(let ((,k (u1-digit n)))
     (declare (type (signed-byte 8) ,k))
     (if (<= ,k 0) (raise :shift :address insn) (progn ,@body))))
(defu1 shift-right-sign #\. ".nm: rA's 12 positions right n places"
  (with-count (k) (u1-shift (univac-ra cpu) k 1 0)))
(defu1 shift-left-sign #\; ";nm: rA's 12 positions left n places"
  (with-count (k) (u1-shift (univac-ra cpu) k 0 0)))
(defu1 shift-right #\- "-nm: rA's positions 2 to 12 right n places, the sign kept"
  (with-count (k) (u1-shift (univac-ra cpu) k 1 1)))
(defu1 skip-or-shift-left #\0 "00m: skip; 0nm: rA's positions 2 to 12 left n places, the sign kept"
  (unless (= n +c0+)
    (with-count (k) (u1-shift (univac-ra cpu) k 0 1))))

;;; ---- arithmetic ([U1-M54] PDF p62) -------------------------------------------------------------

(defu1 add #\A "Am: (m) to rX, then (rA) + (rX) to rA"
  (with-addr (a) (u1-load cpu (univac-rx cpu) a) (u1-add-to-ra cpu n insn)))
(defu1 subtract #\S "Sm: -(m) to rX, then (rA) + (rX) to rA; the sign character's low bit inverted"
  (with-addr (a)
    (u1-load cpu (univac-rx cpu) a)
    (setf (aref (univac-rx cpu) 0) (logxor (aref (univac-rx cpu) 0) 1))
    (u1-add-to-ra cpu n insn)))
(defu1 x-add #\X "Xm: (rA) + (rX) to rA; m is ignored"
  (u1-add-to-ra cpu n insn))
(defu1 multiply #\M "Mm: (m) to rX, the product rL x rX rounded to 11 digits to rA"
  (with-addr (a) (u1-load cpu (univac-rx cpu) a) (u1-product cpu n insn 1)))
(defu1 negative-multiply #\N "Nm: -(m) to rX, then as M"
  (with-addr (a)
    (u1-load cpu (univac-rx cpu) a)
    (setf (aref (univac-rx cpu) 0) (logxor (aref (univac-rx cpu) 0) 1))
    (u1-product cpu n insn 1)))
(defu1 precision-multiply #\P "Pm: as M, no round-off: the 22 digits to rA and rX"
  (with-addr (a) (u1-load cpu (univac-rx cpu) a) (u1-product cpu n insn 0)))
;; [U1-M59] printed p31 and p112: (m) to rA; the 12-digit quotient |rA| / |rL| to rX; plus 5 to rA; both
;; shifted right one place; the quotient's sign to both. |rL| not larger than |(m)| is an overflow, the
;; registers then as the steps left them (*our choice*: the result is not given).
(defu1 divide #\D "Dm: (m) / (rL): rounded to rA, not rounded to rX"
  (with-addr (a)
    (let* ((ra (univac-ra cpu)) (rx (univac-rx cpu)))
      (u1-load cpu ra a)
      (let ((x (abs (u1-mag ra))) (l (abs (u1-mag (univac-rl cpu)))))
        (declare (type (signed-byte 64) x l))
        (if (<= l x)
            (u1-overflow cpu n insn)
            (let ((r x) (q 0)
                  (neg (not (eq (= (aref ra 0) +cminus+) (= (aref (univac-rl cpu) 0) +cminus+)))))
              (declare (type (signed-byte 64) r q))
              (dotimes (k 12)
                (setq r (* r 10))
                (let ((d (floor r l))) (setq r (- r (* d l)) q (+ (* q 10) d))))
              (u1-set-mag rx 1 11 (floor q 10))
              (u1-set-mag ra 1 11 (floor (+ q 5) 10))
              (setf (aref ra 0) (if neg +cminus+ +c0+) (aref rx 0) (if neg +cminus+ +c0+))))))))

;;; ---- control ([U1-M54] PDF p63) ------------------------------------------------------------------

(defu1 transfer #\U "Um: CR's digits 10 to 12 to CC"
  (u1-transfer cpu insn))
(defu1 equality-transfer #\Q "Qnm: when (rA) and (rL) are identical, as U; console breakpoint/override in sys-mode"
  (if (/= (u1-bp-hit-p cpu n) 0)
      (raise :breakpoint :address insn)
      (let* ((eqp (dotimes (i 12 t)
                    (unless (= (aref (univac-ra cpu) i) (aref (univac-rl cpu) i)) (return nil))))
             (mode (if (/= (univac-sys-mode cpu) 0) (univac-sw-q-mode cpu) 0))
             (take (cond ((= mode 1) t) ((= mode 2) nil) (t eqp))))
        (when take (u1-transfer cpu insn)))))
(defu1 threshold-transfer #\T "Tnm: when (rA) > (rL), as U; console breakpoint/override in sys-mode"
  (if (/= (u1-bp-hit-p cpu n) 0)
      (raise :breakpoint :address insn)
      (let* ((gtp (u1-greater-p (univac-ra cpu) (univac-rl cpu)))
             (mode (if (/= (univac-sys-mode cpu) 0) (univac-sw-t-mode cpu) 0))
             (take (cond ((= mode 1) t) ((= mode 2) nil) (t gtp))))
        (when take (u1-transfer cpu insn)))))
(defu1 stop #\9 "9m: the machine stops"
  (raise :stop :address insn))
(defu1 comma-breakpoint #\, ",m: a stop when the comma breakpoint switch is on; otherwise a skip"
  (if (/= (univac-bp-resume cpu) 0)
      (setf (univac-bp-resume cpu) 0)
      (when (and (/= (univac-sys-mode cpu) 0) (/= (univac-bp-comma cpu) 0))
        (raise :breakpoint :address insn))))

;;; ---- input and output ([U1-M54] PDF p70 and p73) ------------------------------------------------

(defu1 type-in-or-read #\1 "10m: Supervisory Control type-in; 1n: Uniservo read forward"
  (if (= (univac-sys-mode cpu) 0)
      (if (= n +c0+) (raise :console :address insn) (raise :tape :address insn))
      (if (= n +c0+)
          (with-addr (a) (u1-sys-type-in cpu a insn))
          (u1-tape-read-fwd cpu n insn))))
(defu1 read-backward #\2 "2n: Uniservo read backward"
  (if (= (univac-sys-mode cpu) 0)
      (raise :tape :address insn)
      (u1-tape-read-bwd cpu n insn)))
;; 30m and 40m: rI's 60 words to m to m+59, then rI binary zeros ([U1-M54] PDF p70)
(defmacro u1-from-ri ()
  `(with-addr (a)
     (dotimes (w 60)
       (dotimes (i 12) (u1-put cpu (mod (+ a w) 1000) i (aref (univac-ri cpu) (+ (* 12 w) i)))))
     (dotimes (i 720) (setf (aref (univac-ri cpu) i) 0))))
(defu1 ri-or-read #\3 "30m: rI to m; 3nm: rI to m then Uniservo read forward"
  (if (= n +c0+)
      (u1-from-ri)
      (if (= (univac-sys-mode cpu) 0)
          (raise :tape :address insn)
          (progn
            (u1-from-ri)
            (when (= (univac-exc cpu) +exc-none+)
              (u1-tape-read-fwd cpu n insn))))))
(defu1 ri-or-read-back #\4 "40m: rI to m; 4nm: rI to m then Uniservo read backward"
  (if (= n +c0+)
      (u1-from-ri)
      (if (= (univac-sys-mode cpu) 0)
          (raise :tape :address insn)
          (progn
            (u1-from-ri)
            (when (= (univac-exc cpu) +exc-none+)
              (u1-tape-read-bwd cpu n insn))))))
(defu1 print-or-write #\5 "50m: print (m) on Supervisory Control printer; 5nm: Uniservo write high density"
  (if (= n +c0+)
      (with-addr (a)
        (dotimes (i 12)
          (if (= (univac-sys-mode cpu) 0)
              (u1-print-char cpu (u1-get cpu a i))
              (u1-sys-print-char cpu (u1-get cpu a i)))))
      (if (= (univac-sys-mode cpu) 0)
          (raise :tape :address insn)
          (with-addr (a) (u1-tape-write cpu n a 0 insn)))))
(defu1 rewind #\6 "6n: Uniservo rewind"
  (if (= (univac-sys-mode cpu) 0)
      (raise :tape :address insn)
      (u1-tape-rewind cpu n 0 insn)))
(defu1 write-low #\7 "7nm: Uniservo write at low density"
  (if (= (univac-sys-mode cpu) 0)
      (raise :tape :address insn)
      (with-addr (a) (u1-tape-write cpu n a 1 insn))))
(defu1 rewind-interlock #\8 "8n: Uniservo rewind with interlock"
  (if (= (univac-sys-mode cpu) 0)
      (raise :tape :address insn)
      (u1-tape-rewind cpu n 1 insn)))
