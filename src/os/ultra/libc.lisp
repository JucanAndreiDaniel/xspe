;;;; libc.lisp - libultra & IDO C library, string, pure-IEEE math, and 64-bit arithmetic routines.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Clean-room implementation of N64 libultra and SGI IDO libc/math/ll
;;;; routines ([OPTN64-SIGS] core/hle/oshle.s, [ULTRALIB] src/libc/*.s,
;;;; src/libc/*.c, src/gu/sinf.c, cosf.c; [ZELDARET-OOT]).
;;;;
;;;; Floating-point routines use core's IEEE 754 primitives (src/core/float.lisp)
;;;; exclusively — no host libm calls and identical results on every host.

(in-package :os.ultra)

;;; ---- pure-IEEE 754 binary32 trig / sqrt / abs helpers (shared with gu.lisp) ----------------------

(defun ultra-sqrtf (x)
  "IEEE 754 single-precision square root on binary32 bit pattern X."
  (declare (type u32 x))
  (wrap 32 (fsqrt :f32 :rne x)))

(defun ultra-fabsf (x)
  "IEEE 754 single-precision absolute value on binary32 bit pattern X."
  (declare (type u32 x))
  (wrap 32 (fabs :f32 x)))

(defun ultra-trig-core (x is-cos)
  "Pure-IEEE sinf (IS-COS=0) or cosf (IS-COS=1) on binary32 bit pattern X via f64 Cody-Waite
   pi/2 range reduction and 5-term minimax polynomial on [-pi/4, pi/4] (< 0.5 ULP in f32)."
  (declare (type u32 x) (type u8 is-cos))
  (when (or (fnan-p :f32 x) (finf-p :f32 x))
    (return-from ultra-trig-core #x7FC00000))
  (let* ((xd (fcvt :f64 :f32 :rne x))
         ;; q = round(xd * (2/pi)), 2/pi = 0x3FE45F306DC9C883
         (q (fcvt-to-int :f64 :rne (fmul :f64 :rne xd #x3FE45F306DC9C883) -2147483648 2147483647))
         (qf (int-to-f :f64 :rne q))
         ;; Cody-Waite reduction: r = (xd - q*pio2_hi) - q*pio2_lo
         (r1 (fsub :f64 :rne xd (fmul :f64 :rne qf #x3FF921FB54400000)))
         (r (fsub :f64 :rne r1 (fmul :f64 :rne qf #x3DD0B4611A626331)))
         (r2 (fmul :f64 :rne r r))
         (quad (logand (+ q is-cos) 3))
         (val 0))
    (declare (type u64 xd qf r1 r r2 val) (type s64 q) (type u32 quad))
    (if (= (logand quad 1) 0)
        ;; sin(r) = r + r * r2 * (c1 + r2*(c2 + r2*(c3 + r2*(c4 + r2*c5))))
        (let* ((p #xBE5AE64567F544E4)                                    ; -1/39916800
               (p (fadd :f64 :rne #x3EC71DE3A556C734 (fmul :f64 :rne r2 p))) ; +1/362880
               (p (fadd :f64 :rne #xBF2A01A01A01A01A (fmul :f64 :rne r2 p))) ; -1/5040
               (p (fadd :f64 :rne #x3F81111111111111 (fmul :f64 :rne r2 p))) ; +1/120
               (p (fadd :f64 :rne #xBFC5555555555555 (fmul :f64 :rne r2 p)))) ; -1/6
          (declare (type u64 p))
          (setq val (fadd :f64 :rne r (fmul :f64 :rne (fmul :f64 :rne r r2) p))))
        ;; cos(r) = 1 + r2 * (d1 + r2*(d2 + r2*(d3 + r2*(d4 + r2*d5))))
        (let* ((p #xBE927E4FB7789F5C)                                    ; -1/3628800
               (p (fadd :f64 :rne #x3EFA01A01A01A01A (fmul :f64 :rne r2 p))) ; +1/40320
               (p (fadd :f64 :rne #xBF56C16C16C16C17 (fmul :f64 :rne r2 p))) ; -1/720
               (p (fadd :f64 :rne #x3FA5555555555555 (fmul :f64 :rne r2 p))) ; +1/24
               (p (fadd :f64 :rne #xBFE0000000000000 (fmul :f64 :rne r2 p)))) ; -1/2
          (declare (type u64 p))
          (setq val (fadd :f64 :rne #x3FF0000000000000 (fmul :f64 :rne r2 p)))))
    (when (>= quad 2) (setq val (fneg :f64 val)))
    (wrap 32 (fcvt :f32 :f64 :rne val))))

(defun ultra-sinf (x)
  "IEEE 754 single-precision sine on binary32 bit pattern X."
  (declare (type u32 x))
  (ultra-trig-core x 0))

(defun ultra-cosf (x)
  "IEEE 754 single-precision cosine on binary32 bit pattern X."
  (declare (type u32 x))
  (ultra-trig-core x 1))

;;; ---- bulk memory operations (preserving exact [OPTN64-SIGS] bzero/bcopy schedules & plans) -------

(defultra "bzero" :ret :void :args ((dst :addr) (n :u32))
  :effects ((:writes dst n)) :inline (:fill dst n 0)
  :patterns (((subu 3 0 4) (slti 1 5 12) (bne 1 0 116) (sll 0 0 0) (andi 3 3 3)
              (beq 3 0 12) (subu 5 5 3) (swl 0 0 4) (addu 4 4 3))
             ((slti 1 5 12) (bne 1 0 116) (subu 3 0 4) (andi 3 3 3) (beq 3 0 12)
              (subu 5 5 3) (swl 0 0 4) (addu 4 4 3)))
  ;; n is signed in the guest's loop (blez): a negative one writes nothing
  (let ((p (ultra-phys dst (if (>= n #x80000000) 0 n))))
    (declare (type u32 p))
    (cond ((>= n #x80000000) (ultra-charge 4))
          ((= p #xFFFFFFFF) (ultra-decline))
          (t (dotimes (i n) (ultra-wr8 (+ p i) 0))
             (ultra-charge (+ 12 (ash n -2)))))))

(defultra "bcopy" :ret :void :args ((src :addr) (dst :addr) (n :u32)) :install :thunk
  :effects ((:writes dst n) (:reads src n)) :inline (:move dst src n)
  :patterns (((beq 6 0 108) (addu 7 5 0) (beq 4 5 100) (sll 0 0 0) (slt 1 5 4) (bne 1 0 28)
              (sll 0 0 0) (add 2 4 6) (slt 1 5 2) (beq 1 0 12) (sll 0 0 0) (beq 0 0 368))
             ((beq 6 0 104) (or 7 5 0) (beq 4 5 96) (slt 1 5 4) (bnel 1 0 32) (slti 1 6 16)
              (add 2 4 6) (slt 1 5 2) (beql 1 0 16) (slti 1 6 16) (beq 0 0 364)))
  ;; overlap as the guest's: forward copy unless dst is inside the source
  (let ((ps (ultra-phys src (if (>= n #x80000000) 0 n)))
        (pd (ultra-phys dst (if (>= n #x80000000) 0 n))))
    (declare (type u32 ps pd))
    (cond ((or (= n 0) (>= n #x80000000) (= src dst)) (ultra-charge 4))
          ((or (= ps #xFFFFFFFF) (= pd #xFFFFFFFF)) (ultra-decline))
          ((and (> pd ps) (< pd (+ ps n)))
           (dotimes (i n)
             (let ((k (- n 1 i)))
               (declare (type u32 k))
               (ultra-wr8 (+ pd k) (ultra-rd8 (+ ps k)))))
           (ultra-charge (+ 16 (ash n -1))))
          (t
           (dotimes (i n) (ultra-wr8 (+ pd i) (ultra-rd8 (+ ps i))))
           (ultra-charge (+ 16 (ash n -1)))))))

(defultra "bcmp" :ret :i32 :args ((s1 :addr) (s2 :addr) (n :u32))
  :effects ((:reads s1 n) (:reads s2 n))
  (let ((p1 (ultra-phys s1 (if (>= n #x80000000) 0 n)))
        (p2 (ultra-phys s2 (if (>= n #x80000000) 0 n))))
    (declare (type u32 p1 p2))
    (cond ((or (= n 0) (>= n #x80000000) (= s1 s2))
           (ultra-charge 4)
           0)
          ((or (= p1 #xFFFFFFFF) (= p2 #xFFFFFFFF))
           (ultra-decline)
           0)
          (t
           (let ((res 0))
             (declare (type u32 res))
             (dotimes (i n)
               (let ((a (ultra-rd8 (+ p1 i))) (b (ultra-rd8 (+ p2 i))))
                 (declare (type u8 a b))
                 (when (/= a b)
                   (setq res (wrap 32 (- a b)))
                   (return))))
             (ultra-charge (+ 10 (ash n -1)))
             res)))))

(defultra "memcpy" :ret :addr :args ((dst :addr) (src :addr) (n :u32))
  :effects ((:writes dst n) (:reads src n)) :inline (:move dst src n)
  (let ((ps (ultra-phys src n)) (pd (ultra-phys dst n)))
    (declare (type u32 ps pd))
    (cond ((= n 0) (ultra-charge 4) dst)
          ((or (= ps #xFFFFFFFF) (= pd #xFFFFFFFF)) (ultra-decline) dst)
          (t
           (dotimes (i n) (ultra-wr8 (+ pd i) (ultra-rd8 (+ ps i))))
           (ultra-charge (+ 12 (ash n -1)))
           dst))))

(defultra "memmove" :ret :addr :args ((dst :addr) (src :addr) (n :u32))
  :effects ((:writes dst n) (:reads src n)) :inline (:move dst src n)
  (let ((ps (ultra-phys src n)) (pd (ultra-phys dst n)))
    (declare (type u32 ps pd))
    (cond ((or (= n 0) (= src dst)) (ultra-charge 4) dst)
          ((or (= ps #xFFFFFFFF) (= pd #xFFFFFFFF)) (ultra-decline) dst)
          ((and (> pd ps) (< pd (+ ps n)))
           (dotimes (i n)
             (let ((k (- n 1 i)))
               (declare (type u32 k))
               (ultra-wr8 (+ pd k) (ultra-rd8 (+ ps k)))))
           (ultra-charge (+ 14 (ash n -1)))
           dst)
          (t
           (dotimes (i n) (ultra-wr8 (+ pd i) (ultra-rd8 (+ ps i))))
           (ultra-charge (+ 14 (ash n -1)))
           dst))))

(defultra "memset" :ret :addr :args ((dst :addr) (c :i32) (n :u32))
  :effects ((:writes dst n)) :inline (:fill dst n c)
  (let ((pd (ultra-phys dst n)) (b (wrap 8 c)))
    (declare (type u32 pd) (type u8 b))
    (cond ((= n 0) (ultra-charge 4) dst)
          ((= pd #xFFFFFFFF) (ultra-decline) dst)
          (t
           (dotimes (i n) (ultra-wr8 (+ pd i) b))
           (ultra-charge (+ 10 (ash n -2)))
           dst))))

;;; ---- string routines -----------------------------------------------------------------------------

(defultra "strlen" :ret :u32 :args ((s :addr)) :effects :none
  (let ((p (ultra-vtop cpu s)))
    (declare (type u32 p))
    (if (or (= p #xFFFFFFFF) (>= p *ultra-ram*))
        (progn (ultra-decline) 0)
        (let ((len 0))
          (declare (type u32 len))
          (loop while (and (< (+ p len) *ultra-ram*) (/= (ultra-rd8 (+ p len)) 0)) do
            (setq len (+ len 1)))
          (ultra-charge (+ 6 (* len 2)))
          len))))

(defultra "strchr" :ret :addr :args ((s :addr) (c :i32)) :effects :none
  (let ((p (ultra-vtop cpu s)) (ch (wrap 8 c)))
    (declare (type u32 p) (type u8 ch))
    (if (or (= p #xFFFFFFFF) (>= p *ultra-ram*))
        (progn (ultra-decline) 0)
        (let ((i 0) (found 0))
          (declare (type u32 i found))
          (loop while (< (+ p i) *ultra-ram*) do
            (let ((b (ultra-rd8 (+ p i))))
              (declare (type u8 b))
              (when (= b ch)
                (setq found (wrap 32 (+ s i)))
                (return))
              (when (= b 0) (return))
              (setq i (+ i 1))))
          (ultra-charge (+ 8 (* i 2)))
          found))))

(defultra "strcmp" :ret :i32 :args ((s1 :addr) (s2 :addr)) :effects :none
  (let ((p1 (ultra-vtop cpu s1)) (p2 (ultra-vtop cpu s2)))
    (declare (type u32 p1 p2))
    (if (or (= p1 #xFFFFFFFF) (= p2 #xFFFFFFFF) (>= p1 *ultra-ram*) (>= p2 *ultra-ram*))
        (progn (ultra-decline) 0)
        (let ((i 0) (diff 0))
          (declare (type u32 i diff))
          (loop while (and (< (+ p1 i) *ultra-ram*) (< (+ p2 i) *ultra-ram*)) do
            (let ((a (ultra-rd8 (+ p1 i))) (b (ultra-rd8 (+ p2 i))))
              (declare (type u8 a b))
              (when (or (/= a b) (= a 0))
                (setq diff (wrap 32 (- a b)))
                (return))
              (setq i (+ i 1))))
          (ultra-charge (+ 8 (* i 3)))
          diff))))

(defultra "strcpy" :ret :addr :args ((dst :addr) (src :addr))
  (let ((pd (ultra-vtop cpu dst)) (ps (ultra-vtop cpu src)))
    (declare (type u32 pd ps))
    (if (or (= pd #xFFFFFFFF) (= ps #xFFFFFFFF) (>= pd *ultra-ram*) (>= ps *ultra-ram*))
        (progn (ultra-decline) dst)
        (let ((i 0))
          (declare (type u32 i))
          (loop while (and (< (+ pd i) *ultra-ram*) (< (+ ps i) *ultra-ram*)) do
            (let ((b (ultra-rd8 (+ ps i))))
              (declare (type u8 b))
              (ultra-wr8 (+ pd i) b)
              (setq i (+ i 1))
              (when (= b 0) (return))))
          (ultra-charge (+ 8 (* i 3)))
          dst))))

(defultra "strncpy" :ret :addr :args ((dst :addr) (src :addr) (n :u32))
  (let ((pd (ultra-phys dst n)) (ps (ultra-vtop cpu src)))
    (declare (type u32 pd ps))
    (cond ((= n 0) (ultra-charge 4) dst)
          ((or (= pd #xFFFFFFFF) (= ps #xFFFFFFFF) (>= ps *ultra-ram*)) (ultra-decline) dst)
          (t
           (let ((ended 0))
             (declare (type u8 ended))
             (dotimes (i n)
               (if (= ended 1)
                   (ultra-wr8 (+ pd i) 0)
                   (let ((b (if (< (+ ps i) *ultra-ram*) (ultra-rd8 (+ ps i)) 0)))
                     (declare (type u8 b))
                     (ultra-wr8 (+ pd i) b)
                     (when (= b 0) (setq ended 1)))))
             (ultra-charge (+ 10 (* n 2)))
             dst)))))

;;; ---- sprintf formatter (O32 varargs from slot 2 onward) ------------------------------------------

(defun ultra-vararg-u32 (cpu slot)
  "Read O32 variadic 32-bit argument at SLOT (2..3 from a2..a3, >=4 from sp+4*slot)."
  (declare (type mips cpu) (type u32 slot))
  (if (< slot 4)
      (wrap 32 (aref (mips-gpr cpu) (+ 4 slot)))
      (ultra-stack-u32 cpu (* slot 4))))

(defun ultra-vararg-u64 (cpu slot)
  "Read O32 variadic 64-bit argument at even SLOT."
  (declare (type mips cpu) (type u32 slot))
  (if (<= (+ slot 2) 4)
      (logior (ash (wrap 32 (aref (mips-gpr cpu) (+ 4 slot))) 32)
              (wrap 32 (aref (mips-gpr cpu) (+ 5 slot))))
      (ultra-stack-u64 cpu (* slot 4))))

(defun ultra-fmt-uint (buf val base upper)
  "Format unsigned 64-bit VAL in BASE (8, 10, 16) into BUF (reversed) -> digit count."
  (declare (type (simple-array u8 (32)) buf) (type u64 val) (type u32 base) (type u8 upper))
  (if (= val 0)
      (progn (setf (aref buf 0) 48) 1)
      (let ((n 0) (v val))
        (declare (type u32 n) (type u64 v))
        (loop while (and (> v 0) (< n 32)) do
          (let ((d (wrap 8 (mod v base))))
            (declare (type u8 d))
            (setf (aref buf n)
                  (if (< d 10) (+ 48 d) (+ (if (= upper 1) 65 97) (- d 10))))
            (setq v (floor v base) n (+ n 1))))
        n)))

(defultra "sprintf" :ret :i32 :args ((dst :addr) (fmt :addr)) :variadic 1
  (let ((pd (ultra-vtop cpu dst)) (pf (ultra-vtop cpu fmt)))
    (declare (type u32 pd pf))
    (if (or (= pd #xFFFFFFFF) (= pf #xFFFFFFFF) (>= pd *ultra-ram*) (>= pf *ultra-ram*))
        (progn (ultra-decline) 0)
        (let ((out 0) (fi 0) (slot 2)
              (digs (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0)))
          (declare (type u32 out fi slot))
          (loop while (and (< (+ pf fi) *ultra-ram*) (< (+ pd out 1) *ultra-ram*)) do
            (let ((ch (ultra-rd8 (+ pf fi))))
              (declare (type u8 ch))
              (when (= ch 0) (return))
              (setq fi (+ fi 1))
              (if (/= ch 37) ; '%'
                  (progn (ultra-wr8 (+ pd out) ch) (setq out (+ out 1)))
                  ;; Parse flags, width, precision, length, specifier
                  (let ((left 0) (zero 0) (plus 0) (space 0) (width 0) (prec -1) (is-ll 0) (spec 0))
                    (declare (type u8 left zero plus space is-ll spec) (type u32 width) (type s32 prec))
                    (loop while (< (+ pf fi) *ultra-ram*) do
                      (let ((c (ultra-rd8 (+ pf fi))))
                        (declare (type u8 c))
                        (cond ((= c 45) (setq left 1 fi (+ fi 1)))   ; '-'
                              ((= c 48) (setq zero 1 fi (+ fi 1)))   ; '0'
                              ((= c 43) (setq plus 1 fi (+ fi 1)))   ; '+'
                              ((= c 32) (setq space 1 fi (+ fi 1)))  ; ' '
                              (t (return)))))
                    (loop while (< (+ pf fi) *ultra-ram*) do
                      (let ((c (ultra-rd8 (+ pf fi))))
                        (declare (type u8 c))
                        (if (and (>= c 48) (<= c 57))
                            (setq width (+ (* width 10) (- c 48)) fi (+ fi 1))
                            (return))))
                    (when (and (< (+ pf fi) *ultra-ram*) (= (ultra-rd8 (+ pf fi)) 46)) ; '.'
                      (setq fi (+ fi 1) prec 0)
                      (loop while (< (+ pf fi) *ultra-ram*) do
                        (let ((c (ultra-rd8 (+ pf fi))))
                          (declare (type u8 c))
                          (if (and (>= c 48) (<= c 57))
                              (setq prec (+ (* prec 10) (- c 48)) fi (+ fi 1))
                              (return)))))
                    ;; Length modifiers: h, l, ll
                    (loop while (< (+ pf fi) *ultra-ram*) do
                      (let ((c (ultra-rd8 (+ pf fi))))
                        (declare (type u8 c))
                        (cond ((= c 108) (setq is-ll (+ is-ll 1) fi (+ fi 1))) ; 'l'
                              ((= c 104) (setq fi (+ fi 1)))                   ; 'h'
                              (t (return)))))
                    (when (< (+ pf fi) *ultra-ram*)
                      (setq spec (ultra-rd8 (+ pf fi)) fi (+ fi 1)))
                    (cond
                      ((= spec 37) ; '%%'
                       (ultra-wr8 (+ pd out) 37) (setq out (+ out 1)))
                      ((= spec 99) ; '%c'
                       (let ((v (wrap 8 (ultra-vararg-u32 cpu slot))))
                         (declare (type u8 v))
                         (setq slot (+ slot 1))
                         (when (and (= left 0) (> width 1))
                           (dotimes (k (- width 1))
                             (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 32) (setq out (+ out 1)))))
                         (ultra-wr8 (+ pd out) v) (setq out (+ out 1))
                         (when (and (= left 1) (> width 1))
                           (dotimes (k (- width 1))
                             (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 32) (setq out (+ out 1)))))))
                      ((= spec 115) ; '%s'
                       (let* ((sva (ultra-vararg-u32 cpu slot))
                              (spa (if (/= sva 0) (ultra-vtop cpu sva) #xFFFFFFFF))
                              (slen 0))
                         (declare (type u32 sva spa slen))
                         (setq slot (+ slot 1))
                         (when (and (/= spa #xFFFFFFFF) (< spa *ultra-ram*))
                           (loop while (and (< (+ spa slen) *ultra-ram*) (/= (ultra-rd8 (+ spa slen)) 0)
                                            (or (< prec 0) (< slen (wrap 32 prec)))) do
                             (setq slen (+ slen 1))))
                         (let ((pad (if (> width slen) (- width slen) 0)))
                           (declare (type u32 pad))
                           (when (= left 0)
                             (dotimes (k pad)
                               (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 32) (setq out (+ out 1)))))
                           (when (and (/= spa #xFFFFFFFF) (< spa *ultra-ram*))
                             (dotimes (k slen)
                               (when (< (+ pd out 1) *ultra-ram*)
                                 (ultra-wr8 (+ pd out) (ultra-rd8 (+ spa k)))
                                 (setq out (+ out 1)))))
                           (when (= left 1)
                             (dotimes (k pad)
                               (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 32) (setq out (+ out 1))))))))
                      ((or (= spec 100) (= spec 105) (= spec 117) (= spec 120) (= spec 88) (= spec 111) (= spec 112))
                       (let ((signed-p (if (or (= spec 100) (= spec 105)) 1 0))
                             (base (cond ((or (= spec 120) (= spec 88) (= spec 112)) 16)
                                         ((= spec 111) 8)
                                         (t 10)))
                             (upper (if (= spec 88) 1 0))
                             (uval 0)
                             (sign-ch 0))
                         (declare (type u8 signed-p upper sign-ch) (type u32 base) (type u64 uval))
                         (if (>= is-ll 2)
                             (progn
                               (setq slot (logand (+ slot 1) (lognot 1)))
                               (let ((raw (ultra-vararg-u64 cpu slot)))
                                 (declare (type u64 raw))
                                 (setq slot (+ slot 2))
                                 (if (and (= signed-p 1) (< (sext 64 raw) 0))
                                     (setq sign-ch 45 uval (wrap 64 (- 0 raw)))
                                     (setq uval raw))))
                             (let ((raw (ultra-vararg-u32 cpu slot)))
                               (declare (type u32 raw))
                               (setq slot (+ slot 1))
                               (if (and (= signed-p 1) (< (sext 32 raw) 0))
                                   (setq sign-ch 45 uval (wrap 32 (- 0 raw)))
                                   (setq uval raw))))
                         (when (and (= signed-p 1) (= sign-ch 0))
                           (cond ((= plus 1) (setq sign-ch 43))
                                 ((= space 1) (setq sign-ch 32))))
                         (let* ((nd (ultra-fmt-uint digs uval base upper))
                                (tot (+ nd (if (/= sign-ch 0) 1 0)))
                                (pad (if (> width tot) (- width tot) 0))
                                (pad-ch (if (and (= zero 1) (= left 0)) 48 32)))
                           (declare (type u32 nd tot pad) (type u8 pad-ch))
                           (when (and (= left 0) (= pad-ch 32))
                             (dotimes (k pad)
                               (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 32) (setq out (+ out 1)))))
                           (when (and (/= sign-ch 0) (< (+ pd out 1) *ultra-ram*))
                             (ultra-wr8 (+ pd out) sign-ch) (setq out (+ out 1)))
                           (when (and (= left 0) (= pad-ch 48))
                             (dotimes (k pad)
                               (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 48) (setq out (+ out 1)))))
                           (dotimes (k nd)
                             (when (< (+ pd out 1) *ultra-ram*)
                               (ultra-wr8 (+ pd out) (aref digs (- nd 1 k)))
                               (setq out (+ out 1))))
                           (when (= left 1)
                             (dotimes (k pad)
                               (when (< (+ pd out 1) *ultra-ram*) (ultra-wr8 (+ pd out) 32) (setq out (+ out 1))))))))
                      (t nil))))))
          (when (< (+ pd out) *ultra-ram*) (ultra-wr8 (+ pd out) 0))
          (ultra-charge (+ 40 (* out 4)))
          out))))

;;; ---- floating-point math routines ----------------------------------------------------------------

(defultra "sinf" :ret :f32 :args ((x :f32)) :effects :none
  (ultra-charge 48)
  (ultra-sinf x))

(defultra "cosf" :ret :f32 :args ((x :f32)) :effects :none
  (ultra-charge 48)
  (ultra-cosf x))

;; [ULTRALIB] / IDO sqrtf.s: single-instruction VR4300 FPU leaf
(defultra "sqrtf" :ret :f32 :args ((x :f32)) :install :inline :effects :none
  :patterns (((sqrt.s 0 12) (jr 31) (sll 0 0 0))
             ((jr 31) (sqrt.s 0 12)))
  (ultra-charge 4)
  (ultra-sqrtf x))

;; [ULTRALIB] / IDO fabsf.s: single-instruction VR4300 FPU leaf
(defultra "fabsf" :ret :f32 :args ((x :f32)) :install :inline :effects :none
  :patterns (((abs.s 0 12) (jr 31) (sll 0 0 0))
             ((jr 31) (abs.s 0 12)))
  (ultra-charge 3)
  (ultra-fabsf x))

;;; ---- SGI IDO 64-bit integer helpers ([ULTRALIB] src/libc/ll.c, verified MIPS III leaves) ---------

(defultra "__ll_lshift" :ret :u64 :args ((a :u64) (s :u32)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsllv %r3 %r1 6) (dsra32 2 %r3 0) (dsll32 3 %r3 0) (dsra32 3 3 0) (jr 31) (sll 0 0 0))
  (ultra-charge 10)
  (wrap 64 (ash a (logand s 63))))

(defultra "__ll_rshift" :ret :i64 :args ((a :i64) (s :u32)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsrav %r3 %r1 6) (dsra32 2 %r3 0) (dsll32 3 %r3 0) (dsra32 3 3 0) (jr 31) (sll 0 0 0))
  (ultra-charge 10)
  (wrap 64 (ash (sext 64 a) (- (logand s 63)))))

(defultra "__ull_rshift" :ret :u64 :args ((a :u64) (s :u32)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsrlv %r3 %r1 6) (dsra32 2 %r3 0) (dsll32 3 %r3 0) (dsra32 3 3 0) (jr 31) (sll 0 0 0))
  (ultra-charge 10)
  (wrap 64 (ash a (- (logand s 63)))))

(defultra "__ll_mul" :ret :u64 :args ((a :u64) (b :u64)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsll32 %r3 6 0) (dsll32 %r4 7 0) (dsrl32 %r4 %r4 0) (or %r3 %r3 %r4)
            (dmultu %r1 %r3) (mflo %r5) (dsra32 2 %r5 0) (dsll32 3 %r5 0) (dsra32 3 3 0)
            (jr 31) (sll 0 0 0))
  (ultra-charge 15)
  (wrap 64 (* a b)))

(defultra "__ll_div" :ret :i64 :args ((a :i64) (b :i64)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsll32 %r3 6 0) (dsll32 %r4 7 0) (dsrl32 %r4 %r4 0) (or %r3 %r3 %r4)
            (ddiv %r1 %r3) (mflo %r5) (dsra32 2 %r5 0) (dsll32 3 %r5 0) (dsra32 3 3 0)
            (jr 31) (sll 0 0 0))
  (ultra-charge 40)
  (let ((sa (sext 64 a)) (sb (sext 64 b)))
    (declare (type s64 sa sb))
    (cond ((= sb 0) 0)
          ((and (= sa (- (ash 1 63))) (= sb -1)) (wrap 64 sa))
          (t (wrap 64 (truncate sa sb))))))

(defultra "__ull_div" :ret :u64 :args ((a :u64) (b :u64)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsll32 %r3 6 0) (dsll32 %r4 7 0) (dsrl32 %r4 %r4 0) (or %r3 %r3 %r4)
            (ddivu %r1 %r3) (mflo %r5) (dsra32 2 %r5 0) (dsll32 3 %r5 0) (dsra32 3 3 0)
            (jr 31) (sll 0 0 0))
  (ultra-charge 40)
  (if (= b 0) 0 (wrap 64 (floor a b))))

(defultra "__ll_rem" :ret :i64 :args ((a :i64) (b :i64)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsll32 %r3 6 0) (dsll32 %r4 7 0) (dsrl32 %r4 %r4 0) (or %r3 %r3 %r4)
            (ddiv %r1 %r3) (mfhi %r5) (dsra32 2 %r5 0) (dsll32 3 %r5 0) (dsra32 3 3 0)
            (jr 31) (sll 0 0 0))
  (ultra-charge 40)
  (let ((sa (sext 64 a)) (sb (sext 64 b)))
    (declare (type s64 sa sb))
    (cond ((= sb 0) 0)
          ((and (= sa (- (ash 1 63))) (= sb -1)) 0)
          (t (wrap 64 (rem sa sb))))))

(defultra "__ull_rem" :ret :u64 :args ((a :u64) (b :u64)) :install :inline :effects :none
  :pattern ((dsll32 %r1 4 0) (dsll32 %r2 5 0) (dsrl32 %r2 %r2 0) (or %r1 %r1 %r2)
            (dsll32 %r3 6 0) (dsll32 %r4 7 0) (dsrl32 %r4 %r4 0) (or %r3 %r3 %r4)
            (ddivu %r1 %r3) (mfhi %r5) (dsra32 2 %r5 0) (dsll32 3 %r5 0) (dsra32 3 3 0)
            (jr 31) (sll 0 0 0))
  (ultra-charge 40)
  (if (= b 0) 0 (wrap 64 (mod a b))))
