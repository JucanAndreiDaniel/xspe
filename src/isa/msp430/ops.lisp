;;;; ops.lisp - TI MSP430 / MSP430X instruction semantics (Format I/II/III + MSP430X).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.msp430)

;;; ---- Arithmetic, BCD & Shift Helpers ---------------------------------------

(defun msp430-sign-bit (bits)
  (declare (type (unsigned-byte 8) bits))
  (case bits (8 7) (16 15) (t 19)))

(defun msp430-dadd-val (bits a b cin)
  "Packed BCD addition of A + B + CIN across 2 (8-bit), 4 (16-bit), or 5 (20-bit) nibbles.
Returns (logior (ash carry 24) result)."
  (declare (type (unsigned-byte 8) bits cin) (type (unsigned-byte 32) a b))
  (let ((nibbles (case bits (8 2) (16 4) (t 5)))
        (c (logand cin 1))
        (res 0))
    (declare (type (unsigned-byte 8) nibbles c) (type (unsigned-byte 32) res))
    (dotimes (k nibbles)
      (let* ((sh (* k 4))
             (da (logand (ash a (- sh)) #xF))
             (db (logand (ash b (- sh)) #xF))
             (s (+ da db c)))
        (if (>= s 10)
            (progn (setq s (- s 10) c 1))
            (setq c 0))
        (setq res (logior res (ash (logand s #xF) sh)))))
    (logior (ash c 24) res)))

(defun msp430-add-op (cpu bits dst src cin set-flags)
  "Compute (DST + SRC + CIN) at BITS width; update V/N/Z/C if SET-FLAGS /= 0 -> masked result."
  (declare (type msp430 cpu) (type (unsigned-byte 8) bits cin set-flags)
           (type (unsigned-byte 32) dst src))
  (let* ((mask (msp430-width-mask bits))
         (sb (msp430-sign-bit bits))
         (a (logand dst mask))
         (b (logand src mask))
         (full (+ a b (logand cin 1)))
         (res (logand full mask)))
    (when (/= set-flags 0)
      (let* ((c (b2i (> full mask)))
             (na (bit-at a sb)) (nb (bit-at b sb)) (nr (bit-at res sb))
             (v (b2i (and (= na nb) (/= na nr))))
             (z (b2i (= res 0))))
        (msp430-set-flags cpu v nr z c)))
    res))

(defun msp430-sub-op (cpu bits dst src cin set-flags)
  "Compute (DST + (~SRC & mask) + CIN) at BITS width (MSP430 SUB/SUBC/CMP: C=1 means no borrow)."
  (declare (type msp430 cpu) (type (unsigned-byte 8) bits cin set-flags)
           (type (unsigned-byte 32) dst src))
  (let* ((mask (msp430-width-mask bits))
         (sb (msp430-sign-bit bits))
         (a (logand dst mask))
         (b (logand src mask))
         (nb (logxor b mask))
         (full (+ a nb (logand cin 1)))
         (res (logand full mask)))
    (when (/= set-flags 0)
      (let* ((c (b2i (> full mask)))
             (sa (bit-at a sb)) (snb (bit-at nb sb)) (sr (bit-at res sb))
             (v (b2i (and (= sa snb) (/= sa sr))))
             (z (b2i (= res 0))))
        (msp430-set-flags cpu v sr z c)))
    res))

;;; ---- Format I (Double-Operand) Core ----------------------------------------
;;; op codes: 0=mov 1=add 2=addc 3=subc 4=sub 5=cmp 6=dadd 7=bit 8=bic 9=bis 10=xor 11=and

(defun msp430-do-fmt1 (cpu op rs ad bw as rd)
  (declare (type msp430 cpu) (type (unsigned-byte 8) op rs ad bw as rd))
  (let* ((bits (msp430-op-bits cpu bw))
         (mask (msp430-width-mask bits))
         (sb (msp430-sign-bit bits))
         (reg-only (if (and (= ad 0)
                            (or (= as 0) (= rs 3) (and (= rs 2) (>= as 2))))
                       1 0))
         (reps (msp430-repeat-count cpu reg-only))
         (zc (msp430-zc-p cpu reg-only))
         (dsxt (if (/= (msp430-ext-active cpu) 0) (msp430-ext-dsxt cpu) 0))
         (src (msp430-read-src cpu rs as bits))
         (dst-addr (if (/= ad 0) (msp430-idx-addr cpu rd dsxt) 0)))
    (declare (type (unsigned-byte 8) bits reg-only reps zc dsxt)
             (type (unsigned-byte 32) mask src dst-addr))
    (dotimes (iter reps)
      (let* ((dst (if (= ad 0)
                      (logand (msp430-rget cpu rd) mask)
                      (msp430-mem-read bits dst-addr)))
             (cin (if (and (= iter 0) (/= zc 0)) 0 (logand (msp430-sr cpu) 1)))
             (write-back 1)
             (res dst))
        (case op
          (0  (setq res src))                                     ; MOV
          (1  (setq res (msp430-add-op cpu bits dst src 0 1)))    ; ADD
          (2  (setq res (msp430-add-op cpu bits dst src cin 1)))  ; ADDC
          (3  (setq res (msp430-sub-op cpu bits dst src cin 1)))  ; SUBC
          (4  (setq res (msp430-sub-op cpu bits dst src 1 1)))    ; SUB
          (5  (msp430-sub-op cpu bits dst src 1 1)                ; CMP
              (setq write-back 0))
          (6  (let* ((packed (msp430-dadd-val bits dst src cin))  ; DADD
                     (r (logand packed mask))
                     (c (bit-at packed 24)))
                (msp430-set-flags cpu 0 (bit-at r sb) (b2i (= r 0)) c)
                (setq res r)))
          (7  (let ((r (logand dst src)))                         ; BIT
                (msp430-set-flags cpu 0 (bit-at r sb) (b2i (= r 0)) (b2i (/= r 0)))
                (setq write-back 0)))
          (8  (setq res (logand dst (logxor src mask))))          ; BIC
          (9  (setq res (logior dst src)))                        ; BIS
          (10 (let* ((r (logxor dst src))                         ; XOR
                     (v (b2i (and (/= (bit-at src sb) 0) (/= (bit-at dst sb) 0)))))
                (msp430-set-flags cpu v (bit-at r sb) (b2i (= r 0)) (b2i (/= r 0)))
                (setq res r)))
          (t  (let ((r (logand dst src)))                         ; AND
                (msp430-set-flags cpu 0 (bit-at r sb) (b2i (= r 0)) (b2i (/= r 0)))
                (setq res r))))
        (when (/= write-back 0)
          (if (= ad 0)
              (msp430-rset cpu rd res)
              (msp430-mem-write bits dst-addr res))))))
  nil)

(defmsp430 mov  (:asm "mov"  rs ad bw as rd) (:doc "Move Source to Destination")
  (msp430-do-fmt1 cpu 0 rs ad bw as rd))
(defmsp430 add  (:asm "add"  rs ad bw as rd) (:doc "Add Source to Destination")
  (msp430-do-fmt1 cpu 1 rs ad bw as rd))
(defmsp430 addc (:asm "addc" rs ad bw as rd) (:doc "Add Source and Carry to Destination")
  (msp430-do-fmt1 cpu 2 rs ad bw as rd))
(defmsp430 subc (:asm "subc" rs ad bw as rd) (:doc "Subtract Source with Carry from Destination")
  (msp430-do-fmt1 cpu 3 rs ad bw as rd))
(defmsp430 sub  (:asm "sub"  rs ad bw as rd) (:doc "Subtract Source from Destination")
  (msp430-do-fmt1 cpu 4 rs ad bw as rd))
(defmsp430 cmp  (:asm "cmp"  rs ad bw as rd) (:doc "Compare Source and Destination")
  (msp430-do-fmt1 cpu 5 rs ad bw as rd))
(defmsp430 dadd (:asm "dadd" rs ad bw as rd) (:doc "Decimal (BCD) Add with Carry")
  (msp430-do-fmt1 cpu 6 rs ad bw as rd))
(defmsp430 bit  (:asm "bit"  rs ad bw as rd) (:doc "Bit Test (dst & src -> flags)")
  (msp430-do-fmt1 cpu 7 rs ad bw as rd))
(defmsp430 bic  (:asm "bic"  rs ad bw as rd) (:doc "Bit Clear (dst &= ~src)")
  (msp430-do-fmt1 cpu 8 rs ad bw as rd))
(defmsp430 bis  (:asm "bis"  rs ad bw as rd) (:doc "Bit Set (dst |= src)")
  (msp430-do-fmt1 cpu 9 rs ad bw as rd))
(defmsp430 xor  (:asm "xor"  rs ad bw as rd) (:doc "Exclusive OR")
  (msp430-do-fmt1 cpu 10 rs ad bw as rd))
(defmsp430 and  (:asm "and"  rs ad bw as rd) (:doc "Bitwise AND")
  (msp430-do-fmt1 cpu 11 rs ad bw as rd))

;;; ---- Format II (Single-Operand) Core ---------------------------------------
;;; op codes: 0=rrc 1=swpb 2=rra 3=sxt

(defun msp430-do-fmt2-rmw (cpu op bw as rd)
  (declare (type msp430 cpu) (type (unsigned-byte 8) op bw as rd))
  (let* ((bits (msp430-op-bits cpu bw))
         (mask (msp430-width-mask bits))
         (sb (msp430-sign-bit bits))
         (reg-only (if (and (= as 0) (/= rd 3)) 1 0))
         (reps (msp430-repeat-count cpu reg-only))
         (zc (msp430-zc-p cpu reg-only))
         (srxt (if (/= (msp430-ext-active cpu) 0) (msp430-ext-srxt cpu) 0))
         (is-mem 0)
         (mem-addr 0))
    (declare (type (unsigned-byte 8) bits reg-only reps zc srxt is-mem)
             (type (unsigned-byte 32) mask mem-addr))
    (cond
      ((= as 0) nil)
      ((and (= as 1) (/= rd 3))
       (setq is-mem 1 mem-addr (msp430-idx-addr cpu rd srxt)))
      ((and (= as 2) (/= rd 2) (/= rd 3))
       (setq is-mem 1 mem-addr (msp430-rget cpu rd)))
      ((and (= as 3) (/= rd 0) (/= rd 2) (/= rd 3))
       (let ((addr (msp430-rget cpu rd))
             (step (cond ((= bits 20) 4) ((and (= bits 8) (/= rd 1)) 1) (t 2))))
         (setq is-mem 1 mem-addr addr)
         (msp430-rset cpu rd (+ addr step))))
      ((and (= as 3) (= rd 0))
       (msp430-fetch-word cpu)))
    (dotimes (iter reps)
      (let* ((v (if (/= is-mem 0)
                    (msp430-mem-read bits mem-addr)
                    (logand (msp430-rget cpu rd) mask)))
             (res v))
        (case op
          (0 (let* ((cin (if (and (= iter 0) (/= zc 0)) 0 (logand (msp430-sr cpu) 1)))
                    (cout (logand v 1))
                    (r (logior (ash cin sb) (ash v -1))))
               (msp430-set-flags cpu 0 (bit-at r sb) (b2i (= r 0)) cout)
               (setq res r)))
          (1 (let ((lo (logand v #xFF))
                   (hi (logand (ash v -8) #xFF)))
               (setq res (logior (ash lo 8) hi))))
          (2 (let* ((cout (logand v 1))
                    (msb (bit-at v sb))
                    (r (logior (ash msb sb) (ash v -1))))
               (msp430-set-flags cpu 0 (bit-at r sb) (b2i (= r 0)) cout)
               (setq res r)))
          (t (let* ((b7 (bit-at v 7))
                    (r (if (/= b7 0)
                           (logior (logand v #xFF) (logand #xFFF00 mask))
                           (logand v #xFF))))
               (msp430-set-flags cpu 0 (bit-at r sb) (b2i (= r 0)) (b2i (/= r 0)))
               (setq res r))))
        (if (/= is-mem 0)
            (msp430-mem-write bits mem-addr res)
            (when (and (= as 0) (/= rd 3))
              (msp430-rset cpu rd res))))))
  nil)

(defmsp430 rrc  (:asm "rrc"  bw as rd) (:doc "Rotate Right Through Carry")
  (msp430-do-fmt2-rmw cpu 0 bw as rd))

(defmsp430 swpb (:asm "swpb" as rd) (:doc "Swap Bytes")
  (msp430-do-fmt2-rmw cpu 1 0 as rd))

(defmsp430 rra  (:asm "rra"  bw as rd) (:doc "Rotate Right Arithmetic")
  (msp430-do-fmt2-rmw cpu 2 bw as rd))

(defmsp430 sxt  (:asm "sxt"  as rd) (:doc "Sign Extend Low Byte")
  (msp430-do-fmt2-rmw cpu 3 0 as rd))

(defmsp430 push (:asm "push" bw as rd) (:doc "Push Operand onto Stack")
  (let* ((bits (msp430-op-bits cpu bw))
         (v (msp430-read-src cpu rd as bits)))
    (msp430-push cpu bits v)))

(defmsp430 call (:asm "call" as rd) (:doc "Subroutine Call (16-bit)")
  (let ((tgt (msp430-read-src cpu rd as 16)))
    (msp430-push cpu 16 (msp430-npc cpu))
    (msp430-rset cpu 0 tgt)))

(defmsp430 reti (:asm "reti") (:doc "Return from Interrupt")
  (let* ((srw (msp430-pop cpu 16))
         (pclo (msp430-pop cpu 16)))
    (if (msp430x-p)
        (let ((pc20 (logior (ash (logand srw #xF000) 4) pclo)))
          (msp430-rset cpu 2 (logand srw #x0FFF))
          (msp430-rset cpu 0 pc20))
        (progn
          (msp430-rset cpu 2 srw)
          (msp430-rset cpu 0 pclo)))))

;;; ---- Format III (Conditional & Unconditional Jumps) ------------------------

(defmacro defmsp430-jmp (name mnem doc cond-expr)
  `(defmsp430 ,name (:asm ,mnem (rel10 disp10)) (:doc ,doc)
     (let* ((sr (msp430-sr cpu))
            (c (bit-at sr 0)) (z (bit-at sr 1)) (n (bit-at sr 2)) (v (bit-at sr 8)))
       (declare (ignorable c z n v))
       (when ,cond-expr
         (let ((tgt (msp430-addr-mask (wrap 32 (+ (msp430-npc cpu) (ash (sext 10 disp10) 1))))))
           (msp430-rset cpu 0 tgt))))))

(defmsp430-jmp jnz "jnz" "Jump if Not Zero (Z=0)"             (= z 0))
(defmsp430-jmp jz  "jz"  "Jump if Zero (Z=1)"                 (/= z 0))
(defmsp430-jmp jnc "jnc" "Jump if No Carry (C=0)"             (= c 0))
(defmsp430-jmp jc  "jc"  "Jump if Carry (C=1)"                (/= c 0))
(defmsp430-jmp jn  "jn"  "Jump if Negative (N=1)"             (/= n 0))
(defmsp430-jmp jge "jge" "Jump if Greater or Equal (N==V)"    (= n v))
(defmsp430-jmp jl  "jl"  "Jump if Less (N!=V)"                (/= n v))
(defmsp430-jmp jmp "jmp" "Jump Unconditionally"               t)

;;; ---- MSP430X Extension Word ------------------------------------------------

(defmsp430 ext-word (:asm "ext" srx tbit al dsxt) (:doc "MSP430X Extension Word Prefix")
  (setf (msp430-ext-active cpu) 1
        (msp430-ext-al cpu) al
        (msp430-ext-srxt cpu) (logior (ash srx 1) tbit)
        (msp430-ext-dsxt cpu) dsxt)
  nil)

;;; ---- MSP430X 20-bit Address Instructions (MOVA, CMPA, ADDA, SUBA) ----------

(defmsp430 mova-ind (:asm "mova-ind" rs rd) (:doc "MOVA @Rs, Rd (20-bit)")
  (msp430-rset cpu rd (msp430-mem-read 20 (msp430-rget cpu rs))))

(defmsp430 mova-inc (:asm "mova-inc" rs rd) (:doc "MOVA @Rs+, Rd (20-bit, Rs += 4)")
  (let* ((a (msp430-rget cpu rs))
         (v (msp430-mem-read 20 a)))
    (msp430-rset cpu rs (+ a 4))
    (msp430-rset cpu rd v)))

(defmsp430 mova-abs-r (:asm "mova-abs-r" ext4 rd) (:doc "MOVA &abs20, Rd")
  (let ((addr (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-rset cpu rd (msp430-mem-read 20 addr))))

(defmsp430 mova-idx-r (:asm "mova-idx-r" rs rd) (:doc "MOVA disp16(Rs), Rd")
  (let* ((disp (sext 16 (msp430-fetch-word cpu)))
         (addr (msp430-addr-mask (wrap 32 (+ (msp430-rget cpu rs) disp)))))
    (msp430-rset cpu rd (msp430-mem-read 20 addr))))

(defmsp430 mova-r-abs (:asm "mova-r-abs" rs ext4) (:doc "MOVA Rs, &abs20")
  (let ((addr (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-mem-write 20 addr (msp430-rget cpu rs))))

(defmsp430 mova-r-idx (:asm "mova-r-idx" rs rd) (:doc "MOVA Rs, disp16(Rd)")
  (let* ((disp (sext 16 (msp430-fetch-word cpu)))
         (addr (msp430-addr-mask (wrap 32 (+ (msp430-rget cpu rd) disp)))))
    (msp430-mem-write 20 addr (msp430-rget cpu rs))))

(defmsp430 mova-imm (:asm "mova-imm" ext4 rd) (:doc "MOVA #imm20, Rd")
  (let ((imm (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-rset cpu rd imm)))

(defmsp430 cmpa-imm (:asm "cmpa-imm" ext4 rd) (:doc "CMPA #imm20, Rd")
  (let ((imm (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-sub-op cpu 20 (msp430-rget cpu rd) imm 1 1)))

(defmsp430 adda-imm (:asm "adda-imm" ext4 rd) (:doc "ADDA #imm20, Rd")
  (let ((imm (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-rset cpu rd (msp430-add-op cpu 20 (msp430-rget cpu rd) imm 0 1))))

(defmsp430 suba-imm (:asm "suba-imm" ext4 rd) (:doc "SUBA #imm20, Rd")
  (let ((imm (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-rset cpu rd (msp430-sub-op cpu 20 (msp430-rget cpu rd) imm 1 1))))

(defmsp430 mova-reg (:asm "mova" rs rd) (:doc "MOVA Rs, Rd")
  (msp430-rset cpu rd (msp430-rget cpu rs)))

(defmsp430 cmpa-reg (:asm "cmpa" rs rd) (:doc "CMPA Rs, Rd")
  (msp430-sub-op cpu 20 (msp430-rget cpu rd) (msp430-rget cpu rs) 1 1))

(defmsp430 adda-reg (:asm "adda" rs rd) (:doc "ADDA Rs, Rd")
  (msp430-rset cpu rd (msp430-add-op cpu 20 (msp430-rget cpu rd) (msp430-rget cpu rs) 0 1)))

(defmsp430 suba-reg (:asm "suba" rs rd) (:doc "SUBA Rs, Rd")
  (msp430-rset cpu rd (msp430-sub-op cpu 20 (msp430-rget cpu rd) (msp430-rget cpu rs) 1 1)))

;;; ---- MSP430X Multi-Bit Rotates/Shifts (RRCM, RRAM, RLAM, RRUM) -------------

(defun msp430-do-rotm (cpu kind cnt w rd)
  "Multi-bit rotate/shift (0=rrcm, 1=rram, 2=rlam, 3=rrum) by (cnt+1) bits (16 if w=1 else 20)."
  (declare (type msp430 cpu) (type (unsigned-byte 8) kind cnt w rd))
  (let* ((bits (if (/= w 0) 16 20))
         (mask (msp430-width-mask bits))
         (sb (msp430-sign-bit bits))
         (n (+ cnt 1))
         (v (logand (msp430-rget cpu rd) mask))
         (c (logand (msp430-sr cpu) 1)))
    (declare (type (unsigned-byte 8) bits sb n c) (type (unsigned-byte 32) mask v))
    (dotimes (k n)
      (declare (ignore k))
      (case kind
        (0 (let ((cout (logand v 1)))                     ; RRCM
             (setq v (logior (ash c sb) (ash v -1))
                   c cout)))
        (1 (let ((cout (logand v 1)) (msb (bit-at v sb))) ; RRAM
             (setq v (logior (ash msb sb) (ash v -1))
                   c cout)))
        (2 (let ((cout (bit-at v sb)))                    ; RLAM
             (setq v (logand (ash v 1) mask)
                   c cout)))
        (t (let ((cout (logand v 1)))                     ; RRUM
             (setq v (ash v -1)
                   c cout)))))
    (msp430-set-flags cpu 0 (bit-at v sb) (b2i (= v 0)) c)
    (msp430-rset cpu rd v))
  nil)

(defmsp430 rrcm (:asm "rrcm" cnt w rd) (:doc "Rotate Right Through Carry Multiple (1..4, MSP430X)")
  (msp430-do-rotm cpu 0 cnt w rd))
(defmsp430 rram (:asm "rram" cnt w rd) (:doc "Rotate Right Arithmetic Multiple (1..4, MSP430X)")
  (msp430-do-rotm cpu 1 cnt w rd))
(defmsp430 rlam (:asm "rlam" cnt w rd) (:doc "Rotate Left Arithmetic Multiple (1..4, MSP430X)")
  (msp430-do-rotm cpu 2 cnt w rd))
(defmsp430 rrum (:asm "rrum" cnt w rd) (:doc "Rotate Right Unsigned Multiple (1..4, MSP430X)")
  (msp430-do-rotm cpu 3 cnt w rd))

;;; ---- MSP430X CALLA, PUSHM, POPM --------------------------------------------

(defmsp430 calla-ea (:asm "calla-ea" as rd) (:doc "CALLA via Register/Indexed/Indirect/Postinc (20-bit)")
  (let ((tgt (msp430-read-src cpu rd as 20)))
    (msp430-push cpu 20 (msp430-npc cpu))
    (msp430-rset cpu 0 tgt)))

(defmsp430 calla-abs (:asm "calla-abs" ext4) (:doc "CALLA &abs20 (indirect via 20-bit pointer)")
  (let* ((addr (logior (ash ext4 16) (msp430-fetch-word cpu)))
         (tgt (msp430-mem-read 20 addr)))
    (msp430-push cpu 20 (msp430-npc cpu))
    (msp430-rset cpu 0 tgt)))

(defmsp430 calla-sym (:asm "calla-sym" ext4) (:doc "CALLA sym20(PC) (indirect via PC-rel pointer)")
  (let* ((pc-of-disp (msp430-addr-mask (msp430-npc cpu)))
         (off (logior (ash ext4 16) (msp430-fetch-word cpu)))
         (addr (msp430-addr-mask (+ pc-of-disp off)))
         (tgt (msp430-mem-read 20 addr)))
    (msp430-push cpu 20 (msp430-npc cpu))
    (msp430-rset cpu 0 tgt)))

(defmsp430 calla-imm (:asm "calla-imm" ext4) (:doc "CALLA #imm20 (direct 20-bit call)")
  (let ((tgt (logior (ash ext4 16) (msp430-fetch-word cpu))))
    (msp430-push cpu 20 (msp430-npc cpu))
    (msp430-rset cpu 0 tgt)))

(defmsp430 pushm (:asm "pushm" w cnt rs) (:doc "Push Multiple Registers (cnt+1 regs from Rs down, MSP430X)")
  (let ((bits (if (/= w 0) 16 20))
        (n (+ cnt 1)))
    (dotimes (k n)
      (let ((r (logand (- rs k) 15)))
        (msp430-push cpu bits (msp430-rget cpu r))))))

(defmsp430 popm (:asm "popm" w cnt rd) (:doc "Pop Multiple Registers (cnt+1 regs up to Rd, MSP430X)")
  (let ((bits (if (/= w 0) 16 20))
        (n (+ cnt 1)))
    (dotimes (k n)
      (let ((r (logand (+ (- rd cnt) k) 15)))
        (msp430-rset cpu r (msp430-pop cpu bits))))))
