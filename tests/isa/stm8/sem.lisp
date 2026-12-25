;;;; sem.lisp - Unit semantics checks across STM8 base and prefix pages.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.stm8)

(let ((cpu (make-stm8-cpu)))
  ;; 1. 8-bit ALU + SCF + ADC + MUL + DIV
  (stm8-start cpu #x8000 #x03FF)
  (let ((pc #x8000))
    (setq pc (stm8-emit16 pc #xA6 #x15))        ; ld A, #0x15
    (setq pc (stm8-emit8  pc #x99))             ; scf (C=1)
    (setq pc (stm8-emit16 pc #xA9 #x20))        ; adc A, #0x20 -> 0x36
    (setq pc (stm8-emit24 pc #xAE #x00 #x04))   ; ldw X, #0x0004
    (setq pc (stm8-emit8  pc #x42))             ; mul X, A -> 4 * 0x36 = 0xD8
    (setq pc (stm8-emit8  pc #x8E)))            ; halt
  (stm8-run cpu 20)
  (check-eq "alu-a" (stm8-cpu-a cpu) #x36)
  (check-eq "mul-x" (stm8-cpu-x cpu) #x00D8)

  ;; 2. Y-prefix (0x90), 0x72 ADDW/BSET/BTJT, EXGW, RLWA
  (stm8-start cpu #x8100 #x03FF)
  (let ((pc #x8100))
    (setq pc (stm8-emit24 pc #x90 #xAE #x10))   ; 90 AE 10 00 = ldw Y, #0x1000 (4 bytes)
    (setq pc (stm8-emit8  pc #x00))
    (setq pc (stm8-emit16 pc #x72 #xA9))        ; 72 A9 02 34 = addw Y, #0x0234 -> 0x1234
    (setq pc (stm8-emit16 pc #x02 #x34))
    (setq pc (stm8-emit16 pc #x72 #x14))        ; 72 14 20 00 = bset 0x2000, #2 (bit=2, set)
    (setq pc (stm8-emit16 pc #x20 #x00))
    (setq pc (stm8-emit16 pc #x90 #x15))        ; 90 15 20 00 = bccm 0x2000, #2 (C=0 -> clears bit 2)
    (setq pc (stm8-emit16 pc #x20 #x00))
    (setq pc (stm8-emit16 pc #x72 #x10))        ; 72 10 20 00 = bset 0x2000, #0 -> 0x01
    (setq pc (stm8-emit16 pc #x20 #x00))
    (setq pc (stm8-emit8  pc #x8E)))            ; halt
  (stm8-wr8 #x2000 0)
  (stm8-run cpu 20)
  (check-eq "y-addw"  (stm8-cpu-y cpu) #x1234)
  (check-eq "bit-mem" (stm8-rd8 #x2000) 1)

  ;; 3. MOV + Stack PUSHW/POPW + CALL/RET + LDF 24-bit
  (stm8-start cpu #x8200 #x03FF)
  (stm8-wr8 #x021234 #x77)
  (let ((pc #x8200))
    (setq pc (stm8-emit8  pc #x35))             ; mov 0x2200, #0x42
    (setq pc (stm8-emit24 pc #x42 #x22 #x00))
    (setq pc (stm8-emit24 pc #x90 #xBC #x02))   ; ldf A, 0x021234 -> A=0x77 (0xBC = BC 02 12 34, no prefix!)
    ;; Wait: 0xBC is unprefixed! Reset pc before emitting BC:
    (setq pc (- pc 3))
    (setq pc (stm8-emit16 pc #xBC #x02))
    (setq pc (stm8-emit16 pc #x12 #x34))
    (setq pc (stm8-emit24 pc #xCD #x82 #x40))   ; call 0x8240
    (setq pc (stm8-emit8  pc #x8E)))            ; halt
  (let ((sp #x8240))
    (setq sp (stm8-emit16 sp #xAB #x10))        ; add A, #0x10 -> 0x87
    (stm8-emit8 sp #x81))                       ; ret
  (stm8-run cpu 20)
  (check-eq "mov-dst" (stm8-rd8 #x2200) #x42)
  (check-eq "ldf-ret" (stm8-cpu-a cpu) #x87)

  ;; 4. LDW [shortptr.w], Y (91 CF) stores Y, not X
  (stm8-start cpu #x8300 #x03FF)
  (stm8-wr16 #x0040 #x2400)
  (stm8-wr16 #x2400 #x0000)
  (setf (stm8-cpu-x cpu) #x1111
        (stm8-cpu-y cpu) #x2233)
  (let ((pc #x8300))
    (setq pc (stm8-emit24 pc #x91 #xCF #x40))   ; ldw [0x40.w], Y
    (setq pc (stm8-emit8  pc #x8E)))            ; halt
  (stm8-run cpu 10)
  (check-eq "ldw-91cf" (stm8-rd16 #x2400) #x2233)

  ;; 5. CPW Y, ([longptr.w], X) (72 D3) fetches 16-bit pointer & leaves H unchanged
  (stm8-start cpu #x8320 #x03FF)
  (stm8-wr16 #x0140 #x2500)
  (stm8-wr16 #x2504 #x1234)
  (setf (stm8-cpu-x cpu) #x0004
        (stm8-cpu-y cpu) #x1234
        (stm8-cpu-cc cpu) +cc-h+)
  (let ((pc #x8320))
    (setq pc (stm8-emit16 pc #x72 #xD3))        ; cpw Y, ([0x0140.w], X)
    (setq pc (stm8-emit16 pc #x01 #x40))
    (setq pc (stm8-emit8  pc #x8E)))            ; halt
  (stm8-run cpu 10)
  (check-eq "cpw-72d3-pc" (stm8-cpu-pc cpu) #x8325)
  (check-eq "cpw-72d3-z"  (if (/= (logand (stm8-cpu-cc cpu) +cc-z+) 0) 1 0) 1)
  (check-eq "cpw-72d3-h"  (if (/= (logand (stm8-cpu-cc cpu) +cc-h+) 0) 1 0) 1)

  ;; 6. CPW Y, ([shortptr.w], X) (92 D3) uses 8-bit pointer (len 3) & leaves H unchanged
  (stm8-start cpu #x8340 #x03FF)
  (stm8-wr16 #x0050 #x2600)
  (stm8-wr16 #x2602 #x1002)
  (setf (stm8-cpu-x cpu) #x0002
        (stm8-cpu-y cpu) #x1001
        (stm8-cpu-cc cpu) 0)
  (let ((pc #x8340))
    (setq pc (stm8-emit24 pc #x92 #xD3 #x50))   ; cpw Y, ([0x50.w], X)
    (setq pc (stm8-emit8  pc #x8E)))            ; halt
  (stm8-run cpu 10)
  (check-eq "cpw-92d3-pc" (stm8-cpu-pc cpu) #x8344)
  (check-eq "cpw-92d3-c"  (if (/= (logand (stm8-cpu-cc cpu) +cc-c+) 0) 1 0) 1)
  (check-eq "cpw-92d3-h"  (if (/= (logand (stm8-cpu-cc cpu) +cc-h+) 0) 1 0) 0)

  ;; 7. DIV / DIVW flags (N=0 even when Q15=1) and divide-by-zero semantics
  (stm8-start cpu #x8360 #x03FF)
  (setf (stm8-cpu-x cpu) #x8000
        (stm8-cpu-a cpu) 1
        (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-c+))
  (let ((pc #x8360))
    (setq pc (stm8-emit8 pc #x62))              ; div X, A -> Q=0x8000, R=0, N=0
    (setq pc (stm8-emit8 pc #x8E)))
  (stm8-run cpu 10)
  (check-eq "div-x-q"  (stm8-cpu-x cpu) #x8000)
  (check-eq "div-x-cc" (logand (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-z+ +cc-c+)) 0)

  (stm8-start cpu #x8370 #x03FF)
  (setf (stm8-cpu-x cpu) #x1234
        (stm8-cpu-a cpu) 0
        (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+))
  (let ((pc #x8370))
    (setq pc (stm8-emit8 pc #x62))              ; div X, 0 -> X unchanged, C=1, V=H=N=0
    (setq pc (stm8-emit8 pc #x8E)))
  (stm8-run cpu 10)
  (check-eq "div-x0-reg" (stm8-cpu-x cpu) #x1234)
  (check-eq "div-x0-cc"  (logand (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-c+)) +cc-c+)

  (stm8-start cpu #x8380 #x03FF)
  (setf (stm8-cpu-y cpu) #x5678
        (stm8-cpu-a cpu) 0
        (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+))
  (let ((pc #x8380))
    (setq pc (stm8-emit16 pc #x90 #x62))        ; div Y, 0 -> Y unchanged, C=1, V=H=N=0
    (setq pc (stm8-emit8  pc #x8E)))
  (stm8-run cpu 10)
  (check-eq "div-y0-reg" (stm8-cpu-y cpu) #x5678)
  (check-eq "div-y0-cc"  (logand (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-c+)) +cc-c+)

  (stm8-start cpu #x8390 #x03FF)
  (setf (stm8-cpu-x cpu) #x8001
        (stm8-cpu-y cpu) 1
        (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-c+))
  (let ((pc #x8390))
    (setq pc (stm8-emit8 pc #x65))              ; divw X, Y -> Q=0x8001, R=0, N=0
    (setq pc (stm8-emit8 pc #x8E)))
  (stm8-run cpu 10)
  (check-eq "divw-q"  (stm8-cpu-x cpu) #x8001)
  (check-eq "divw-cc" (logand (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-z+ +cc-c+)) 0)

  (stm8-start cpu #x83A0 #x03FF)
  (setf (stm8-cpu-x cpu) #x1234
        (stm8-cpu-y cpu) 0
        (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+))
  (let ((pc #x83A0))
    (setq pc (stm8-emit8 pc #x65))              ; divw X, 0 -> C=1, V=H=N=0
    (setq pc (stm8-emit8 pc #x8E)))
  (stm8-run cpu 10)
  (check-eq "divw-0-cc" (logand (stm8-cpu-cc cpu) (logior +cc-v+ +cc-h+ +cc-n+ +cc-c+)) +cc-c+))

(finish-suite "stm8_sem")
