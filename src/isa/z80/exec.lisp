;;;; exec.lisp - the Z80 as a guest: opcode decode (unprefixed, CB, DD/FD, ED), interrupts, step, run, reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [Z80UM] "Z80 CPU Instructions", "Interrupts": orthogonal decoding by
;;;; x = op >> 6, y = (op >> 3) & 7, z = op & 7, p = y >> 1, q = y & 1.
;;;; DD/FD prefixes select IX/IY for HL, (HL) -> (IX/IY+d), and undocumented
;;;; H/L -> IXH/IXL/IYH/IYL when (IX/IY+d) is not used.

(in-package :isa.z80)

(defun z80-exec-cb (cpu idx)
  "execute a CB-prefixed instruction (or DD CB d op / FD CB d op when IDX > 0)"
  (declare (type z80 cpu) (type u8 idx))
  (let ((ea 0) (op 0))
    (declare (type u16 ea) (type u8 op))
    (if (> idx 0)
        (let ((d (z80-s8 (z80-fetch8 cpu))))
          (declare (type s32 d))
          (setq ea (wrap 16 (+ (z80-hl-get cpu idx) d))
                op (z80-fetch8 cpu))
          (setf (z80-wz cpu) ea))
        (progn
          (z80-inc-r cpu)
          (setq op (z80-fetch8 cpu))))
    (let ((x (ash op -6)) (y (logand (ash op -3) 7)) (z (logand op 7)))
      (declare (type u8 x y z))
      (if (> idx 0)
          ;; DD CB d op / FD CB d op: always operates on (IX/IY+d)
          (let ((v (z80-rd8 ea)))
            (declare (type u8 v))
            (case x
              (0 (let ((r (z80-rot cpu y v)))
                   (declare (type u8 r))
                   (z80-wr8 ea r)
                   (when (/= z 6) (z80-r8-set cpu z 0 r))
                   (z80-add-cycles cpu 19)))
              (1 (z80-bit cpu y v (ash ea -8))
                 (z80-add-cycles cpu 16))
              (2 (let ((r (logand v (logxor #xFF (ash 1 y)))))
                   (declare (type u8 r))
                   (z80-wr8 ea r)
                   (when (/= z 6) (z80-r8-set cpu z 0 r))
                   (z80-add-cycles cpu 19)))
              (t (let ((r (logior v (ash 1 y))))
                   (declare (type u8 r))
                   (z80-wr8 ea r)
                   (when (/= z 6) (z80-r8-set cpu z 0 r))
                   (z80-add-cycles cpu 19)))))
          ;; plain CB op
          (let* ((mem-p (= z 6))
                 (hl (if mem-p (z80-hl-get cpu 0) 0))
                 (v (if mem-p (z80-rd8 hl) (z80-r8-get cpu z 0))))
            (declare (type u16 hl) (type u8 v))
            (case x
              (0 (let ((r (z80-rot cpu y v)))
                   (declare (type u8 r))
                   (if mem-p (progn (z80-wr8 hl r) (z80-add-cycles cpu 15))
                       (progn (z80-r8-set cpu z 0 r) (z80-add-cycles cpu 8)))))
              (1 (z80-bit cpu y v (if mem-p (ash (z80-wz cpu) -8) v))
                 (z80-add-cycles cpu (if mem-p 12 8)))
              (2 (let ((r (logand v (logxor #xFF (ash 1 y)))))
                   (declare (type u8 r))
                   (if mem-p (progn (z80-wr8 hl r) (z80-add-cycles cpu 15))
                       (progn (z80-r8-set cpu z 0 r) (z80-add-cycles cpu 8)))))
              (t (let ((r (logior v (ash 1 y))))
                   (declare (type u8 r))
                   (if mem-p (progn (z80-wr8 hl r) (z80-add-cycles cpu 15))
                       (progn (z80-r8-set cpu z 0 r) (z80-add-cycles cpu 8))))))))))
  nil)

(defun z80-exec-ed (cpu)
  "execute an ED-prefixed instruction"
  (declare (type z80 cpu))
  (z80-inc-r cpu)
  (let* ((op (z80-fetch8 cpu))
         (x (ash op -6)) (y (logand (ash op -3) 7)) (z (logand op 7))
         (p (ash y -1)) (q (logand y 1)))
    (declare (type u8 op x y z p q))
    (cond
      ((= x 1)
       (case z
         (0 (let* ((bc (z80-rp-get cpu 0 0)) (v (z80-io-read8 bc)))
              (declare (type u16 bc) (type u8 v))
              (setf (z80-wz cpu) (wrap 16 (+ bc 1)))
              (when (/= y 6) (z80-r8-set cpu y 0 v))
              (z80-set-f cpu (logior (z80-szxyp v) (logand (z80-f cpu) +flag-c+)))
              (z80-add-cycles cpu 12)))
         (1 (let ((bc (z80-rp-get cpu 0 0)))
              (declare (type u16 bc))
              (z80-io-write8 bc (if (= y 6) 0 (z80-r8-get cpu y 0)))
              (setf (z80-wz cpu) (wrap 16 (+ bc 1)))
              (z80-add-cycles cpu 12)))
         (2 (let ((hl (z80-hl-get cpu 0)) (rp (z80-rp-get cpu p 0)))
              (declare (type u16 hl rp))
              (z80-hl-set cpu 0 (if (= q 0) (z80-sbc16 cpu hl rp) (z80-adc16 cpu hl rp)))
              (z80-add-cycles cpu 15)))
         (3 (let ((nn (z80-fetch16 cpu)))
              (declare (type u16 nn))
              (if (= q 0)
                  (z80-wr16 nn (z80-rp-get cpu p 0))
                  (z80-rp-set cpu p 0 (z80-rd16 nn)))
              (setf (z80-wz cpu) (wrap 16 (+ nn 1)))
              (z80-add-cycles cpu 20)))
         (4 (let ((a (z80-a cpu)))
              (declare (type u8 a))
              (setf (z80-a cpu) 0)
              (z80-sub8 cpu a 0 0)
              (z80-add-cycles cpu 8)))
         (5 (let ((dst (z80-pop16 cpu)))
              (declare (type u16 dst))
              (setf (z80-pc cpu) dst (z80-wz cpu) dst
                    (z80-iff1 cpu) (z80-iff2 cpu))
              ;; ED 4D (y = 1) is RETI: notify daisy-chained Z80 peripherals
              (when (= y 1)
                (z80-reti-hook cpu))
              (z80-add-cycles cpu 14)))
         (6 (setf (z80-im cpu) (case (logand y 3) (2 1) (3 2) (t 0)))
            (z80-add-cycles cpu 8))
         (t (case y
              (0 (setf (z80-i cpu) (z80-a cpu)) (z80-add-cycles cpu 9))
              (1 (setf (z80-r cpu) (z80-a cpu)) (z80-add-cycles cpu 9))
              (2 (let ((v (z80-i cpu)))
                   (declare (type u8 v))
                   (setf (z80-a cpu) v)
                   (z80-set-f cpu (logior (z80-szxy v) (if (/= (z80-iff2 cpu) 0) +flag-pv+ 0)
                                          (logand (z80-f cpu) +flag-c+)))
                   (z80-add-cycles cpu 9)))
              (3 (let ((v (z80-r cpu)))
                   (declare (type u8 v))
                   (setf (z80-a cpu) v)
                   (z80-set-f cpu (logior (z80-szxy v) (if (/= (z80-iff2 cpu) 0) +flag-pv+ 0)
                                          (logand (z80-f cpu) +flag-c+)))
                   (z80-add-cycles cpu 9)))
              (4 (let* ((hl (z80-hl-get cpu 0)) (m (z80-rd8 hl)) (a (z80-a cpu))
                        (na (logior (logand a #xF0) (logand m #x0F))))
                   (declare (type u16 hl) (type u8 m a na))
                   (z80-wr8 hl (logior (ash (logand a #x0F) 4) (ash m -4)))
                   (setf (z80-a cpu) na (z80-wz cpu) (wrap 16 (+ hl 1)))
                   (z80-set-f cpu (logior (z80-szxyp na) (logand (z80-f cpu) +flag-c+)))
                   (z80-add-cycles cpu 18)))
              (5 (let* ((hl (z80-hl-get cpu 0)) (m (z80-rd8 hl)) (a (z80-a cpu))
                        (na (logior (logand a #xF0) (ash m -4))))
                   (declare (type u16 hl) (type u8 m a na))
                   (z80-wr8 hl (logior (wrap 8 (ash m 4)) (logand a #x0F)))
                   (setf (z80-a cpu) na (z80-wz cpu) (wrap 16 (+ hl 1)))
                   (z80-set-f cpu (logior (z80-szxyp na) (logand (z80-f cpu) +flag-c+)))
                   (z80-add-cycles cpu 18)))
              (t (z80-add-cycles cpu 8))))))
      ((and (= x 2) (>= y 4) (<= z 3))
       (let ((step (if (logbitp 0 y) -1 1))
             (rep (if (logbitp 1 y) 1 0)))
         (declare (type s32 step) (type u8 rep))
         (case z
           (0 (z80-block-ld cpu step rep))
           (1 (z80-block-cp cpu step rep))
           (2 (z80-block-in cpu step rep))
           (t (z80-block-out cpu step rep)))))
      (t (z80-add-cycles cpu 8))))
  nil)

(defun z80-exec-main (cpu op idx prev-q)
  "execute unprefixed (IDX 0) or DD/FD-prefixed (IDX 1/2) opcode OP"
  (declare (type z80 cpu) (type u8 op idx prev-q))
  (let ((x (ash op -6)) (y (logand (ash op -3) 7)) (z (logand op 7))
        (p (logand (ash op -4) 3)) (q (logand (ash op -3) 1)))
    (declare (type u8 x y z p q))
    (case x
      (0
       (case z
         (0 (case y
              (0 (z80-add-cycles cpu 4))                                          ; NOP
              (1 (let ((a (z80-a cpu)) (f (z80-f cpu)))                           ; EX AF, AF'
                   (declare (type u8 a f))
                   (setf (z80-a cpu) (z80-a2 cpu) (z80-f cpu) (z80-f2 cpu)
                         (z80-a2 cpu) a (z80-f2 cpu) f))
                 (z80-add-cycles cpu 4))
              (2 (let ((d (z80-s8 (z80-fetch8 cpu))) (b (wrap 8 (- (z80-b cpu) 1)))) ; DJNZ d
                   (declare (type s32 d) (type u8 b))
                   (setf (z80-b cpu) b)
                   (if (/= b 0)
                       (let ((npc (wrap 16 (+ (z80-pc cpu) d))))
                         (declare (type u16 npc))
                         (setf (z80-pc cpu) npc (z80-wz cpu) npc)
                         (z80-add-cycles cpu 13))
                       (z80-add-cycles cpu 8))))
              (3 (let* ((d (z80-s8 (z80-fetch8 cpu)))                             ; JR d
                        (npc (wrap 16 (+ (z80-pc cpu) d))))
                   (declare (type s32 d) (type u16 npc))
                   (setf (z80-pc cpu) npc (z80-wz cpu) npc)
                   (z80-add-cycles cpu 12)))
              (t (let ((d (z80-s8 (z80-fetch8 cpu))))                             ; JR cc, d
                   (declare (type s32 d))
                   (if (= (z80-cc cpu (- y 4)) 1)
                       (let ((npc (wrap 16 (+ (z80-pc cpu) d))))
                         (declare (type u16 npc))
                         (setf (z80-pc cpu) npc (z80-wz cpu) npc)
                         (z80-add-cycles cpu 12))
                       (z80-add-cycles cpu 7))))))
         (1 (if (= q 0)
                (progn (z80-rp-set cpu p idx (z80-fetch16 cpu)) (z80-add-cycles cpu 10))  ; LD rp, nn
                (progn (z80-hl-set cpu idx (z80-add16 cpu (z80-hl-get cpu idx) (z80-rp-get cpu p idx)))
                       (z80-add-cycles cpu 11))))                                          ; ADD HL, rp
         (2 (case y
              (0 (let ((bc (z80-rp-get cpu 0 0)) (a (z80-a cpu)))                          ; LD (BC), A
                   (declare (type u16 bc) (type u8 a))
                   (z80-wr8 bc a)
                   (setf (z80-wz cpu) (logior (ash a 8) (logand (+ bc 1) #xFF)))
                   (z80-add-cycles cpu 7)))
              (1 (let ((bc (z80-rp-get cpu 0 0)))                                          ; LD A, (BC)
                   (declare (type u16 bc))
                   (setf (z80-a cpu) (z80-rd8 bc) (z80-wz cpu) (wrap 16 (+ bc 1)))
                   (z80-add-cycles cpu 7)))
              (2 (let ((de (z80-rp-get cpu 1 0)) (a (z80-a cpu)))                          ; LD (DE), A
                   (declare (type u16 de) (type u8 a))
                   (z80-wr8 de a)
                   (setf (z80-wz cpu) (logior (ash a 8) (logand (+ de 1) #xFF)))
                   (z80-add-cycles cpu 7)))
              (3 (let ((de (z80-rp-get cpu 1 0)))                                          ; LD A, (DE)
                   (declare (type u16 de))
                   (setf (z80-a cpu) (z80-rd8 de) (z80-wz cpu) (wrap 16 (+ de 1)))
                   (z80-add-cycles cpu 7)))
              (4 (let ((nn (z80-fetch16 cpu)))                                             ; LD (nn), HL
                   (declare (type u16 nn))
                   (z80-wr16 nn (z80-hl-get cpu idx))
                   (setf (z80-wz cpu) (wrap 16 (+ nn 1)))
                   (z80-add-cycles cpu 16)))
              (5 (let ((nn (z80-fetch16 cpu)))                                             ; LD HL, (nn)
                   (declare (type u16 nn))
                   (z80-hl-set cpu idx (z80-rd16 nn))
                   (setf (z80-wz cpu) (wrap 16 (+ nn 1)))
                   (z80-add-cycles cpu 16)))
              (6 (let ((nn (z80-fetch16 cpu)) (a (z80-a cpu)))                             ; LD (nn), A
                   (declare (type u16 nn) (type u8 a))
                   (z80-wr8 nn a)
                   (setf (z80-wz cpu) (logior (ash a 8) (logand (+ nn 1) #xFF)))
                   (z80-add-cycles cpu 13)))
              (t (let ((nn (z80-fetch16 cpu)))                                             ; LD A, (nn)
                   (declare (type u16 nn))
                   (setf (z80-a cpu) (z80-rd8 nn) (z80-wz cpu) (wrap 16 (+ nn 1)))
                   (z80-add-cycles cpu 13)))))
         (3 (z80-rp-set cpu p idx (wrap 16 (+ (z80-rp-get cpu p idx) (if (= q 0) 1 -1))))  ; INC/DEC rp
            (z80-add-cycles cpu 6))
         (4 (if (= y 6)
                (let ((ea (z80-ea cpu idx)))
                  (declare (type u16 ea))
                  (z80-wr8 ea (z80-inc8 cpu (z80-rd8 ea)))
                  (z80-add-cycles cpu 11))
                (progn (z80-r8-set cpu y idx (z80-inc8 cpu (z80-r8-get cpu y idx)))
                       (z80-add-cycles cpu 4))))
         (5 (if (= y 6)
                (let ((ea (z80-ea cpu idx)))
                  (declare (type u16 ea))
                  (z80-wr8 ea (z80-dec8 cpu (z80-rd8 ea)))
                  (z80-add-cycles cpu 11))
                (progn (z80-r8-set cpu y idx (z80-dec8 cpu (z80-r8-get cpu y idx)))
                       (z80-add-cycles cpu 4))))
         (6 (if (= y 6)
                (let* ((ea (z80-ea cpu idx)) (n (z80-fetch8 cpu)))
                  (declare (type u16 ea) (type u8 n))
                  (z80-wr8 ea n)
                  (z80-add-cycles cpu (if (> idx 0) 7 10))) ; 8 already added by z80-ea -> 15+4=19
                (progn (z80-r8-set cpu y idx (z80-fetch8 cpu))
                       (z80-add-cycles cpu 7))))
         (t (case y
              (0 (let* ((a (z80-a cpu)) (c (ash a -7)) (r (logior (wrap 8 (ash a 1)) c)))  ; RLCA
                   (declare (type u8 a c r))
                   (setf (z80-a cpu) r)
                   (z80-set-f cpu (logior (logand (z80-f cpu) (logior +flag-s+ +flag-z+ +flag-pv+))
                                          (logand r +flag-xy+) c))
                   (z80-add-cycles cpu 4)))
              (1 (let* ((a (z80-a cpu)) (c (logand a 1)) (r (logior (ash a -1) (ash c 7)))) ; RRCA
                   (declare (type u8 a c r))
                   (setf (z80-a cpu) r)
                   (z80-set-f cpu (logior (logand (z80-f cpu) (logior +flag-s+ +flag-z+ +flag-pv+))
                                          (logand r +flag-xy+) c))
                   (z80-add-cycles cpu 4)))
              (2 (let* ((a (z80-a cpu)) (c (ash a -7)) (r (logior (wrap 8 (ash a 1)) (logand (z80-f cpu) 1)))) ; RLA
                   (declare (type u8 a c r))
                   (setf (z80-a cpu) r)
                   (z80-set-f cpu (logior (logand (z80-f cpu) (logior +flag-s+ +flag-z+ +flag-pv+))
                                          (logand r +flag-xy+) c))
                   (z80-add-cycles cpu 4)))
              (3 (let* ((a (z80-a cpu)) (c (logand a 1)) (r (logior (ash a -1) (ash (logand (z80-f cpu) 1) 7)))) ; RRA
                   (declare (type u8 a c r))
                   (setf (z80-a cpu) r)
                   (z80-set-f cpu (logior (logand (z80-f cpu) (logior +flag-s+ +flag-z+ +flag-pv+))
                                          (logand r +flag-xy+) c))
                   (z80-add-cycles cpu 4)))
              (4 (z80-daa cpu) (z80-add-cycles cpu 4))                                     ; DAA
              (5 (let ((r (logxor (z80-a cpu) #xFF)))                                      ; CPL
                   (declare (type u8 r))
                   (setf (z80-a cpu) r)
                   (z80-set-f cpu (logior (logand (z80-f cpu) (logior +flag-s+ +flag-z+ +flag-pv+ +flag-c+))
                                          +flag-h+ +flag-n+ (logand r +flag-xy+)))
                   (z80-add-cycles cpu 4)))
              (6 (let* ((f (z80-f cpu))                                                    ; SCF
                        (xy (logand (logior (z80-a cpu) (logand f (logxor #xFF prev-q))) +flag-xy+)))
                   (declare (type u8 f xy))
                   (z80-set-f cpu (logior (logand f (logior +flag-s+ +flag-z+ +flag-pv+))
                                          +flag-c+ xy))
                   (z80-add-cycles cpu 4)))
              (t (let* ((f (z80-f cpu)) (c (logand f +flag-c+))                            ; CCF
                        (xy (logand (logior (z80-a cpu) (logand f (logxor #xFF prev-q))) +flag-xy+)))
                   (declare (type u8 f c xy))
                   (z80-set-f cpu (logior (logand f (logior +flag-s+ +flag-z+ +flag-pv+))
                                          (if (/= c 0) +flag-h+ +flag-c+)
                                          xy))
                   (z80-add-cycles cpu 4)))))))
      (1
       (cond
         ((and (= y 6) (= z 6))
          (setf (z80-halt cpu) 1)                                                          ; HALT
          (z80-add-cycles cpu 4))
         ((= y 6)
          ;; LD (HL/IX+d/IY+d), r  (r is always H/L, never IXH/IXL)
          (z80-wr8 (z80-ea cpu idx) (z80-r8-get cpu z 0))
          (z80-add-cycles cpu 7))
         ((= z 6)
          ;; LD r, (HL/IX+d/IY+d)
          (z80-r8-set cpu y 0 (z80-rd8 (z80-ea cpu idx)))
          (z80-add-cycles cpu 7))
         (t
          (z80-r8-set cpu y idx (z80-r8-get cpu z idx))
          (z80-add-cycles cpu 4))))
      (2
       (let ((v (if (= z 6) (z80-rd8 (z80-ea cpu idx)) (z80-r8-get cpu z idx))))
         (declare (type u8 v))
         (z80-alu cpu y v)
         (z80-add-cycles cpu (if (= z 6) 7 4))))
      (t
       (case z
         (0 (if (= (z80-cc cpu y) 1)                                                       ; RET cc
                (let ((dst (z80-pop16 cpu)))
                  (declare (type u16 dst))
                  (setf (z80-pc cpu) dst (z80-wz cpu) dst)
                  (z80-add-cycles cpu 11))
                (z80-add-cycles cpu 5)))
         (1 (if (= q 0)
                (progn (z80-rp2-set cpu p idx (z80-pop16 cpu)) (z80-add-cycles cpu 10))    ; POP rp2
                (case p
                  (0 (let ((dst (z80-pop16 cpu)))                                          ; RET
                       (declare (type u16 dst))
                       (setf (z80-pc cpu) dst (z80-wz cpu) dst)
                       (z80-add-cycles cpu 10)))
                  (1 (let ((b (z80-b cpu)) (c (z80-c cpu)) (d (z80-d cpu)) (e (z80-e cpu))
                           (h (z80-h cpu)) (l (z80-l cpu)))                                ; EXX
                       (declare (type u8 b c d e h l))
                       (setf (z80-b cpu) (z80-b2 cpu) (z80-c cpu) (z80-c2 cpu)
                             (z80-d cpu) (z80-d2 cpu) (z80-e cpu) (z80-e2 cpu)
                             (z80-h cpu) (z80-h2 cpu) (z80-l cpu) (z80-l2 cpu)
                             (z80-b2 cpu) b (z80-c2 cpu) c (z80-d2 cpu) d (z80-e2 cpu) e
                             (z80-h2 cpu) h (z80-l2 cpu) l))
                     (z80-add-cycles cpu 4))
                  (2 (setf (z80-pc cpu) (z80-hl-get cpu idx)) (z80-add-cycles cpu 4))      ; JP (HL/IX/IY)
                  (t (setf (z80-sp cpu) (z80-hl-get cpu idx)) (z80-add-cycles cpu 6)))))   ; LD SP, HL/IX/IY
         (2 (let ((nn (z80-fetch16 cpu)))                                                  ; JP cc, nn
              (declare (type u16 nn))
              (setf (z80-wz cpu) nn)
              (when (= (z80-cc cpu y) 1) (setf (z80-pc cpu) nn))
              (z80-add-cycles cpu 10)))
         (3 (case y
              (0 (let ((nn (z80-fetch16 cpu)))                                             ; JP nn
                   (declare (type u16 nn))
                   (setf (z80-pc cpu) nn (z80-wz cpu) nn)
                   (z80-add-cycles cpu 10)))
              (1 (z80-exec-cb cpu idx))                                                    ; CB prefix
              (2 (let ((n (z80-fetch8 cpu)) (a (z80-a cpu)))                               ; OUT (n), A
                   (declare (type u8 n a))
                   (z80-io-write8 (logior (ash a 8) n) a)
                   (setf (z80-wz cpu) (logior (ash a 8) (logand (+ n 1) #xFF)))
                   (z80-add-cycles cpu 11)))
              (3 (let* ((n (z80-fetch8 cpu))                                               ; IN A, (n)
                        (port (logior (ash (z80-a cpu) 8) n)))
                   (declare (type u8 n) (type u16 port))
                   (setf (z80-a cpu) (z80-io-read8 port)
                         (z80-wz cpu) (wrap 16 (+ port 1)))
                   (z80-add-cycles cpu 11)))
              (4 (let* ((sp (z80-sp cpu)) (m (z80-rd16 sp)))                               ; EX (SP), HL/IX/IY
                   (declare (type u16 sp m))
                   (z80-wr16 sp (z80-hl-get cpu idx))
                   (z80-hl-set cpu idx m)
                   (setf (z80-wz cpu) m)
                   (z80-add-cycles cpu 19)))
              (5 (let ((d (z80-d cpu)) (e (z80-e cpu)))                                    ; EX DE, HL (never IX/IY)
                   (declare (type u8 d e))
                   (setf (z80-d cpu) (z80-h cpu) (z80-e cpu) (z80-l cpu)
                         (z80-h cpu) d (z80-l cpu) e)
                   (z80-add-cycles cpu 4)))
              (6 (setf (z80-iff1 cpu) 0 (z80-iff2 cpu) 0 (z80-eidelay cpu) 0)              ; DI
                 (z80-add-cycles cpu 4))
              (t (setf (z80-eidelay cpu) 1)                                                ; EI
                 (z80-add-cycles cpu 4))))
         (4 (let ((nn (z80-fetch16 cpu)))                                                  ; CALL cc, nn
              (declare (type u16 nn))
              (setf (z80-wz cpu) nn)
              (if (= (z80-cc cpu y) 1)
                  (progn (z80-push16 cpu (z80-pc cpu)) (setf (z80-pc cpu) nn) (z80-add-cycles cpu 17))
                  (z80-add-cycles cpu 10))))
         (5 (if (= q 0)
                (progn (z80-push16 cpu (z80-rp2-get cpu p idx)) (z80-add-cycles cpu 11))   ; PUSH rp2
                (case p
                  (0 (let ((nn (z80-fetch16 cpu)))                                         ; CALL nn
                       (declare (type u16 nn))
                       (z80-push16 cpu (z80-pc cpu))
                       (setf (z80-pc cpu) nn (z80-wz cpu) nn)
                       (z80-add-cycles cpu 17)))
                  (2 (z80-exec-ed cpu))                                                    ; ED prefix
                  (t (z80-add-cycles cpu 4)))))                                            ; DD/FD handled in step
         (6 (z80-alu cpu y (z80-fetch8 cpu))                                               ; ALU A, n
            (z80-add-cycles cpu 7))
         (t (let ((dst (ash y 3)))                                                         ; RST y*8
              (declare (type u16 dst))
              (z80-push16 cpu (z80-pc cpu))
              (setf (z80-pc cpu) dst (z80-wz cpu) dst)
              (z80-add-cycles cpu 11)))))))
  nil)

(defun z80-serve-nmi (cpu)
  (declare (type z80 cpu))
  (setf (z80-halt cpu) 0 (z80-iff2 cpu) (z80-iff1 cpu) (z80-iff1 cpu) 0 (z80-eidelay cpu) 0
        (z80-q cpu) 0)
  (z80-inc-r cpu)
  (z80-push16 cpu (z80-pc cpu))
  (setf (z80-pc cpu) #x0066 (z80-wz cpu) #x0066)
  (z80-add-cycles cpu 11)
  nil)

(defun z80-im0-single-byte-p (op)
  "Return 1 when OP is a single-byte main-page Z80 instruction (no extra bus operand bytes)."
  (declare (type u8 op))
  (if (or (and (>= op #x40) (<= op #xBF))
          (= (logand op #xC7) #xC7) ; RST 00h..38h
          (= (logand op #xC7) #xC0) ; RET cc
          (= (logand op #xCF) #xC1) ; POP rr
          (= (logand op #xCF) #xC5) ; PUSH rr
          (= (logand op #xCF) #x03) ; INC rr
          (= (logand op #xCF) #x0B) ; DEC rr
          (= (logand op #xCF) #x09) ; ADD HL,rr
          (= (logand op #xC7) #x04) ; INC r
          (= (logand op #xC7) #x05) ; DEC r
          (= (logand op #xC7) #x07) ; RLCA/RRCA/RLA/RRA/DAA/CPL/SCF/CCF
          (= op #x00) (= op #x02) (= op #x08) (= op #x0A) (= op #x12) (= op #x1A)
          (= op #xC9) (= op #xD9) (= op #xE3) (= op #xE9) (= op #xEB)
          (= op #xF3) (= op #xF9) (= op #xFB))
      1
      0))

(defun z80-serve-irq (cpu)
  (declare (type z80 cpu))
  (setf (z80-halt cpu) 0 (z80-iff1 cpu) 0 (z80-iff2 cpu) 0 (z80-eidelay cpu) 0
        (z80-q cpu) 0)
  (z80-inc-r cpu)
  (let ((vec (z80-irq-ack-hook cpu)))
    (declare (type u8 vec))
    (case (z80-im cpu)
      (2 (z80-push16 cpu (z80-pc cpu))
         (let ((dst (z80-rd16 (logior (ash (z80-i cpu) 8) vec))))
           (declare (type u16 dst))
           (setf (z80-pc cpu) dst (z80-wz cpu) dst))
         (z80-add-cycles cpu 19))
      (0 (z80-add-cycles cpu 2)
         ;; IM 0: CALL nn / JP nn use im0-lo/im0-hi; single-byte opcodes (RST/NOP/etc.) via exec-main;
         ;; other multi-byte or prefixed bus opcodes are refused cleanly rather than reading from PC.
         (cond
           ((= vec #xCD)
            (let ((dst (logior (z80-im0-lo cpu) (ash (z80-im0-hi cpu) 8))))
              (declare (type u16 dst))
              (z80-push16 cpu (z80-pc cpu))
              (setf (z80-pc cpu) dst (z80-wz cpu) dst)
              (z80-add-cycles cpu 17)))
           ((= vec #xC3)
            (let ((dst (logior (z80-im0-lo cpu) (ash (z80-im0-hi cpu) 8))))
              (declare (type u16 dst))
              (setf (z80-pc cpu) dst (z80-wz cpu) dst)
              (z80-add-cycles cpu 10)))
           ((/= (z80-im0-single-byte-p vec) 0)
            (z80-exec-main cpu vec 0 0))
           (t
            (setf (z80-exc cpu) +exc-refused+
                  (z80-refused cpu) vec))))
      (t (z80-push16 cpu (z80-pc cpu))
         (setf (z80-pc cpu) #x0038 (z80-wz cpu) #x0038)
         (z80-add-cycles cpu 13))))
  nil)

(defun z80-step (cpu)
  "execute one Z80 instruction (or serve NMI/IRQ, or 4 T-states halted)"
  (declare (type z80 cpu))
  (let ((nmi (with-isa (z80) (interrupt-p :nmi))))
    (setf (z80-nmilast cpu) (z80-nmi cpu))
    (when nmi
      (z80-serve-nmi cpu)
      (return-from z80-step 0)))
  (when (with-isa (z80) (interrupt-p :irq))
    (z80-serve-irq cpu)
    (return-from z80-step 0))
  ;; HALT: 4 T-states of NOP until an interrupt wakes it
  (when (= (z80-halt cpu) 1)
    (setf (z80-q cpu) 0)
    (z80-inc-r cpu)
    (z80-add-cycles cpu 4)
    (return-from z80-step 0))
  ;; Fetch opcode, consuming any DD/FD prefix chain
  (let ((idx 0) (op 0) (prev-q (z80-q cpu)))
    (declare (type u8 idx op prev-q))
    (setf (z80-q cpu) 0)
    (loop
      (z80-inc-r cpu)
      (setq op (z80-fetch8 cpu))
      (cond ((= op #xDD) (setq idx 1 prev-q 0) (z80-add-cycles cpu 4))
            ((= op #xFD) (setq idx 2 prev-q 0) (z80-add-cycles cpu 4))
            (t (return))))
    (cond ((= op #xED) (z80-exec-ed cpu))
          ((= op #xCB) (z80-exec-cb cpu idx))
          (t (z80-exec-main cpu op idx prev-q))))
  ;; EI takes effect after the instruction following EI
  (case (z80-eidelay cpu)
    (1 (setf (z80-eidelay cpu) 2))
    (2 (setf (z80-eidelay cpu) 0 (z80-iff1 cpu) 1 (z80-iff2 cpu) 1))
    (t nil))
  0)

(defun z80-run (cpu max)
  "step up to MAX instructions -> steps executed"
  (declare (type z80 cpu) (type u32 max))
  (let ((n 0))
    (declare (type u32 n))
    (loop while (and (< n max) (= (z80-exc cpu) 0))
          do (z80-step cpu) (setq n (+ n 1)))
    n))

(defun z80-reset (cpu)
  "hardware reset [Z80UM]: PC 0, IFF1/IFF2 0, IM 0, I/R 0, AF/SP FFFFh; clears daisy-chain & IM0 state"
  (declare (type z80 cpu))
  (setf (z80-a cpu) #xFF (z80-f cpu) #xFF (z80-b cpu) 0 (z80-c cpu) 0
        (z80-d cpu) 0 (z80-e cpu) 0 (z80-h cpu) 0 (z80-l cpu) 0
        (z80-a2 cpu) 0 (z80-f2 cpu) 0 (z80-b2 cpu) 0 (z80-c2 cpu) 0
        (z80-d2 cpu) 0 (z80-e2 cpu) 0 (z80-h2 cpu) 0 (z80-l2 cpu) 0
        (z80-ix cpu) #xFFFF (z80-iy cpu) #xFFFF (z80-sp cpu) #xFFFF
        (z80-pc cpu) 0 (z80-npc cpu) 0 (z80-wz cpu) 0 (z80-q cpu) 0
        (z80-i cpu) 0 (z80-r cpu) 0
        (z80-iff1 cpu) 0 (z80-iff2 cpu) 0 (z80-im cpu) 0 (z80-eidelay cpu) 0
        (z80-halt cpu) 0 (z80-irq cpu) 0 (z80-nmi cpu) 0 (z80-nmilast cpu) 0
        (z80-ivec cpu) #xFF (z80-im0-lo cpu) 0 (z80-im0-hi cpu) 0
        (z80-daisy-pending cpu) 0 (z80-daisy-isr cpu) 0
        (z80-cycles cpu) 0 (z80-exc cpu) 0 (z80-refused cpu) 0)
  (dotimes (i 8) (setf (aref (z80-daisy-vec cpu) i) #xFF))
  nil)

(defun z80-reset-sys (cpu)
  "Hardware reset Z80 in system mode (alias of z80-reset)."
  (declare (type z80 cpu))
  (z80-reset cpu))

(defun z80-step-dt (cpu &optional (min-cycles 0))
  "execute one Z80 step and return elapsed T-states (clamped below at MIN-CYCLES)"
  (declare (type z80 cpu) (type u32 min-cycles))
  (let ((before (z80-cycles cpu)))
    (declare (type u64 before))
    (z80-step cpu)
    (let ((dt (wrap 32 (- (z80-cycles cpu) before))))
      (declare (type u32 dt))
      (if (< dt min-cycles) min-cycles dt))))

(declaim (type u32 *z80-last-ran*)
         (notinline z80-step-block-dt))
(defparameter *z80-last-ran* 1 "guest instructions run by the last Z80-STEP-BLOCK-DT")

(defun z80-step-block-dt (cpu budget room &optional (min-cycles 0))
  "execute one Z80 step (redefined by src/rec/z80.lisp to run a recompiled block) -> elapsed T-states"
  (declare (type z80 cpu) (type u32 budget room min-cycles) (ignore budget room))
  (setq *z80-last-ran* 1)
  (z80-step-dt cpu min-cycles))

(defun z80-report-stop (cpu)
  "log why CPU stopped on a non-zero Z80-EXC"
  (declare (type z80 cpu))
  (host-write-string "run: the Z80 stopped at $")
  (host-write-hex (z80-pc cpu) 4)
  (host-write-string ": opcode $")
  (host-write-hex (z80-refused cpu) 2)
  (host-newline)
  nil)

(defmacro z80-step-or-fault (cpu step-form stop-var &key (report t))
  "execute STEP-FORM on CPU; if Z80-EXC is non-zero, optionally log why,
   set STOP-VAR to 2, and (return) from the enclosing loop."
  `(progn
     ,step-form
     (when (/= (z80-exc ,cpu) 0)
       ,@(when report `((z80-report-stop ,cpu)))
       (setq ,stop-var 2)
       (return))))
