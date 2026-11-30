;; The R3000A's load delay slot, exactly ([R3000] 2.5, [PSXSPX] "Caution -
;; Load Delay", "Unaligned Load/Store"): a program assembled for the R3000A
;; and run by its interpreter (r3000a-run), evaluated (mips_delay: ctil
;; --eval, with run.lisp calling main) and lowered to C (lower_mips_delay).
;; Each case is checked against the value the R3000A gives, and printed.
(in-package :isa.mips)

(defconstant +dorg+ #x10000)
(defparameter *dprog*
  (coerce (mips-assemble
           :r3000a
           '((lui 10 2)                                 ; r10 = #x20000, the data
             ;; 1: the slot reads the old value, the next instruction the new
             (lw 3 0 10) (addu 4 3 0) (addu 5 3 0)      ; r4 = 0, r5 = 9
             ;; 2: the slot writes the register: its write wins
             (lw 6 0 10) (addiu 6 0 7) (addu 7 6 0)     ; r6 = r7 = 7
             ;; 3: the slot writes the value the register already held
             (addiu 8 0 5) (lw 8 0 10) (addiu 8 0 5)    ; r8 = 5, not 9
             (addu 9 8 0)                               ; r9 = 5
             ;; 4: two loads to one register: the second replaces the first
             (lw 11 4 10) (lw 11 8 10)
             (addu 12 11 0) (addu 13 11 0)              ; r12 = 0, r13 = #x55667788
             ;; 5: lwr then lwl, the unaligned word at #x20005, merging
             ;; through the load in flight; neither has landed in lwl's slot
             (addiu 14 0 -1) (lwr 14 5 10) (lwl 14 8 10)
             (addu 15 14 0) (addu 16 14 0)              ; r15 = -1, r16 = #x88112233
             ;; 6: lw then lwl merges with the loaded word
             (lw 17 4 10) (lwl 17 9 10) (sll 0 0 0)
             (addu 18 17 0)                             ; r18 = #x77883344
             ;; 7: a load into r0 is dropped
             (lw 0 0 10) (addu 19 0 0)                  ; r19 = 0
             ;; multiply, divide, shifts, lowered too
             (addiu 23 0 -7) (addiu 24 0 2) (div 23 24) (mflo 25) (mfhi 26)
             (mult 23 24) (mflo 27) (srav 28 23 24)     ; r25 = -3, r26 = -1, r27 = -14, r28 = -2
             (lui 22 #x7FFF) (ori 22 22 #xFFFF)
             ;; 8: an exception in the slot: the load still lands
             (lw 20 0 10) (add 21 22 22)                ; overflow; r20 = 9
             (sll 0 0 0))
           +dorg+)
          'vector))
(declaim (type (simple-array (unsigned-byte 32) (39)) *dprog*))

(defparameter *dwant*
  (make-array 32 :element-type '(unsigned-byte 32) :initial-contents '(0 0 0 9 0 9 7 7 5 5 #x20000 #x55667788 0 #x55667788 #x88112233 #xFFFFFFFF #x88112233
            #x77883344 #x77883344 0 9 0 #x7FFFFFFF #xFFFFFFF9 2 #xFFFFFFFD #xFFFFFFFF #xFFFFFFF2
            #xFFFFFFFE 0 0 0)))
(declaim (type (simple-array (unsigned-byte 32) (32)) *dwant*))

(defvar *dcpu* (make-mips))
(declaim (type mips *dcpu*))

(define-entry main "main" ()
  (let ((cpu *dcpu*) (bad 0))
    (dotimes (i (length *dprog*))
      (mips-store 32 (+ +dorg+ (* 4 i)) (aref *dprog* i)))
    (mips-store 32 #x20000 9)
    (mips-store 32 #x20004 #x11223344)
    (mips-store 32 #x20008 #x55667788)
    (mips-reset cpu +dorg+)
    (let ((n (r3000a-run cpu 0 1000)))
      (host-write-string "r3000a: ran ")
      (host-write-dec n)
      (host-write-string " exc ")
      (host-write-dec (mips-exc cpu))
      (host-write-string " at ")
      (host-write-hex (mips-pc cpu) 8)
      (host-newline))
    (dotimes (r 32)
      (host-write-string " r")
      (host-write-dec r)
      (host-write-string "=")
      (host-write-hex (aref (mips-gpr cpu) r) 8)
      (unless (= (aref (mips-gpr cpu) r) (aref *dwant* r))
        (host-write-string "(WRONG)")
        (setq bad (+ bad 1)))
      (when (= (logand r 3) 3) (host-newline)))
    (host-write-dec bad)
    (host-write-string " wrong")
    (host-newline)))

#-ctil (main)
