;; the Gekko's paired singles (src/isa/ppc/ps.lisp, gen/ps.lisp): the
;; encodings binutils gives against Dolphin's decode tables, each operation
;; on values worked out by hand, the quantized loads and stores, the single
;; forms that fill both halves, the 25-bit C operand and the estimate tables

(in-package :isa.ppc)

;; Dolphin's decode tables for primary opcode 4 (Interpreter_Tables.cpp at
;; [DOLPHIN]'s commit): (sub-opcode name), the sub-opcode at bits 1 and up;
;; and the primary opcodes of the quantized D forms
(defparameter *dolphin-op4*
  '((0 ps_cmpu0) (32 ps_cmpo0) (40 ps_neg) (136 ps_nabs) (264 ps_abs) (64 ps_cmpu1) (72 ps_mr) (96 ps_cmpo1)
    (528 ps_merge00) (560 ps_merge01) (592 ps_merge10) (624 ps_merge11) (1014 dcbz_l)
    (10 ps_sum0) (11 ps_sum1) (12 ps_muls0) (13 ps_muls1) (14 ps_madds0) (15 ps_madds1) (18 ps_div)
    (20 ps_sub) (21 ps_add) (23 ps_sel) (24 ps_res) (25 ps_mul) (26 ps_rsqrte) (28 ps_msub) (29 ps_madd)
    (30 ps_nmsub) (31 ps_nmadd) (6 psq_lx) (7 psq_stx) (38 psq_lux) (39 psq_stux)))
(defparameter *dolphin-primary* '((56 psq_l) (57 psq_lu) (60 psq_st) (61 psq_stu)))

(defun decoded-name (word)
  (let ((i (ppu-decode word)))
    (if (< i (length (isa-insn-list 'ppu))) (insn-name (nth i (isa-insn-list 'ppu))) 'none)))

(format t "encodings against Dolphin's tables:")
(let ((bad 0) (n 0))
  (dolist (e *dolphin-op4*)
    (setq n (+ n 1))
    (unless (eq (decoded-name (logior (ash 4 26) (ash (first e) 1))) (second e))
      (setq bad (+ bad 1)) (format t " ~(~A~)?" (second e))))
  (dolist (e *dolphin-primary*)
    (setq n (+ n 1))
    (unless (eq (decoded-name (ash (first e) 26)) (second e))
      (setq bad (+ bad 1)) (format t " ~(~A~)?" (second e))))
  (format t " ~D of ~D decode as Dolphin's~%" (- n bad) n))

;; run PROGRAM at *org* in supervisor state with FP on, HID2 = LSQE WPE PSE
;; LCE and HID0[DCE]; INIT prepares the cpu; an exception stops the run
(defun run-ps (program &optional init)
  (let ((cpu (make-ppu)) (end (ppu-load-program program *org*)))
    (setf (ppu-pc cpu) *org* (ppu-msr cpu) #x2000
          (ppu-hid2 cpu) #xF0000000 (aref (ppu-spr cpu) 1008) #x4000)
    (when init (funcall init cpu))
    (let ((n (ppu-run cpu end 500)))
      (unless (= (ppu-pc cpu) end)
        (format t " stopped at ~X after ~D steps, exc ~D~%" (- (ppu-pc cpu) *org*) n (ppu-exc cpu))))
    cpu))

(defun show-ps (cpu &rest regs)
  (dolist (r regs) (format t " f~D=~X/~X" r (aref (ppu-fpr cpu) r) (aref (ppu-ps1 cpu) r)))
  (terpri))

;; doubles of the values the cases use
(defconstant +d0.25+ #x3FD0000000000000)
(defconstant +d0.5+ #x3FE0000000000000)
(defconstant +d1+ #x3FF0000000000000)
(defconstant +d1.5+ #x3FF8000000000000)
(defconstant +d2+ #x4000000000000000)
(defconstant +d2.25+ #x4002000000000000)
(defconstant +d3+ #x4008000000000000)
(defconstant +d4+ #x4010000000000000)
(defconstant +d5+ #x4014000000000000)
(defconstant +dm0.5+ #xBFE0000000000000)
(defconstant +dm1+ #xBFF0000000000000)

(defun set-pair (cpu n a b) (setf (aref (ppu-fpr cpu) n) a (aref (ppu-ps1 cpu) n) b))

(format t "ps_add ps_sub ps_mul ps_div: each half~%")
;; f1 = (1.5, 2.25), f2 = (0.25, -0.5): add (1.75, 1.75), sub (1.25, 2.75), mul (0.375, -1.125),
;; div (6, -4.5)
(show-ps (run-ps '((ps_add 3 1 2) (ps_sub 4 1 2) (ps_mul 5 1 2) (ps_div 6 1 2))
                 (lambda (cpu) (set-pair cpu 1 +d1.5+ +d2.25+) (set-pair cpu 2 +d0.25+ +dm0.5+)))
         3 4 5 6)

(format t "ps_madd ps_msub ps_nmadd ps_nmsub, ps_madds0 ps_madds1, ps_muls0 ps_muls1~%")
;; a = (2, 3), c = (3, 4), b = (1, 5): madd (7, 17), msub (5, 7), nmadd (-7, -17), nmsub (-5, -7),
;; madds0 (2*3+1, 3*3+5) = (7, 14), madds1 (2*4+1, 3*4+5) = (9, 17), muls0 (6, 9), muls1 (8, 12)
(show-ps (run-ps '((ps_madd 10 1 2 3) (ps_msub 11 1 2 3) (ps_nmadd 12 1 2 3) (ps_nmsub 13 1 2 3)
                   (ps_madds0 14 1 2 3) (ps_madds1 15 1 2 3) (ps_muls0 16 1 2) (ps_muls1 17 1 2))
                 (lambda (cpu) (set-pair cpu 1 +d2+ +d3+) (set-pair cpu 2 +d3+ +d4+) (set-pair cpu 3 +d1+ +d5+)))
         10 11 12 13 14 15 16 17)

(format t "ps_sum0 ps_sum1, the merges, ps_mr ps_neg ps_abs ps_nabs, ps_sel~%")
;; a = (1, 0.25), b = (0.5, 2), c = (3, 5): sum0 (1 + 2, 5) = (3, 5), sum1 (3, 3); merge00 (1, 0.5),
;; merge01 (1, 2), merge10 (0.25, 0.5), merge11 (0.25, 2); neg of (-0.5, 1) is (0.5, -1); sel by
;; a2 = (-1, 0.25): (b0, c1) = (0.5, 5)
(show-ps (run-ps '((ps_sum0 4 1 3 2) (ps_sum1 5 1 3 2) (ps_merge00 6 1 2) (ps_merge01 7 1 2)
                   (ps_merge10 8 1 2) (ps_merge11 9 1 2) (ps_mr 10 9) (ps_neg 11 12) (ps_abs 13 12)
                   (ps_nabs 14 11) (ps_sel 15 16 3 2))
                 (lambda (cpu) (set-pair cpu 1 +d1+ +d0.25+) (set-pair cpu 2 +d0.5+ +d2+) (set-pair cpu 3 +d3+ +d5+)
                   (set-pair cpu 12 +dm0.5+ +d1+) (set-pair cpu 16 +dm1+ +d0.25+)))
         4 5 6 7 8 9 10 11 13 14 15)

(format t "ps_cmpu0 ps_cmpo1: CR fields~%")
;; f1 = (1, 3), f2 = (2, 2): cmpu0 1 < 2 -> LT in cr1; cmpo1 3 > 2 -> GT in cr2; cmpu1 of a NaN -> SO in cr3
(let ((cpu (run-ps '((ps_cmpu0 1 1 2) (ps_cmpo1 2 1 2) (ps_cmpu1 3 1 4) (mfcr 3))
                   (lambda (cpu) (set-pair cpu 1 +d1+ +d3+) (set-pair cpu 2 +d2+ +d2+)
                     (set-pair cpu 4 +d1+ #x7FF8000000000000)))))
  (show-gprs cpu 3))

(format t "the single forms fill both halves, the double forms ps0 alone~%")
;; f1 = (1, 1), f2 = (2, 2) by lfs; fadds f3 = 3 in both; fadd f4 = 3 in ps0, ps1 kept (0.5); lfd
;; f5 = 4 in ps0, ps1 kept; frsp f6 of 1/3 in both
(let ((cpu (run-ps '((lis 3 2) (lis 4 #x3F80) (stw 4 0 3) (lis 4 #x4000) (stw 4 4 3)
                     (lfs 1 0 3) (lfs 2 4 3) (fadds 3 1 2) (fadd 4 1 2)
                     (lis 4 #x4010) (stw 4 8 3) (li 4 0) (stw 4 12 3) (lfd 5 8 3) (frsp 6 7))
                   (lambda (cpu) (set-pair cpu 4 0 +d0.5+) (set-pair cpu 5 0 +d0.5+)
                     (setf (aref (ppu-fpr cpu) 7) #x3FD5555555555555)))))
  (show-ps cpu 1 2 3 4 5 6))

(format t "a single multiply's C operand rounded to 25 bits~%")
;; c = 1 + 2^-24 + 2^-40: its bit 27 is 0, so it becomes 1 + 2^-24, and a = 1 times it is a tie that
;; rounds to 1.0 in single (to 1 + 2^-23 = #x3FF0000020000000 had c been taken whole); fmul (double)
;; takes c whole
(show-ps (run-ps '((ps_mul 3 1 2) (fmuls 4 1 2) (fmul 5 1 2) (fmadds 6 1 2 7))
                 (lambda (cpu) (set-pair cpu 1 +d1+ +d1+) (set-pair cpu 2 #x3FF0000010001000 #x3FF0000010001000)
                   (set-pair cpu 7 0 0)))
         3 4 5 6)
(format t " mul-c25: ~X ~X ~X~%" (mul-c25 #x3FF0000018000000) (mul-c25 #x3FF0000007FFFFFF)
        (mul-c25 #x0000000000000003))

(format t "the Gekko's estimates~%")
;; fres(1) = 2^-1 * (1 + #x7FF800/2^23); fres(2) a quarter of 2 * that; fres of an exponent field
;; under 895 the largest single; frsqrte(4) = 2^-2 * (1 + #x3FFA000/2^26); ps_res and ps_rsqrte
;; per half
(show-ps (run-ps '((fres 3 1) (fres 4 2) (fres 5 8) (frsqrte 6 9) (ps_res 10 11) (ps_rsqrte 12 11))
                 (lambda (cpu) (set-pair cpu 1 +d1+ 0) (set-pair cpu 2 +d2+ 0)
                   (set-pair cpu 8 #x3700000000000000 0) (set-pair cpu 9 +d4+ 0) (set-pair cpu 11 +d1+ +d4+)))
         3 4 5 6 10 12)

(format t "quantized loads and stores~%")
;; GQR1: load s16 scale 8, store s8 scale 2; GQR2: load u8 scale -1 (x 2), store u16 scale 0;
;; memory at #x20000: s16 256, -256 (-> 1, -1); at #x20004 the u8s 3, 200 (-> 6, 400)
(let ((cpu (run-ps '((lis 3 2) (li 4 256) (sth 4 0 3) (li 4 -256) (sth 4 2 3)
                     (li 4 #x3C8) (sth 4 4 3)              ; bytes 3, 200
                     (psq_l 1 0 3 0 1)                      ; (1, -1)
                     (psq_l 2 4 3 0 2)                      ; (6, 400)
                     (psq_l 3 0 3 1 1)                      ; w: (1, 1.0)
                     (psq_st 1 16 3 0 1) (lwz 5 16 3)       ; s8 x4: 04 FC at +16
                     (psq_st 2 20 3 0 1) (lwz 6 20 3)       ; s8 x4 clamped: 24 = #x18, 1600 -> 127
                     (psq_st 2 24 3 0 2) (lwz 7 24 3)       ; u16: 6, 400
                     (psq_st 1 28 3 1 2) (lwz 8 28 3)       ; w: ps0 alone, u16 1: two bytes
                     (psq_l 4 8 3 0 0)                       ; GQR0 singles: whatever is at +8, +12
                     (addi 9 3 32) (psq_stu 1 8 9 0 0) (lwz 10 40 3) (lwz 11 44 3))
                   (lambda (cpu) (setf (aref (ppu-spr cpu) 913) #x08070206 (aref (ppu-spr cpu) 914) #x3F040005)))))
  (show-ps cpu 1 2 3)
  (show-gprs cpu 5 6 7 8 9 10 11))

;; a NaN stores the end of the range its sign gives, as an infinity of that sign does ([750CL]
;; 2.3.4.3): f1 = (+NaN, -NaN), f2 = (+inf, -inf); GQR3 stores u8, GQR4 s16: FF 00 at +0,
;; 7FFF 8000 at +4, FF 00 at +8, 7FFF 8000 at +12, from #x30000 (the cases after read #x20000)
(format t "quantized stores of NaNs and infinities~%")
(let ((cpu (run-ps '((lis 3 3)
                     (psq_st 1 0 3 0 3) (psq_st 1 4 3 0 4) (psq_st 2 8 3 0 3) (psq_st 2 12 3 0 4)
                     (lhz 5 0 3) (lwz 6 4 3) (lhz 7 8 3) (lwz 8 12 3))
                   (lambda (cpu)
                     (set-pair cpu 1 #x7FF8000000000000 #xFFF8000000000000)
                     (set-pair cpu 2 #x7FF0000000000000 #xFFF0000000000000)
                     (setf (aref (ppu-spr cpu) 915) #x00000004 (aref (ppu-spr cpu) 916) #x00000007)))))
  (show-gprs cpu 5 6 7 8))

;; HID2 with LSQE alone (PSE clear): ps_add and psq_lx are illegal instructions ([750CL] table
;; 2-7), each stopped at its own address with :illegal
(format t "HID2[PSE] clear~%")
(run-ps '((ps_add 1 2 3)) (lambda (cpu) (setf (ppu-hid2 cpu) #x80000000)))
(run-ps '((lis 3 2) (psq_lx 1 3 0 0 0)) (lambda (cpu) (setf (ppu-hid2 cpu) #x80000000)))

(format t "a reserved type, HID2[LSQE] clear, dcbz_l's checks~%")
(let ((cpu (run-ps '((lis 3 2) (psq_l 1 0 3 0 3)) (lambda (cpu) (setf (aref (ppu-spr cpu) 915) #x00010000)))))
  (declare (ignore cpu)))
(let ((cpu (run-ps '((lis 3 2) (psq_l 1 0 3 0 0)) (lambda (cpu) (setf (ppu-hid2 cpu) #x60000000)))))
  (declare (ignore cpu)))
(let ((cpu (run-ps '((lis 3 2) (psq_lx 1 3 0 0 0)) (lambda (cpu) (setf (ppu-hid2 cpu) #x60000000)))))
  (format t " psq_lx with LSQE clear: f1 ps1 ~X~%" (aref (ppu-ps1 cpu) 1)))
(let ((cpu (run-ps '((lis 3 2) (li 4 -1) (stw 4 36 3) (li 5 32) (dcbz_l 3 5) (lwz 6 36 3)))))
  (show-gprs cpu 6))
(let ((cpu (run-ps '((lis 3 2) (li 5 32) (dcbz_l 3 5)) (lambda (cpu) (setf (ppu-hid2 cpu) #xE0000000)))))
  (declare (ignore cpu)))
(let ((cpu (run-ps '((lis 3 2) (li 5 32) (dcbz_l 3 5)) (lambda (cpu) (setf (aref (ppu-spr cpu) 1008) 0)))))
  (declare (ignore cpu)))

(format t "FP unavailable for a paired single~%")
(let ((cpu (run-ps '((ps_add 3 1 2)) (lambda (cpu) (setf (ppu-msr cpu) 0)))))
  (declare (ignore cpu)))
