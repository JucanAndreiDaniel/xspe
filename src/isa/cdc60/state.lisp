;;;; state.lisp - the CDC 60-bit CP's state: X, A, B, P and its parcel, RA FL, the exit mode, the monitor flag; central memory; the one's complement adders.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One state for every model ([C170HR] 4-1 to 4-10, figure "exchange
;;;; package"):
;;;;
;;;;   x        X0-X7, the 60-bit operand registers (the GPR file)
;;;;   a b      A0-A7 and B0-B7, 18 bits; B0 is zero (:zero)
;;;;   pc npc   the parcel address: P (the word) in bits 19-2, the parcel
;;;;            (0 the upper 15 bits) in bits 1-0. A jump goes to parcel 0
;;;;   word     the instruction word at P (the CMU's direct forms read
;;;;            their 60 bits from it)
;;;;   ra fl    the reference address and field length of central memory
;;;;   rae fle  those of extended memory (ECS, the 7600's LCM)
;;;;   em       the exit mode: bits 12-14 select an error exit on an
;;;;            address out of range, an operand out of range (infinite),
;;;;            an indefinite operand; the rest as the exchange package
;;;;            holds it (24 bits)
;;;;   ma       the monitor address: the package a program's exchange jump
;;;;            takes (013 with the monitor flag clear)
;;;;   spare    word 7's upper field, kept
;;;;   mf       the monitor flag
;;;;   stop     +STOP-RUN+, or why the CP does not run: the program stop (00)
;;;;            or an error exit
;;;;   exitc    the exit condition bits (1 address out of range, 2 operand
;;;;            out of range, 4 indefinite), stored at RA by an error exit
;;;;   exc refused  an exception for the caller, what a refusal names
;;;;   cmwords  the central memory's size in words (a machine's)
;;;;   clock    the microsecond clock the 800 series' 016 reads
;;;;
;;;; Central memory is the flat memory: a 60-bit word as 64 bits big-endian
;;;; at 8 times its absolute address, the layout the PPs read
;;;; (src/isa/cdc12/io.lisp). A relative address r < FL is RA + r by the
;;;; one's complement adder ([DTCYBER] cpu.c cpuAddRa), taken modulo
;;;; the memory's size (on the 800 series a reference past it reads all
;;;; ones and writes nothing).
;;;;
;;;; The adders are one's complement subtractive adders, as the PP's
;;;; (src/isa/cdc12/state.lisp, [CDC160ARM] 2-1): the 18-bit increment adder
;;;; (A, B, the SX forms), and the 60-bit long adder (IX, 36 and 37: [C170HR]
;;;; 4-21, "performed in one's complement ... the result is negative zero
;;;; only if both operands are negative zero" for the sum).

(in-package :isa.cdc60)

(defstruct (cdc60 (:conc-name cdc60-))
  (x (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (8)))
  (a (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (b (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (word 0 :type (unsigned-byte 64))
  (ra 0 :type (unsigned-byte 32))
  (fl 0 :type (unsigned-byte 32))
  (rae 0 :type (unsigned-byte 32))
  (fle 0 :type (unsigned-byte 32))
  (em 0 :type (unsigned-byte 32))
  (ma 0 :type (unsigned-byte 32))
  (spare 0 :type (unsigned-byte 32))
  (mf 0 :type (unsigned-byte 8))
  (stop 0 :type (unsigned-byte 8))
  (exitc 0 :type (unsigned-byte 8))
  (exc 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  (cmwords #o1000000 :type (unsigned-byte 32))
  (clock 0 :type (unsigned-byte 64))
  ;; system-mode state (mmu.lisp, sys.lisp): 0 preserves standalone user-mode/io.lisp hooks
  (sys-mode 0 :type (unsigned-byte 8))
  (err-pc 0 :type (unsigned-byte 32))       ; Preserved P+1 parcel address across error-exit for Monitor swap
  (cej-en 1 :type (unsigned-byte 8))        ; CEJ/MEJ switch enabled
  (nea 0 :type (unsigned-byte 32))          ; CDC 7600 Normal Exit Address
  (eea 0 :type (unsigned-byte 32))          ; Error Exit Exchange Address (0 -> use MA)
  (psd 0 :type (unsigned-byte 64))          ; Program Status Designator (exit conditions/flags)
  (xj-count 0 :type (unsigned-byte 32))     ; total exchange jumps executed
  ;; Built-in Extended Core Storage (ECS / LCM) bank for system-mode RL/WL/RXE/WXE
  (ecs-words 4096 :type (unsigned-byte 32))
  (ecs (make-array 4096 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (4096)))
  ;; PP-to-CP Exchange Jump request latch (EXN=0, MXN=1, MAN=2)
  (pp-req-pending 0 :type (unsigned-byte 8))
  (pp-req-kind 0 :type (unsigned-byte 8))
  (pp-req-addr 0 :type (unsigned-byte 32)))

(defconstant +cdc60-ecs-cap+ 4096)
(defconstant +exit-parity+ 8)             ; parity / hardware error exit bit
(defconstant +exit-step+ 16)              ; step / breakpoint exit bit
(defconstant +exit-monitor+ 32)           ; monitor condition exit bit
(defconstant +pp-xj-exn+ 0)
(defconstant +pp-xj-mxn+ 1)
(defconstant +pp-xj-man+ 2)

(defconstant +stop-run+ 0)
(defconstant +stop-ps+ 1)                ; the program stop (00) on a 6000
(defconstant +stop-error+ 2)             ; an error exit: P and the conditions at RA

(defconstant +exit-address+ 1)           ; address out of range
(defconstant +exit-operand+ 2)           ; an infinite operand
(defconstant +exit-indefinite+ 4)        ; an indefinite operand

(defconstant +exc-refused+ 1)
(defconstant +refused-lcm+ 1)            ; the 7600's LCM block copies and exchange exit
(defconstant +refused-ecs+ 2)

(defexceptions cdc60 :place (cdc60-exc cpu)
  :exit (return-from c60-sem 0)
  :kinds ((:not-described +exc-refused+)))

(defmacro refuse (what)
  `(progn (setf (cdc60-refused cpu) ,what) (raise :not-described)))

(defregs cdc60
  (gpr :count 8 :width 60 :storage 64 :role :gpr :slot cdc60-x :doc "X0-X7")
  (areg :count 8 :width 18 :storage 32 :slot cdc60-a :doc "A0-A7")
  (breg :count 8 :width 18 :storage 32 :zero 0 :slot cdc60-b :doc "B0-B7, B0 zero"))

(defcontrol cdc60 :pc (cdc60-pc cpu) :npc (cdc60-npc cpu) :addr-width 20 :insn-bytes :variable
  :rel-base :pc)

;;; ---- the adders --------------------------------------------------------------------

;; A - B in N bits, one's complement, the end-around borrow
(defmacro oc-sub (n a b)
  (let ((x (gensym "A")) (y (gensym "B")))
    `(let ((,x ,a) (,y ,b))
       (wrap ,n (- ,x ,y (b2i (< ,x ,y)))))))

;; A + B in N bits: A minus the complement of B
(defmacro oc-add (n a b) `(oc-sub ,n ,a (logxor ,b (ones ,n))))

(defmacro add18 (a b) `(oc-add 18 ,a ,b))
(defmacro sub18 (a b) `(oc-sub 18 ,a ,b))

;; an 18-bit quantity sign-extended to 60 bits (the SX forms)
(defmacro sx60 (v) `(wrap 60 (sext 18 ,v)))

(defmacro xr (i) `(reg gpr ,i))
(defmacro set-x (i v) `(set-reg gpr ,i (wrap 60 ,v)))
(defmacro ar (i) `(reg areg ,i))
(defmacro set-a (i v) `(set-reg areg ,i (wrap 18 ,v)))
(defmacro br (i) `(reg breg ,i))
(defmacro set-b (i v) `(set-reg breg ,i (wrap 18 ,v)))

;;; ---- P -----------------------------------------------------------------------------

(defmacro p-word () `(wrap 18 (ash (insn-pc) -2)))
(defmacro jump (k) `(branch-to (ash (wrap 18 ,k) 2)))
(defmacro done () `(return-from c60-sem 0))

;;; ---- central memory ----------------------------------------------------------------

(defmacro rawidth () `(model-value :rawidth))

;; the absolute address of relative R: RA + R by the one's complement adder
(defmacro cm-abs (r) `(oc-add (rawidth) (cdc60-ra cpu) (wrap (rawidth) ,r)))

;; the word at absolute address L, as the memory's size and the model take it
(defmacro cm-word (l)
  (let ((x (gensym "L")))
    `(let ((,x ,l))
       (feature-case
         (:nowrap (if (>= ,x (cdc60-cmwords cpu)) (ones 60) (wrap 60 (mem-read 64 (* 8 ,x) :be))))
         (t (wrap 60 (mem-read 64 (* 8 (mod ,x (cdc60-cmwords cpu))) :be)))))))

(defmacro cm-store (l v)
  (let ((x (gensym "L")))
    `(let ((,x ,l))
       (feature-case
         (:nowrap (when (< ,x (cdc60-cmwords cpu)) (mem-write 64 (* 8 ,x) (wrap 60 ,v) :be)))
         (t (mem-write 64 (* 8 (mod ,x (cdc60-cmwords cpu))) (wrap 60 ,v) :be))))))

;;; ---- exits -------------------------------------------------------------------------
;;;
;;; The error exit ([C170HR] table 5-7, figure 5-7; [DTCYBER] cpu.c
;;; cpuInitiateErrorExit): the CP stops, the word at RA gets the exit
;;; conditions in bits 53-48 and P + 1 in bits 47-30, and P is cleared.

(defmacro error-exit ()
  `(progn
     (when (< (cdc60-ra cpu) (cdc60-cmwords cpu))
       (mem-write 64 (* 8 (cdc60-ra cpu))
                  (logior (ash (cdc60-exitc cpu) 48) (ash (wrap 18 (+ (p-word) 1)) 30)) :be))
     (setf (cdc60-err-pc cpu) (ash (wrap 18 (+ (p-word) 1)) 2)
           (cdc60-stop cpu) +stop-error+)
     (branch-to 0)
     ;; P cleared also where no step-end follows (the step's own exits)
     (setf (cdc60-pc cpu) 0)
     (done)))

;; condition BIT: kept, and an error exit when the exit mode selects it
(defmacro exit-condition (bit)
  `(progn
     (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) ,bit))
     (when (/= (logand (cdc60-em cpu) (ash ,bit 12)) 0) (error-exit))))

;; the relative address R checked against FL: the address condition when it is out
(defmacro in-range-p (r) `(< (wrap (rawidth) ,r) (cdc60-fl cpu)))

;; X I loaded from relative R ([C170HR] table 5-7: out of range, zeros read)
(defmacro load-x (i r)
  (let ((y (gensym "R")))
    `(let ((,y ,r))
       (if (in-range-p ,y)
           (set-x ,i (cm-word (cm-abs ,y)))
           (progn (set-x ,i 0) (exit-condition +exit-address+))))))

;; X I stored at relative R (out of range: nothing written)
(defmacro store-x (i r)
  (let ((y (gensym "R")))
    `(let ((,y ,r))
       (if (in-range-p ,y)
           (cm-store (cm-abs ,y) (xr ,i))
           (exit-condition +exit-address+)))))

;; the A register's side effect ([C170HR] 4-23: setting A1-A5 reads Xi from
;; the address, A6 and A7 write Xi there, A0 nothing)
(defmacro a-effect (i)
  `(cond ((= ,i 0))
         ((<= ,i 5) (load-x ,i (ar ,i)))
         (t (store-x ,i (ar ,i)))))

;; the floating point exit conditions of operand or result V ([DTCYBER]
;; cpu.c cpuFloatCheck): an infinite exponent (3777, 4000) or an indefinite
;; one (1777, 6000); the error exit after the result is written
(defmacro float-flags (v)
  (let ((e (gensym "E")))
    `(let ((,e (ldb (byte 12 48) ,v)))
       (cond ((or (= ,e #o3777) (= ,e #o4000)) (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-operand+)) 1)
             ((or (= ,e #o1777) (= ,e #o6000)) (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-indefinite+)) 1)
             (t 0)))))

(defmacro float-exit (flagged)
  `(when (and (/= ,flagged 0) (/= (logand (cdc60-em cpu) (ash (cdc60-exitc cpu) 12)) 0))
     (error-exit)))
