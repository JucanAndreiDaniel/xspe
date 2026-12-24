;;;; state.lisp - the PA-RISC (HPPA) state: GR0-GR31, FR0-FR31, SR0-SR7, CR0-CR31, IAQ, PSW, exceptions, memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One state struct for both PA-RISC 1.1 (hppa32) and PA-RISC 2.0 (hppa64):
;;;;
;;;;   gr[0..31]     64-bit general registers; GR0 reads as 0 and writes are
;;;;                 dropped (core's :zero). On hppa32, results are masked to
;;;;                 32 bits; on hppa64, PSW.W selects 64-bit wide addressing.
;;;;   fr[0..31]     64-bit floating-point registers; FR0 high 32 bits hold FPSR
;;;;                 (rounding mode, comparison queue C/CA, sticky flags) and
;;;;                 data reads of FR0 return +0.0. Single-precision 6-bit
;;;;                 indices select fr[n & 31] high 32 bits (n < 32, Left) or
;;;;                 low 32 bits (n >= 32, Right).
;;;;   sr[0..7]      Space registers SR0-SR7.
;;;;   cr[0..31]     Control registers (CR11 = SAR, CR14 = IVA, CR16 = IT,
;;;;                 CR17 = IIASQ, CR18 = IIAOQ, CR19 = IIR, CR20 = ISR,
;;;;                 CR21 = IOR, CR22 = IPSW, CR24..31 = TR0..TR7).
;;;;   shadow[0..6]  Shadow registers (GR1, 8, 9, 16, 17, 24, 25).
;;;;   iaoq-f/b/n    Two-stage Instruction Address Offset Queue (front, back,
;;;;                 next for branches) and corresponding IASQ.
;;;;   psw           Processor Status Word (bit 21 = N nullify, bit 26 = E
;;;;                 little-endian data, bit 27 = W wide addressing, bits
;;;;                 15..8 = CB[7..0]).
;;;;   cb            16-bit nibble carry/borrow vector (bits 7..0 mirrored in
;;;;                 PSW.CB; bit 7 is 32-bit carry out, bit 15 is 64-bit).
;;;;   branch-taken  1 when the executing instruction wrote iaoq-n / iasq-n.
;;;;   exc faddr     Pending exception code and faulting address.
;;;;   stop refused  Run state (0 running, 1 halted, 2 reset, 3 refused).

(in-package :isa.hppa)

(defmacro defhppasem (name params &body body)
  "DEFSEMANTICS for the whole family: under the ISA of the first model that the build loads (the body asks no model)"
  `(defsemantics ,(hppa-model-isa (first (hppa-models))) ,name ,params ,@body))

(defstruct (hppa (:conc-name hppa-))
  (gr (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (fr (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (sr (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (8)))
  (cr (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (shadow (make-array 7 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (7)))
  (iaoq-f 0 :type (unsigned-byte 64))
  (iaoq-b 4 :type (unsigned-byte 64))
  (iaoq-n 8 :type (unsigned-byte 64))
  (iasq-f 0 :type (unsigned-byte 64))
  (iasq-b 0 :type (unsigned-byte 64))
  (iasq-n 0 :type (unsigned-byte 64))
  (psw 0 :type (unsigned-byte 64))
  (cb 0 :type (unsigned-byte 16))
  (branch-taken 0 :type (unsigned-byte 8))
  (exc 0 :type (unsigned-byte 16))
  (faddr 0 :type (unsigned-byte 64))
  (stop 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8)))

;;; ---- PSW bit masks (Linux/QEMU PA-RISC layout) ----

(defconstant +psw-i+ #x00000001)  ; External interrupt enable
(defconstant +psw-d+ #x00000002)  ; Data address translation enable
(defconstant +psw-p+ #x00000004)  ; Protection ID validation enable
(defconstant +psw-q+ #x00000008)  ; Interruption state collection enable
(defconstant +psw-r+ #x00000010)  ; Recovery counter enable
(defconstant +psw-f+ #x00000020)  ; Performance monitor interrupt disable
(defconstant +psw-g+ #x00000040)  ; Debug SFU enable (PA1.x)
(defconstant +psw-o+ #x00000080)  ; Ordered references (PA2.0)
(defconstant +psw-cb-mask+ #x0000FF00)
(defconstant +psw-m+ #x00010000)  ; High-priority machine check mask
(defconstant +psw-v+ #x00020000)  ; Divide step correction flag
(defconstant +psw-c+ #x00040000)  ; Code address translation enable
(defconstant +psw-b+ #x00080000)  ; Taken branch
(defconstant +psw-x+ #x00100000)  ; Data memory break disable
(defconstant +psw-n+ #x00200000)  ; Nullify next instruction
(defconstant +psw-l+ #x00400000)  ; Lower-privilege transfer trap enable
(defconstant +psw-h+ #x00800000)  ; Higher-privilege transfer trap enable
(defconstant +psw-t+ #x01000000)  ; Taken branch trap enable
(defconstant +psw-s+ #x02000000)  ; Secure interval timer
(defconstant +psw-e+ #x04000000)  ; Little-endian data access enable
(defconstant +psw-w+ #x08000000)  ; Wide (64-bit) addressing mode (PA2.0)
(defconstant +psw-sm-e+ #x100)
(defconstant +psw-sm-w+ #x200)

;;; ---- Control register numbers ----

(defconstant +cr-rc+ 0)
(defconstant +cr-pid1+ 8)
(defconstant +cr-pid2+ 9)
(defconstant +cr-scrccr+ 10)
(defconstant +cr-sar+ 11)
(defconstant +cr-pid3+ 12)
(defconstant +cr-pid4+ 13)
(defconstant +cr-iva+ 14)
(defconstant +cr-eiem+ 15)
(defconstant +cr-it+ 16)
(defconstant +cr-iiasq+ 17)
(defconstant +cr-iiaoq+ 18)
(defconstant +cr-iir+ 19)
(defconstant +cr-isr+ 20)
(defconstant +cr-ior+ 21)
(defconstant +cr-ipsw+ 22)
(defconstant +cr-eirr+ 23)

;;; ---- Exception codes (PA-RISC interruption numbers) ----

(defconstant +exc-ill+ 8)
(defconstant +exc-break+ 9)
(defconstant +exc-priv-opr+ 10)
(defconstant +exc-priv-reg+ 11)
(defconstant +exc-overflow+ 12)
(defconstant +exc-cond+ 13)
(defconstant +exc-assist+ 14)
(defconstant +exc-unalign+ 28)
(defconstant +exc-refused+ #x100)

(defconstant +refused-undescribed+ 1)

;;; ---- core declarations (regs, control, exceptions, memory) ----

(defregs hppa
  (gr :count 32 :width 64 :zero 0 :role :gpr)
  (fr :count 32 :width 64 :role :fpr)
  (sr :count 8 :width 64)
  (cr :count 32 :width 64)
  (psw :width 64)
  (cb :width 16))

(defcontrol hppa :pc (hppa-iaoq-f cpu) :npc (hppa-iaoq-b cpu) :addr-width 64 :insn-bytes 4 :rel-base :next)

(defexceptions hppa :place (hppa-exc cpu)
  :record ((:address (hppa-faddr cpu) 64))
  :exit (return-from hppa-sem 0)
  :kinds ((:illegal +exc-ill+)
          (:break +exc-break+)
          (:priv-opr +exc-priv-opr+)
          (:priv-reg +exc-priv-reg+)
          (:overflow +exc-overflow+)
          (:cond +exc-cond+)
          (:float +exc-assist+)
          (:alignment +exc-unalign+)
          (:not-described +exc-refused+)))

(defmem hppa :order :be :addr-width 64)

(defmacro refuse (what)
  `(progn (setf (hppa-refused cpu) ,what) (raise :not-described)))

;;; ---- width and addressing helpers ----

(defmacro hppa-pa20-p ()
  `(model-value :is-pa20))

(defmacro hppa-wide-p ()
  `(not (zerop (logand (hppa-psw cpu) +psw-w+))))

(defmacro hppa-gr-get (idx)
  `(feature-case
    (:pa20 (reg gr ,idx))
    (t (logand (reg gr ,idx) #xFFFFFFFF))))

(defmacro hppa-gr-set (idx val)
  `(feature-case
    (:pa20 (set-reg gr ,idx (wrap 64 ,val)))
    (t (set-reg gr ,idx (logand (wrap 64 ,val) #xFFFFFFFF)))))

(defmacro hppa-addr-mask (addr)
  `(if (hppa-wide-p)
       (wrap 64 ,addr)
       (logand (wrap 64 ,addr) #xFFFFFFFF)))

(defmacro hppa-set-nullify (cond-p)
  `(when ,cond-p
     (setf (hppa-psw cpu) (logior (hppa-psw cpu) +psw-n+))))

(defmacro hppa-sar ()
  `(logand (aref (hppa-cr cpu) +cr-sar+)
           (feature-case (:pa20 63) (t 31))))

(defmacro hppa-set-sar (v)
  `(setf (aref (hppa-cr cpu) +cr-sar+)
         (logand ,v (feature-case (:pa20 63) (t 31)))))

(defmacro hppa-set-cb (cb16)
  (let ((g (gensym "CB")))
    `(let ((,g (logand ,cb16 #xFFFF)))
       (declare (type u16 ,g))
       (setf (hppa-cb cpu) ,g)
       (setf (hppa-psw cpu)
             (logior (logandc2 (hppa-psw cpu) +psw-cb-mask+)
                     (ash (logand ,g #xFF) 8))))))

(defun hppa-nibble-carries-add (a b cin)
  "16-bit nibble carry-out vector for A + B + CIN (bit k = carry out of bit 4k+3)"
  (declare (type u64 a b) (type u8 cin))
  (let ((c (logand cin 1))
        (out 0))
    (declare (type u64 c) (type u16 out))
    (dotimes (k 16)
      (let* ((sh (* k 4))
             (na (logand (ash a (- sh)) #xF))
             (nb (logand (ash b (- sh)) #xF))
             (s (+ na nb c)))
        (declare (type u64 sh na nb s))
        (setq c (if (>= s 16) 1 0))
        (when (= c 1)
          (setq out (logior out (ash 1 k))))))
    out))

(defun hppa-fpsr-get (cpu)
  "FPSR is the high 32 bits of FR0"
  (declare (type hppa cpu))
  (ldb (byte 32 32) (aref (hppa-fr cpu) 0)))

(defun hppa-fpsr-set (cpu v)
  (declare (type hppa cpu) (type u32 v))
  (setf (aref (hppa-fr cpu) 0)
        (logior (ash (logand v #xFFFFFFFF) 32)
                (ldb (byte 32 0) (aref (hppa-fr cpu) 0))))
  0)

(defun hppa-frw-get (cpu idx)
  "read 32-bit single-precision FP register (bit 5 selects low/right half; idx 0 reads 0)"
  (declare (type hppa cpu) (type u8 idx))
  (if (= idx 0)
      0
      (let ((w (aref (hppa-fr cpu) (logand idx 31))))
        (declare (type u64 w))
        (if (logbitp 5 idx)
            (ldb (byte 32 0) w)
            (ldb (byte 32 32) w)))))

(defhppasem hppa-frw-set ((idx (unsigned-byte 6)) (v (unsigned-byte 32)))
  "write 32-bit single-precision FP register (bit 5 selects low/right half)"
  (let* ((r (logand idx 31))
         (old (aref (hppa-fr cpu) r))
         (val (logand v #xFFFFFFFF)))
    (declare (type u8 r) (type u64 old val))
    (setf (aref (hppa-fr cpu) r)
          (if (logbitp 5 idx)
              (logior (logand old #xFFFFFFFF00000000) val)
              (logior (ash val 32) (logand old #xFFFFFFFF)))))
  0)

(defun hppa-frd-get (cpu idx)
  "read 64-bit double-precision FP register (idx 0 reads 0)"
  (declare (type hppa cpu) (type u8 idx))
  (if (= idx 0) 0 (aref (hppa-fr cpu) (logand idx 31))))

(defun hppa-frd-set (cpu idx v)
  "write 64-bit double-precision FP register"
  (declare (type hppa cpu) (type u8 idx) (type u64 v))
  (setf (aref (hppa-fr cpu) (logand idx 31)) (wrap 64 v))
  0)

;;; ---- QEMU decodetree argument expanders (target/hppa/translate.c) ----

(defmacro dt-fn-expand-shl2 (val)
  `(ash ,val 2))

(defmacro dt-fn-expand-shl11 (val)
  `(ash ,val 11))

(defmacro dt-fn-assemble-6 (val)
  `(+ (logxor ,val 31) 1))

(defmacro dt-fn-expand-sr3x (val)
  `(lognot ,val))

(defmacro dt-fn-ma-to-m (val)
  (let ((g (gensym "V")))
    `(let ((,g ,val))
       (declare (type s64 ,g))
       (if (not (zerop (logand ,g 2)))
           (if (not (zerop (logand ,g 1))) -1 1)
           0))))

(defmacro dt-fn-pos-to-m (val)
  `(if (not (zerop ,val)) 1 -1))

(defmacro dt-fn-neg-to-m (val)
  `(if (not (zerop ,val)) -1 1))

(defmacro dt-fn-cmpbid-c (val)
  (let ((g (gensym "V")))
    `(let ((,g ,val))
       (declare (type s64 ,g))
       (if (not (zerop ,g)) ,g 4))))

(defmacro dt-fn-pa20-d (val)
  `(feature-case (:pa20 ,val) (t 0)))

(defmacro dt-fn-sp0-if-wide (val)
  `(if (hppa-wide-p) 0 ,val))

(defmacro dt-fn-expand-sm-imm (val)
  (let ((g (gensym "V")))
    `(let ((,g ,val))
       (declare (type s64 ,g))
       (feature-case
        (:pa20 (let ((w (if (not (zerop (logand ,g +psw-sm-w+))) (logior ,g +psw-w+) ,g)))
                 (declare (type s64 w))
                 (logandc2 w (logior +psw-sm-w+ +psw-sm-e+ +psw-g+))))
        (t (logandc2 ,g (logior +psw-sm-w+ +psw-sm-e+ +psw-o+)))))))

(defmacro dt-fn-expand-16 (val)
  (let ((g (gensym "V")) (s (gensym "S")) (i (gensym "I")))
    `(let* ((,g ,val)
            (,s (ldb (byte 2 14) ,g))
            (,i (logior (if (not (zerop (logand ,g 1))) (ash -1 13) 0)
                        (ldb (byte 13 1) ,g))))
       (declare (type s64 ,g ,s ,i))
       (if (hppa-wide-p)
           (logxor ,i (ash ,s 13))
           ,i))))

(defmacro dt-fn-expand-12a (val)
  (let ((g (gensym "V")) (im (gensym "IM")) (s (gensym "S")) (i (gensym "I")))
    `(let* ((,g ,val)
            (,im (ldb (byte 11 1) ,g))
            (,s (ldb (byte 2 12) ,g))
            (,i (logior (if (not (zerop (logand ,g 1))) (ash -1 13) 0)
                        (ash ,im 2))))
       (declare (type s64 ,g ,im ,s ,i))
       (if (hppa-wide-p)
           (logxor ,i (ash ,s 13))
           ,i))))

(defmacro dt-fn-expand-11a (val)
  (let ((g (gensym "V")) (im (gensym "IM")) (s (gensym "S")) (i (gensym "I")))
    `(let* ((,g ,val)
            (,im (ldb (byte 10 1) ,g))
            (,s (ldb (byte 2 11) ,g))
            (,i (logior (if (not (zerop (logand ,g 1))) (ash -1 13) 0)
                        (ash ,im 3))))
       (declare (type s64 ,g ,im ,s ,i))
       (if (hppa-wide-p)
           (logxor ,i (ash ,s 13))
           ,i))))

;;; ---- PA-RISC condition evaluation ----

(defun hppa-cond-add (cf d res carry sv)
  "evaluate PA-RISC add condition CF (c:3, f:1) on width D (0=32-bit, 1=64-bit)"
  (declare (type u8 cf d carry sv) (type u64 res))
  (let* ((c (ash cf -1))
         (f (logand cf 1))
         (v (if (= d 1) res (logand res #xFFFFFFFF)))
         (neg (if (= d 1) (if (logbitp 63 v) 1 0) (if (logbitp 31 v) 1 0)))
         (z (if (= v 0) 1 0))
         (lt (logxor neg sv))
         (hit (case c
                (0 0)
                (1 z)
                (2 lt)
                (3 (logior z lt))
                (4 (logxor carry 1))
                (5 (logior z (logxor carry 1)))
                (6 sv)
                (t (logand v 1)))))
    (declare (type u8 c f neg z lt hit))
    (= (logxor hit f) 1)))

(defun hppa-cond-sub (cf d res carry sv)
  "evaluate PA-RISC sub/cmp condition CF (c:3, f:1) on width D (0=32-bit, 1=64-bit);
   CARRY is 1 when no borrow (in1 >=u in2 for plain sub)"
  (declare (type u8 cf d carry sv) (type u64 res))
  (let* ((c (ash cf -1))
         (f (logand cf 1))
         (v (if (= d 1) res (logand res #xFFFFFFFF)))
         (neg (if (= d 1) (if (logbitp 63 v) 1 0) (if (logbitp 31 v) 1 0)))
         (z (if (= v 0) 1 0))
         (lt (logxor neg sv))
         (hit (case c
                (0 0)
                (1 z)
                (2 lt)
                (3 (logior z lt))
                (4 (logxor carry 1))
                (5 (logior z (logxor carry 1)))
                (6 sv)
                (t (logand v 1)))))
    (declare (type u8 c f neg z lt hit))
    (= (logxor hit f) 1)))

(defun hppa-cond-log (cf d res)
  "evaluate PA-RISC logical condition CF on width D"
  (declare (type u8 cf d) (type u64 res))
  (let* ((c (ash cf -1))
         (f (logand cf 1))
         (v (if (= d 1) res (logand res #xFFFFFFFF)))
         (neg (if (= d 1) (if (logbitp 63 v) 1 0) (if (logbitp 31 v) 1 0)))
         (z (if (= v 0) 1 0))
         (hit (case c
                (0 0)
                (1 z)
                (2 neg)
                (3 (logior z neg))
                (7 (logand v 1))
                (t 0))))
    (declare (type u8 c f neg z hit))
    (= (logxor hit f) 1)))

(defun hppa-cond-unit (cf d res cb)
  "evaluate PA-RISC unit condition CF on width D (bytes/halfwords zero, nibble/byte/halfword carries)"
  (declare (type u8 cf d) (type u64 res) (type u16 cb))
  (let* ((c (ash cf -1))
         (f (logand cf 1))
         (nbytes (if (= d 1) 8 4))
         (nhalfs (if (= d 1) 4 2))
         (cb-mask (if (= d 1) #xFFFF #x00FF))
         (sbc-mask (if (= d 1) #xAAAA #x00AA))
         (shc-mask (if (= d 1) #x8888 #x0088))
         (hit 0))
    (declare (type u8 c f nbytes nhalfs hit) (type u16 cb-mask sbc-mask shc-mask))
    (case c
      (0 (setq hit 0))
      (2 (dotimes (i nbytes)
           (when (= (logand (ash res (- (* i 8))) #xFF) 0)
             (setq hit 1))))
      (3 (dotimes (i nhalfs)
           (when (= (logand (ash res (- (* i 16))) #xFFFF) 0)
             (setq hit 1))))
      (4 (when (/= (logand cb cb-mask) 0) (setq hit 1)))
      (6 (when (/= (logand cb sbc-mask) 0) (setq hit 1)))
      (7 (when (/= (logand cb shc-mask) 0) (setq hit 1)))
      (t (setq hit 0)))
    (= (logxor hit f) 1)))

(defun hppa-cond-sed (c d res)
  "evaluate PA-RISC shift/extract/deposit 3-bit condition C on width D"
  (declare (type u8 c d) (type u64 res))
  (let* ((v (if (= d 1) res (logand res #xFFFFFFFF)))
         (neg (if (= d 1) (if (logbitp 63 v) 1 0) (if (logbitp 31 v) 1 0)))
         (z (if (= v 0) 1 0))
         (od (logand v 1))
         (hit (case (logand c 3)
                (0 0)
                (1 z)
                (2 neg)
                (t od)))
         (f (logand (ash c -2) 1)))
    (declare (type u8 neg z od hit f))
    (= (logxor hit f) 1)))

;;; ---- memory access helpers ----

(defmacro hppa-mem-read (bits addr)
  (let ((g (gensym "A")))
    `(let ((,g (hppa-addr-mask ,addr)))
       (declare (type u64 ,g))
       ,(if (= bits 8)
            `(mem 8 ,g)
            `(if (not (zerop (logand (hppa-psw cpu) +psw-e+)))
                 (mem-read ,bits ,g :le)
                 (mem-read ,bits ,g :be))))))

(defmacro hppa-mem-write (bits addr val)
  (let ((g (gensym "A")) (v (gensym "V")))
    `(let ((,g (hppa-addr-mask ,addr))
           (,v (wrap ,bits ,val)))
       (declare (type u64 ,g ,v))
       ,(if (= bits 8)
            `(set-mem 8 ,g ,v)
            `(if (not (zerop (logand (hppa-psw cpu) +psw-e+)))
                 (mem-write ,bits ,g ,v :le)
                 (mem-write ,bits ,g ,v :be))))))
