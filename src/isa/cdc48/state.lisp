;;;; state.lisp - the CDC 1604's state: A, Q, B1-B6, P with its half, the fault indicators; addressing and the adders.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [C1604RM] chapter 1 and 2-1 to 2-5:
;;;;
;;;;   r       A (r 0) and Q (r 1), 48 bits, one's complement
;;;;   b       the index registers B1-B6, 15 bits (B0 reads 0; b = 7 is
;;;;           indirect addressing, not a register)
;;;;   pc npc  the program step and its half: word * 2 + 0 for the upper
;;;;           instruction (bits 47-24), + 1 for the lower (23-0)
;;;;   fault   the fault indicators: overflow, divide, shift, exponent
;;;;   keys    the console's jump keys 1-3 (bits 0-2) and stop keys 1-3
;;;;           (bits 3-5), set by a machine
;;;;   stop    0 running; a fault stop (00, 77), a selective stop (SLS: npc
;;;;           holds where the run goes on)
;;;;
;;;; Storage is the flat memory's 64-bit big-endian words at 8 times the
;;;; address, as the 60-bit line keeps them (src/isa/cdc60/README.md); a
;;;; model's :mwords of them, the address wrapping at 15 bits.
;;;;
;;;; Exits ([C1604RM] 1-7): a half exit goes to the lower instruction of
;;;; the step (from the lower one, to itself), a full exit to the upper
;;;; instruction of the next step, a jump exit to the upper instruction of
;;;; step m. An instruction ends with a half exit from the upper position
;;;; and a full exit from the lower, which is P + 1 in the half-step count.

(in-package :isa.cdc48)

(defstruct (cdc48 (:conc-name cdc48-))
  (r (make-array 2 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (2)))
  (b (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (ob 0 :type (unsigned-byte 8))
  (ib 0 :type (unsigned-byte 8))
  (protect 0 :type (unsigned-byte 8))
  (bounds-lo 0 :type (unsigned-byte 32))
  (bounds-hi 0 :type (unsigned-byte 32))
  (reloc 0 :type (unsigned-byte 8))
  (pif (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (16)))
  (fault 0 :type (unsigned-byte 8))
  (keys 0 :type (unsigned-byte 8))
  (stop 0 :type (unsigned-byte 8))
  (exc 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  (clock 0 :type (unsigned-byte 64))
  ;; system-mode state (mmu.lisp, sys.lisp): 0 preserves standalone user-mode/io.lisp hooks
  (sys-mode 0 :type (unsigned-byte 8))
  (mon 1 :type (unsigned-byte 8))           ; 1 = Monitor/Executive mode, 0 = Program/Slave mode
  (reloc-base 0 :type (unsigned-byte 32))   ; 3600/3800 Program Relocation Base address
  (reloc-limit 0 :type (unsigned-byte 32))  ; 3600/3800 Program Relocation Field Length limit
  (int-en 0 :type (unsigned-byte 8))        ; master interrupt enable
  (int-mask 0 :type (unsigned-byte 32))     ; 32-bit interrupt/trap mask register
  (int-pend 0 :type (unsigned-byte 32))     ; 32-bit pending interrupt/trap latch
  (int-vec-base #o20 :type (unsigned-byte 32)) ; vector table base word address (Monitor bank 0)
  (saved-p 0 :type (unsigned-byte 32))      ; saved P on interrupt/trap entry
  (saved-ob 0 :type (unsigned-byte 8))      ; saved OB on interrupt/trap entry
  (saved-ib 0 :type (unsigned-byte 8))      ; saved IB on interrupt/trap entry
  (saved-mon 0 :type (unsigned-byte 8))     ; saved MON on interrupt/trap entry
  ;; 8 bidirectional I/O channels (0..7, [C3600RM] ch. 5)
  (ch-active (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (8)))
  (ch-dir (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (8)))
  (ch-addr (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (ch-rem (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (ch-func (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (ch-status (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (ch-data (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (8)))
  (ch-ready (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (8))))

(defconstant +cdc48-max-chans+ 8)
(defconstant +ch-idle+ 0)
(defconstant +ch-in+ 1)
(defconstant +ch-out+ 2)

;; Interrupt / Trap bit numbers (bits 0..7 = channels 0..7, bits 8..16 = CPU faults/traps)
(defconstant +irq-chan0+    0)
(defconstant +irq-overflow+ 8)
(defconstant +irq-divide+   9)
(defconstant +irq-shift+    10)
(defconstant +irq-exponent+ 11)
(defconstant +irq-bounds+   12)
(defconstant +irq-protect+  13)
(defconstant +irq-illegal+  14)
(defconstant +irq-monitor+  15)
(defconstant +irq-clock+    16)

(defconstant +stop-run+ 0)
(defconstant +stop-fault+ 1)              ; the codes 00 and 77
(defconstant +stop-sls+ 2)                ; a selective stop

(defconstant +fault-overflow+ 1)
(defconstant +fault-divide+ 2)
(defconstant +fault-shift+ 4)
(defconstant +fault-exponent+ 8)
(defconstant +fault-bounds+ 16)

(defconstant +exc-refused+ 1)
(defconstant +refused-float+ 1)           ; FAD FSB FMU FDV: not described yet
(defconstant +refused-io+ 2)              ; a buffer channel's transfer with no machine

(defexceptions cdc48 :place (cdc48-exc cpu)
  :exit (return-from c48-sem 0)
  :kinds ((:not-described +exc-refused+)))

(defmacro refuse (what)
  `(progn (setf (cdc48-refused cpu) ,what) (raise :not-described)))

(defregs cdc48
  (gpr :count 2 :width 48 :storage 64 :role :gpr :slot cdc48-r :doc "A, Q")
  (breg :count 8 :width 15 :storage 32 :zero 0 :slot cdc48-b :doc "B0 (0), B1-B6, B7 (not used)"))

(defcontrol cdc48 :pc (cdc48-pc cpu) :npc (cdc48-npc cpu) :addr-width 16 :insn-bytes :variable
  :rel-base :pc)

;;; ---- the adders ------------------------------------------------------------------

;; A - B in N bits, one's complement, the subtractive adder (end-around borrow)
(defmacro oc-sub (n a b)
  (let ((x (gensym "A")) (y (gensym "B")))
    `(let ((,x ,a) (,y ,b))
       (wrap ,n (- ,x ,y (b2i (< ,x ,y)))))))
(defmacro oc-add (n a b) `(oc-sub ,n ,a (logxor ,b (ones ,n))))

(defmacro neg48-p (v) `(= (bit-at ,v 47) 1))
(defmacro zero48-p (v) `(let ((z ,v)) (or (= z 0) (= z (ones 48)))))
;; one's complement 15 to 48 bits: bit 14 copied up
(defmacro sx48 (v) `(wrap 48 (sext 15 ,v)))

;; overflow of A + B = S (the same signs in, another out)
(defmacro add-overflow-p (a b s)
  `(and (= (bit-at ,a 47) (bit-at ,b 47)) (/= (bit-at ,s 47) (bit-at ,a 47))))

(defmacro ar () `(reg gpr 0))
(defmacro qr () `(reg gpr 1))
(defmacro set-ar (v) `(set-reg gpr 0 (wrap 48 ,v)))
(defmacro set-qr (v) `(set-reg gpr 1 (wrap 48 ,v)))
(defmacro br (i) `(reg breg ,i))
(defmacro set-br (i v) `(set-reg breg ,i (wrap 15 ,v)))

(defmacro fault (f) `(setf (cdc48-fault cpu) (logior (cdc48-fault cpu) ,f)))

;;; ---- storage ---------------------------------------------------------------------

(defmacro mwords () `(model-value :mwords))
(defmacro pword (a)
  (let ((x (gensym "A")))
    `(let ((,x ,a))
       (if (/= (cdc48-sys-mode cpu) 0)
           (cdc48-sys-read48 cpu ,x 1)
           (feature-case
             (:banked (wrap 48 (mem-read 64 (* 8 (logior (ash (logand (cdc48-ib cpu) 7) 15) (wrap 15 ,x))) :be)))
             (t       (wrap 48 (mem-read 64 (* 8 (mod (wrap 15 ,x) (mwords))) :be))))))))
(defmacro set-pword (a v)
  (let ((x (gensym "A")) (val (gensym "V")))
    `(let ((,x ,a) (,val ,v))
       (if (/= (cdc48-sys-mode cpu) 0)
           (let ((pa (cdc48-translate48 cpu ,x 1 1)))
             (declare (type (unsigned-byte 32) pa))
             (when (/= pa #xFFFFFFFF)
               (mem-write 64 (* 8 pa) (wrap 48 ,val) :be)))
           (feature-case
             (:banked (mem-write 64 (* 8 (logior (ash (logand (cdc48-ib cpu) 7) 15) (wrap 15 ,x))) (wrap 48 ,val) :be))
             (t       (mem-write 64 (* 8 (mod (wrap 15 ,x) (mwords))) (wrap 48 ,val) :be)))))))
(defmacro word (a)
  (let ((x (gensym "A")))
    `(let ((,x ,a))
       (if (/= (cdc48-sys-mode cpu) 0)
           (cdc48-sys-read48 cpu ,x 0)
           (feature-case
             (:banked (wrap 48 (mem-read 64 (* 8 (logior (ash (logand (cdc48-ob cpu) 7) 15) (wrap 15 ,x))) :be)))
             (t       (wrap 48 (mem-read 64 (* 8 (mod (wrap 15 ,x) (mwords))) :be))))))))
(defmacro set-word (a v)
  (let ((x (gensym "A")) (pa (gensym "PA")) (val (gensym "V")))
    `(let ((,x ,a) (,val (wrap 48 ,v)))
       (if (/= (cdc48-sys-mode cpu) 0)
           (cdc48-sys-write48 cpu ,x ,val)
           (feature-case
             (:banked
              (let ((,pa (logior (ash (logand (cdc48-ob cpu) 7) 15) (wrap 15 ,x))))
                (declare (type (unsigned-byte 32) ,pa) (type (unsigned-byte 64) ,val))
                (if (and (/= (cdc48-protect cpu) 0)
                         (or (< ,pa (cdc48-bounds-lo cpu)) (>= ,pa (cdc48-bounds-hi cpu))))
                    (progn
                      (setf (cdc48-fault cpu) (logior (cdc48-fault cpu) +fault-bounds+)
                            (cdc48-stop cpu) +stop-fault+)
                      nil)
                    (mem-write 64 (* 8 ,pa) ,val :be))))
             (t (mem-write 64 (* 8 (mod (wrap 15 ,x) (mwords))) ,val :be)))))))

;;; ---- P and the exits -------------------------------------------------------------

(defmacro p-step () `(ash (insn-pc) -1))
(defmacro lower-p () `(= (logand (insn-pc) 1) 1))
(defmacro done () `(return-from c48-sem 0))
(defmacro jump (m) `(branch-to (ash (wrap 15 ,m) 1)))
(defmacro full-exit () `(branch-to (ash (wrap 15 (+ (p-step) 1)) 1)))
(defmacro half-exit () `(branch-to (logior (ash (p-step) 1) 1)))
;; a return jump to m: the address P + 1 into the upper address of m, then m + 1
(defmacro return-jump (m)
  (let ((x (gensym "M")))
    `(let ((,x (wrap 15 ,m)))
       (set-pword ,x (logior (logand (pword ,x) (lognot (ash #o77777 24))) (ash (wrap 15 (+ (p-step) 1)) 24)))
       (jump (+ ,x 1)))))

;;; ---- address modification ([C1604RM] 2-2, 2-3) ------------------------------------
;;;
;;; b = 7 reads the word at m: its low 18 bits are the new b and m, again
;;; and again while b is 7 (CDC48-INDIRECT, a function: the common forms
;;; stay plain for the host's tiles). b 1-6 adds Bb by the one's complement
;;; adder; b 0 leaves m. A chain of indirect words that never ends is cut
;;; after 32768 steps (the machine would run on; a test must not).

(declaim (ftype (function (cdc48 (unsigned-byte 32) (unsigned-byte 8)) (unsigned-byte 64)) cdc48-sys-read48))

(defun cdc48-indirect (cpu m)
  "the final b and m of an indirect chain from word M: b * 2^15 + m"
  (declare (type cdc48 cpu) (type (unsigned-byte 32) m))
  (let ((bv 7) (mv m) (n 0) (bank (ash (logand (cdc48-ob cpu) 7) 15)))
    (declare (type (unsigned-byte 32) bv mv n bank))
    (loop
      (when (or (/= bv 7) (> n 32767)) (return))
      (let ((w (if (/= (cdc48-sys-mode cpu) 0)
                   (cdc48-sys-read48 cpu mv 0)
                   (wrap 48 (mem-read 64 (* 8 (logior bank mv)) :be)))))
        (setq bv (ldb (byte 3 15) w) mv (ldb (byte 15 0) w) n (+ n 1))))
    (the (unsigned-byte 32) (logior (ash bv 15) mv))))

(defmacro with-indirect ((bv mv) &body body)
  (let ((r (gensym "R")))
    `(let* ((,r (if (= b 7) (cdc48-indirect cpu m) (logior (ash b 15) m)))
            (,bv (ash ,r -15)) (,mv (logand ,r #o77777)))
       (declare (type (unsigned-byte 32) ,r ,bv ,mv))
       ,@body)))

(defmacro with-m ((mm) &body body)
  `(let ((,mm (if (= b 7)
                  (let ((r (cdc48-indirect cpu m)))
                    (if (or (= (ash r -15) 0) (= (ash r -15) 7))
                        (logand r #o77777)
                        (oc-add 15 (logand r #o77777) (reg breg (ash r -15)))))
                  (if (= b 0) m (oc-add 15 m (reg breg b))))))
     (declare (type (unsigned-byte 32) ,mm))
     ,@body))

;;; ---- 24-bit lower-3000-series helpers (CDC 3300, [C3200RM]/[C3300RM]) ------------
;;;
;;; 24-bit one's complement words (sign bit 23, -0 = #o77777777), one 24-bit
;;; instruction per word stored big-endian in 32-bit slots, and 16 x 2K-word
;;; Page Index File relocation mapping 15-bit logical addresses into 18-bit
;;; physical core (262,144 words).

(defmacro neg24-p (v) `(= (bit-at ,v 23) 1))
(defmacro zero24-p (v) `(let ((z (wrap 24 ,v))) (or (= z 0) (= z (ones 24)))))
(defmacro sx24 (v) `(wrap 24 (sext 15 ,v)))
(defmacro mag24 (v) `(if (neg24-p ,v) (logxor (wrap 24 ,v) (ones 24)) (wrap 24 ,v)))
(defmacro add24-overflow-p (a b s)
  `(and (= (bit-at ,a 23) (bit-at ,b 23)) (/= (bit-at ,s 23) (bit-at ,a 23))))
(defmacro ar24 () `(wrap 24 (reg gpr 0)))
(defmacro qr24 () `(wrap 24 (reg gpr 1)))
(defmacro set-ar24 (v) `(set-reg gpr 0 (wrap 24 ,v)))
(defmacro set-qr24 (v) `(set-reg gpr 1 (wrap 24 ,v)))

(defcdc48sem cdc48-translate24 ((a (unsigned-byte 32)) (is-inst (unsigned-byte 8)))
  "translate 15-bit logical word address A to 18-bit physical address (0..262143) via PIF or OB/IB bank"
  (let ((la (logand a #x7FFF)))
    (declare (type (unsigned-byte 32) la))
    (if (/= (cdc48-reloc cpu) 0)
        (let ((entry (aref (cdc48-pif cpu) (logand (ash la -11) 15))))
          (declare (type (unsigned-byte 16) entry))
          (the (unsigned-byte 32) (logior (ash (logand entry #x7F) 11) (logand la #x7FF))))
        (let ((bank (logand (if (= is-inst 1) (cdc48-ib cpu) (cdc48-ob cpu)) 7)))
          (declare (type (unsigned-byte 8) bank))
          (the (unsigned-byte 32) (logior (ash bank 15) la))))))

(defcdc48sem cdc48-pif-check ((a (unsigned-byte 32)) (write-p (unsigned-byte 8)))
  "verify PIF present/write-protect (when reloc=1) or storage-protect bounds (when reloc=0) -> 1 ok, 0 fault"
  (let ((la (logand a #x7FFF)))
    (declare (type (unsigned-byte 32) la))
    (cond
      ((/= (cdc48-reloc cpu) 0)
       (let ((entry (aref (cdc48-pif cpu) (logand (ash la -11) 15))))
         (declare (type (unsigned-byte 16) entry))
         (if (or (= (logand entry #x100) 0)
                 (and (= write-p 1) (/= (logand entry #x80) 0)))
             (progn
               (setf (cdc48-fault cpu) (logior (cdc48-fault cpu) +fault-bounds+))
               (if (/= (cdc48-sys-mode cpu) 0)
                   (progn
                     (setf (cdc48-int-pend cpu) (logior (cdc48-int-pend cpu) (ash 1 +irq-bounds+)))
                     (when (= (cdc48-int-en cpu) 0)
                       (setf (cdc48-stop cpu) +stop-fault+)))
                   (setf (cdc48-stop cpu) +stop-fault+))
               (the (unsigned-byte 8) 0))
             (the (unsigned-byte 8) 1))))
      ((and (= write-p 1) (/= (cdc48-protect cpu) 0))
       (let ((pa (logior (ash (logand (cdc48-ob cpu) 7) 15) la)))
         (declare (type (unsigned-byte 32) pa))
         (if (or (< pa (cdc48-bounds-lo cpu)) (>= pa (cdc48-bounds-hi cpu)))
             (progn
               (setf (cdc48-fault cpu) (logior (cdc48-fault cpu) +fault-bounds+))
               (if (/= (cdc48-sys-mode cpu) 0)
                   (progn
                     (setf (cdc48-int-pend cpu) (logior (cdc48-int-pend cpu) (ash 1 +irq-bounds+)))
                     (when (= (cdc48-int-en cpu) 0)
                       (setf (cdc48-stop cpu) +stop-fault+)))
                   (setf (cdc48-stop cpu) +stop-fault+))
               (the (unsigned-byte 8) 0))
             (the (unsigned-byte 8) 1))))
      (t (the (unsigned-byte 8) 1)))))

(defmacro pword24 (a)
  (let ((addr (gensym "A")))
    `(let ((,addr (wrap 15 ,a)))
       (declare (type (unsigned-byte 32) ,addr))
       (if (= (cdc48-pif-check cpu ,addr 0) 1)
           (wrap 24 (mem-read 32 (* 4 (cdc48-translate24 cpu ,addr 1)) :be))
           0))))

(defmacro word24 (a)
  (let ((addr (gensym "A")))
    `(let ((,addr (wrap 15 ,a)))
       (declare (type (unsigned-byte 32) ,addr))
       (if (= (cdc48-pif-check cpu ,addr 0) 1)
           (wrap 24 (mem-read 32 (* 4 (cdc48-translate24 cpu ,addr 0)) :be))
           0))))

(defmacro set-word24 (a v)
  (let ((addr (gensym "A")) (val (gensym "V")))
    `(let ((,addr (wrap 15 ,a)) (,val (wrap 24 ,v)))
       (declare (type (unsigned-byte 32) ,addr ,val))
       (when (= (cdc48-pif-check cpu ,addr 1) 1)
         (mem-write 32 (* 4 (cdc48-translate24 cpu ,addr 0)) ,val :be)))))

(defmacro jump24 (m) `(branch-to (wrap 15 ,m)))
(defmacro skip24 () `(branch-to (wrap 15 (+ (insn-pc) 2))))
(defmacro return-jump24 (m)
  (let ((x (gensym "M")))
    `(let ((,x (wrap 15 ,m)))
       (declare (type (unsigned-byte 32) ,x))
       (set-word24 ,x (logior (logand (word24 ,x) (lognot #o77777)) (wrap 15 (+ (insn-pc) 1))))
       (jump24 (+ ,x 1)))))

(defun cdc48-indirect24 (cpu b m)
  "resolve lower-3000-series addressing: bit 2 of B = indirect, bits 1..0 = index B1..B3"
  (declare (type cdc48 cpu) (type (unsigned-byte 32) b m))
  (let* ((ix (logand b 3))
         (addr (if (= ix 0) (logand m #x7FFF) (oc-add 15 (logand m #x7FFF) (aref (cdc48-b cpu) ix))))
         (ind (if (>= b 4) 1 0))
         (n 0))
    (declare (type (unsigned-byte 32) ix addr n) (type (unsigned-byte 8) ind))
    (loop
      (when (or (= ind 0) (> n 32767)) (return))
      (when (= (cdc48-pif-check cpu addr 0) 0) (return))
      (let* ((pa (cdc48-translate24 cpu addr 0))
             (w (wrap 24 (mem-read 32 (* 4 pa) :be)))
             (nb (ldb (byte 3 15) w))
             (nm (ldb (byte 15 0) w))
             (nix (logand nb 3)))
        (declare (type (unsigned-byte 32) pa w nb nm nix))
        (setq addr (if (= nix 0) nm (oc-add 15 nm (aref (cdc48-b cpu) nix)))
              ind (if (>= nb 4) 1 0)
              n (+ n 1))))
    (the (unsigned-byte 32) addr)))

(defmacro with-m24 ((mm) &body body)
  `(let ((,mm (if (>= b 4)
                  (cdc48-indirect24 cpu b m)
                  (if (= b 0) m (oc-add 15 m (reg breg b))))))
     (declare (type (unsigned-byte 32) ,mm))
     ,@body))
