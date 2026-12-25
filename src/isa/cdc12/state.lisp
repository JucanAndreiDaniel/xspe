;;;; state.lisp - the CDC 12-bit state: the accumulator, P, the 160-A's bank controls and buffer registers, memory, stops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One state for every model; a model uses the slots it has (model.lisp):
;;;;
;;;;   r          A (+RA+), 12 bits on the 160s, 18 on the PPs
;;;;   pc npc     P: the instruction's address and the next one's (12 bits;
;;;;              the step sets npc past the instruction's one or two words,
;;;;              a jump writes it)
;;;;   bank       the 160-A's storage bank controls r d i b (+BANK-R+ ...),
;;;;              3 bits each [CDC160ARM] 2-9; 0 on the other models
;;;;   ber bxr    the 160-A's buffer entrance and exit registers
;;;;   sw         the 160-A's console switches: jump 1 2 4 in bits 5-3, stop
;;;;              1 2 4 in bits 2-0 (77 XY's tests, [CDC160ARM] 3-29)
;;;;   m          the memory: 32768 words (eight banks) of 16 bits, big-endian
;;;;              in a byte array (DEFMEM :space 16 :slot); a word of a 12-bit
;;;;              model holds 12 bits. A PP has its own (:instances 20: a
;;;;              machine's PPs)
;;;;   stop       why the processor does not run: +STOP-RUN+, ERR, HLT, a
;;;;              selective stop, or SEL (the 160's external function that no
;;;;              equipment answered, [CDC160PM] 9)
;;;;   wait       1 when the last step waited (a channel not ready, the PP's
;;;;              hang): P stays at the instruction
;;;;   exc refused  an exception for the caller, and what a refusal names
;;;;   id         the processor's number in a machine (the PP's), set by it
;;;;
;;;; Arithmetic [CDC160ARM] 2-1: "All arithmetic is binary, one's
;;;; complement notation ... The internal arithmetic of the computer is
;;;; based on subtraction. Addition is performed by subtracting the
;;;; complement of the addend from the augend", with the end-around borrow;
;;;; so -0 results only from -0 + (-0) and -0 - (+0). The PP's A is the
;;;; same adder on 18 bits ([C170HR] 4-65: "performed in a one's complement
;;;; mode. This mode treats a value of 777777 in A register as a negative
;;;; zero"; [DTCYBER] pp.c ppAdd18, ppSubtract18). OC-ADD and OC-SUB below.
;;;;
;;;; The address adder: the PP's indexed address m + (d) [C170HR] table
;;;; 4-9 and its relative jumps (4-65: "If d is negative (40 through 76),
;;;; 7740 through 7776 is added"), and the 160-A's P (1-3), add with the
;;;; end-around carry and never give 7777 from two operands that are not
;;;; both 7777: ADR-ADD.

(in-package :isa.cdc12)

(defstruct (cdc12 (:conc-name cdc12-))
  (r (make-array 1 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (1)))
  (pc 0 :type (unsigned-byte 16))
  (npc 0 :type (unsigned-byte 16))
  (bank (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (4)))
  (ber 0 :type (unsigned-byte 16))
  (bxr 0 :type (unsigned-byte 16))
  (sw 0 :type (unsigned-byte 8))
  (m (make-array 65536 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (65536)))
  (stop 0 :type (unsigned-byte 8))
  (wait 0 :type (unsigned-byte 8))
  ;; a PP's block transfer (IAM, OAM) in progress: its next address + 1
  ;; (0: none), and its instruction, which STEP runs again in place of
  ;; the words at P (the transfer may overwrite them)
  (blk 0 :type (unsigned-byte 16))
  (blkop 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  (id 0 :type (unsigned-byte 8))
  ;; system-mode state (sys.lisp): 0 preserves standalone user-mode/io.lisp hooks
  (sys-mode 0 :type (unsigned-byte 8))
  ;; 160-A buffer channel & 4-line interrupt controller ([CDC160ARM] ch. II-III)
  (buf-active 0 :type (unsigned-byte 8))   ; 0 idle, 1 input, 2 output
  (buf-func 0 :type (unsigned-byte 16))
  (buf-data 0 :type (unsigned-byte 16))
  (buf-ready 0 :type (unsigned-byte 8))    ; 1 when buffer device word ready
  (ilock 0 :type (unsigned-byte 8))        ; 1 = interrupt lockout active (cleared by CIL)
  (ipend 0 :type (unsigned-byte 8))        ; pending interrupt lines 0..3 (vectors 0010..0040)
  (imask #x0F :type (unsigned-byte 8))     ; interrupt enable mask for lines 0..3
  ;; PP 24-channel R/W/F/A/D state ([C6000HR], [C170HR] 4-72..4-74)
  (ch-active (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (24)))
  (ch-full (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (24)))
  (ch-dir (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (24)))
  (ch-data (make-array 24 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (24)))
  (ch-func (make-array 24 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (24)))
  (ch-status (make-array 24 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (24)))
  ;; PP-to-CP Exchange Jump trigger & deadstart interface ([C170HR] 4-67, 4-75)
  (xj-pending 0 :type (unsigned-byte 8))
  (xj-kind 0 :type (unsigned-byte 8))      ; 0=EXN, 1=MXN, 2=MAN
  (xj-addr 0 :type (unsigned-byte 32))
  (cp-pc 0 :type (unsigned-byte 32))
  (ds-active 0 :type (unsigned-byte 8)))

(defconstant +cdc12-max-chans+ 24)
(defconstant +buf-idle+ 0)
(defconstant +buf-in+ 1)
(defconstant +buf-out+ 2)
(defconstant +ch-idle+ 0)
(defconstant +ch-in+ 1)
(defconstant +ch-out+ 2)
(defconstant +xj-exn+ 0)
(defconstant +xj-mxn+ 1)
(defconstant +xj-man+ 2)

(defconstant +ra+ 0)

(defconstant +bank-r+ 0)                 ; relative: instructions, F, B, C modes
(defconstant +bank-d+ 1)                 ; direct: D mode, the first reference of I
(defconstant +bank-i+ 2)                 ; indirect: I and M modes, normal I/O
(defconstant +bank-b+ 3)                 ; buffer

(defconstant +stop-run+ 0)
(defconstant +stop-err+ 1)               ; ERR (00 / 0000)
(defconstant +stop-hlt+ 2)               ; HLT (77 / 7700, 7777)
(defconstant +stop-sel+ 3)               ; the 160's EXF that no equipment answered
(defconstant +stop-switch+ 4)            ; the 160-A's selective stop

;;; exceptions for the caller
(defconstant +exc-illegal+ 1)            ; a code the model does not have
(defconstant +exc-refused+ 2)            ; not described yet (cdc12-refused says what)

;;; what a refusal names
(defconstant +refused-buffer+ 1)         ; the 160-A's buffer channel (BLS ATE ATX IBI IBO ...)
(defconstant +refused-interrupt+ 2)      ; the 160-A's interrupts (CIL)
(defconstant +refused-no-cp+ 3)          ; a PP's exchange jump or RPN with no central processor (io.lisp)

(defexceptions cdc12 :place (cdc12-exc cpu)
  :exit (return-from c12-sem 0)
  :kinds ((:illegal +exc-illegal+) (:not-described +exc-refused+)))

(defmacro refuse (what)
  `(progn (setf (cdc12-refused cpu) ,what) (raise :not-described)))

(defregs cdc12
  (gpr :count 1 :width (model-value :awidth) :storage 32 :role :gpr :slot cdc12-r :doc "A")
  (bank :count 4 :width 3 :storage 8 :slot cdc12-bank :doc "the 160-A's bank controls r d i b")
  (ber :width 16 :slot cdc12-ber)
  (bxr :width 16 :slot cdc12-bxr))

(defcontrol cdc12 :pc (cdc12-pc cpu) :npc (cdc12-npc cpu) :addr-width 12 :insn-bytes :variable
  :rel-base :pc)

(defmem cdc12 :order :be :addr-width 16 :space 16 :slot cdc12-m :instances 20)

;;; ---- the accumulator and the adders ------------------------------------------------

(defmacro reg-a () `(reg gpr +ra+))
(defmacro set-a (v) `(set-reg gpr +ra+ (wrap (model-value :awidth) ,v)))
(defmacro aw () `(model-value :awidth))

;; A - B in N bits, one's complement: the subtractive adder's difference with
;; the end-around borrow
(defmacro oc-sub (n a b)
  (let ((x (gensym "A")) (y (gensym "B")))
    `(let ((,x ,a) (,y ,b))
       (wrap ,n (- ,x ,y (b2i (< ,x ,y)))))))

;; A + B in N bits: A minus the complement of B
(defmacro oc-add (n a b)
  `(oc-sub ,n ,a (logxor ,b (ones ,n))))

;; the 12-bit address adder: the end-around carry, 7777 read as 0000
(defmacro adr-add (a b)
  (let ((s (gensym "S")))
    `(let ((,s (+ ,a ,b)))
       (if (>= ,s #o7777) (wrap 12 (+ ,s 1)) ,s))))

;; P advanced by K words, as the model's P counts
(defmacro p-plus (p k)
  `(model-case ((:cdc160 :cdc160a) (adr-add ,p ,k)) (t (wrap 12 (+ ,p ,k)))))

;; the 6-bit d of a PP relative jump as a 12-bit one's complement increment
(defmacro rel6 (d) `(if (= (bit-at ,d 5) 1) (logior ,d #o7700) ,d))

;;; ---- memory ------------------------------------------------------------------------
;;;
;;; A word address is a bank's number in bits 14-12 and the 12-bit address;
;;; a word is 16 bits at twice its address (big-endian), its low :wwidth bits
;;; the word.

(defmacro bank (b) `(feature-case (:banks (reg bank ,b)) (t 0)))
(defmacro waddr (b a) `(logior (ash ,b 12) (wrap 12 ,a)))
(defmacro rdw (wa) `(wrap (model-value :wwidth) (mem 16 (* 2 ,wa))))
(defmacro wrw (wa v) `(set-mem 16 (* 2 ,wa) (wrap (model-value :wwidth) ,v)))

;; the word at P + K in the relative bank (the instruction's second word, a constant's place)
(defmacro rel-addr (k) `(waddr (bank +bank-r+) (p-plus (insn-pc) ,k)))

;; leave the body
(defmacro done () `(return-from c12-sem 0))

;; wait: P stays at the instruction, which runs again at the next step
;; (a channel not ready; the PP's hang)
(defmacro hang () `(progn (setf (cdc12-wait cpu) 1) (branch-to (insn-pc)) (done)))

;; stop the processor with WHY; P goes past the instruction
(defmacro halt (why) `(setf (cdc12-stop cpu) ,why))
