;;;; state.lisp - the CDC 1700's state: A, Q, M, P, the indicators, the protect bits; addressing and the adder.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [C1700RM] section 3 and 4:
;;;;
;;;;   r       A (r 0) and Q (r 1), 16 bits, one's complement; Q is also
;;;;           index register 1 and the I/O address
;;;;   m       the interrupt mask M, 16 bits (an interregister destination)
;;;;   pc npc  P, 15 bits, and the next P
;;;;   ovf     the OVERFLOW indicator: set by an add or divide past 16 bits,
;;;;           kept until a Skip On Overflow
;;;;   ien     the interrupt system active; ienp: EIN's activation, after
;;;;           one more instruction
;;;;   pfault  the program protect fault
;;;;   keys    the console's switches: SELECTIVE STOP (+key-stop+),
;;;;           SELECTIVE SKIP (+key-skip+), PROGRAM PROTECT (+key-protect+)
;;;;   prot    the program protect bit of each word, 8 to a byte
;;;;   stop    0 running; a selective stop (npc holds where the run goes on)
;;;;
;;;; The Cyber 18 ([CY18HR]) adds the registers R1-R4 (x), the unprotected
;;;; bounds (lub, llb), the page mode (pmode: 0 absolute, 1 page mode 0, 2
;;;; page mode 1) and the 64 page registers (page), kept and not used for
;;;; addressing: only the 32K mode is described.
;;;;
;;;; Storage is the flat memory's 16-bit big-endian words at 2 times the
;;;; address, a model's :mwords of them. Index register 2 (I) is storage
;;;; location 00FF.

(in-package :isa.cdc16)

(defstruct (cdc16 (:conc-name cdc16-))
  (r (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (2)))
  (m (make-array 1 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (1)))
  (x (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (lub 0 :type (unsigned-byte 32))
  (llb 0 :type (unsigned-byte 32))
  (pmode 0 :type (unsigned-byte 8))
  (page (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (ovf 0 :type (unsigned-byte 8))
  (ien 0 :type (unsigned-byte 8))
  (ienp 0 :type (unsigned-byte 8))
  (pfault 0 :type (unsigned-byte 8))
  (keys 0 :type (unsigned-byte 8))
  (stop 0 :type (unsigned-byte 8))
  (exc 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  (prot (make-array 8192 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (8192)))
  (clock 0 :type (unsigned-byte 64))
  ;; system-mode state (mmu.lisp, sys.lisp): 0 preserves standalone user-mode/io.lisp hooks
  (sys-mode 0 :type (unsigned-byte 8))
  (irq-pend 0 :type (unsigned-byte 16))     ; 16-level interrupt request latch (masked by M)
  (prot-irq 0 :type (unsigned-byte 8))      ; 1 = program protect fault asserts IRQ line 0
  (status 0 :type (unsigned-byte 16))       ; halt/status snapshot register
  (ecc-stat 0 :type (unsigned-byte 16))     ; Cyber 18 ECC status register
  (micro-ien 1 :type (unsigned-byte 8))     ; Cyber 18 micro-interrupt enable (DMI clears)
  (micro-seq 0 :type (unsigned-byte 16))    ; Cyber 18 micro-sequence / status latch (EMS)
  ;; 16-station A/Q I/O channel & port interface ([C1700RM] ch. 5, [CY18HR] table 4-12)
  (io-data (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (16)))
  (io-status (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (16)))
  (io-ready (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (16)))
  (io-func (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (16))))

(defconstant +cdc16-max-stations+ 16)
(defconstant +io-present+ 1)
(defconstant +io-in-rdy+ 2)
(defconstant +io-out-rdy+ 4)

(defconstant +stop-run+ 0)
(defconstant +stop-sls+ 2)                ; a selective stop

(defconstant +key-stop+ 1)
(defconstant +key-skip+ 2)
(defconstant +key-protect+ 4)

;; an I/O answer past 16 bits (io.lisp): the device's Reject, or the
;; processor's own (internal) Reject
(defconstant +io-reject+ #x10000)
(defconstant +io-internal+ #x20000)

(defconstant +exc-refused+ 1)
(defconstant +refused-io+ 1)              ; not used: a missing device is a Reject
(defconstant +refused-micro+ 2)           ; the Cyber 18's micro memory, ports and M05 devices

(defmacro refuse (what)
  `(progn (setf (cdc16-refused cpu) ,what) (raise :not-described)))

(defexceptions cdc16 :place (cdc16-exc cpu)
  :exit (return-from c16-sem 0)
  :kinds ((:not-described +exc-refused+)))

(defregs cdc16
  (gpr :count 2 :width 16 :storage 32 :role :gpr :slot cdc16-r :doc "A, Q")
  (mreg :count 1 :width 16 :storage 32 :slot cdc16-m :doc "the interrupt mask M")
  (xreg :count 4 :width 16 :storage 32 :slot cdc16-x :doc "the Cyber 18's R1-R4"))

(defcontrol cdc16 :pc (cdc16-pc cpu) :npc (cdc16-npc cpu) :addr-width 16 :insn-bytes :variable
  :rel-base :pc)

;;; ---- the adder -------------------------------------------------------------------
;;;
;;; "The computer has a one's complement subtractive adder" (3-19): A + B
;;; is A minus the complement of B, so -0 + -0 is -0 and -0 - +0 is -0.

(defmacro oc-sub (n a b)
  (let ((x (gensym "A")) (y (gensym "B")))
    `(let ((,x ,a) (,y ,b))
       (wrap ,n (- ,x ,y (b2i (< ,x ,y)))))))
(defmacro oc-add (n a b) `(oc-sub ,n ,a (logxor ,b (ones ,n))))

(defmacro neg16-p (v) `(= (bit-at ,v 15) 1))
;; 8 bits to 16, bit 7 copied up (the one's complement extension is the same)
(defmacro sx16 (v) `(wrap 16 (sext 8 ,v)))

;; overflow of A + B = S (the same signs in, another out)
(defmacro add-overflow-p (a b s)
  `(and (= (bit-at ,a 15) (bit-at ,b 15)) (/= (bit-at ,s 15) (bit-at ,a 15))))

(defmacro ar () `(reg gpr 0))
(defmacro qr () `(reg gpr 1))
(defmacro mr () `(reg mreg 0))
(defmacro set-ar (v) `(set-reg gpr 0 (wrap 16 ,v)))
(defmacro set-qr (v) `(set-reg gpr 1 (wrap 16 ,v)))
(defmacro set-mr (v) `(set-reg mreg 0 (wrap 16 ,v)))

(defmacro overflow () `(setf (cdc16-ovf cpu) 1))

;;; ---- storage ---------------------------------------------------------------------

(defmacro mwords () `(model-value :mwords))
(defmacro word (a)
  (let ((x (gensym "A")))
    `(let ((,x ,a))
       (if (/= (cdc16-sys-mode cpu) 0)
           (cdc16-sys-read cpu ,x)
           (mem-read 16 (* 2 (mod (wrap 16 ,x) (mwords))) :be)))))
(defmacro set-word-raw (a v) `(mem-write 16 (* 2 (mod (wrap 16 ,a) (mwords))) (wrap 16 ,v) :be))

(defmacro prot-bit (a)
  `(let ((x (mod (wrap 16 ,a) (mwords))))
     (ldb (byte 1 (logand x 7)) (aref (cdc16-prot cpu) (ash x -3)))))
(defmacro set-prot-bit (a v)
  `(let ((x (mod (wrap 16 ,a) (mwords))))
     (setf (aref (cdc16-prot cpu) (ash x -3))
           (logior (logand (aref (cdc16-prot cpu) (ash x -3)) (logxor #xFF (ash 1 (logand x 7))))
                   (ash (logand ,v 1) (logand x 7))))))

;; the PROGRAM PROTECT switch on and the instruction at P not protected
(defmacro unprotected-p ()
  `(and (/= (logand (cdc16-keys cpu) +key-protect+) 0) (= (prot-bit (insn-pc)) 0)))

;; a store: "A nonprotected instruction attempting to write into an address
;; which is protected" sets the fault, and the write is aborted (3-19, 4-6)
(defmacro set-word (a v)
  (let ((x (gensym "A")) (val (gensym "V")))
    `(let ((,x ,a) (,val ,v))
       (if (/= (cdc16-sys-mode cpu) 0)
           (cdc16-sys-write cpu ,x ,val)
           (if (and (unprotected-p) (= (prot-bit ,x) 1))
               (setf (cdc16-pfault cpu) 1)
               (set-word-raw ,x ,val))))))

;;; ---- the Cyber 18's register numbers ([CY18HR] 4-11) ------------------------------
;;;
;;; Ra and Rb: 0 none (the value 0), 1-4 R1-R4, 5 Q, 6 A, 7 I (the word 00FF).

(defmacro reg-n (k)
  (let ((n (gensym "K")))
    `(let ((,n ,k))
       (cond ((= ,n 0) 0) ((<= ,n 4) (reg xreg (- ,n 1))) ((= ,n 5) (qr)) ((= ,n 6) (ar)) (t (word #xFF))))))
(defmacro set-reg-n (k v)
  (let ((n (gensym "K")) (x (gensym "V")))
    `(let ((,n ,k) (,x (wrap 16 ,v)))
       (cond ((= ,n 0) nil) ((<= ,n 4) (set-reg xreg (- ,n 1) ,x)) ((= ,n 5) (set-qr ,x))
             ((= ,n 6) (set-ar ,x)) (t (set-word #xFF ,x))))))

;;; ---- P ---------------------------------------------------------------------------

(defmacro done () `(return-from c16-sem 0))
(defmacro jump (m) `(branch-to (wrap 15 ,m)))
;; the instruction's second word, as a 16-bit value
(defmacro w16 () `(logior (ash wi 15) w))

;;; ---- addressing ([C1700RM] 3-3 to 3-8, table 3-2) ---------------------------------
;;;
;;; The mode bits r (relative), i (indirect), q (index Q), x (index I, the
;;; word at 00FF); delta d; w16 the instruction's second word, used when d
;;; is 0. An indirect address with bit 15 set is another indirect address
;;; (CDC16-INDIRECT, a function: the common forms stay plain for the
;;; host's tiles); a chain that never ends is cut after 32768 steps.
;;; Indexing adds by the 16-bit one's complement adder.

(declaim (ftype (function (cdc16 (unsigned-byte 32)) (unsigned-byte 32)) cdc16-sys-read))

(defun cdc16-indirect (cpu a mwords)
  "the base address at the end of the indirect chain from the word at A"
  (declare (type cdc16 cpu) (type (unsigned-byte 32) a mwords))
  (let ((v (if (/= (cdc16-sys-mode cpu) 0)
               (cdc16-sys-read cpu (wrap 15 a))
               (mem-read 16 (* 2 (mod (wrap 15 a) mwords)) :be)))
        (n 0))
    (declare (type (unsigned-byte 32) v n))
    (loop
      (when (or (= (bit-at v 15) 0) (> n 32767)) (return))
      (setq v (if (/= (cdc16-sys-mode cpu) 0)
                  (cdc16-sys-read cpu (wrap 15 v))
                  (mem-read 16 (* 2 (mod (wrap 15 v) mwords)) :be))
            n (+ n 1)))
    (the (unsigned-byte 32) (wrap 15 v))))

;; the index sum of the q and x flags, or nil-free 0 when neither
(defmacro index-sum ()
  `(if (= q 0)
       (if (= x 0) 0 (word #xFF))
       (if (= x 0) (qr) (oc-add 16 (qr) (word #xFF)))))

(defmacro indexed (base)
  `(if (and (= q 0) (= x 0)) ,base (oc-add 16 ,base (index-sum))))

;; the base address, before indexing
(defmacro base-address ()
  `(if (= r 0)
       (if (= i 0)
           (if (= d 0) (wrap 15 (+ (insn-pc) 1)) d)
           (if (= d 0)
               (if (= wi 0) w (cdc16-indirect cpu w (mwords)))
               (cdc16-indirect cpu d (mwords))))
       (if (= i 0)
           (if (= d 0) (oc-add 16 (wrap 15 (+ (insn-pc) 1)) (w16)) (oc-add 16 (insn-pc) (sx16 d)))
           (if (= d 0)
               (cdc16-indirect cpu (oc-add 16 (wrap 15 (+ (insn-pc) 1)) (w16)) (mwords))
               (cdc16-indirect cpu (oc-add 16 (insn-pc) (sx16 d)) (mwords))))))

;; the effective address. Absolute constant (r 0, i 0, d 0) with indexing
;; adds the index to the word at P + 1 (table 3-2: (P + 1) + index)
(defmacro effective-address ()
  `(if (and (= r 0) (= i 0) (= d 0))
       (indexed (if (and (= q 0) (= x 0)) (wrap 15 (+ (insn-pc) 1)) (w16)))
       (indexed (base-address))))

;; a read-operand instruction's operand: the word at the effective address,
;; but the effective address itself in the absolute constant mode with
;; indexing (table 3-2's note), and the second word with none
(defmacro operand ()
  `(if (and (= r 0) (= i 0) (= d 0))
       (if (and (= q 0) (= x 0)) (w16) (oc-add 16 (w16) (index-sum)))
       (word (effective-address))))
