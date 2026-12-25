;;;; sem.lisp - concrete PA-RISC (HPPA) semantics tests on hppa32 and hppa64.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.hppa)

(defun test-common (m)
  ;; 1. GR0 invariance + LDO / LDIL / ADDIL
  (let ((c (setup m (hppa-assemble m '((:ldo 0 0 42)
                                       (:ldo 0 3 100)
                                       (:ldo 3 4 -25)
                                       (:ldil 5 #x12345800)
                                       (:ldo 5 5 #x123)
                                       (addil 5 0)
                                       (halt))
                                   #x1000))))
    (steps m c 20)
    (want m "gr0 stays zero" (gr c 0) 0)
    (want m "ldo r3=100" (gr c 3) 100)
    (want m "ldo r4=75" (gr c 4) 75)
    (want m "ldil+ldo r5=#x12345923" (gr c 5) #x12345923)
    (want m "addil r1=r5" (gr c 1) #x12345923))

  ;; 2. ADD / ADD,L / ADD,C / SUB / SUB,B / shift-and-add / nullification
  (let ((c (setup m (hppa-assemble m '(;; r1=10, r2=25 -> r3 = (r1<<2)+r2 = 65
                                       (add 2 1 0 2 0 3)
                                       ;; r4 = r2 - r1 = 15 (r2=r1_field=2, r1=r2_field=1 -> r1_field - r2_field)
                                       (sub 1 2 0 0 4)
                                       ;; cmpclr,= r4, r4, r5 -> r5=0 and nullify next insn!
                                       (cmpclr 4 4 2 0 5)
                                       (:ldo 0 6 999) ; nullified!
                                       (:ldo 0 7 77)  ; executed!
                                       ;; subi 100 - r4(15) = 85
                                       (halt))
                                   #x1000))))
    (set-gr c 1 10)
    (set-gr c 2 25)
    (set-gr c 5 #xDEAD)
    (set-gr c 6 123)
    (steps m c 20)
    (want m "sh2add r3=65" (gr c 3) 65)
    (want m "sub r4=15" (gr c 4) 15)
    (want m "cmpclr r5=0" (gr c 5) 0)
    (want m "nullified ldo keeps r6=123" (gr c 6) 123)
    (want m "post-nullify ldo r7=77" (gr c 7) 77))

  ;; 3. Carry / borrow chain: add + add_c (32-bit overflow into high word)
  (let ((c (setup m (hppa-assemble m '((add 2 1 0 0 0 3)   ; #xFFFFFFFF + 1 -> 0, cb[7]=1
                                       (add_c 5 4 0 0 6)   ; 10 + 20 + 1 = 31
                                       (halt))
                                   #x1000))))
    (set-gr c 1 #xFFFFFFFF)
    (set-gr c 2 1)
    (set-gr c 4 10)
    (set-gr c 5 20)
    (steps m c 10)
    (want m "add_c r6=31" (gr c 6) 31))

  ;; 4. Logical & unit ops (and, andcm, or, xor, uxor, uaddcm)
  (let ((c (setup m (hppa-assemble m '((and 2 1 0 0 3)
                                       (or 2 1 0 0 4)
                                       (xor 2 1 0 0 5)
                                       (andcm 2 1 0 0 6)
                                       (uaddcm 2 0 0 0 7)  ; ~r2
                                       (halt))
                                   #x1000))))
    (set-gr c 1 #x0F0F00FF)
    (set-gr c 2 #x00FF0F0F)
    (steps m c 10)
    (want m "and" (gr c 3) #x000F000F)
    (want m "or" (gr c 4) #x0FFF0FFF)
    (want m "xor" (gr c 5) #x0FF00FF0)
    (want m "andcm (r1 & ~r2)" (gr c 6) #x0F0000F0)
    (want m "uaddcm ~r2 low32" (logand (gr c 7) #xFFFFFFFF) #xFF00F0F0))

  ;; 5. Shift / Extract / Deposit (32-bit)
  (let ((c (setup m (hppa-assemble m '(;; extr_imm.0 (d=0): r=1, tgt=2, c=0, se=0, pos=15 (bits 16..31 BE = LSB 16..23), len5=24 -> len=8
                                       ;; BE bit 15 = LSB bit 16; len5 = (32 - 8) = 24 -> assemble_6(24) = (24^31)+1 = 8
                                       (extr_imm.0 1 2 0 0 15 24)
                                       ;; dep_imm.0 (d=0): tgt=3, r=4, c=0, nz=1, cpos=8, len5=24 (len=8)
                                       (dep_imm.0 3 4 0 1 8 24)
                                       ;; shrp_imm.0 (d=0): r2=5, r1=6, c=0, cpos=23 (sa=31-23=8), tgt=7
                                       (shrp_imm.0 5 6 0 23 7)
                                       (halt))
                                   #x1000))))
    (set-gr c 1 #x12345678)
    (set-gr c 3 #xAABBCCDD)
    (set-gr c 4 #x00000055)
    (set-gr c 5 #x11223344)
    (set-gr c 6 #xAABBCCDD)
    (steps m c 10)
    (want m "extr_imm byte=0x34" (gr c 2) #x34)
    (want m "dep_imm r3=#xAABB55DD" (gr c 3) #xAABB55DD)
    (want m "shrp_imm r7=#xDD112233" (gr c 7) #xDD112233))

  ;; 6. Memory: st/ld (byte, half, word) + ldc + post-modify
  (mem-write 32 #x2000 0 :be)
  (let ((c (setup m (hppa-assemble m '(;; st.3 (stw): b=1, tgt=2, disp=0
                                       (st.3 1 2 0)
                                       ;; ld.4 (ldw): b=1, tgt=3, disp=0
                                       (ld.4 1 3 0)
                                       ;; ld.2 (ldb): b=1, tgt=4, disp=0 (MSB of big-endian word = #xDE)
                                       (ld.2 1 4 0)
                                       ;; ld.3 (ldh): b=1, tgt=5, disp=2*2=4 (lowsign14(2)=4)
                                       (ld.3 1 5 4)
                                       ;; ldc.0 (im5=0, m=0): b=1, disp=0, sp=0, m=0, m_1=0, tgt=6
                                       (ldc.0 1 0 0 0 0 6)
                                       (ld.4 1 7 0)
                                       (halt))
                                   #x1000))))
    (set-gr c 1 #x2000)
    (set-gr c 2 #xDEADBEEF)
    (steps m c 15)
    (want m "ldw #xDEADBEEF" (gr c 3) #xDEADBEEF)
    (want m "ldb BE #xDE" (gr c 4) #xDE)
    (want m "ldh BE+2 #xBEEF" (gr c 5) #xBEEF)
    (want m "ldc old=#xDEADBEEF" (gr c 6) #xDEADBEEF)
    (want m "ldc cleared=0" (gr c 7) 0))

  ;; 7. Branches: bl with delay slot (n=0), bl with nullified delay slot (n=1), cmpb loop
  (let ((c (setup m (hppa-assemble m '(;; call sub with delay slot (n=0) setting r3=10
                                       (:bl 2 sub 0)
                                       (:ldo 0 3 10)
                                       ;; skip next via bl n=1
                                       (:bl 0 after 1)
                                       (:ldo 0 4 999) ; nullified!
                                       after
                                       (halt)
                                       sub
                                       (:ldo 3 5 5)   ; r5 = r3 + 5 = 15
                                       (bv 2 0 1))    ; return to r2, nullify delay slot
                                   #x1000))))
    (set-gr c 4 42)
    (steps m c 20)
    (want m "delay slot r3=10" (gr c 3) 10)
    (want m "subroutine r5=15" (gr c 5) 15)
    (want m "nullified bl,n keeps r4=42" (gr c 4) 42))

  ;; 8. Floating-point: fadd_d, fmpy_d, fsqrt_d, fcmp_d + ftest, xmpyu
  (let ((c (setup m (hppa-assemble m '(;; fadd_d.0 (001100): r1=4, r2=5, tgt=6
                                       (fadd_d.0 4 5 6)
                                       ;; fmpy_d.0: r1=6, r2=5, tgt=7 -> (2.0+3.0)*3.0 = 15.0
                                       (fmpy_d.0 6 5 7)
                                       ;; fsqrt_d.0: r=8 (9.0), tgt=9 -> 3.0
                                       (fsqrt_d.0 8 9)
                                       ;; fcmp_d.0: r1=9 (3.0), r2=5 (3.0), y=0, c=2 (EQ) -> FPSR.C=1
                                       (fcmp_d.0 9 5 0 2)
                                       ;; ftest: y=0, c=0 -> nullify next when C=1
                                       (ftest 0 0)
                                       (:ldo 0 10 999) ; nullified!
                                       (:ldo 0 11 55)  ; executed!
                                       ;; xmpyu: r1=10L, r2=11L -> f25_16 = (10<<5)|11 = 331, r2_hi=0, r1_hi=0, tgt=12
                                       (xmpyu 331 0 0 12)
                                       (halt))
                                   #x1000))))
    (set-fr c 4 #x4000000000000000) ; 2.0
    (set-fr c 5 #x4008000000000000) ; 3.0
    (set-fr c 8 #x4022000000000000) ; 9.0
    (set-fr c 10 (ash 7 32))        ; 10L = 7
    (set-fr c 11 (ash 6 32))        ; 11L = 6
    (set-gr c 10 1)
    (steps m c 20)
    (want m "fadd_d 2.0+3.0=5.0" (fr c 6) #x4014000000000000)
    (want m "fmpy_d 5.0*3.0=15.0" (fr c 7) #x402E000000000000)
    (want m "fsqrt_d sqrt(9.0)=3.0" (fr c 9) #x4008000000000000)
    (want m "ftest nullified r10=1" (gr c 10) 1)
    (want m "post-ftest r11=55" (gr c 11) 55)
    (want m "xmpyu 7*6=42" (fr c 12) 42))

  ;; 9. System: mtctl/mfctl (SAR), mtsp/mfsp, mfia, break
  (let ((c (setup m (hppa-assemble m '((mtctl 11 1)
                                       (mfctl 11 0 2)
                                       (mtsp 3 5)
                                       (mfsp 5 4)
                                       (mfia 6)
                                       (break))
                                   #x1000))))
    (set-gr c 1 19)
    (set-gr c 3 #x77)
    (steps m c 10)
    (want m "mfctl SAR=19" (gr c 2) 19)
    (want m "mfsp SR5=#x77" (gr c 4) #x77)
    (want m "mfia=#x1010" (gr c 6) #x1010)
    (want m "break raises +exc-break+" (hppa-exc c) +exc-break+))

  ;; 10. SHLADD shift-out unsigned (UV) and signed (SV / TSV) overflow (32-bit)
  (let ((c (setup m (hppa-assemble m '(;; sh=1, r1=#x80000000, r2=0: shifted-out bit 31 = 1 -> UV (cf=9) nullifies next
                                       (add 2 1 9 1 0 3)
                                       (:ldo 0 4 999)
                                       ;; sh=1, r5=#x40000000, r2=0: bit 31 = 0 -> no UV (cf=9 does NOT nullify)
                                       (add 2 5 9 1 0 3)
                                       (:ldo 0 6 55)
                                       ;; sh=1, r5=#x40000000, r2=0: bit 31 != bit 30 -> SV (cf=12) nullifies next
                                       (add 2 5 12 1 0 3)
                                       (:ldo 0 7 999)
                                       ;; sh=3, r8=#x10000000, r2=0: bits 31..28 = 0001 -> add_tsv traps
                                       (add_tsv 2 8 0 3 0 9)
                                       (halt))
                                   #x1000))))
    (set-gr c 1 #x80000000)
    (set-gr c 2 0)
    (set-gr c 4 11)
    (set-gr c 5 #x40000000)
    (set-gr c 6 22)
    (set-gr c 7 33)
    (set-gr c 8 #x10000000)
    (steps m c 15)
    (want m "sh1add UV nullifies r4=11" (gr c 4) 11)
    (want m "sh1add no-UV runs r6=55" (gr c 6) 55)
    (want m "sh1add SV nullifies r7=33" (gr c 7) 33)
    (want m "sh3add TSV traps overflow" (hppa-exc c) +exc-overflow+)))

(defun test-pa20-differences ()
  ;; PA-2.0 64-bit arithmetic, MAX-2 multimedia, fmpyfadd_d, and hppa32 illegal check
  (let ((c64 (setup :hppa64 (hppa-assemble :hppa64
                                           '((add 2 1 0 0 1 3)        ; 64-bit add
                                             (hadd 5 4 6)             ; MAX-2 modular halfword add
                                             (hadd_ss 5 4 7)          ; MAX-2 signed saturating halfword add
                                             (hshladd.1 5 4 8)        ; sh=1: (r4<<1)+r5 sat
                                             (mixw_r 5 4 9)
                                             (permh 4 4 3 2 1 0 10)   ; reverse 4 halfwords
                                             (mtsarcm 11)             ; SAR = ~7 & 63 = 56
                                             (mfctl 11 0 12)
                                             (fmpyfadd_d 4 5 1 2 0 7) ; 2.0*3.0 + 4.0 = 10.0 (ra3=6: hi=1, lo=2)
                                             (halt))
                                           #x1000))))
    (set-gr c64 1 #x00000001FFFFFFFF)
    (set-gr c64 2 #x0000000000000001)
    (set-gr c64 4 #x7000000100020003)
    (set-gr c64 5 #x2000000400050006)
    (set-gr c64 11 7)
    (set-fr c64 4 #x4000000000000000) ; 2.0
    (set-fr c64 5 #x4008000000000000) ; 3.0
    (set-fr c64 6 #x4010000000000000) ; 4.0
    (steps :hppa64 c64 20)
    (want :hppa64 "64-bit add" (gr c64 3) #x0000000200000000)
    (want :hppa64 "hadd modular" (gr c64 6) #x9000000500070009)
    (want :hppa64 "hadd_ss sat" (gr c64 7) #x7FFF000500070009)
    (want :hppa64 "hshladd sh=1" (gr c64 8) #x7FFF00060009000C)
    (want :hppa64 "mixw_r" (gr c64 9) #x0002000300050006)
    (want :hppa64 "permh reverse" (gr c64 10) #x0003000200017000)
    (want :hppa64 "mtsarcm ~7&63=56" (gr c64 12) 56)
    (want :hppa64 "fmpyfadd_d 2*3+4=10.0" (fr c64 7) #x4024000000000000))

  ;; 64-bit SHLADD (d=1) shift-out UV and TSV
  (let ((c64 (setup :hppa64 (hppa-assemble :hppa64
                                           '((add 2 1 9 1 1 3)        ; sh=1, d=1, *UV -> nullifies
                                             (:ldo 0 4 999)
                                             (add_tsv 2 5 0 2 1 6)    ; sh=2, d=1 -> overflow trap
                                             (halt))
                                           #x1000))))
    (set-gr c64 1 #x8000000000000000)
    (set-gr c64 2 0)
    (set-gr c64 4 19)
    (set-gr c64 5 #x2000000000000000)
    (steps :hppa64 c64 10)
    (want :hppa64 "sh1add64 *UV nullifies r4=19" (gr c64 4) 19)
    (want :hppa64 "sh2add64 TSV traps overflow" (hppa-exc c64) +exc-overflow+))

  ;; Verify PA-2.0-only instruction raises +exc-ill+ on hppa32
  (let ((c32 (setup :hppa32 (hppa-assemble :hppa32 '((hadd 2 1 3)) #x1000))))
    (steps :hppa32 c32 1)
    (want :hppa32 "hadd illegal on pa1.1" (hppa-exc c32) +exc-ill+)))

(dolist (m (hppa-models)) (test-common m))
(test-pa20-differences)
(summary)
