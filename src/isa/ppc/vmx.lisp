;;;; vmx.lisp - the PPU's VMX (AltiVec) unit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Lane-wise operations are written with vmap (src/core/vec.lisp), and a
;;;; lane by its number with lane-be, set-lane-be and vlanes-be: numbered
;;;; big-endian as in the VMX manual (docs/norm.md, topic 5). Whole-register
;;;; bitwise operations are plain 128-bit logand/logior/... on the v128 value.
;;;;
;;;; VSCR: SAT (bit 31, MSB-0) is set by every saturating instruction that
;;;; clamps a lane; NJ (bit 15) selects non-Java mode, where denormal float
;;;; operands and results are flushed to zero of the same sign. Float lanes
;;;; are single precision, the kit's IEEE primitives in round to nearest even
;;;; with VMX's rules around them (below, "single-precision lanes").
;;;;
;;;; TODO: vrefp/vrsqrtefp return the correctly rounded value where the Cell
;;;; gives its estimate (a model feature, model.lisp, once known).
;;;;
;;;; Every instruction here is a model's with the feature :vmx (the Cell,
;;;; ppc64le); the 750 family has none, and primary opcode 4 is its paired
;;;; singles' there.

(in-package :isa.ppc)

;; a VMX instruction: defined when the model has the feature :vmx.
;; On :oea64, raises :vmx-unusable (#xF20) when MSR[VEC] (bit 25 LSB-0) is clear.
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun vmx-guarded (options-and-body &optional (model (isa-model 'ppu)))
    (if (model-has-all model '(:oea64))
        (let ((options (loop while (and (consp (car options-and-body)) (keywordp (caar options-and-body)))
                             collect (pop options-and-body))))
          (append options
                  (list `(if (= (reg-field msr vec) 0) (raise :vmx-unusable) (progn ,@options-and-body)))))
        options-and-body)))

(defmacro defvmx (name pieces &rest options-and-body)
  (let ((enc (ppu-enc pieces)))
    `(with-family-models (m ppc)
       `(definsn ,(ppu-isa m) ,',name ,,enc (:feature :vmx) ,@(vmx-guarded ',options-and-body m)))))

(defmacro vscr-nj () `(reg-field vscr nj))
(defmacro set-sat () `(set-reg-field vscr sat 1))

;; the core's clamp to the w-bit range of SIGN (:signed or :unsigned), and
;; its test of a value out of that range
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun sat-op (sign) (ecase sign (:signed 'sats) (:unsigned 'satu)))
  (defun sat-p-op (sign) (ecase sign (:signed 'sats-p) (:unsigned 'satu-p))))

;; (vmap-sat w sign (lambda (args) expr) v...): lanes of expr clamped to the
;; w-bit range of SIGN; SAT is set when any lane was out of range
(defmacro vmap-sat (w sign fn &rest vectors)
  (let ((args (cadr fn)) (expr (caddr fn)))
    `(let ((r (vmap ,w (lambda ,args (,(sat-op sign) ,w ,expr)) ,@vectors))
           (o (vmap ,w (lambda ,args (,(sat-p-op sign) ,w ,expr)) ,@vectors)))
       (when (/= o 0) (set-sat))
       r)))

(defmacro defvx (name xo fields asm-ops doc &body body)
  `(defvmx ,name ((4 6) ,fields (,xo 11)) (:asm ,(ppu-mnemonic name) ,@asm-ops) (:doc ,doc) ,@body))
(defmacro defva (name xo doc &body body)
  `(defvmx ,name ((4 6) "vd:5 va:5 vb:5 vc:5" (,xo 6)) (:asm ,(ppu-mnemonic name) vd va vb vc)
     (:doc ,doc) ,@body))
;; the float multiply-adds are written vD, vA, vC, vB in assembler
(defmacro defva-acb (name xo doc &body body)
  `(defvmx ,name ((4 6) "vd:5 va:5 vb:5 vc:5" (,xo 6)) (:asm ,(ppu-mnemonic name) vd va vc vb)
     (:doc ,doc) ,@body))

;; the common VX shape: vd <- f(va, vb)
(defmacro defvx3 (name xo doc expr)
  `(defvx ,name ,xo "vd:5 va:5 vb:5" (vd va vb) ,doc
     (let ((a (reg vr va)) (b (reg vr vb))) (declare (ignorable a b)) (set-reg vr vd ,expr))))
(defmacro defvx2 (name xo doc expr)
  `(defvx ,name ,xo "vd:5 00000 vb:5" (vd vb) ,doc
     (let ((b (reg vr vb))) (set-reg vr vd ,expr))))

;;; integer add and subtract

(defvx3 vaddubm 0 "Vector Add Unsigned Byte Modulo" (vmap 8 (lambda (x y) (wrap 8 (+ x y))) a b))
(defvx3 vadduhm 64 "Vector Add Unsigned Halfword Modulo" (vmap 16 (lambda (x y) (wrap 16 (+ x y))) a b))
(defvx3 vadduwm 128 "Vector Add Unsigned Word Modulo" (vmap 32 (lambda (x y) (wrap 32 (+ x y))) a b))
(defvx3 vsububm 1024 "Vector Subtract Unsigned Byte Modulo" (vmap 8 (lambda (x y) (wrap 8 (- x y))) a b))
(defvx3 vsubuhm 1088 "Vector Subtract Unsigned Halfword Modulo" (vmap 16 (lambda (x y) (wrap 16 (- x y))) a b))
(defvx3 vsubuwm 1152 "Vector Subtract Unsigned Word Modulo" (vmap 32 (lambda (x y) (wrap 32 (- x y))) a b))
(defvx3 vaddcuw 384 "Vector Add and Write Carry-Out Unsigned Word"
  (vmap 32 (lambda (x y) (carry-out 32 x y)) a b))
(defvx3 vsubcuw 1408 "Vector Subtract and Write Carry-Out Unsigned Word"
  (vmap 32 (lambda (x y) (carry-out 32 x (wrap 32 (lognot y)) 1)) a b))

(defvx3 vaddubs 512 "Vector Add Unsigned Byte Saturate" (vmap-sat 8 :unsigned (lambda (x y) (+ x y)) a b))
(defvx3 vadduhs 576 "Vector Add Unsigned Halfword Saturate" (vmap-sat 16 :unsigned (lambda (x y) (+ x y)) a b))
(defvx3 vadduws 640 "Vector Add Unsigned Word Saturate" (vmap-sat 32 :unsigned (lambda (x y) (+ x y)) a b))
(defvx3 vaddsbs 768 "Vector Add Signed Byte Saturate"
  (vmap-sat 8 :signed (lambda (x y) (+ (sext 8 x) (sext 8 y))) a b))
(defvx3 vaddshs 832 "Vector Add Signed Halfword Saturate"
  (vmap-sat 16 :signed (lambda (x y) (+ (sext 16 x) (sext 16 y))) a b))
(defvx3 vaddsws 896 "Vector Add Signed Word Saturate"
  (vmap-sat 32 :signed (lambda (x y) (+ (sext 32 x) (sext 32 y))) a b))
(defvx3 vsububs 1536 "Vector Subtract Unsigned Byte Saturate" (vmap-sat 8 :unsigned (lambda (x y) (- x y)) a b))
(defvx3 vsubuhs 1600 "Vector Subtract Unsigned Halfword Saturate"
  (vmap-sat 16 :unsigned (lambda (x y) (- x y)) a b))
(defvx3 vsubuws 1664 "Vector Subtract Unsigned Word Saturate"
  (vmap-sat 32 :unsigned (lambda (x y) (- x y)) a b))
(defvx3 vsubsbs 1792 "Vector Subtract Signed Byte Saturate"
  (vmap-sat 8 :signed (lambda (x y) (- (sext 8 x) (sext 8 y))) a b))
(defvx3 vsubshs 1856 "Vector Subtract Signed Halfword Saturate"
  (vmap-sat 16 :signed (lambda (x y) (- (sext 16 x) (sext 16 y))) a b))
(defvx3 vsubsws 1920 "Vector Subtract Signed Word Saturate"
  (vmap-sat 32 :signed (lambda (x y) (- (sext 32 x) (sext 32 y))) a b))

;;; max, min, average

(defmacro defminmax (specs)
  `(progn
     ,@(mapcar (lambda (s)
                 (destructuring-bind (name xo w signed op doc) s
                   `(defvx3 ,name ,xo ,doc
                      (vmap ,w (lambda (x y)
                                 ,(if signed
                                      `(if (,op (sext ,w x) (sext ,w y)) x y)
                                      `(if (,op x y) x y)))
                            a b))))
               specs)))
(defminmax ((vmaxub 2 8 nil > "Vector Maximum Unsigned Byte")
            (vmaxuh 66 16 nil > "Vector Maximum Unsigned Halfword")
            (vmaxuw 130 32 nil > "Vector Maximum Unsigned Word")
            (vmaxsb 258 8 t > "Vector Maximum Signed Byte")
            (vmaxsh 322 16 t > "Vector Maximum Signed Halfword")
            (vmaxsw 386 32 t > "Vector Maximum Signed Word")
            (vminub 514 8 nil < "Vector Minimum Unsigned Byte")
            (vminuh 578 16 nil < "Vector Minimum Unsigned Halfword")
            (vminuw 642 32 nil < "Vector Minimum Unsigned Word")
            (vminsb 770 8 t < "Vector Minimum Signed Byte")
            (vminsh 834 16 t < "Vector Minimum Signed Halfword")
            (vminsw 898 32 t < "Vector Minimum Signed Word")))

(defvx3 vavgub 1026 "Vector Average Unsigned Byte" (vmap 8 (lambda (x y) (avgr 8 x y)) a b))
(defvx3 vavguh 1090 "Vector Average Unsigned Halfword" (vmap 16 (lambda (x y) (avgr 16 x y)) a b))
(defvx3 vavguw 1154 "Vector Average Unsigned Word" (vmap 32 (lambda (x y) (avgr 32 x y)) a b))
(defvx3 vavgsb 1282 "Vector Average Signed Byte"
  (vmap 8 (lambda (x y) (avgr 8 x y :signed)) a b))
(defvx3 vavgsh 1346 "Vector Average Signed Halfword"
  (vmap 16 (lambda (x y) (avgr 16 x y :signed)) a b))
(defvx3 vavgsw 1410 "Vector Average Signed Word"
  (vmap 32 (lambda (x y) (avgr 32 x y :signed)) a b))

;;; logical (whole register)

(defvx3 vand 1028 "Vector Logical AND" (logand a b))
(defvx3 vandc 1092 "Vector Logical AND with Complement" (logand a (wrap 128 (lognot b))))
(defvx3 vor 1156 "Vector Logical OR" (logior a b))
(defvx3 vxor 1220 "Vector Logical XOR" (logxor a b))
(defvx3 vnor 1284 "Vector Logical NOR" (wrap 128 (lognot (logior a b))))
(defva vsel 42 "Vector Select"
  (let ((c (reg vr vc))) (set-reg vr vd (logior (logand (reg vr vb) c) (logand (reg vr va) (wrap 128 (lognot c)))))))

;;; rotate and shift (lane-be counts are the low log2(w) bits of vB's lane)

(defvx3 vrlb 4 "Vector Rotate Left Byte" (vmap 8 (lambda (x y) (rotl 8 x y)) a b))
(defvx3 vrlh 68 "Vector Rotate Left Halfword" (vmap 16 (lambda (x y) (rotl 16 x y)) a b))
(defvx3 vrlw 132 "Vector Rotate Left Word" (vmap 32 (lambda (x y) (rotl 32 x y)) a b))
(defvx3 vslb 260 "Vector Shift Left Byte" (vmap 8 (lambda (x y) (wrap 8 (ash x (bit-field y 0 3)))) a b))
(defvx3 vslh 324 "Vector Shift Left Halfword" (vmap 16 (lambda (x y) (wrap 16 (ash x (bit-field y 0 4)))) a b))
(defvx3 vslw 388 "Vector Shift Left Word" (vmap 32 (lambda (x y) (wrap 32 (ash x (bit-field y 0 5)))) a b))
(defvx3 vsrb 516 "Vector Shift Right Byte" (vmap 8 (lambda (x y) (ash x (- (bit-field y 0 3)))) a b))
(defvx3 vsrh 580 "Vector Shift Right Halfword" (vmap 16 (lambda (x y) (ash x (- (bit-field y 0 4)))) a b))
(defvx3 vsrw 644 "Vector Shift Right Word" (vmap 32 (lambda (x y) (ash x (- (bit-field y 0 5)))) a b))
(defvx3 vsrab 772 "Vector Shift Right Algebraic Byte"
  (vmap 8 (lambda (x y) (ash (sext 8 x) (- (bit-field y 0 3)))) a b))
(defvx3 vsrah 836 "Vector Shift Right Algebraic Halfword"
  (vmap 16 (lambda (x y) (ash (sext 16 x) (- (bit-field y 0 4)))) a b))
(defvx3 vsraw 900 "Vector Shift Right Algebraic Word"
  (vmap 32 (lambda (x y) (ash (sext 32 x) (- (bit-field y 0 5)))) a b))

;; whole-register shifts by bits (count in the low 3 bits of vB's last byte)
;; and by octets (bits 1..4 of vB's last byte, MSB-0 121..124)
(defvx3 vsl 452 "Vector Shift Left" (wrap 128 (ash a (bit-field b 0 3))))
(defvx3 vsr 708 "Vector Shift Right" (ash a (- (bit-field b 0 3))))
(defvx3 vslo 1036 "Vector Shift Left by Octet" (wrap 128 (ash a (* 8 (bit-field b 3 4)))))
(defvx3 vsro 1100 "Vector Shift Right by Octet" (ash a (- (* 8 (bit-field b 3 4)))))

(defvmx vsldoi ((4 6) "vd:5 va:5 vb:5 . shb:4" (44 6)) (:asm "vsldoi" vd va vb shb)
  (:doc "Vector Shift Left Double by Octet Immediate")
  ;; the high 128 bits of vA:vB shifted left, with no value wider than a register
  (set-reg vr vd (if (= shb 0)
                     (reg vr va)
                     (logior (wrap 128 (ash (reg vr va) (* 8 shb))) (ash (reg vr vb) (- (* 8 shb) 128))))))

;;; compare (Rc = 1: CR6 <- all true, 0, all false, 0)

(defmacro defvcmp (name xo doc w test)
  `(defvmx ,name ((4 6) "vd:5 va:5 vb:5 rc:1" (,xo 10)) (:asm ,(ppu-mnemonic name) vd va vb) (:doc ,doc)
     (let ((r (vmap ,w (lambda (x y) (if ,test (ones ,w) 0)) (reg vr va) (reg vr vb))))
       (set-reg vr vd r)
       (when (= rc 1)
         (set-cr-field 6 (logior (ash (b2i (= r (ones 128))) 3) (ash (b2i (= r 0)) 1)))))))

(defvcmp vcmpequb 6 "Vector Compare Equal-to Unsigned Byte" 8 (= x y))
(defvcmp vcmpequh 70 "Vector Compare Equal-to Unsigned Halfword" 16 (= x y))
(defvcmp vcmpequw 134 "Vector Compare Equal-to Unsigned Word" 32 (= x y))
(defvcmp vcmpgtub 518 "Vector Compare Greater-Than Unsigned Byte" 8 (> x y))
(defvcmp vcmpgtuh 582 "Vector Compare Greater-Than Unsigned Halfword" 16 (> x y))
(defvcmp vcmpgtuw 646 "Vector Compare Greater-Than Unsigned Word" 32 (> x y))
(defvcmp vcmpgtsb 774 "Vector Compare Greater-Than Signed Byte" 8 (> (sext 8 x) (sext 8 y)))
(defvcmp vcmpgtsh 838 "Vector Compare Greater-Than Signed Halfword" 16 (> (sext 16 x) (sext 16 y)))
(defvcmp vcmpgtsw 902 "Vector Compare Greater-Than Signed Word" 32 (> (sext 32 x) (sext 32 y)))

;;; permute, merge, splat

;; byte vC[i][3:7] of the 32 bytes vA || vB: its bit 4 picks the register (as SPU shufb's selection reads)
(defva vperm 43 "Vector Permute"
  (let ((a (reg vr va)) (b (reg vr vb)) (c (reg vr vc)))
    (set-reg vr vd (vlanes-be 8 (i) (let ((k (lane-be 8 c i)))
                                      (if (logbitp 4 k) (lane-be 8 b (bit-field k 0 4)) (lane-be 8 a (bit-field k 0 4))))))))

(defmacro defmerge (name xo w base doc)
  `(defvx3 ,name ,xo ,doc
     (vlanes-be ,w (i) (if (evenp i) (lane-be ,w a (+ ,base (ash i -1))) (lane-be ,w b (+ ,base (ash i -1)))))))
(defmerge vmrghb 12 8 0 "Vector Merge High Byte")
(defmerge vmrghh 76 16 0 "Vector Merge High Halfword")
(defmerge vmrghw 140 32 0 "Vector Merge High Word")
(defmerge vmrglb 268 8 8 "Vector Merge Low Byte")
(defmerge vmrglh 332 16 4 "Vector Merge Low Halfword")
(defmerge vmrglw 396 32 2 "Vector Merge Low Word")

(defvx vspltb 524 "vd:5 . uimm:4 vb:5" (vd vb uimm) "Vector Splat Byte"
  (set-reg vr vd (vsplat 8 (lane-be 8 (reg vr vb) uimm))))
(defvx vsplth 588 "vd:5 .. uimm:3 vb:5" (vd vb uimm) "Vector Splat Halfword"
  (set-reg vr vd (vsplat 16 (lane-be 16 (reg vr vb) uimm))))
(defvx vspltw 652 "vd:5 ... uimm:2 vb:5" (vd vb uimm) "Vector Splat Word"
  (set-reg vr vd (vsplat 32 (lane-be 32 (reg vr vb) uimm))))
(defvx vspltisb 780 "vd:5 simm:5 00000" (vd simm) "Vector Splat Immediate Signed Byte"
  (set-reg vr vd (vsplat 8 (sext 5 simm))))
(defvx vspltish 844 "vd:5 simm:5 00000" (vd simm) "Vector Splat Immediate Signed Halfword"
  (set-reg vr vd (vsplat 16 (sext 5 simm))))
(defvx vspltisw 908 "vd:5 simm:5 00000" (vd simm) "Vector Splat Immediate Signed Word"
  (set-reg vr vd (vsplat 32 (sext 5 simm))))

;;; pack and unpack
;;; a pack's lane i of width w comes from lane i of (vA || vB) of width 2w

(defmacro pack-src (w i)
  (let ((n (floor 64 w)))                       ; source lanes per register
    `(if (< ,i ,n) (lane-be ,(* 2 w) a ,i) (lane-be ,(* 2 w) b (- ,i ,n)))))

(defvx3 vpkuhum 14 "Vector Pack Unsigned Halfword Unsigned Modulo" (vlanes-be 8 (i) (pack-src 8 i)))
(defvx3 vpkuwum 78 "Vector Pack Unsigned Word Unsigned Modulo" (vlanes-be 16 (i) (pack-src 16 i)))

(defmacro defpack-sat (name xo w signed-src sign doc)
  (let ((x (if signed-src `(sext ,(* 2 w) (pack-src ,w i)) `(pack-src ,w i))))
    `(defvx3 ,name ,xo ,doc
       (let ((r (vlanes-be ,w (i) (,(sat-op sign) ,w ,x)))
             (o (vlanes-be ,w (i) (,(sat-p-op sign) ,w ,x))))
         (when (/= o 0) (set-sat))
         r))))
(defpack-sat vpkuhus 142 8 nil :unsigned "Vector Pack Unsigned Halfword Unsigned Saturate")
(defpack-sat vpkuwus 206 16 nil :unsigned "Vector Pack Unsigned Word Unsigned Saturate")
(defpack-sat vpkshus 270 8 t :unsigned "Vector Pack Signed Halfword Unsigned Saturate")
(defpack-sat vpkswus 334 16 t :unsigned "Vector Pack Signed Word Unsigned Saturate")
(defpack-sat vpkshss 398 8 t :signed "Vector Pack Signed Halfword Signed Saturate")
(defpack-sat vpkswss 462 16 t :signed "Vector Pack Signed Word Signed Saturate")

;; 8:8:8:8 pixels to 1:5:5:5
(defvx3 vpkpx 782 "Vector Pack Pixel"
  (vlanes-be 16 (i) (let ((p (pack-src 16 i)))
                      (logior (ash (bit-at p 24) 15) (ash (bit-field p 19 5) 10)
                              (ash (bit-field p 11 5) 5) (bit-field p 3 5)))))

(defvx2 vupkhsb 526 "Vector Unpack High Signed Byte" (vlanes-be 16 (i) (sext 8 (lane-be 8 b i))))
(defvx2 vupkhsh 590 "Vector Unpack High Signed Halfword" (vlanes-be 32 (i) (sext 16 (lane-be 16 b i))))
(defvx2 vupklsb 654 "Vector Unpack Low Signed Byte" (vlanes-be 16 (i) (sext 8 (lane-be 8 b (+ i 8)))))
(defvx2 vupklsh 718 "Vector Unpack Low Signed Halfword" (vlanes-be 32 (i) (sext 16 (lane-be 16 b (+ i 4)))))
;; 1:5:5:5 pixels to 8:8:8:8 (the 1 bit sign-extended to a byte)
(defmacro unpack-pixel (p)
  `(let ((x ,p))
     (logior (ash (wrap 8 (sext 1 (bit-at x 15))) 24) (ash (bit-field x 10 5) 16)
             (ash (bit-field x 5 5) 8) (bit-field x 0 5))))
(defvx2 vupkhpx 846 "Vector Unpack High Pixel" (vlanes-be 32 (i) (unpack-pixel (lane-be 16 b i))))
(defvx2 vupklpx 974 "Vector Unpack Low Pixel" (vlanes-be 32 (i) (unpack-pixel (lane-be 16 b (+ i 4)))))

;;; multiply

;; even (odd = 0) or odd (odd = 1) lanes of width w, product in 2w
(defmacro defvmul (name xo w odd signed doc)
  (let ((x `(lane-be ,w a (+ (* 2 i) ,odd))) (y `(lane-be ,w b (+ (* 2 i) ,odd))))
    `(defvx3 ,name ,xo ,doc
       (vlanes-be ,(* 2 w) (i) ,(if signed `(* (sext ,w ,x) (sext ,w ,y)) `(* ,x ,y))))))
(defvmul vmuleub 520 8 0 nil "Vector Multiply Even Unsigned Byte")
(defvmul vmuleuh 584 16 0 nil "Vector Multiply Even Unsigned Halfword")
(defvmul vmulesb 776 8 0 t "Vector Multiply Even Signed Byte")
(defvmul vmulesh 840 16 0 t "Vector Multiply Even Signed Halfword")
(defvmul vmuloub 8 8 1 nil "Vector Multiply Odd Unsigned Byte")
(defvmul vmulouh 72 16 1 nil "Vector Multiply Odd Unsigned Halfword")
(defvmul vmulosb 264 8 1 t "Vector Multiply Odd Signed Byte")
(defvmul vmulosh 328 16 1 t "Vector Multiply Odd Signed Halfword")

(defva vmhaddshs 32 "Vector Multiply-High-Add Signed Halfword Saturate"
  (set-reg vr vd (vmap-sat 16 :signed
                           (lambda (x y z) (+ (ash (* (sext 16 x) (sext 16 y)) -15) (sext 16 z)))
                           (reg vr va) (reg vr vb) (reg vr vc))))
(defva vmhraddshs 33 "Vector Multiply-High Round-Add Signed Halfword Saturate"
  (set-reg vr vd (vmap-sat 16 :signed
                           (lambda (x y z) (+ (ash (+ (* (sext 16 x) (sext 16 y)) #x4000) -15) (sext 16 z)))
                           (reg vr va) (reg vr vb) (reg vr vc))))
(defva vmladduhm 34 "Vector Multiply-Low-Add Unsigned Halfword Modulo"
  (set-reg vr vd (vmap 16 (lambda (x y z) (wrap 16 (+ (* x y) z))) (reg vr va) (reg vr vb) (reg vr vc))))

;; sum over the n lanes of width w inside word i of f(a lane, b lane)
(defmacro word-sum (w i expr)
  (let ((n (floor 32 w)))
    `(+ ,@(loop for j below n
                collect `(let ((x (lane-be ,w a (+ (* ,n ,i) ,j))) (y (lane-be ,w b (+ (* ,n ,i) ,j))))
                           (declare (ignorable x y))
                           ,expr)))))

(defmacro defvmsum (name xo w doc term &optional sat)
  `(defva ,name ,xo ,doc
     (let ((a (reg vr va)) (b (reg vr vb)) (c (reg vr vc)))
       (set-reg vr vd ,(if sat
                           (let ((s `(+ (word-sum ,w i ,term) ,(if (eq sat :signed) '(sext 32 (lane-be 32 c i)) '(lane-be 32 c i)))))
                             `(let ((r (vlanes-be 32 (i) (,(sat-op sat) 32 ,s)))
                                    (o (vlanes-be 32 (i) (,(sat-p-op sat) 32 ,s))))
                                (when (/= o 0) (set-sat))
                                r))
                           `(vlanes-be 32 (i) (+ (word-sum ,w i ,term) (lane-be 32 c i))))))))

(defvmsum vmsumubm 36 8 "Vector Multiply-Sum Unsigned Byte Modulo" (* x y))
(defvmsum vmsummbm 37 8 "Vector Multiply-Sum Mixed Byte Modulo" (* (sext 8 x) y))
(defvmsum vmsumuhm 38 16 "Vector Multiply-Sum Unsigned Halfword Modulo" (* x y))
(defvmsum vmsumuhs 39 16 "Vector Multiply-Sum Unsigned Halfword Saturate" (* x y) :unsigned)
(defvmsum vmsumshm 40 16 "Vector Multiply-Sum Signed Halfword Modulo" (* (sext 16 x) (sext 16 y)))
(defvmsum vmsumshs 41 16 "Vector Multiply-Sum Signed Halfword Saturate" (* (sext 16 x) (sext 16 y))
  :signed)

;;; sum across

(defmacro sum-sat (sign make)
  `(let ((r (vlanes-be 32 (i) (,(sat-op sign) 32 ,make)))
         (o (vlanes-be 32 (i) (,(sat-p-op sign) 32 ,make))))
     (when (/= o 0) (set-sat))
     r))

(defvx3 vsum4ubs 1544 "Vector Sum across Quarter Unsigned Byte Saturate"
  (sum-sat :unsigned (+ (word-sum 8 i x) (lane-be 32 b i))))
(defvx3 vsum4sbs 1800 "Vector Sum across Quarter Signed Byte Saturate"
  (sum-sat :signed (+ (word-sum 8 i (sext 8 x)) (sext 32 (lane-be 32 b i)))))
(defvx3 vsum4shs 1608 "Vector Sum across Quarter Signed Halfword Saturate"
  (sum-sat :signed (+ (word-sum 16 i (sext 16 x)) (sext 32 (lane-be 32 b i)))))
(defvx3 vsum2sws 1672 "Vector Sum across Half Signed Word Saturate"
  (sum-sat :signed
           (if (evenp i) 0
               (+ (sext 32 (lane-be 32 a (- i 1))) (sext 32 (lane-be 32 a i)) (sext 32 (lane-be 32 b i))))))
(defvx3 vsumsws 1928 "Vector Sum across Signed Word Saturate"
  (sum-sat :signed
           (if (/= i 3) 0
               (+ (sext 32 (lane-be 32 a 0)) (sext 32 (lane-be 32 a 1)) (sext 32 (lane-be 32 a 2))
                  (sext 32 (lane-be 32 a 3)) (sext 32 (lane-be 32 b 3))))))

;;; VSCR

(defvx mfvscr 1540 "vd:5 00000 00000" (vd) "Move From Vector Status and Control Register"
  (set-reg vr vd (reg vscr)))
(defvx mtvscr 1604 "00000 00000 vb:5" (vb) "Move To Vector Status and Control Register"
  (set-reg vscr (logand (lane-be 32 (reg vr vb) 3) #x10001)))

;;; single-precision lanes ([AVPEM] 3.2, p. 3-9 to 3-14): the primitives in
;;; :f32 rounded to nearest even (3.2.3), no status bits but SAT. The rules
;;; around them:
;;;  * NJ = 1: a denormal operand reads as a zero of its sign (fdaz), a
;;;    denormal result is written as one (fftz) (3.2.1.2). The result is
;;;    flushed after rounding: the Cell gives FLT_MIN for a vnmsubfp whose
;;;    exact result lies just below it ([RPCS3] PPUInterpreter.cpp,
;;;    VNMSUBFP), where 3.2.4.6's tininess before rounding would give 0;
;;;  * a NaN operand: the first NaN of vA, vB, vC, made quiet (3.2.4.1);
;;;  * an invalid operation: 0x7FC00000 (3.2.4.2), the primitives' NaN.

(defmacro vscr-nj-p () `(= (vscr-nj) 1))
(defmacro vf-in (x) `(if (vscr-nj-p) (fdaz :f32 ,x) ,x))
(defmacro vf-out (r) `(if (vscr-nj-p) (fftz :f32 ,r) ,r))

;; the first NaN of a, b, c (lane-be bits), quiet
(defmacro vf-nan (a b c)
  `(fquiet :f32 (cond ((fnan-p :f32 ,a) ,a) ((fnan-p :f32 ,b) ,b) (t ,c))))

;; (op :f32 :rne x...) on the lanes xs (vA, vB, vC order) after NJ's
;; flush, with the VMX NaN rule (fmin and fmax take no rounding mode)
(defmacro vf-op (op &rest xs)
  (let ((vs (loop repeat (length xs) collect (gensym "X"))))
    `(let ,(mapcar (lambda (v x) `(,v (vf-in ,x))) vs xs)
       (if (or ,@(mapcar (lambda (v) `(fnan-p :f32 ,v)) vs))
           (vf-nan ,@(subseq (append vs (last vs) (last vs)) 0 3))
           (vf-out ,(if (member op '(fmin fmax)) `(,op :f32 ,@vs) `(,op :f32 :rne ,@vs)))))))

(defmacro defvf3 (name xo doc expr)
  `(defvx3 ,name ,xo ,doc (vmap 32 (lambda (x y) ,expr) a b)))

(defvf3 vaddfp 10 "Vector Add Floating-Point" (vf-op fadd x y))
(defvf3 vsubfp 74 "Vector Subtract Floating-Point" (vf-op fsub x y))
;; the larger (smaller) of the two, +0 above -0: IEEE 754-2019's maximum
;; (minimum) on non-NaNs [AVPEM] vmaxfp, vminfp
(defvf3 vmaxfp 1034 "Vector Maximum Floating-Point" (vf-op fmax x y))
(defvf3 vminfp 1098 "Vector Minimum Floating-Point" (vf-op fmin x y))

;; a * c + b with one rounding ([AVPEM] vmaddfp: RndToNearFP32 of the
;; exact (vA * vC) + vB; the Cell fuses it, [RPCS3] VMADDFP). The NaN order
;; is vA, vB, vC
(defva-acb vmaddfp 46 "Vector Multiply-Add Floating-Point"
  (set-reg vr vd (vmap 32 (lambda (x y z)
                            (let ((a (vf-in x)) (b (vf-in y)) (c (vf-in z)))
                              (if (or (fnan-p :f32 a) (fnan-p :f32 b) (fnan-p :f32 c))
                                  (vf-nan a b c)
                                  (vf-out (ffma :f32 :rne a c b)))))
                       (reg vr va) (reg vr vb) (reg vr vc))))
;; -(a * c - b), one rounding, a NaN result not negated
(defva-acb vnmsubfp 47 "Vector Negative Multiply-Subtract Floating-Point"
  (set-reg vr vd (vmap 32 (lambda (x y z)
                            (let ((a (vf-in x)) (b (vf-in y)) (c (vf-in z)))
                              (if (or (fnan-p :f32 a) (fnan-p :f32 b) (fnan-p :f32 c))
                                  (vf-nan a b c)
                                  (let ((r (ffma :f32 :rne a c (fneg :f32 b))))
                                    (vf-out (if (fnan-p :f32 r) r (fneg :f32 r)))))))
                       (reg vr va) (reg vr vb) (reg vr vc))))

;; [AVPEM] vexptefp, Table 6-5. Use the core exponential for the estimate, with the VMX
;; NaN and non-Java rules on each lane. Integral powers in range are exact.
(defvx2 vexptefp 394 "Vector 2 Raised to the Exponent Estimate Floating-Point"
  (vmap 32 (lambda (y)
             (let ((x (vf-in y)))
               (if (fnan-p :f32 x) (fquiet :f32 x) (vf-out (fexp2 :f32 x)))))
        b))

;; [AVPEM] vlogefp, Table 6-6. Use the core base-2 logarithm for the estimate, with the VMX
;; NaN and non-Java rules on each lane. Integral powers of two are exact.
(defvx2 vlogefp 458 "Vector Log2 Estimate Floating-Point"
  (vmap 32 (lambda (y)
             (let ((x (vf-in y)))
               (if (fnan-p :f32 x) (fquiet :f32 x) (vf-out (flog2 :f32 x)))))
        b))

;; reciprocal and reciprocal square root: [AVPEM] bounds the estimates'
;; error (1/4096), this gives the correctly rounded 1/x and the reciprocal
;; of the double square root rounded once to single (TODO: the Cell's
;; estimates, a model feature once known). The special values (Tables 6-7,
;; 6-8) are the primitives': 1/+-0 = +-inf, 1/sqrt(-x) a NaN
(defvx2 vrefp 266 "Vector Reciprocal Estimate Floating-Point"
  (vmap 32 (lambda (x) (vf-op fdiv #x3F800000 x)) b))
(defvx2 vrsqrtefp 330 "Vector Reciprocal Square Root Estimate Floating-Point"
  (vmap 32 (lambda (y)
             (let ((x (vf-in y)))
               (cond ((fnan-p :f32 x) (fquiet :f32 x))
                     ((fzero-p :f32 x) (fdiv :f32 :rne #x3F800000 x))
                     ((= (fsign :f32 x) 1) (fdefault-nan :f32))
                     (t (let* ((s (fsqrt :f64 :rne (fcvt :f64 :f32 :rne x)))
                               (q (fdiv :f64 :rtz #x3FF0000000000000 s)))
                          ;; 1/s rounded once to single: to odd in double, then to single [BOLDO08]
                          (vf-out (fcvt :f32 :f64 :rne
                                        (if (= (fflags fdiv :f64 :rtz #x3FF0000000000000 s) 0)
                                            q
                                            (logior q 1)))))))))
        b))

;; round to an integral value in rm, sign kept ([AVPEM] vrfin, vrfiz, vrfip, vrfim)
(defmacro vf-rint (x rm)
  `(let ((v (vf-in ,x))) (if (fnan-p :f32 v) (fquiet :f32 v) (fround-int :f32 ,rm v))))
(defvx2 vrfin 522 "Vector Round to Floating-Point Integer Nearest" (vmap 32 (lambda (x) (vf-rint x :rne)) b))
(defvx2 vrfiz 586 "Vector Round to Floating-Point Integer toward Zero" (vmap 32 (lambda (x) (vf-rint x :rtz)) b))
(defvx2 vrfip 650 "Vector Round to Floating-Point Integer toward +Infinity" (vmap 32 (lambda (x) (vf-rint x :rup)) b))
(defvx2 vrfim 714 "Vector Round to Floating-Point Integer toward -Infinity" (vmap 32 (lambda (x) (vf-rint x :rdn)) b))

;; 2^n as single bits (-126 <= n <= 127)
(defmacro f32-pow2 (n) `(ash (+ 127 ,n) 23))

;; integer lanes to float rounded to nearest, then divided by 2^uimm: exact,
;; the quotient stays normal ([AVPEM] vcfux, vcfsx)
(defvx vcfux 778 "vd:5 uimm:5 vb:5" (vd vb uimm) "Vector Convert From Unsigned Fixed-Point Word"
  (set-reg vr vd (vmap 32 (lambda (x) (fmul :f32 :rne (int-to-f :f32 :rne x) (f32-pow2 (- uimm))))
                       (reg vr vb))))
(defvx vcfsx 842 "vd:5 uimm:5 vb:5" (vd vb uimm) "Vector Convert From Signed Fixed-Point Word"
  (set-reg vr vd (vmap 32 (lambda (x) (fmul :f32 :rne (int-to-f :f32 :rne (sext 32 x)) (f32-pow2 (- uimm))))
                       (reg vr vb))))

;; float lanes * 2^uimm (exact, or an infinity that saturates the same) to
;; integers, truncated and saturated, SAT when saturated; a NaN gives 0
;; without SAT ([AVPEM] vctuxs, vctsxs; 3.2.4.1, 3.2.4.5)
(defmacro vf-to-int (lo hi)
  `(let* ((o 0)
          (r (vmap 32 (lambda (y)
                        (let ((x (fmul :f32 :rne (vf-in y) (f32-pow2 uimm))))
                          (when (and (not (fnan-p :f32 x))
                                     (/= (logand (fflags fcvt-to-int :f32 :rtz x ,lo ,hi) +fflag-invalid+) 0))
                            (setq o 1))
                          (wrap 32 (fcvt-to-int :f32 :rtz x ,lo ,hi))))
                   (reg vr vb))))
     (when (= o 1) (set-sat))
     (set-reg vr vd r)))
(defvx vctuxs 906 "vd:5 uimm:5 vb:5" (vd vb uimm) "Vector Convert To Unsigned Fixed-Point Word Saturate"
  (vf-to-int 0 #xFFFFFFFF))
(defvx vctsxs 970 "vd:5 uimm:5 vb:5" (vd vb uimm) "Vector Convert To Signed Fixed-Point Word Saturate"
  (vf-to-int #x-80000000 #x7FFFFFFF))

;; the quiet comparisons, false for a NaN ([AVPEM] 3.2.4.1)
(defvcmp vcmpeqfp 198 "Vector Compare Equal-to Floating-Point" 32 (= (feq :f32 (vf-in x) (vf-in y)) 1))
(defvcmp vcmpgefp 454 "Vector Compare Greater-Than-or-Equal-to Floating-Point" 32
  (= (fle :f32 (vf-in y) (vf-in x)) 1))
(defvcmp vcmpgtfp 710 "Vector Compare Greater-Than Floating-Point" 32 (= (flt :f32 (vf-in y) (vf-in x)) 1))

;; bounds: bit 0 <- not (a <= b), bit 1 <- not (a >= -b): both for a NaN;
;; Rc = 1: CR6 <- 0 0 (all within bounds) 0 ([AVPEM] vcmpbfp)
(defvmx vcmpbfp ((4 6) "vd:5 va:5 vb:5 rc:1" (966 10)) (:asm "vcmpbfp" vd va vb)
  (:doc "Vector Compare Bounds Floating-Point")
  (let ((r (vmap 32 (lambda (x y)
                      (let ((a (vf-in x)) (b (vf-in y)))
                        (logior (ash (- 1 (fle :f32 a b)) 31)
                                (ash (- 1 (fle :f32 (fneg :f32 b) a)) 30))))
                 (reg vr va) (reg vr vb))))
    (set-reg vr vd r)
    (when (= rc 1) (set-cr-field 6 (ash (b2i (= r 0)) 1)))))

;;; loads and stores (vector EAs are X-form; lvx/stvx ignore the low 4 bits)

(defmacro vea () `(ea-x ra rb))

(defmacro defvls (name xo doc &body options-and-body)
  "a VMX load or store indexed; options (:feature ...) before the body"
  (let ((options (loop while (and (consp (car options-and-body)) (keywordp (caar options-and-body)))
                       collect (pop options-and-body))))
    `(defvmx ,name ((31 6) "vd:5 ra:5 rb:5" (,xo 10) ".") (:asm ,(ppu-mnemonic name) vd ra rb) (:doc ,doc)
       ,@options
       (let ((ea (vea))) ,@options-and-body))))

(defvls lvx 103 "Load Vector Indexed" (ppu-commit (set-reg vr vd (mem 128 (logand ea (wrap 64 (lognot 15)))))))
(defvls lvxl 359 "Load Vector Indexed LRU" (ppu-commit (set-reg vr vd (mem 128 (logand ea (wrap 64 (lognot 15)))))))
(defvls stvx 231 "Store Vector Indexed" (set-mem 128 (logand ea (wrap 64 (lognot 15))) (reg vr vd)))
(defvls stvxl 487 "Store Vector Indexed LRU" (set-mem 128 (logand ea (wrap 64 (lognot 15))) (reg vr vd)))

;; element loads leave the other elements of vD unchanged
(defvls lvebx 7 "Load Vector Element Byte Indexed"
  (ppu-commit (set-reg vr vd (set-lane-be 8 (reg vr vd) (bit-field ea 0 4) (mem 8 ea)))))
(defvls lvehx 39 "Load Vector Element Halfword Indexed"
  (let ((a (logand ea (wrap 64 (lognot 1)))))
    (ppu-commit (set-reg vr vd (set-lane-be 16 (reg vr vd) (bit-field a 1 3) (mem 16 a))))))
(defvls lvewx 71 "Load Vector Element Word Indexed"
  (let ((a (logand ea (wrap 64 (lognot 3)))))
    (ppu-commit (set-reg vr vd (set-lane-be 32 (reg vr vd) (bit-field a 2 2) (mem 32 a))))))
(defvls stvebx 135 "Store Vector Element Byte Indexed"
  (set-mem 8 ea (lane-be 8 (reg vr vd) (bit-field ea 0 4))))
(defvls stvehx 167 "Store Vector Element Halfword Indexed"
  (let ((a (logand ea (wrap 64 (lognot 1))))) (set-mem 16 a (lane-be 16 (reg vr vd) (bit-field a 1 3)))))
(defvls stvewx 199 "Store Vector Element Word Indexed"
  (let ((a (logand ea (wrap 64 (lognot 3))))) (set-mem 32 a (lane-be 32 (reg vr vd) (bit-field a 2 2)))))

(defvls lvsl 6 "Load Vector for Shift Left"
  (set-reg vr vd (vlanes-be 8 (i) (+ (bit-field ea 0 4) i))))
(defvls lvsr 38 "Load Vector for Shift Right"
  (set-reg vr vd (vlanes-be 8 (i) (+ (- 16 (bit-field ea 0 4)) i))))

;;; The Cell's left/right loads and stores (the model feature :vmx-left-right,
;;; model/cell.lisp): not in other VMX implementations.

;; the bytes from ea to the end of its quadword, left justified, zero filled
(defmacro load-left () `(wrap 128 (ash (mem 128 (logand ea (wrap 64 (lognot 15)))) (* 8 (bit-field ea 0 4)))))
;; the bytes of ea's quadword before ea, right justified
(defmacro load-right () `(ash (mem 128 (logand ea (wrap 64 (lognot 15)))) (- (* 8 (- 16 (bit-field ea 0 4))))))
(defvls lvlx 519 "Load Vector Left Indexed" (:feature :vmx-left-right) (ppu-commit (set-reg vr vd (load-left))))
(defvls lvlxl 775 "Load Vector Left Indexed LRU" (:feature :vmx-left-right) (ppu-commit (set-reg vr vd (load-left))))
(defvls lvrx 551 "Load Vector Right Indexed" (:feature :vmx-left-right) (ppu-commit (set-reg vr vd (load-right))))
(defvls lvrxl 807 "Load Vector Right Indexed LRU" (:feature :vmx-left-right) (ppu-commit (set-reg vr vd (load-right))))

;; the leftmost 16 - (ea & 15) bytes of vS to ea...
(defmacro store-left ()
  `(let ((v (reg vr vd)) (sh (bit-field ea 0 4)))
     (dotimes (i (- 16 sh)) (set-mem 8 (+ ea i) (lane-be 8 v i)))))
;; ...and the rightmost (ea & 15) bytes to the start of ea's quadword
(defmacro store-right ()
  `(let ((v (reg vr vd)) (sh (bit-field ea 0 4)) (base (logand ea (wrap 64 (lognot 15)))))
     (dotimes (i sh) (set-mem 8 (+ base i) (lane-be 8 v (+ (- 16 sh) i))))))
(defvls stvlx 647 "Store Vector Left Indexed" (:feature :vmx-left-right) (store-left))
(defvls stvlxl 903 "Store Vector Left Indexed LRU" (:feature :vmx-left-right) (store-left))
(defvls stvrx 679 "Store Vector Right Indexed" (:feature :vmx-left-right) (store-right))
(defvls stvrxl 935 "Store Vector Right Indexed LRU" (:feature :vmx-left-right) (store-right))
