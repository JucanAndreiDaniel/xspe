;;;; sem.lisp - the UNIVAC 1219's instructions: each code of ops.lisp, its meaning from [PX3943] section 1.2.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each body names its table of [PX3943] (PX 3943-0-1, February 1967).
;;;; A choice that the manual leaves open is MODEL-CHOICE or said here with
;;;; *(unverified)*; README.md lists each place where [U1219-SE] differs.
;;;; An instruction writes its register or its word with the forms of core:
;;;; AL, AU and A (the view of both) are registers, B and memory are
;;;; words (MWORD), the designators are fields of DES.

(in-package :isa.u1219)

;;; ---- Table 1.2-3: enter ----------------------------------------------------------------

(defu12 entau (set-reg au (mword (ya))))
(defu12 entaub (set-reg au (mword (yab))))
(defu12 ental (set-reg al (mword (ya))))
(defu12 entalb (set-reg al (mword (yab))))
;; "The full 18 bits of (y) are transmitted to the B-register (a normally addressable core cell)"
(defu12 entb (set-b (mword (ya))))
(defu12 entbb (set-b (mword (yab))))
;; u, a 12-bit one's complement number, sign extended: u = 7701 gives B = 777701
(defu12 entbk (set-b (xu u)))
(defu12 entalk (set-reg al (xu u)))
;; "the three low-order bits of k", "the five low-order bits of k" (SR3 = 1 activates the SR)
(defu12 enticr (set-reg icr (wrap 3 k)))
(defu12 entsr (set-reg sr (wrap 5 k)))

;;; ---- Table 1.2-4: store ----------------------------------------------------------------

(defu12 cl (set-mword (ya) 0))
(defu12 clb (set-mword (yab) 0))
(defu12 strb (set-mword (ya) (breg)))
(defu12 strbb (set-mword (yab) (breg)))
(defu12 stral (set-mword (ya) (reg al)))
(defu12 stralb (set-mword (yab) (reg al)))
(defu12 strau (set-mword (ya) (reg au)))
(defu12 straub (set-mword (yab) (reg au)))
;; y = u_P. The low six bits of (y) take the address of the index register, four bits ([PX5010]
;; "Programming considerations" 6: "STRICR 0 - Store 10"), the upper 12 bits kept
(defu12 stricr
  (let ((a (yp))) (set-mword a (logior (logand (mword a) #o777700) (b-addr)))))
;; the low 12 bits of (y) take AL's: AL 742504, (y) 567777 give 562504
(defu12 stradr
  (let ((a (yp))) (set-mword a (logior (logand (mword a) #o770000) (logand (reg al) #o7777)))))
;; the low six bits of (y) take the SR (five bits, the sixth 0), "then clear SR"
(defu12 strsr
  (let ((a (yp)))
    (set-mword a (logior (logand (mword a) #o777700) (reg sr)))
    (set-reg sr 0)))

;;; ---- Table 1.2-5: modify ---------------------------------------------------------------

;; B + xY to B, by the adder
(defu12 entbkb (set-b (oc-add 18 (breg) (xu u))))
;; y = u_P. B = (y): skip; else B + 1 to B
(defu12 bsk
  (let ((b (breg)))
    (if (= b (mword (yp))) (skip) (set-b (oc-add 18 b 1)))))
;; y = u_P. (y) = 0: skip, (y) kept; else (y) - 1 to y
(defu12 isk
  (let* ((a (yp)) (v (mword a)))
    (if (= v 0) (skip) (set-mword a (oc-sub 18 v 1)))))
;; y = u_P. B /= 0: B - 1 to B and jump to y; "neg zero /= 0"
(defu12 bjp
  (let ((b (breg)))
    (unless (= b 0) (set-b (oc-sub 18 b 1)) (jump (yp)))))

;;; ---- Table 1.2-6: unconditional jumps -----------------------------------------------------
;;;
;;; Run from an interrupt entrance register, IRJP, IRJPB and RJP store P,
;;; not P + 1 ("the interrupt condition does not initiate the (P) + 1
;;; sequence", 1.1f and the entries); their y is u, as the entrance
;;; registers are in bank 0. NEXT-P (ops.lisp) is the one or the other.

;; P + 1 to the address in the low 16 bits of (y), then to that address + 1 ([PX3943]'s example: at 22000,
;; 30 6500 with (26500) = 017420 stores 022001 at 17420 and goes to 17421)
(defmacro irjp-to (a)
  `(let ((to (wrap 16 (mword ,a))))
     (set-mword to (wrap 16 (next-p)))
     (jump (+ to 1))))
(defu12 irjp (irjp-to (yp)))
(defu12 irjpb (irjp-to (ypb)))
(defu12 jp (jump (yp)))
(defu12 jpb (jump (ypb)))
;; to the low 16 bits of (y); IJPEI reads the Executive jump cell first, then removes lockout and enters Worker if armed
(defu12 ijpei
  (when (/= (u1219-priv-check cpu) 0) (return-from u12-sem 0))
  (let ((dst (wrap 16 (mword (yp)))))
    (set-des il 0)
    (when (and (/= (u1219-sys-mode cpu) 0) (/= (u1219-ret-worker cpu) 0))
      (setf (u1219-exec-mode cpu) 1 (u1219-ret-worker cpu) 0))
    (jump dst)))
(defu12 ijp (jump (wrap 16 (mword (yp)))))
;; P + 1 to y, "the upper two bits set to zero", then to y + 1
(defu12 rjp
  (let ((a (yp)))
    (set-mword a (wrap 16 (next-p)))
    (jump (+ a 1))))

;;; ---- Table 1.2-7 and 1.2-8: conditional jumps ----------------------------------------------
;;;
;;; With the compare stage of the comparison designator set (a compare, then
;;; a string of 60 to 67 that the step does not clear), 60 and 61 jump on
;;; equal, 62 and 63 on not equal, 64 and 65 when the less-than stage is
;;; not set, 66 and 67 when it is. Without it, on AU or AL: zero is +0
;;; only ("Negative zero acts as not zero"), positive is bit 17 clear.

(defmacro jif (test) `(when ,test (jump (yp))))
(defmacro cmp-p () `(= (des cmp) 1))
(defu12 jpauz (jif (if (cmp-p) (= (des eq) 1) (= (reg au) 0))))
(defu12 jpalz (jif (if (cmp-p) (= (des eq) 1) (= (reg al) 0))))
(defu12 jpaunz (jif (if (cmp-p) (= (des eq) 0) (/= (reg au) 0))))
(defu12 jpalnz (jif (if (cmp-p) (= (des eq) 0) (/= (reg al) 0))))
(defu12 jpaup (jif (if (cmp-p) (= (des lt) 0) (= (oc-sign 18 (reg au)) 0))))
(defu12 jpalp (jif (if (cmp-p) (= (des lt) 0) (= (oc-sign 18 (reg al)) 0))))
(defu12 jpaung (jif (if (cmp-p) (= (des lt) 1) (= (oc-sign 18 (reg au)) 1))))
(defu12 jpalng (jif (if (cmp-p) (= (des lt) 1) (= (oc-sign 18 (reg al)) 1))))

;;; ---- Table 1.2-9: arithmetic ------------------------------------------------------------

;; AL + M, the overflow designator set on an overflow
(defmacro add-al (m)
  `(let* ((x (reg al)) (y ,m) (r (oc-add 18 x y)))
     (set-reg al r)
     (note-ovf (oc-ovf 18 x y r))))
;; AL - M: AL plus the complement of M
(defmacro sub-al (m) `(add-al (oc-neg 18 ,m)))

(defu12 addal (add-al (mword (ya))))
(defu12 addalb (add-al (mword (yab))))
(defu12 subal (sub-al (mword (ya))))
(defu12 subalb (sub-al (mword (yab))))
;; AL + xY. The entry does not say that it sets the overflow designator: it does not here *(unverified)*
(defu12 addalk (set-reg al (oc-add 18 (reg al) (xu u))))

;; A + (Y + 1, Y) and A - (Y + 1, Y), 36 bits: "any end-around borrow required by AU is blocked and
;; recorded in the borrow designator, leaving A uncorrected" (the NOTE of 20; [PX5010] 20: "Clear the
;; BORROW designator" first). A + Y is A minus the complement of Y: 201007430145 + 077430351123 gives
;; 300440001271 with a borrow, 1 more than the sum; +0 + +0 gives +1 ([PX5010] "Programming
;; considerations" 10)
(defmacro add-a (m)
  `(let* ((x (reg a)) (y ,m) (c (oc-neg 36 y)) (r (wrap 36 (- x c))))
     (set-reg a r)
     (set-des bo (b2i (< x c)))
     (note-ovf (oc-ovf 36 x y r))))
(defmacro sub-a (m)
  `(let* ((x (reg a)) (y ,m) (r (wrap 36 (- x y))))
     (set-reg a r)
     (set-des bo (b2i (< x y)))
     (note-ovf (oc-ovf 36 x (oc-neg 36 y) r))))

(defu12 adda (add-a (dword (ya))))
(defu12 addab (add-a (dword (yab))))
(defu12 suba (sub-a (dword (ya))))
(defu12 subab (sub-a (dword (yab))))

;; AL times M into A: the product of the magnitudes, "then corrected for algebraic sign" (complemented, 36
;; bits, when the signs differ, a product of 0 too). No overflow ([PX5010] "Arithmetic": every arithmetic
;; instruction "except multiply")
(defmacro mul-al (m)
  `(let* ((x (reg al)) (y ,m) (p (* (oc-mag 18 x) (oc-mag 18 y))))
     (set-reg a (if (= (logxor (oc-sign 18 x) (oc-sign 18 y)) 1) (oc-neg 36 p) p))))
(defu12 mulal (mul-al (mword (ya))))
(defu12 mulalb (mul-al (mword (yab))))

;; A divided by M: the quotient to AL, the remainder to AU; "The remainder always bears the sign of the
;; dividend" (+5 / -4 = -1 rem +1; -5 / +4 = -1 rem -1), a remainder of 0 too. The quotient is complemented
;; when the signs differ, a quotient of 0 too, as the product *(unverified: the manual's examples have no
;; zero)*. An overflow (a quotient past 17 bits, or a divisor of +0 or -0): the overflow designator, and
;; "(AL) becomes 0" ([PX5010] 26); AU kept *(model-choice: neither manual says)*
(defmacro div-a (m)
  `(let* ((x (reg a)) (d ,m) (sx (oc-sign 36 x)) (sd (oc-sign 18 d)) (mx (oc-mag 36 x)) (md (oc-mag 18 d)))
     (if (>= mx (* md #o400000))
         (progn (set-reg al 0)
                (set-reg au (model-choice (reg au) "[PX5010] 26 gives AL only"))
                (note-ovf 1))
         (let ((q (floor mx md)) (r (mod mx md)))
           (set-reg al (if (= (logxor sx sd) 1) (oc-neg 18 q) q))
           (set-reg au (if (= sx 1) (oc-neg 18 r) r))))))
(defu12 diva (div-a (mword (ya))))
(defu12 divab (div-a (mword (yab))))

;; 50:60: AU positive: AU + AL17 to AL; negative: AU - (AL17)' to AL. The overflow designator
(defu12 rnd
  (let* ((x (reg au)) (b (bit-at (reg al) 17)) (y (if (= (oc-sign 18 x) 0) b (oc-neg 18 (- 1 b))))
         (r (oc-add 18 x y)))
    (set-reg al r)
    (note-ovf (oc-ovf 18 x y r))))

;;; ---- Table 1.2-10: logical --------------------------------------------------------------

;; 02, 03: AL against M, algebraically ("all compares are algebraic"): the compare stage, the equals stage,
;; the less-than stage. -0 equals +0 here *(unverified)*. The CMAL entry says "greater-than"; Table 1.2-8,
;; the jumps 64 to 67 and [PX5010] name the less-than stage
(defmacro compare (x m)
  `(let ((u (oc-val 18 ,x)) (v (oc-val 18 ,m)))
     (set-reg-fields des cmp 1 eq (b2i (= u v)) lt (b2i (< u v)))))
(defu12 cmal (compare (reg al) (mword (ya))))
(defu12 cmalb (compare (reg al) (mword (yab))))
;; 06, 07: L(AL)(AU) against L(M)(AU): AU 007777, (y) 123451, AL 222351 compare 2351 with 3451
(defu12 cmsk (compare (logand (reg al) (reg au)) (logand (mword (ya)) (reg au))))
(defu12 cmskb (compare (logand (reg al) (reg au)) (logand (mword (yab)) (reg au))))

;; 04, 05: the bits of M where AU has ones, AL's elsewhere: AU 007777, (y) 123451, AL 666666 give 663451
(defmacro slsu-of (m) `(set-reg al (logior (logand (reg al) (oc-neg 18 (reg au))) (logand ,m (reg au)))))
(defu12 slsu (slsu-of (mword (ya))))
(defu12 slsub (slsu-of (mword (yab))))
;; 51 to 53, y = u_P: OR (123456, 000077: 123477), AND (123456, 707070: 103050), XOR (123456, 070007: 153451)
(defu12 slset (set-reg al (logior (reg al) (mword (yp)))))
(defu12 slcl (set-reg al (logand (reg al) (mword (yp)))))
(defu12 slcp (set-reg al (logxor (reg al) (mword (yp)))))
;; 50:61 to 63: the complement, "all zeros (positive zero) will remain all zeros" (A: all 36 bits zero)
(defu12 cpal (let ((x (reg al))) (set-reg al (if (= x 0) 0 (oc-neg 18 x)))))
(defu12 cpau (let ((x (reg au))) (set-reg au (if (= x 0) 0 (oc-neg 18 x)))))
(defu12 cpa (let ((x (reg a))) (set-reg a (if (= x 0) 0 (oc-neg 36 x)))))

;;; ---- Table 1.2-11: shifts ---------------------------------------------------------------

;; right: end off, the sign copied in (AU 400000 by 2: 700000); a count past the width gives the sign
(defu12 rshau (set-reg au (wrap 18 (ash (sext 18 (reg au)) (- (min k 18))))))
(defu12 rshal (set-reg al (wrap 18 (ash (sext 18 (reg al)) (- (min k 18))))))
(defu12 rsha (set-reg a (wrap 36 (ash (sext 36 (reg a)) (- (min k 36))))))
;; left: circular (AU 300000 by 2: 400001)
(defu12 lshau (set-reg au (rotl 18 (reg au) k)))
(defu12 lshal (set-reg al (rotl 18 (reg al) k)))
(defu12 lsha (set-reg a (rotl 36 (reg a) k)))

;; 50:44 SF: A circularly left until A35 /= A34 or k shifts; k minus the shifts to address 00017. The time:
;; 4, and 2 for each 4 shifts made (the footnote of Table 1.2-11). The manual's example 2 (600000 000000,
;; k = 3) prints 400000 000000 after one shift; a circular shift gives 400000 000001, as here (README.md)
(defu12 sf
  (let ((v (reg a)) (n 0))
    (declare (type (unsigned-byte 64) v) (type (unsigned-byte 8) n))
    (loop while (and (< n k) (= (bit-at v 35) (bit-at v 34)))
          do (setq v (rotl 36 v 1) n (+ n 1)))
    (set-reg a v)
    (set-mword #o17 (- k n))
    (setf (u1219-us cpu) (+ (u1219-us cpu) (* 2 (floor n 4))))))

;;; ---- Tables 1.2-12 and 1.2-13: skips ------------------------------------------------------

;; skip when the last add A or subtract A needed no borrow; the borrow designator cleared
(defu12 skpnbo (let ((b (des bo))) (set-des bo 0) (when (= b 0) (skip))))
;; skip on overflow, on no overflow; the overflow designator cleared
(defu12 skpov (let ((o (des ov))) (set-des ov 0) (when (= o 1) (skip))))
(defu12 skpnov (let ((o (des ov))) (set-des ov 0) (when (= o 0) (skip))))
;; the parity of L(AL)(AU): AU 000077, AL 127723: 000023, three ones, odd
(defu12 skpodd (when (= (logand (popcnt 18 (logand (reg al) (reg au))) 1) 1) (skip)))
(defu12 skpevn (when (= (logand (popcnt 18 (logand (reg al) (reg au))) 1) 0) (skip)))
;; skip when a skip key of k's bits 4-0 is set, or k's bit 5
(defu12 skp
  (when (or (= (bit-at k 5) 1) (/= (logand k (u1219-skipkeys cpu) 31) 0)) (skip)))

;;; ---- Table 1.2-15: stop -----------------------------------------------------------------

;; stop when a stop key of k's bits 4-0 is set, or k's bit 5 ("Stop unconditionally"); P goes on to the
;; next instruction, where the computer starts again (privileged in Worker mode)
(defu12 stop
  (when (/= (u1219-priv-check cpu) 0) (return-from u12-sem 0))
  (let ((s (logior (logand k #o40) (logand k (u1219-stopkeys cpu) 31))))
    (unless (= s 0)
      (setf (u1219-stop cpu) +stop-key+ (u1219-stopped cpu) s))))

;;; ---- Table 1.2-14: interrupts, I/O --------------------------------------------------------
;;;
;;; The lockouts: SIL and RIL the interrupt lockout (all interrupts), SXL
;;; and EXL the external interrupt lockout (the channels' external
;;; interrupts only); the NOTEs: one pair does not change the other. WTFI
;;; stops the computer until an interrupt (exec.lisp). RTC enables the
;;; clock's monitor (io.lisp). All are privileged when sys-mode != 0.

(defmacro u1219-need-exec ()
  `(when (/= (u1219-priv-check cpu) 0) (return-from u12-sem 0)))

(defu12 ril (u1219-need-exec) (set-des il 0))
(defu12 exl (u1219-need-exec) (set-des xl 0))
(defu12 sil (u1219-need-exec) (set-des il 1))
(defu12 sxl (u1219-need-exec) (set-des xl 1))
(defu12 wtfi (u1219-need-exec) (setf (u1219-wait cpu) 1))
(defu12 rtc (u1219-need-exec) (setf (u1219-rtcen cpu) 1))

;; a channel of the model: k below its :channels
(defmacro chan () `(progn (u1219-need-exec) (when (>= k ,(u1219-model-prop (first (u1219-models)) :channels)) (refuse +refused-channel+))))
(defmacro chan-bit () `(ash 1 k))

;; IN, OUT, EXF: (P + 1) and (P + 2) to the control words, the buffer active; output and the external functions
;; cancel each other (1.5e.3); the next instruction at P + 3
(defmacro buffer-of (kind)
  `(let* ((tac (mword (+ (insn-pc) 1))) (cur (mword (+ (insn-pc) 2))) (cw (u1219-bcw k ,kind)))
     (chan)
     (set-mword cw tac)
     (set-mword (+ cw 1) cur)
     (start-buffer ,kind)
     (branch-to (+ (insn-pc) 3))))
(defmacro start-buffer (kind)
  `(progn
     ,@(case kind
         (0 '((u1219-set-active cpu k 1 0) (u1219-set-active cpu k 0 1)))
         (1 '((u1219-set-active cpu k 0 0) (u1219-set-active cpu k 1 1)))
         (t '((u1219-set-active cpu k 2 1))))))
(defu12 in (buffer-of 2))
(defu12 out (buffer-of 0))
(defu12 exf (buffer-of 1))

;; SIN, SOUT, SEXF: the buffer active with the control words that are there
(defu12 sin (chan) (start-buffer 2))
(defu12 sout (chan) (start-buffer 0))
(defu12 sexf (chan) (start-buffer 1))

;; INSTP, OUTSTP, EXFSTP: the buffer no longer active, no monitor interrupt
(defu12 instp (chan) (u1219-set-active cpu k 2 0))
(defu12 outstp (chan) (u1219-set-active cpu k 0 0))
(defu12 exfstp (chan) (u1219-set-active cpu k 1 0))

;; skip when the channel's input, output or external function is not active
(defu12 skpiin (chan) (when (= (logand (u1219-inam cpu) (chan-bit)) 0) (skip)))
(defu12 skpoin (chan) (when (= (logand (u1219-outam cpu) (chan-bit)) 0) (skip)))
(defu12 skpfin (chan) (when (= (logand (u1219-efam cpu) (chan-bit)) 0) (skip)))

;; SRSM: the resume designator of channel k's group set; a word that the group's output register held for a
;; device may be lost ([PX5010] 50 20): an intercomputer word that waits is dropped *(unverified)*
(defu12 srsm
  (chan)
  (let ((g (u1219-group k)))
    (setf (u1219-resume cpu) (logior (u1219-resume cpu) (ash 1 g)) (u1219-ictd cpu) 0)
    (loop for c of-type (unsigned-byte 32) from 0 below 16
          do (when (= (u1219-group c) g)
               (setf (u1219-ofull cpu) (logand (u1219-ofull cpu) (lognot (ash 1 c))))))))
;; SKPNR: skip when the resume designator of channel k's group is not set
(defu12 skpnr (chan) (unless (u1219-resume-p cpu k) (skip)))

;; OUTOV, EXFOV: "Wait for the output device to accept the word in the C register(s)": while channel k holds an
;; intercomputer word, the instruction runs again (P kept): on an intercomputer channel, while its group waits
;; for a resume. Then one word of the buffer, active or not, to the
;; channel's lines. The two control words "must not be equal": when they are, this model moves the word and
;; ends the buffer, as the I/O sequence does *(model-choice)*
(defmacro force (kind)
  `(progn
     (chan)
     (if (and (u1219-chan-ic cpu k) (not (u1219-resume-p cpu k)))
         (branch-to (insn-pc))
         (let* ((was (logand (u1219-active cpu ,kind) (chan-bit)))
                (w (logior (wrap 18 (u1219-io-word cpu k ,kind 0)) ,(if (= kind 1) #x40000 0))))
           ;; a forced word does not start a buffer that was not active
           (when (= was 0) (u1219-set-active cpu k ,kind 0))
           (if (u1219-chan-ic cpu k)
               (u1219-ic-hold cpu k w)
               (u1219-dev-forced cpu k w))))))
(defu12 outov (force 0))
(defu12 exfov (force 1))
