;;;; sm89-emit.lisp - scheduled run-time emitter of SM75+ SASS (128-bit words) over sasssch.lisp's scoreboard.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each SASS-* function appends one instruction (SM89-ENC-LO/HI, sm89-enc64.lisp) with its stall count,
;;;; barriers and wait mask. sm6x-emit.lisp gives the same functions for Pascal.

(in-package :isa.nvsass)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(+sass-max-scope+ sass-mov-i sass-mov-c sass-mov-r sass-s2r sass-iadd3 sass-imad sass-imul-hi sass-lop3
            sass-shf sass-isetp sass-isetp-imm sass-sel sass-plop3 sass-popc sass-flo
            sass-fadd sass-fmul sass-ffma sass-fmnmx sass-fsetp sass-dsetp sass-mufu sass-sincos sass-ex2 sass-frnd
            sass-f2f sass-f2i sass-i2f sass-dadd sass-dmul sass-dfma sass-ldg sass-stg sass-atomg sass-barrier sass-exit
            sass-scope-open sass-scope-close sass-branch sass-patch-scope sass-patch-branch sass-loop-close
            sass-dwords sass-word)
          :isa.nvsass)

  (defun %sm89-enc-sym (prefix op)
    (intern (concatenate 'string prefix (symbol-name op)) :isa.nvsass)))

(defconstant +sass-max-scope+ 16 "divergence scopes open at once: B0..B15")

(defun sass-emit128 (lo hi stall wr-bar rd-bar wait-mask)
  "Append the 128-bit instruction HI:LO with its scheduling control -> instruction index."
  (declare (type u64 lo hi) (type u32 stall wr-bar rd-bar wait-mask))
  (sass-put lo (sm89-set-ctrl-hi hi stall 0 wr-bar rd-bar wait-mask 0)))

(defmacro sm89-op (op args stall wr rd wt)
  `(sass-emit128 (,(%sm89-enc-sym "SM89-ENC-LO/" op) ,@args)
                 (,(%sm89-enc-sym "SM89-ENC-HI/" op) ,@args)
                 ,stall ,wr ,rd ,wt))

(defun sass-emit-reg (rd lo hi stall wide-d r1 r2 r3 r1-w r2-w r3-w bar-p)
  "Append HI:LO, which writes RD from R1, R2 and R3, under barrier 0 when BAR-P."
  (declare (type u32 rd stall wide-d r1 r2 r3 r1-w r2-w r3-w bar-p) (type u64 lo hi))
  (let ((wt (sass-wait-regs r1 r2 r3 r1-w r2-w r3-w 1 rd wide-d 7 7)))
    (declare (type u32 wt))
    (sass-touch-gpr rd wide-d)
    (sass-emit128 lo hi stall (if (/= bar-p 0) 0 7) 7 wt)
    (when (/= bar-p 0) (sass-note-wr rd wide-d)))
  1)

(defmacro sm89-reg-op (rd op args &key (stall 6) (wide-d 0) (r1 +sass-rz+) (r2 +sass-rz+) (r3 +sass-rz+)
                                    (r1-w 0) (r2-w 0) (r3-w 0) (bar-p 0))
  `(sass-emit-reg ,rd (,(%sm89-enc-sym "SM89-ENC-LO/" op) ,@args)
                      (,(%sm89-enc-sym "SM89-ENC-HI/" op) ,@args)
                      ,stall ,wide-d ,r1 ,r2 ,r3 ,r1-w ,r2-w ,r3-w ,bar-p))

;;; ---- Moves and system registers ---------------------------------------------

(defun sass-mov-i (rd imm32)
  (declare (type u32 rd imm32))
  (sm89-reg-op rd mov-ir (15 (wrap 32 imm32) rd 0 +sass-pt+)))

(defun sass-mov-c (rd bank byte-off)
  "RD = c[BANK][BYTE-OFF]"
  (declare (type u32 rd bank byte-off))
  (sm89-reg-op rd mov-cr (0 15 bank byte-off rd 0 +sass-pt+) :stall 15 :bar-p 1))

(defun sass-mov-r (rd rs)
  (declare (type u32 rd rs))
  (when (= rd rs) (return-from sass-mov-r 0))
  (sm89-reg-op rd mov-rr (15 rs rd 0 +sass-pt+) :r1 rs))

(defun sass-s2r (rd sr)
  (declare (type u32 rd sr))
  (sm89-reg-op rd s2r (sr rd 0 +sass-pt+) :stall 15 :bar-p 1))

;;; ---- Integers -----------------------------------------------------------------

(defun sass-iadd3-raw (rd ra rb b-neg carry-out-p carry-in-p)
  (declare (type u32 rd ra rb b-neg carry-out-p carry-in-p))
  (sass-touch-gpr rd 0)
  (let* ((p (if (/= carry-out-p 0) +sass-p0+ 7))
         (c0 (if (/= carry-in-p 0) +sass-p0+ 7))
         (wt (sass-wait-regs ra rb +sass-rz+ 0 0 0 1 rd 0 c0 p)))
    (declare (type u32 p c0 wt))
    (sm89-op iadd3-rr (1 7 7 p (if (/= carry-in-p 0) 0 1) c0 0 (if (/= carry-in-p 0) 1 0) 0 +sass-rz+ b-neg rb ra rd
                       0 +sass-pt+)
             (if (/= carry-out-p 0) 4 6) 7 7 wt)))

(defmacro sass-iadd3 (rd ra rb &key (b-neg 0) (carry-out 0) (carry-in 0))
  "RD = RA + RB, or RA - RB with B-NEG; CARRY-OUT writes and CARRY-IN adds the carry between two halves."
  `(sass-iadd3-raw ,rd ,ra ,rb ,b-neg ,carry-out ,carry-in))

(defun sass-imad (rd ra rb rc)
  "RD = RA * RB + RC, the low word. RD is none of RA and RB."
  (declare (type u32 rd ra rb rc))
  (sm89-reg-op rd imad-rr (1 7 7 0 0 0 rc 0 rb ra rd 0 +sass-pt+) :r1 ra :r2 rb :r3 rc))

(defun sass-imul-hi (rd ra rb)
  "RD = the high word of the unsigned RA * RB"
  (declare (type u32 rd ra rb))
  (sm89-reg-op rd imad-hi-rr (1 7 7 0 0 0 0 +sass-rz+ 0 rb ra rd 0 +sass-pt+) :r1 ra :r2 rb))

(defun sass-lop3 (rd ra rb rc lut)
  (declare (type u32 rd ra rb rc lut))
  (sm89-reg-op rd lop3-rr (15 7 0 lut rc rb ra rd 0 +sass-pt+) :r1 ra :r2 rb :r3 rc))

(defun sass-shf-raw (rd ra rb rc right dtype hi w)
  (declare (type u32 rd ra rb rc right dtype hi w))
  (sm89-reg-op rd shf-rr (hi right w dtype rc rb ra rd 0 +sass-pt+) :r1 ra :r2 rb :r3 rc))

(defmacro sass-shf (rd ra rb rc right dtype &key (hi 0) (w 0))
  "SHF of the pair RC:RA by RB: RIGHT, DTYPE (2 S32, 3 U32), the HI word of the result, W the count modulo 32."
  `(sass-shf-raw ,rd ,ra ,rb ,rc ,right ,dtype ,hi ,w))

(defun sass-isetp-raw (pd cmp signed ra rb ex plo)
  (declare (type u32 pd cmp signed ra rb ex plo))
  (let ((wt (sass-wait-regs ra rb +sass-rz+ 0 0 0 0 +sass-rz+ 0 plo pd)))
    (sm89-op isetp-rr (0 7 7 pd cmp 0 signed ex 0 plo rb ra 0 +sass-pt+) 8 7 7 wt)))

(defmacro sass-isetp (pd cmp signed ra rb &key (ex 0) (plo 7))
  "PD = RA CMP RB (1 lt, 2 eq, 3 le, 5 ne). EX compares high words, PLO the compare of the low ones."
  `(sass-isetp-raw ,pd ,cmp ,signed ,ra ,rb ,ex ,plo))

(defun sass-isetp-imm (pd cmp signed ra imm32)
  (declare (type u32 pd cmp signed ra imm32))
  (let ((wt (sass-wait-regs ra +sass-rz+ +sass-rz+ 0 0 0 0 +sass-rz+ 0 7 pd)))
    (sm89-op isetp-ir (0 7 7 pd cmp 0 signed 0 0 7 (wrap 32 imm32) ra 0 +sass-pt+) 8 7 7 wt)))

(defun sass-sel (rd ra rb pred-s)
  "RD = PRED-S ? RA : RB"
  (declare (type u32 rd ra rb pred-s))
  (sass-touch-gpr rd 0)
  (let ((wt (sass-wait-regs ra rb +sass-rz+ 0 0 0 1 rd 0 pred-s 7)))
    (sm89-op sel-rr (0 pred-s rb ra rd 0 +sass-pt+) 6 7 7 wt)))

(defun sass-plop3 (pd pa pb lut8)
  "PD = the truth table LUT8 of PA and PB (#xF0 PA, #x0F not PA, #xC0 and, #xFC or, #x3C xor)"
  (declare (type u32 pd pa pb lut8))
  (let ((lo (logand lut8 7))
        (hi (logand (ash lut8 -3) 31))
        (wt (sass-wait-regs +sass-rz+ +sass-rz+ +sass-rz+ 0 0 0 0 +sass-rz+ 0 pa pd)))
    (declare (type u32 lo hi wt))
    (when (= (sass-pred-waits-p pb) 1)
      (setq wt (sass-flush)))
    (sm89-op plop3 (0 pa 7 pd 0 pb hi 0 7 0 lo 0 0 +sass-pt+) 6 7 7 wt)))

(defun sass-popc (rd rb)
  (declare (type u32 rd rb))
  (sm89-reg-op rd popc-rr (0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1))

(defun sass-flo (rd rb)
  "RD = the leading zeros of RB, or -1 for 0"
  (declare (type u32 rd rb))
  (sm89-reg-op rd flo-rr (1 0 0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1))

;;; ---- Floats (a size code: 1 F16, 2 F32 or a word, 3 F64 or a pair) --------------

(defun sass-fadd (rd ra rb b-neg)
  (declare (type u32 rd ra rb b-neg))
  (sm89-reg-op rd fadd-rr (0 0 0 0 0 0 0 0 +sass-rz+ b-neg 0 rb ra rd 0 +sass-pt+) :r1 ra :r2 rb))

(defun sass-fmul (rd ra rb stall)
  (declare (type u32 rd ra rb stall))
  (sm89-reg-op rd fmul-rr (4 0 0 0 0 0 0 0 0 rb ra rd 0 +sass-pt+) :stall stall :r1 ra :r2 rb))

(defun sass-ffma (rd ra rb rc)
  (declare (type u32 rd ra rb rc))
  (sm89-reg-op rd ffma-rr (0 0 0 0 0 0 0 0 rc 0 0 rb ra rd 0 +sass-pt+) :r1 ra :r2 rb :r3 rc))

(defun sass-fmnmx (rd ra rb min-p)
  (declare (type u32 rd ra rb min-p))
  (sm89-reg-op rd fmnmx-rr (min-p 7 0 0 0 0 0 0 0 rb ra rd 0 +sass-pt+) :r1 ra :r2 rb))

(defun sass-fsetp (pd cmp ra rb)
  "PD = RA CMP RB (1 lt, 2 eq, 3 le, 5 ne, all ordered)"
  (declare (type u32 pd cmp ra rb))
  (let ((wt (sass-wait-regs ra rb +sass-rz+ 0 0 0 0 +sass-rz+ 0 7 pd)))
    (sm89-op fsetp-rr (0 7 7 pd 0 cmp 0 0 0 0 0 rb ra 0 +sass-pt+) 8 7 7 wt)))

(defun sass-dsetp (pd cmp ra rb)
  (declare (type u32 pd cmp ra rb))
  (let ((wt (sass-wait-regs ra rb +sass-rz+ 1 1 0 0 +sass-rz+ 0 7 pd)))
    (sm89-op dsetp-rr (0 7 7 pd cmp 0 0 0 0 0 rb ra 0 +sass-pt+) 15 0 7 wt)
    (sass-note-pred pd)))

(defun sass-mufu (op rd rb)
  "RD = function OP of RB (0 COS, 1 SIN, 2 EX2, 3 LG2, 4 RCP, 5 RSQ, 8 SQRT), its argument in MUFU's own form"
  (declare (type u32 op rd rb))
  (sm89-reg-op rd mufu-rr (op 0 0 0 0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1))

(defun sass-sincos (op rd rb tmp)
  "RD = the cosine (OP 0) or sine (OP 1) of RB radians, by way of TMP: MUFU takes turns, RB / (2 pi)"
  (declare (type u32 op rd rb tmp))
  (sass-mov-i tmp #x3E22F983)
  (sass-fmul tmp rb tmp 8)
  (sass-mufu op rd tmp))

(defun sass-ex2 (rd rb tmp)
  "RD = 2 to the power RB. EX2 takes its argument as it is."
  (declare (type u32 rd rb tmp) (ignorable tmp))
  (sass-mufu 2 rd rb))

(defun sass-frnd (rd rb rnd size)
  "RD = RB rounded to an integral float: RND 0 to even, 1 down, 3 towards zero"
  (declare (type u32 rd rb rnd size))
  (if (= size 3)
      (sm89-reg-op rd frnd64-rr (3 0 rnd 3 0 0 rb rd 0 +sass-pt+) :stall 15 :wide-d 1 :r1 rb :r1-w 1 :bar-p 1)
      (sm89-reg-op rd frnd-rr (2 0 rnd 2 0 0 0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1)))

(defun sass-f2f (rd rb dst src)
  (declare (type u32 rd rb dst src))
  (let ((dw (if (= dst 3) 1 0)) (sw (if (= src 3) 1 0)))
    (declare (type u32 dw sw))
    (if (or (= dst 3) (= src 3))
        (sm89-reg-op rd f2f64-rr (src 0 0 dst 0 0 0 rb rd 0 +sass-pt+) :stall 15 :wide-d dw :r1 rb :r1-w sw :bar-p 1)
        (sm89-reg-op rd f2f-rr (src 0 0 dst 0 0 0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1))))

(defun sass-f2i (rd rb dst src signed)
  "RD = RB (a float of SRC) towards zero, as an integer of DST"
  (declare (type u32 rd rb dst src signed))
  (let ((dw (if (= dst 3) 1 0)) (sw (if (= src 3) 1 0)))
    (declare (type u32 dw sw))
    (if (or (= dst 3) (= src 3))
        (sm89-reg-op rd f2i64-rr (src 0 3 (- 1 dw) dst signed 0 0 0 rb rd 0 +sass-pt+)
                     :stall 15 :wide-d dw :r1 rb :r1-w sw :bar-p 1)
        (sm89-reg-op rd f2i-rr (2 0 3 1 2 signed 0 0 0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1))))

(defun sass-i2f (rd rb dst src signed)
  (declare (type u32 rd rb dst src signed))
  (let ((dw (if (= dst 3) 1 0)) (sw (if (= src 3) 1 0)))
    (declare (type u32 dw sw))
    (if (or (= dst 3) (= src 3))
        (sm89-reg-op rd i2f64-rr (src 0 dst signed 0 rb rd 0 +sass-pt+) :stall 15 :wide-d dw :r1 rb :r1-w sw :bar-p 1)
        (sm89-reg-op rd i2f-rr (2 0 2 signed 0 rb rd 0 +sass-pt+) :stall 15 :r1 rb :bar-p 1))))

(defun sass-dadd (rd ra rb b-neg)
  (declare (type u32 rd ra rb b-neg))
  (sm89-reg-op rd dadd-rr (0 b-neg 0 0 0 rb ra rd 0 +sass-pt+)
               :stall 15 :wide-d 1 :r1 ra :r3 rb :r1-w 1 :r3-w 1 :bar-p 1))

(defun sass-dmul (rd ra rb)
  (declare (type u32 rd ra rb))
  (sm89-reg-op rd dmul-rr (0 0 0 0 0 rb ra rd 0 +sass-pt+) :stall 15 :wide-d 1 :r1 ra :r2 rb :r1-w 1 :r2-w 1 :bar-p 1))

(defun sass-dfma (rd ra rb rc)
  (declare (type u32 rd ra rb rc))
  (sm89-reg-op rd dfma-rr (0 0 0 0 0 rc 0 0 rb ra rd 0 +sass-pt+)
               :stall 15 :wide-d 1 :r1 ra :r2 rb :r3 rc :r1-w 1 :r2-w 1 :r3-w 1 :bar-p 1))

;;; ---- Memory and synchronisation (an address is the pair RA:RA + 1) ----------------

(defun sass-ldg (rd ra)
  (declare (type u32 rd ra))
  (sm89-reg-op rd ldg (1 1 7 #xA 0 4 1 0 0 0 63 ra rd 0 +sass-pt+) :stall 15 :r1 ra :r1-w 1 :bar-p 1))

(defun sass-stg (ra rb)
  (declare (type u32 ra rb))
  (let ((wt (sass-wait-regs ra rb +sass-rz+ 1 0 0 1 +sass-rz+ 0 7 7)))
    (sm89-op stg (1 1 #xA 0 4 1 63 0 rb ra 0 +sass-pt+) 15 7 0 wt)
    (sass-note-rd)))

(defun sass-atomg (how rd ra rb)
  "RD = the word at RA, which becomes its HOW (0 add, 5 and, 6 or) with RB"
  (declare (type u32 how rd ra rb))
  (sm89-reg-op rd atomg-nou (how 0 1 0 rb ra rd 0 +sass-pt+) :stall 15 :r1 ra :r2 rb :r1-w 1 :bar-p 1)
  (setq *sass-wr-pending* 1)
  0)

(defun sass-barrier ()
  "The workgroup's lanes meet, and each one's stores are visible to the others."
  (let ((wt (sass-flush)))
    (declare (type u32 wt))
    (sm89-op membar (0 5 0 +sass-pt+) 15 7 7 wt)
    (sm89-op bar (0 0 0 0 +sass-pt+) 15 7 7 0)))

(defun sass-exit ()
  (let ((wt (sass-flush)))
    (declare (type u32 wt))
    (sm89-op exit (0 +sass-pt+ 0 0 0 +sass-pt+) 15 7 7 wt)))

;;; ---- Divergence: BSSY opens a scope, BSYNC closes it, BRA goes between --------------

(defun sass-scope-open (wt)
  "Append the instruction that opens a scope, for SASS-PATCH-SCOPE -> its index"
  (declare (type u32 wt))
  (sass-emit128 0 0 6 7 7 wt))

(defun sass-scope-close (bar wt)
  "Append the instruction at which scope BAR's lanes meet."
  (declare (type u32 bar wt))
  (sm89-op bsync (0 +sass-pt+ bar 0 +sass-pt+) 15 7 7 wt))

(defun sass-branch (wt stall)
  "Append a branch, for SASS-PATCH-BRANCH -> its index"
  (declare (type u32 wt stall))
  (sass-emit128 0 0 stall 7 7 wt))

(defun sass-keep-ctrl (idx lo hi)
  "Put HI:LO at IDX with the scheduling control IDX has."
  (declare (type u32 idx) (type u64 lo hi))
  (setf (aref *sass-code-lo* idx) lo
        (aref *sass-code-hi* idx) (logior (logand hi #xC00001FFFFFFFFFF)
                                          (logand (aref *sass-code-hi* idx) #x003FFE0000000000)))
  0)

(defun sass-patch-scope (idx close-idx bar)
  "The scope opened at IDX closes at CLOSE-IDX."
  (declare (type u32 idx close-idx bar))
  (let ((rel30 (wrap 30 (* 4 (- (the s64 close-idx) (the s64 (+ idx 1)))))))
    (declare (type u64 rel30))
    (sass-keep-ctrl idx (sm89-enc-lo/bssy 0 +sass-pt+ rel30 bar 0 +sass-pt+)
                    (sm89-enc-hi/bssy 0 +sass-pt+ rel30 bar 0 +sass-pt+))))

(defun sass-patch-branch (idx target-idx pp pp-not)
  "The branch at IDX goes to TARGET-IDX where PP (or its negation) holds."
  (declare (type u32 idx target-idx pp pp-not))
  (let ((rel48 (wrap 48 (* 4 (- (the s64 target-idx) (the s64 (+ idx 1)))))))
    (declare (type u64 rel48))
    (sass-keep-ctrl idx (sm89-enc-lo/bra pp-not pp 0 rel48 0 0 +sass-pt+)
                    (sm89-enc-hi/bra pp-not pp 0 rel48 0 0 +sass-pt+))))

(defun sass-loop-close (idx-open top pcond bar wt)
  "End the loop that starts at TOP, in the scope opened at IDX-OPEN: go round where PCOND holds."
  (declare (type u32 idx-open top pcond bar wt))
  (let* ((idx-back (sass-branch wt 15))
         (exit *sass-pc*))
    (declare (type u32 idx-back exit))
    (sass-patch-branch idx-back top pcond 0)
    (sass-scope-close bar 0)
    (sass-patch-scope idx-open exit bar)))

;;; ---- The finished code -------------------------------------------------------------

(defun sass-dwords ()
  "32-bit words of the code in the buffer"
  (the u32 (* 4 *sass-pc*)))

(defun sass-word (idx)
  "32-bit word IDX of the code"
  (declare (type u32 idx))
  (let ((insn (ash idx -2)) (lane (logand idx 3)))
    (declare (type u32 insn lane))
    (if (>= insn *sass-pc*)
        0
        (let ((q (if (< lane 2) (aref *sass-code-lo* insn) (aref *sass-code-hi* insn))))
          (declare (type u64 q))
          (wrap 32 (if (= (logand lane 1) 0) q (ash q -32)))))))
