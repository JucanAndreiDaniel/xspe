;;;; sem.lisp - the semantics of the CDC 12-bit line: the 160's and the 160-A's, and the PP's, from the manuals' descriptions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each body quotes or names its source: [CDC160PM] for the 160,
;;;; [CDC160ARM] chapter III for the 160-A, [C170HR] 4-65 to 4-74 for the
;;;; PP (with the PPU's longer descriptions, 4-48 to 4-62, where the PP's
;;;; send there), cross-checked with [DTCYBER] pp.c. The channels, the
;;;; central memory and the exchange jump are the machine's (io.lisp).

(in-package :isa.cdc12)

;;; ---- the 160 and the 160-A: the operand groups -----------------------------------------
;;;
;;; "Form in A the logical product ...", "Replace contents of A with
;;; operand", "Form in A the sum, modulus 2^12-1 ..." [CDC160PM] table 1;
;;; the 160-A the same in each mode [CDC160ARM] 3-12 to 3-20.

(defc12-group ((lpn :n) (lpd :d) (lpi :i) (lpf :f) (lpb :b) (lpm :m) (lpc :c) (lps :s)) (:line :c160)
  (:doc "Logical product: A AND the operand")
  (set-a (logand (reg-a) (operand $mode))))

(defc12-group ((lsn :n) (lsd :d) (lsi :i) (lsf :f) (lsb :b)) (:line :c160)
  (:doc "Logical sum: A OR the operand (the 160)")
  (set-a (logior (reg-a) (operand $mode))))

(defc12-group ((scn :n) (scd :d) (sci :i) (scf :f) (scb :b) (scm :m) (scc :c) (scs :s)) (:line :c160)
  (:doc "Selective complement: A XOR the operand (the 160-A)")
  (set-a (logxor (reg-a) (operand $mode))))

(defc12-group ((ldn :n) (ldd :d) (ldi :i) (ldf :f) (ldb :b) (ldm :m) (ldc :c) (lds :s)) (:line :c160)
  (:doc "Load: the operand into A")
  (set-a (operand $mode)))

(defc12-group ((lcn :n) (lcd :d) (lci :i) (lcf :f) (lcb :b) (lcm :m) (lcc :c) (lcs :s)) (:line :c160)
  (:doc "Load complement: the operand's one's complement into A")
  (set-a (logxor (operand $mode) (ones 12))))

(defc12-group ((adn :n) (add :d) (adi :i) (adf :f) (adb :b) (adm :m) (adc :c) (ads :s)) (:line :c160)
  (:doc "Add: A + the operand, modulo 2^12 - 1")
  (set-a (oc-add 12 (reg-a) (operand $mode))))

(defc12-group ((sbn :n) (sbd :d) (sbi :i) (sbf :f) (sbb :b) (sbm :m) (sbc :c) (sbs :s)) (:line :c160)
  (:doc "Subtract: A - the operand, modulo 2^12 - 1")
  (set-a (oc-sub 12 (reg-a) (operand $mode))))

(defc12-group ((std :d) (sti :i) (stf :f) (stb :b) (stm :m) (stc :c) (sts :s)) (:line :c160)
  (:doc "Store: A to the operand's place")
  (wrw (place $mode) (reg-a)))

(defc12-group ((srd :d) (sri :i) (srf :f) (srb :b) (srm :m) (src :c) (srs :s)) (:line :c160)
  (:doc "Shift replace: the operand shifted left circularly one place, into A and the operand's place")
  (let ((w (place $mode)))
    (set-a (rotl 12 (rdw w) 1))
    (wrw w (reg-a))))

(defc12-group ((rad :d) (rai :i) (raf :f) (rab :b) (ram :m) (rac :c) (ras :s)) (:line :c160)
  (:doc "Replace add: A + the operand, into A and the operand's place")
  (let ((w (place $mode)))
    (set-a (oc-add 12 (reg-a) (rdw w)))
    (wrw w (reg-a))))

(defc12-group ((aod :d) (aoi :i) (aof :f) (aob :b) (aom :m) (aoc :c) (aos :s)) (:line :c160)
  (:doc "Replace add one: the operand + 1, into A and the operand's place")
  (let ((w (place $mode)))
    (set-a (oc-add 12 (rdw w) 1))
    (wrw w (reg-a))))

;;; ---- the 160 and the 160-A: shifts and A ------------------------------------------------
;;;
;;; "All left shifts in the 160-A are circular ... All right shifts are
;;; end-off shifts; for each bit position shifted, the sign is extended"
;;; [CDC160ARM] 3-19. MUT and MUH: "For the range of numbers -314 to +314
;;; (octal) the result will be algebraically correct. If (A) > +314 or <
;;; -314, the result will be correct modulo 2^12-1" (3-16); the product
;;; modulo 2^12 - 1 is the sum of the circular shifts, 10 = 8 + 2 and
;;; 100 = 64 + 32 + 4, through the adder *(unverified: the hardware's own
;;; sequence)*.

(defc12 ls1 (:line :c160) (:doc "Left shift one, circular") (set-a (rotl 12 (reg-a) 1)))
(defc12 ls2 (:line :c160) (:doc "Left shift two, circular") (set-a (rotl 12 (reg-a) 2)))
(defc12 ls3 (:line :c160) (:doc "Left shift three, circular") (set-a (rotl 12 (reg-a) 3)))
(defc12 ls6 (:line :c160) (:doc "Left shift six, circular") (set-a (rotl 12 (reg-a) 6)))
(defc12 rs1 (:line :c160) (:doc "Right shift one, the sign extended")
  (set-a (wrap 12 (ash (sext 12 (reg-a)) -1))))
(defc12 rs2 (:line :c160) (:doc "Right shift two, the sign extended")
  (set-a (wrap 12 (ash (sext 12 (reg-a)) -2))))
(defc12 mut (:line :c160) (:doc "Multiply A by ten, modulo 2^12 - 1")
  (set-a (oc-add 12 (rotl 12 (reg-a) 3) (rotl 12 (reg-a) 1))))
(defc12 muh (:line :c160) (:doc "Multiply A by one hundred, modulo 2^12 - 1")
  (set-a (oc-add 12 (oc-add 12 (rotl 12 (reg-a) 6) (rotl 12 (reg-a) 5)) (rotl 12 (reg-a) 2))))
(defc12 pta (:line :c160) (:doc "P to A: the PTA's own address [CDC160ARM] 3-12") (set-a (insn-pc)))

;;; ---- the 160 and the 160-A: stops, passes, banks ---------------------------------------

(defc12 err (:line :c160) (:doc "Error stop: the run continues at P + 1 [CDC160ARM] 3-11") (halt +stop-err+))
(defc12 hlt (:line :c160) (:doc "Halt") (halt +stop-hlt+))
(defc12 hlt2 (:line :c160) (:doc "Halt (7777)") (halt +stop-hlt+))
(defc12 nop (:line :c160) (:doc "No operation (00 0X)"))

;; "the next program instruction will be taken from the new (r) at the
;; address specified by the contents of the A register" [CDC160ARM] 3-22
(defmacro set-banks (which)
  `(progn ,@(mapcar (lambda (b) `(set-reg bank ,b x)) which)))
(defc12 srj (:line :c160) (:doc "Set relative bank control and jump to (A)")
  (set-banks (+bank-r+)) (branch-to (reg-a)))
(defc12 sic (:line :c160) (:doc "Set indirect bank control") (set-banks (+bank-i+)))
(defc12 irj (:line :c160) (:doc "Set indirect and relative bank controls and jump to (A)")
  (set-banks (+bank-i+ +bank-r+)) (branch-to (reg-a)))
(defc12 sdc (:line :c160) (:doc "Set direct bank control") (set-banks (+bank-d+)))
(defc12 drj (:line :c160) (:doc "Set direct and relative bank controls and jump to (A)")
  (set-banks (+bank-d+ +bank-r+)) (branch-to (reg-a)))
(defc12 sid (:line :c160) (:doc "Set indirect and direct bank controls") (set-banks (+bank-i+ +bank-d+)))
(defc12 acj (:line :c160) (:doc "Set direct, indirect and relative bank controls and jump to (A)")
  (set-banks (+bank-d+ +bank-i+ +bank-r+)) (branch-to (reg-a)))
(defc12 sbu (:line :c160) (:doc "Set buffer bank control") (set-banks (+bank-b+)))
;; "(b) -> A11-9, (d) -> A8-6, (i) -> A5-3, (r) -> A2-0" [CDC160ARM] 3-13
(defc12 cta (:line :c160) (:doc "Bank controls to A")
  (set-a (logior (ash (reg bank +bank-b+) 9) (ash (reg bank +bank-d+) 6) (ash (reg bank +bank-i+) 3)
                 (reg bank +bank-r+))))
;; "(P) -> (d)005Y" [CDC160ARM] 3-14
(defc12 stp (:line :c160) (:doc "Store P at location 005X of the direct bank")
  (wrw (waddr (bank +bank-d+) (logior #o50 x)) (insn-pc)))
(defc12 eta (:line :c160) (:doc "Buffer entrance register to A") (set-a (reg ber)))
;; "(BER) -> (d)006Y, (A) -> BER" [CDC160ARM] 3-14
(defc12 ste (:line :c160) (:doc "Store BER at location 006X, A to BER")
  (wrw (waddr (bank +bank-d+) (logior #o60 x)) (reg ber))
  (set-reg ber (wrap 12 (reg-a))))
;; the buffer channel and interrupts: active when sys-mode = 1 (sys.lisp),
;; refused in standalone user-mode (sys-mode = 0) for backward compatibility
(defc12 bls (:line :c160) (:doc "Block store (the buffer channel)")
  (if (/= (cdc12-sys-mode cpu) 0) (cdc12-block-store cpu m) (refuse +refused-buffer+)))
(defc12 cbc (:line :c160) (:doc "Clear buffer controls")
  (if (/= (cdc12-sys-mode cpu) 0) (cdc12-buf-clear cpu) (refuse +refused-buffer+)))
(defc12 ate (:line :c160) (:doc "A to buffer entrance register")
  (if (/= (cdc12-sys-mode cpu) 0)
      (progn (set-reg ber (wrap 12 (reg-a))) (cdc12-buf-start cpu +buf-in+ m))
      (refuse +refused-buffer+)))
(defc12 atx (:line :c160) (:doc "A to buffer exit register")
  (if (/= (cdc12-sys-mode cpu) 0)
      (progn (set-reg bxr (wrap 12 (reg-a))) (setf (cdc12-buf-func cpu) m))
      (refuse +refused-buffer+)))
(defc12 ibi (:line :c160) (:doc "Initiate buffer input")
  (if (/= (cdc12-sys-mode cpu) 0) (cdc12-buf-start cpu +buf-in+ m) (refuse +refused-buffer+)))
(defc12 ibo (:line :c160) (:doc "Initiate buffer output")
  (if (/= (cdc12-sys-mode cpu) 0) (cdc12-buf-start cpu +buf-out+ m) (refuse +refused-buffer+)))
(defc12 cil (:line :c160) (:doc "Clear interrupt lockout")
  (if (/= (cdc12-sys-mode cpu) 0) (setf (cdc12-ilock cpu) 0) (refuse +refused-interrupt+)))

;;; ---- the 160 and the 160-A: jumps --------------------------------------------------------
;;;
;;; "1) A zero: the contents of A are equal to 0000, or plus zero. Minus zero
;;; is not considered equivalent to plus zero ... 3) A positive: bit 11 of A
;;; is 0" [CDC160ARM] 3-23. Forward: P + E, backward: P - E (the relative
;;; bank).

(defmacro jump-f (test) `(when ,test (branch-to (adr-add (insn-pc) d))))
(defmacro jump-b (test) `(when ,test (branch-to (adr-add (insn-pc) (logxor d #o7777)))))
(defc12 zjf (:line :c160) (:doc "Zero jump forward") (jump-f (= (reg-a) 0)))
(defc12 nzf (:line :c160) (:doc "Non-zero jump forward") (jump-f (/= (reg-a) 0)))
(defc12 pjf (:line :c160) (:doc "Positive jump forward") (jump-f (= (bit-at (reg-a) 11) 0)))
(defc12 njf (:line :c160) (:doc "Negative jump forward") (jump-f (= (bit-at (reg-a) 11) 1)))
(defc12 zjb (:line :c160) (:doc "Zero jump backward") (jump-b (= (reg-a) 0)))
(defc12 nzb (:line :c160) (:doc "Non-zero jump backward") (jump-b (/= (reg-a) 0)))
(defc12 pjb (:line :c160) (:doc "Positive jump backward") (jump-b (= (bit-at (reg-a) 11) 0)))
(defc12 njb (:line :c160) (:doc "Negative jump backward") (jump-b (= (bit-at (reg-a) 11) 1)))
;; "((d)00YY) -> P", "(r)((P) + 00XX) -> P" [CDC160ARM] 3-23, 3-24
(defc12 jpi (:line :c160) (:doc "Jump indirect") (branch-to (rdw (place :d))))
(defc12 jfi (:line :c160) (:doc "Jump forward indirect") (branch-to (rdw (place :f))))
;; "(P) + 2 -> (r)YYYY, YYYY + 1 -> P" [CDC160ARM] 3-24
(defc12 jpr (:line :c160) (:doc "Return jump")
  (wrw (waddr (bank +bank-r+) m) (p-plus (insn-pc) 2))
  (branch-to (p-plus m 1)))

;; the selective stops and jumps: "The three low order bits of the E portion
;; ... control the testing of the Stop switches and the three high order
;; bits of E control the testing of the Jump switches" [CDC160ARM] 3-29
(defmacro stop-switch (mask) `(/= (logand (cdc12-sw cpu) ,mask) 0))
(defmacro jump-switch (mask) `(/= (logand (ash (cdc12-sw cpu) -3) ,mask) 0))
(defc12 sls (:line :c160) (:doc "Selective stop")
  (when (stop-switch x) (halt +stop-switch+)))
(defc12 slj (:line :c160) (:doc "Selective jump")
  (when (jump-switch x) (branch-to m)))
(defc12 sjs (:line :c160) (:doc "Selective stop and jump")
  (when (jump-switch x) (branch-to m))
  (when (stop-switch y) (halt +stop-switch+)))

;;; ---- the 160 and the 160-A: the normal channel -------------------------------------------
;;;
;;; [CDC160PM] 7-9: EXF puts a 12-bit code on the output lines, and "if no
;;; external unit sends back a resume, the computer will stop and display a
;;; SEL signal"; INP reads words from the starting address (at P + E) to
;;; the terminating address (at P + 1), "On termination, A contains the
;;; address of storage location 1 position following last unit of input
;;; data stored"; OUT the same; OTN sends E; INA reads one word into A.
;;; The 160-A's EXC takes the code from its second word, OTA sends A, HWI
;;; stores A's low 6 bits in the low 6 of the word at (E), indirect bank
;;; [CDC160ARM] 3-15. The words go to and from the indirect bank (2-9).
;;; The devices are the machine's (io.lisp): a word not ready waits.

(defmacro external-function (code)
  `(when (= (cdc12-io-function cpu ,code) 0) (halt +stop-sel+)))
(defc12 exf (:line :c160) (:doc "External function: the code at P + E") (external-function (rdw (place :f))))
(defc12 exc (:line :c160) (:doc "External function constant") (external-function m))
(defc12 otn (:line :c160) (:doc "Output no address: E")
  (when (= (cdc12-io-out cpu d) 0) (hang)))
(defc12 ota (:line :c160) (:doc "Output from A")
  (when (= (cdc12-io-out cpu (reg-a)) 0) (hang)))
(defc12 ina (:line :c160) (:doc "Input to A")
  (let ((w (cdc12-io-in cpu)))
    (when (> w #o7777) (hang))
    (set-a w)))
(defc12 hwi (:line :c160) (:doc "Half write indirect")
  (let ((w (place :i)))
    (wrw w (logior (logand (rdw w) #o7700) (logand (reg-a) #o77)))))
;; a block from the starting address (at P + E) up to the terminating address
;; (the second word); A counts the address
(defc12 inp (:line :c160) (:doc "Normal input")
  (let ((a (rdw (place :f))))
    (loop
      (when (= a m) (return))
      (let ((w (cdc12-io-in cpu)))
        (when (> w #o7777) (return))
        (wrw (waddr (bank +bank-i+) a) w))
      (setq a (wrap 12 (+ a 1))))
    (set-a a)))
(defc12 out (:line :c160) (:doc "Normal output")
  (let ((a (rdw (place :f))))
    (loop
      (when (= a m) (return))
      (cdc12-io-out cpu (rdw (waddr (bank +bank-i+) a)))
      (setq a (wrap 12 (+ a 1))))
    (set-a a)))

;;; ---- the PP: jumps --------------------------------------------------------------------------
;;;
;;; [C170HR] 4-65: LJM "jumps to the address given by m plus the content
;;; of location d. If d equals zero, m is not modified"; RJM: "The current
;;; program address (P) plus 2 is stored at the jump address. The next
;;; instruction starts at the jump address plus 1"; UJN ... MJN: d a 6-bit
;;; one's complement increment of P; 00 and 77 hang the PP (the jump to
;;; itself). "Negative zero (777777) is treated as nonzero"; "Positive zero
;;; is treated as a positive quantity. Negative zero is treated as a
;;; negative quantity".

(defc12 psn (:line :pp) (:doc "Pass"))
(defc12 psn24 (:line :pp) (:doc "Pass (24)"))
(defc12 psn25 (:line :pp) (:doc "Pass (25)"))
(defc12 ljm (:line :pp) (:doc "Long jump to m + (d)") (branch-to (place :x)))
(defc12 rjm (:line :pp) (:doc "Return jump to m + (d)")
  (let ((j (place :x)))
    (wrw j (wrap 12 (+ (insn-pc) 2)))
    (branch-to (wrap 12 (+ j 1)))))
(defmacro jump-rel (test) `(when ,test (branch-to (adr-add (insn-pc) (rel6 d)))))
(defc12 ujn (:line :pp) (:doc "Unconditional jump d") (jump-rel t))
(defc12 zjn (:line :pp) (:doc "Zero jump d") (jump-rel (= (reg-a) 0)))
(defc12 njn (:line :pp) (:doc "Nonzero jump d") (jump-rel (/= (reg-a) 0)))
(defc12 pjn (:line :pp) (:doc "Plus jump d") (jump-rel (= (bit-at (reg-a) 17) 0)))
(defc12 mjn (:line :pp) (:doc "Minus jump d") (jump-rel (= (bit-at (reg-a) 17) 1)))

;;; ---- the PP: A ------------------------------------------------------------------------------
;;;
;;; [C170HR] 4-66: SHN "If d is positive (00 through 37), the shift is left
;;; circular. If d is negative (40 through 77), the shift is right (end-off
;;; with no sign extension). Thus ... d equal to 71 requires a right shift
;;; of six places"; the PPU's 4-50: "A d designator value greater than 18
;;; (decimal) causes the content of A to shift completely around", "For all
;;; shift counts larger than 17 (decimal), the final A register value is
;;; 000000". LMN: "the bit-by-bit logical difference of d and the lower six
;;; bits of A ... The upper 12 bits of A are not altered"; LPN: "The upper
;;; 12 bits of A are zero"; SCN: "clears any of the lower six bits of the A
;;; register where corresponding bits of d are one"; LCN: "The upper 12 bits
;;; of A are one"; ADN, SBN: d as an 18-bit positive operand in the one's
;;; complement adder.

(defc12 shn (:line :pp) (:doc "Shift d")
  (if (= (bit-at d 5) 0)
      (set-a (rotl 18 (reg-a) d))
      (set-a (ash (reg-a) (- (logxor d #o77))))))
(defc12-group ((lmn :n) (lmc :k) (lmd :d) (lmi :i) (lmm :x)) (:line :pp)
  (:doc "Logical difference: A XOR the operand")
  (set-a (logxor (reg-a) (operand $mode))))
(defc12-group ((lpn :n) (lpc :k)) (:line :pp)
  (:doc "Logical product: A AND the operand")
  (set-a (logand (reg-a) (operand $mode))))
(defc12 scn (:line :pp) (:doc "Selective clear d") (set-a (logand (reg-a) (logxor d (ones 18)))))
(defc12-group ((ldn :n) (ldc :k) (ldd :d) (ldi :i) (ldm :x)) (:line :pp)
  (:doc "Load: the operand into A")
  (set-a (operand $mode)))
(defc12 lcn (:line :pp) (:doc "Load complement d") (set-a (logxor d (ones 18))))
(defc12-group ((adn :n) (adc :k) (add :d) (adi :i) (adm :x)) (:line :pp)
  (:doc "Add: A + the operand, 18-bit one's complement")
  (set-a (oc-add 18 (reg-a) (operand $mode))))
(defc12-group ((sbn :n) (sbd :d) (sbi :i) (sbm :x)) (:line :pp)
  (:doc "Subtract: A - the operand, 18-bit one's complement")
  (set-a (oc-sub 18 (reg-a) (operand $mode))))
(defc12-group ((std :d) (sti :i) (stm :x)) (:line :pp)
  (:doc "Store: the lower 12 bits of A")
  (wrw (place $mode) (reg-a)))
(defc12-group ((rad :d) (rai :i) (ram :x)) (:line :pp)
  (:doc "Replace add: A + the operand, its lower 12 bits stored back")
  (let ((w (place $mode)))
    (set-a (oc-add 18 (reg-a) (rdw w)))
    (wrw w (reg-a))))
(defc12-group ((aod :d) (aoi :i) (aom :x)) (:line :pp)
  (:doc "Replace add one: the operand + 1 into A, its lower 12 bits stored back")
  (let ((w (place $mode)))
    (set-a (oc-add 18 (rdw w) 1))
    (wrw w (reg-a))))
(defc12-group ((sod :d) (soi :i) (som :x)) (:line :pp)
  (:doc "Replace subtract one: the operand - 1 into A, its lower 12 bits stored back")
  (let ((w (place $mode)))
    (set-a (oc-sub 18 (rdw w) 1))
    (wrw w (reg-a))))

;;; ---- the PP: central memory and the central processor -----------------------------------------
;;;
;;; [C170HR] 4-71, 4-72: CRD "transfers a 60-bit word from CM to five
;;; consecutive locations in the PPM ... (This is an absolute address.)
;;; The 60-bit word is disassembled into five 12-bit words beginning with
;;; the highest-order 12 bits. Location d receives the first"; CRM "Location
;;; d contains the block length"; A "advances by one to provide the next CM
;;; address after each 60-bit word"; "the content of P (P plus 1) goes to PP
;;; address 0", the PPM addresses wrap from 7777 to 0000, and location 0
;;; ends as the address at which the PP resumes minus one (the instruction
;;; ends with P = (0) + 1). CWD and CWM assemble the words the same way.

(defmacro cm-to-pp (word at)
  `(let ((v ,word))
     (dotimes (k 5)
       (wrw (waddr 0 (+ ,at k)) (bit-field v (* 12 (- 4 k)) 12)))))
(defmacro pp-to-cm (at)
  `(let ((v 0))
     (declare (type (unsigned-byte 64) v))
     (dotimes (k 5)
       (setq v (logior (ash v 12) (rdw (waddr 0 (+ ,at k))))))
     v))

(defc12 crd (:line :pp) (:doc "Central read from (A) to d")
  (cm-to-pp (cdc12-cm-read cpu (reg-a)) d))
(defc12 cwd (:line :pp) (:doc "Central write to (A) from d")
  (cdc12-cm-write cpu (reg-a) (pp-to-cm d)))
(defc12 crm (:line :pp) (:doc "Central read (d) words from (A) to m")
  (let ((n (rdw (waddr 0 d))) (at m))
    (wrw (waddr 0 0) (wrap 12 (+ (insn-pc) 1)))
    (loop
      (when (= n 0) (return))
      (cm-to-pp (cdc12-cm-read cpu (reg-a)) at)
      (setq at (wrap 12 (+ at 5)) n (- n 1))
      (set-a (+ (reg-a) 1)))
    (branch-to (+ (rdw (waddr 0 0)) 1))))
(defc12 cwm (:line :pp) (:doc "Central write (d) words to (A) from m")
  (let ((n (rdw (waddr 0 d))) (at m))
    (wrw (waddr 0 0) (wrap 12 (+ (insn-pc) 1)))
    (loop
      (when (= n 0) (return))
      (cdc12-cm-write cpu (reg-a) (pp-to-cm at))
      (setq at (wrap 12 (+ at 5)) n (- n 1))
      (set-a (+ (reg-a) 1)))
    (branch-to (+ (rdw (waddr 0 0)) 1))))

;; the exchange jump: the central processor's exchange package at (A)
;; ([C170HR] 4-67: 260x "Exchange jump", 261x "Monitor exchange jump",
;; 262x "Monitor exchange jump to MA"); KIND 0, 1, 2. In sys-mode = 1,
;; latches the PP-to-CP trigger (sys.lisp); otherwise calls io.lisp.
(defmacro pp-do-exchange (kind)
  `(let ((ok (if (/= (cdc12-sys-mode cpu) 0)
                 (cdc12-sys-exchange cpu (reg-a) ,kind)
                 (cdc12-exchange cpu (reg-a) ,kind))))
     (when (= ok 0) (hang))))
(defc12 exn (:line :pp) (:doc "Exchange jump") (pp-do-exchange 0))
(defc12 mxn (:line :pp) (:doc "Monitor exchange jump") (pp-do-exchange 1))
(defc12 man (:line :pp) (:doc "Monitor exchange jump to MA") (pp-do-exchange 2))
(defc12 rpn (:line :pp) (:doc "Read program address: the central processor's P into A")
  (set-a (if (/= (cdc12-sys-mode cpu) 0) (cdc12-cp-pc cpu) (cdc12-cp-address cpu))))

;;; ---- the PP: channels ------------------------------------------------------------------------
;;;
;;; [C170HR] 4-72 to 4-74. The channel is d's low bits (DTCYBER masks
;;; with 037); on the Cyber 170, bit 5 of d set keeps the instruction from
;;; hanging (:nohang). In sys-mode = 1, routes through the built-in 24-channel
;;; R/W/F/A/D state machine (sys.lisp); otherwise calls io.lisp.

(defmacro chan () `(logand d #o37))
(defmacro nohang () `(feature-case (:nohang (= (bit-at d 5) 1)) (t nil)))
(defmacro ch-active-p () `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-active cpu (chan)) (cdc12-chan-active cpu (chan))))
(defmacro ch-full-p () `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-full cpu (chan)) (cdc12-chan-full cpu (chan))))
(defmacro ch-do-in () `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-in cpu (chan)) (cdc12-chan-in cpu (chan))))
(defmacro ch-do-out (v) `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-out cpu (chan) ,v) (cdc12-chan-out cpu (chan) ,v)))
(defmacro ch-do-act () `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-activate cpu (chan)) (cdc12-chan-activate cpu (chan))))
(defmacro ch-do-dcn () `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-disconnect cpu (chan)) (cdc12-chan-disconnect cpu (chan))))
(defmacro ch-do-fn (code) `(if (/= (cdc12-sys-mode cpu) 0) (cdc12-sys-chan-function cpu (chan) ,code) (cdc12-chan-function cpu (chan) ,code)))

(defc12 ajm (:line :pp) (:doc "Jump to m if channel d active")
  (when (= (ch-active-p) 1) (branch-to m)))
(defc12 ijm (:line :pp) (:doc "Jump to m if channel d inactive")
  (when (= (ch-active-p) 0) (branch-to m)))
(defc12 fjm (:line :pp) (:doc "Jump to m if channel d full")
  (when (= (ch-full-p) 1) (branch-to m)))
(defc12 ejm (:line :pp) (:doc "Jump to m if channel d empty")
  (when (= (ch-full-p) 0) (branch-to m)))

;; IAN: "If bit 5 of d is clear and the channel is inactive, this instruction
;; hangs the PP, waiting for the channel to go active and full ... If bit 5
;; of d is set and the channel is inactive or is deactivated before a full
;; is received, the instruction exits. The word is not accepted, and the A
;; register clears"
(defc12 ian (:line :pp) (:doc "Input to A from channel d")
  (if (and (nohang) (= (ch-active-p) 0))
      (set-a 0)
      (let ((w (ch-do-in)))
        (when (> w #o7777) (hang))
        (set-a w))))
;; OAN: "If bit 5 of d is set and the channel is inactive, the program
;; continues at P plus 1. The word is not transferred"
(defc12 oan (:line :pp) (:doc "Output from A on channel d")
  (unless (and (nohang) (= (ch-active-p) 0))
    (when (= (ch-do-out (reg-a)) 0) (hang))))
;; IAM: "The A register holds the block length ... The input operation
;; completes when A equals zero or the data channel becomes inactive. If
;; the operation terminates by the channel becoming inactive, the next
;; storage location in PPM is set to zero"; on an inactive channel (the
;; 170's note) the location m is set to zero.
;;
;; A is tested after each word: a block of A = 0 runs until the channel
;; goes inactive, 2^18 words at most ([DTCYBER] pp.c: the count is
;; decremented, then tested; the 18-bit A wraps).
;;
;; A transfer waits word by word for its channel, and it is resumed where
;; it stopped: BLOCK-START gives its address (m, or the saved one), a wait
;; saves the next address in BLK and STEP runs the instruction it saved
;; (BLKOP) again. During the transfer location 0 holds P (the address of
;; the instruction's second word), and the transfer ends at that P plus 1
;; ([DTCYBER] pp.c ppOpIAM, ppOpOAM; the deadstart relies on it: the
;; panel's words overwrite location 0, and the PP starts at 1)
(defmacro block-start ()
  `(if (= (cdc12-blk cpu) 0)
       (progn (wrw (waddr 0 0) (p-plus (insn-pc) 1)) m)
       (- (cdc12-blk cpu) 1)))
(defmacro block-wait (at) `(progn (setf (cdc12-blk cpu) (+ ,at 1)) (hang)))
(defmacro block-end () `(progn (setf (cdc12-blk cpu) 0) (branch-to (p-plus (rdw (waddr 0 0)) 1))))

(defc12 iam (:line :pp) (:doc "Input (A) words to m from channel d")
  (let ((at (block-start)))
    (loop
      (when (= (ch-active-p) 0)
        (wrw (waddr 0 at) 0)
        (return))
      (let ((w (ch-do-in)))
        (when (> w #o7777) (block-wait at))
        (wrw (waddr 0 at) w))
      (setq at (wrap 12 (+ at 1)))
      (set-a (- (reg-a) 1))
      (when (= (reg-a) 0) (return)))
    (block-end)))
(defc12 oam (:line :pp) (:doc "Output (A) words from m on channel d")
  (let ((at (block-start)))
    (loop
      (when (= (ch-active-p) 0) (return))
      (when (= (ch-do-out (rdw (waddr 0 at))) 0) (block-wait at))
      (setq at (wrap 12 (+ at 1)))
      (set-a (- (reg-a) 1))
      (when (= (reg-a) 0) (return)))
    (block-end)))
;; ACN: "activating an already active channel causes the PP to wait until
;; the channel goes inactive"; DCN: "Deactivating an already inactive
;; channel causes the PP to hang until the channel becomes active"; FAN,
;; FNC: the function on an active channel waits (the 170: continues with
;; bit 5 set)
(defc12 acn (:line :pp) (:doc "Activate channel d")
  (if (= (ch-active-p) 1)
      (unless (nohang) (hang))
      (ch-do-act)))
(defc12 dcn (:line :pp) (:doc "Disconnect channel d")
  (if (= (ch-active-p) 0)
      (unless (nohang) (hang))
      (ch-do-dcn)))
(defc12 fan (:line :pp) (:doc "Function (A) on channel d")
  (if (= (ch-active-p) 1)
      (unless (nohang) (hang))
      (when (= (ch-do-fn (wrap 12 (reg-a))) 0) (hang))))
(defc12 fnc (:line :pp) (:doc "Function m on channel d")
  (if (= (ch-active-p) 1)
      (unless (nohang) (hang))
      (when (= (ch-do-fn m) 0) (hang))))
