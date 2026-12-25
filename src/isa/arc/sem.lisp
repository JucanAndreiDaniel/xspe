;;;; sem.lisp - ARC register, flag, AUX, memory, ALU and control semantics helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [ARCISA] ARCompact / ARCv2 Programmer's Reference Manual and [BINUTILS]
;;;; opcodes/arc-tbl.h, opcodes/arc-opc.c, opcodes/arc-dis.c.

(in-package :isa.arc)

;;; ---- Register, short-register and immediate helpers -----------------------

(defun arc-short-reg (v)
  "Decode 3-bit short register number: 0..3 -> r0..r3, 4..7 -> r12..r15."
  (declare (type (unsigned-byte 8) v))
  (if (< v 4) v (+ v 8)))

(defun arc-simm3s (v)
  "Decode 3-bit signed immediate SIMM3_5_S: 7 -> -1, 0..6 -> 0..6."
  (declare (type (unsigned-byte 8) v))
  (if (= v 7) -1 v))

(defun arc-r (cpu idx)
  "Read ARC register IDX (0..63). r62 reads LIMM0; r63 reads PCL (pc & ~3)."
  (declare (type arc cpu) (type (unsigned-byte 8) idx))
  (cond ((= idx 62) (arc-limm0 cpu))
        ((= idx 63) (logand (arc-pc cpu) #xFFFFFFFC))
        (t (aref (arc-gpr cpu) (logand idx 63)))))

(defun arc-w (cpu idx val)
  "Write ARC register IDX (0..63). Writes to r62 (LIMM/ZA) and r63 (PCL) are ignored."
  (declare (type arc cpu) (type (unsigned-byte 8) idx) (type (unsigned-byte 32) val))
  (unless (or (= idx 62) (= idx 63))
    (setf (aref (arc-gpr cpu) (logand idx 63)) (wrap 32 val)))
  nil)

;;; ---- STATUS32 flags (Z=11 N=10 C=9 V=8) and condition codes ---------------

(defun arc-set-zn (cpu res)
  "Update Z (bit 11) and N (bit 10) from 32-bit RES."
  (declare (type arc cpu) (type (unsigned-byte 32) res))
  (let* ((r (wrap 32 res))
         (z (if (= r 0) #x800 0))
         (n (if (/= (bit-at r 31) 0) #x400 0)))
    (setf (arc-status cpu) (logior (logand (arc-status cpu) (lognot #xC00)) z n))
    nil))

(defun arc-set-znc (cpu res c)
  "Update Z (11), N (10) and C (9) from 32-bit RES and 1-bit C."
  (declare (type arc cpu) (type (unsigned-byte 32) res) (type (unsigned-byte 8) c))
  (let* ((r (wrap 32 res))
         (z (if (= r 0) #x800 0))
         (n (if (/= (bit-at r 31) 0) #x400 0))
         (cb (if (/= c 0) #x200 0)))
    (setf (arc-status cpu) (logior (logand (arc-status cpu) (lognot #xE00)) z n cb))
    nil))

(defun arc-set-zncv (cpu res c v)
  "Update Z (11), N (10), C (9) and V (8)."
  (declare (type arc cpu) (type (unsigned-byte 32) res) (type (unsigned-byte 8) c v))
  (let* ((r (wrap 32 res))
         (z (if (= r 0) #x800 0))
         (n (if (/= (bit-at r 31) 0) #x400 0))
         (cb (if (/= c 0) #x200 0))
         (vb (if (/= v 0) #x100 0)))
    (setf (arc-status cpu) (logior (logand (arc-status cpu) (lognot #xF00)) z n cb vb))
    nil))

(defun arc-cond-p (cpu cc)
  "Evaluate 5-bit ARC condition code CC against STATUS32 Z/N/C/V."
  (declare (type arc cpu) (type (unsigned-byte 8) cc))
  (let* ((st (arc-status cpu))
         (z (bit-at st 11))
         (n (bit-at st 10))
         (c (bit-at st 9))
         (v (bit-at st 8)))
    (case cc
      (0  t)                            ; AL / RA
      (1  (= z 1))                      ; EQ / Z
      (2  (= z 0))                      ; NE / NZ
      (3  (= n 0))                      ; PL / P
      (4  (= n 1))                      ; MI / N
      (5  (= c 1))                      ; CS / C / LO
      (6  (= c 0))                      ; CC / NC / HS
      (7  (= v 1))                      ; VS / V
      (8  (= v 0))                      ; VC / NV
      (9  (and (= z 0) (= n v)))        ; GT
      (10 (= n v))                      ; GE
      (11 (/= n v))                     ; LT
      (12 (or (= z 1) (/= n v)))        ; LE
      (13 (and (= c 0) (= z 0)))        ; HI
      (14 (or (= c 1) (= z 1)))         ; LS
      (15 (and (= n 0) (= z 0)))        ; PNZ
      (t  nil))))

;;; ---- Control-flow helpers (with optional delay slot) ----------------------

(defun arc-pcl (cpu)
  (declare (type arc cpu))
  (logand (arc-pc cpu) #xFFFFFFFC))

(defun arc-branch (cpu target dd)
  "Branch to TARGET; if DD=1, defer until after the delay-slot instruction."
  (declare (type arc cpu) (type (unsigned-byte 32) target) (type (unsigned-byte 8) dd))
  (let ((t32 (wrap 32 target)))
    (if (/= dd 0)
        (setf (arc-dly cpu) 1
              (arc-dtarget cpu) t32
              (arc-bta cpu) t32
              (arc-dtaken cpu) 1
              (arc-dcall cpu) 0)
        (setf (arc-npc cpu) t32)))
  nil)

(defun arc-call (cpu target dd)
  "Call TARGET, linking return address into blink (r31). If DD=1, link after delay slot."
  (declare (type arc cpu) (type (unsigned-byte 32) target) (type (unsigned-byte 8) dd))
  (let ((t32 (wrap 32 target)))
    (if (/= dd 0)
        (setf (arc-dly cpu) 1
              (arc-dtarget cpu) t32
              (arc-bta cpu) t32
              (arc-dtaken cpu) 1
              (arc-dcall cpu) 1)
        (progn (arc-w cpu 31 (arc-npc cpu))
               (setf (arc-npc cpu) t32))))
  nil)

;;; ---- Memory load/store helpers (with MMU translation, zz, xx, aa) ---------

(defun arc-mem-r8 (cpu va)
  (declare (type arc cpu) (type (unsigned-byte 32) va))
  (let ((pa (arc-mmu-translate cpu va 0)))
    (if (/= (arc-exc cpu) +exc-none+) 0 (with-isa (arc32) (mem 8 pa)))))

(defun arc-mem-r16 (cpu va)
  (declare (type arc cpu) (type (unsigned-byte 32) va))
  (let ((pa (arc-mmu-translate cpu va 0)))
    (if (/= (arc-exc cpu) +exc-none+) 0 (with-isa (arc32) (mem 16 pa)))))

(defun arc-mem-r32 (cpu va)
  (declare (type arc cpu) (type (unsigned-byte 32) va))
  (let ((pa (arc-mmu-translate cpu va 0)))
    (if (/= (arc-exc cpu) +exc-none+) 0 (with-isa (arc32) (mem 32 pa)))))

(defun arc-mem-w8 (cpu va val)
  (declare (type arc cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) val))
  (let ((pa (arc-mmu-translate cpu va 1)))
    (when (= (arc-exc cpu) +exc-none+)
      (with-isa (arc32) (set-mem 8 pa val))))
  0)

(defun arc-mem-w16 (cpu va val)
  (declare (type arc cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 16) val))
  (let ((pa (arc-mmu-translate cpu va 1)))
    (when (= (arc-exc cpu) +exc-none+)
      (with-isa (arc32) (set-mem 16 pa val))))
  0)

(defun arc-mem-w32 (cpu va val)
  (declare (type arc cpu) (type (unsigned-byte 32) va val))
  (let ((pa (arc-mmu-translate cpu va 1)))
    (when (= (arc-exc cpu) +exc-none+)
      (with-isa (arc32) (set-mem 32 pa val))))
  0)

(defun arc-eff-addr (cpu base-idx base-val off zz aa)
  "Compute effective address and perform pre/post-increment writeback when AA=1/2."
  (declare (type arc cpu) (type (unsigned-byte 8) base-idx zz aa)
           (type (unsigned-byte 32) base-val off))
  (let* ((scale (cond ((= aa 3) (case zz (1 0) (2 1) (t 2))) (t 0)))
         (disp (wrap 32 (ash off scale)))
         (sum (wrap 32 (+ base-val disp))))
    (cond ((= aa 1)                     ; .a / .aw pre-increment
           (when (< base-idx 62) (arc-w cpu base-idx sum))
           sum)
          ((= aa 2)                     ; .ab post-increment
           (when (< base-idx 62) (arc-w cpu base-idx sum))
           base-val)
          (t sum))))

(defun arc-do-load (cpu dst base-idx base-val off zz xx aa)
  "Load byte/halfword/word (ZZ=1/2/0), sign-extending if XX=1, with AA mode."
  (declare (type arc cpu) (type (unsigned-byte 8) dst base-idx zz xx aa)
           (type (unsigned-byte 32) base-val off))
  (let* ((addr (arc-eff-addr cpu base-idx base-val off zz aa))
         (val (case zz
                (1 (let ((b (arc-mem-r8 cpu addr)))
                     (if (/= xx 0) (wrap 32 (sext 8 b)) b)))
                (2 (let ((h (arc-mem-r16 cpu addr)))
                     (if (/= xx 0) (wrap 32 (sext 16 h)) h)))
                (t (arc-mem-r32 cpu addr)))))
    (when (= (arc-exc cpu) +exc-none+)
      (arc-w cpu dst val)))
  nil)

(defun arc-do-store (cpu val base-idx base-val off zz aa)
  "Store byte/halfword/word (ZZ=1/2/0) with AA writeback/scaling mode."
  (declare (type arc cpu) (type (unsigned-byte 8) base-idx zz aa)
           (type (unsigned-byte 32) val base-val off))
  (let ((addr (arc-eff-addr cpu base-idx base-val off zz aa)))
    (case zz
      (1 (arc-mem-w8 cpu addr (wrap 8 val)))
      (2 (arc-mem-w16 cpu addr (wrap 16 val)))
      (t (arc-mem-w32 cpu addr (wrap 32 val)))))
  nil)

;;; ---- Arithmetic, saturation, bit, multiply and divide helpers -------------

(defun arc-add32 (cpu dst b c cin ff)
  (declare (type arc cpu) (type (unsigned-byte 8) dst cin ff)
           (type (unsigned-byte 32) b c))
  (let* ((sum (+ b c cin))
         (res (wrap 32 sum))
         (cout (if (> sum #xFFFFFFFF) 1 0))
         (sb (bit-at b 31))
         (sc (bit-at c 31))
         (sr (bit-at res 31))
         (ov (if (and (= sb sc) (/= sr sb)) 1 0)))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-zncv cpu res cout ov))
    nil))

(defun arc-sub32 (cpu dst b c bin ff)
  "Compute B - C - BIN. ARC carry flag on subtract is borrow (1 when B < C + BIN)."
  (declare (type arc cpu) (type (unsigned-byte 8) dst bin ff)
           (type (unsigned-byte 32) b c))
  (let* ((sub (+ c bin))
         (res (wrap 32 (- b sub)))
         (borrow (if (< b sub) 1 0))
         (sb (bit-at b 31))
         (sc (bit-at c 31))
         (sr (bit-at res 31))
         (ov (if (and (/= sb sc) (/= sr sb)) 1 0)))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-zncv cpu res borrow ov))
    nil))

(defun arc-adds32 (cpu dst b c cin ff)
  "Signed 32-bit saturating add (ADDS / ADCS)."
  (declare (type arc cpu) (type (unsigned-byte 8) dst cin ff)
           (type (unsigned-byte 32) b c))
  (let* ((s (+ (sext 32 b) (sext 32 c) cin))
         (sat (cond ((> s 2147483647) 2147483647)
                    ((< s -2147483648) -2147483648)
                    (t s)))
         (ov (if (/= s sat) 1 0))
         (res (wrap 32 sat)))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-zncv cpu res 0 ov))
    nil))

(defun arc-subs32 (cpu dst b c bin ff)
  "Signed 32-bit saturating subtract (SUBS / SBCS)."
  (declare (type arc cpu) (type (unsigned-byte 8) dst bin ff)
           (type (unsigned-byte 32) b c))
  (let* ((s (- (sext 32 b) (sext 32 c) bin))
         (sat (cond ((> s 2147483647) 2147483647)
                    ((< s -2147483648) -2147483648)
                    (t s)))
         (ov (if (/= s sat) 1 0))
         (res (wrap 32 sat)))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-zncv cpu res 0 ov))
    nil))

(defun arc-logic32 (cpu dst res ff)
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) res))
  (let ((r (wrap 32 res)))
    (arc-w cpu dst r)
    (when (/= ff 0) (arc-set-zn cpu r))
    nil))

(defun arc-asl32 (cpu dst b sh ff)
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) b sh))
  (let* ((n (logand sh 31))
         (res (wrap 32 (ash b n)))
         (c (if (= n 0) (bit-at (arc-status cpu) 9) (bit-at b (- 32 n)))))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-znc cpu res c))
    nil))

(defun arc-lsr32 (cpu dst b sh ff)
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) b sh))
  (let* ((n (logand sh 31))
         (res (ash (wrap 32 b) (- n)))
         (c (if (= n 0) (bit-at (arc-status cpu) 9) (bit-at b (- n 1)))))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-znc cpu res c))
    nil))

(defun arc-asr32 (cpu dst b sh ff)
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) b sh))
  (let* ((n (logand sh 31))
         (res (wrap 32 (ash (sext 32 b) (- n))))
         (c (if (= n 0) (bit-at (arc-status cpu) 9) (bit-at b (- n 1)))))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-znc cpu res c))
    nil))

(defun arc-ror32 (cpu dst b sh ff)
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) b sh))
  (let* ((n (logand sh 31))
         (v (wrap 32 b))
         (res (if (= n 0) v (logior (ash v (- n)) (wrap 32 (ash v (- 32 n))))))
         (c (if (= n 0) (bit-at (arc-status cpu) 9) (bit-at v (- n 1)))))
    (arc-w cpu dst res)
    (when (/= ff 0) (arc-set-znc cpu res c))
    nil))

(defun arc-norm32 (v)
  "Count redundant sign bits in 32-bit V (0..31)."
  (declare (type (unsigned-byte 32) v))
  (let ((x (if (/= (bit-at v 31) 0) (wrap 32 (lognot v)) v))
        (n 0))
    (declare (type (unsigned-byte 32) x n))
    (if (= x 0)
        31
        (progn
          (loop while (and (< n 31) (= (bit-at x (- 30 n)) 0))
                do (setf n (+ n 1)))
          n))))

(defun arc-norm16 (v)
  "Count redundant sign bits in 16-bit V (0..15)."
  (declare (type (unsigned-byte 32) v))
  (let* ((s (wrap 16 v))
         (x (if (/= (bit-at s 15) 0) (wrap 16 (lognot s)) s))
         (n 0))
    (declare (type (unsigned-byte 32) x n))
    (if (= x 0)
        15
        (progn
          (loop while (and (< n 15) (= (bit-at x (- 14 n)) 0))
                do (setf n (+ n 1)))
          n))))

(defun arc-ffs32 (cpu dst v ff)
  "Find first set bit from LSB (0..31; if 0 -> 31 with Z=1)."
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) v))
  (if (= v 0)
      (progn (arc-w cpu dst 31)
             (when (/= ff 0) (arc-set-zncv cpu 0 0 0)))
      (let ((n 0))
        (declare (type (unsigned-byte 32) n))
        (loop while (and (< n 32) (= (bit-at v n) 0))
              do (setf n (+ n 1)))
        (arc-w cpu dst n)
        (when (/= ff 0) (arc-set-zncv cpu n 0 0))))
  nil)

(defun arc-fls32 (cpu dst v ff)
  "Find last set bit from MSB (0..31; if 0 -> 0 with Z=1)."
  (declare (type arc cpu) (type (unsigned-byte 8) dst ff) (type (unsigned-byte 32) v))
  (if (= v 0)
      (progn (arc-w cpu dst 0)
             (when (/= ff 0) (arc-set-zncv cpu 0 0 0)))
      (let ((n 31))
        (declare (type (signed-byte 32) n))
        (loop while (and (> n 0) (= (bit-at v n) 0))
              do (setf n (- n 1)))
        (arc-w cpu dst (wrap 32 n))
        (when (/= ff 0) (arc-set-zncv cpu (wrap 32 n) 0 0))))
  nil)

(defun arc-mac32 (cpu dst b c signed-p ff)
  "64-bit multiply-accumulate into r58 (ACCL) / r59 (ACCH) and write low 32 to DST."
  (declare (type arc cpu) (type (unsigned-byte 8) dst signed-p ff)
           (type (unsigned-byte 32) b c))
  (let* ((acc (logior (aref (arc-gpr cpu) 58) (ash (aref (arc-gpr cpu) 59) 32)))
         (prod (if (/= signed-p 0)
                   (* (sext 32 b) (sext 32 c))
                   (* b c)))
         (sum (wrap 64 (+ acc prod)))
         (lo (wrap 32 sum))
         (hi (ldb (byte 32 32) sum)))
    (setf (aref (arc-gpr cpu) 58) lo
          (aref (arc-gpr cpu) 59) hi)
    (arc-w cpu dst lo)
    (when (/= ff 0) (arc-set-zn cpu lo))
    nil))

(defun arc-div32 (cpu dst b c signed-p rem-p ff)
  "Signed/unsigned 32-bit divide or remainder; guards div-by-0 and INT_MIN / -1."
  (declare (type arc cpu) (type (unsigned-byte 8) dst signed-p rem-p ff)
           (type (unsigned-byte 32) b c))
  (if (= c 0)
      (progn
        (when (/= (bit-at (arc-status cpu) 13) 0) ; DZ enable
          (with-isa (arc32) (raise :div0)))
        (arc-w cpu dst 0)
        (when (/= ff 0) (arc-set-zncv cpu 0 0 1)))
      (let ((res
              (if (/= signed-p 0)
                  (let ((sb (sext 32 b)) (sc (sext 32 c)))
                    (if (and (= sb -2147483648) (= sc -1))
                        (if (/= rem-p 0) 0 #x80000000)
                        (wrap 32 (if (/= rem-p 0) (rem sb sc) (truncate sb sc)))))
                  (wrap 32 (if (/= rem-p 0) (rem b c) (truncate b c))))))
        (arc-w cpu dst res)
        (when (/= ff 0) (arc-set-zncv cpu res 0 0))))
  nil)
