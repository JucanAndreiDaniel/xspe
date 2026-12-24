;;;; shdiff.lisp - differential test of the Dreamcast's SH-4 -> x86-64 recompiler against its interpreter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The same programs run by the machine's own DREAMCAST-RUN with *REC-ENABLED* 0 (the interpreter) and 1 (blocks),
;;;; from the same state, for the same count of instructions: every slot of the CPU's state (DEFINE-STATE-MIRROR), the
;;;; time, the instructions run, the next event, the picture's line, the interrupts pending and the RAM that the
;;;; programs hold and write must end the same.
;;;;
;;;; A program is drawn from the description: any instruction of the SH-4 that neither reaches memory nor changes where
;;;; the CPU goes on, nor GBR, VBR, PR, FPSCR or the TLB; loads and stores through both cached and uncached addresses,
;;;; GBR, the PC and the stack; branches with and without a delay slot, forward and a few back, calls and returns; TRAPA;
;;;; SR's interrupt mask set and cleared; SLEEP; and a store that writes an instruction of the program itself anew, each
;;;; time another one. It starts a little before the machine's next event, so events fall into its blocks; in three
;;;; programs of four each line of the picture interrupts, and the handler counts and returns. Every third program
;;;; runs at the uncached address of its code, every third at the one without a segment. Of those every second runs with
;;;; the MMU on, its page mapped to another place, and another program lies where the address points without it: no block
;;;; may run there.

(in-package :rec)

(defconstant +nprogs+ 32)
(defconstant +plen+ 96 "words of a program")
(defconstant +steps+ 4000 "instructions each program runs")
(defconstant +code+ #x10000 "the first program's place in RAM; each has 200h bytes")
(defconstant +vbr+ #x0C000 "the exceptions' code")
(defconstant +data+ #x20000)
(defconstant +page+ #x100000 "where a mapped program's 1 MiB page lies")
(defconstant +counts+ #x23000 "the handlers' counts: interrupts, traps")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *seed* 20261224)
  (defun lcg (n)
    "a deterministic pseudo-random integer below N (the same in every Lisp)"
    (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
    (mod (ash *seed* -24) n))
  (defun one-of (&rest l) (nth (lcg (length l)) l))

  (defun sh-form (name &rest given)
    "the assembler's form of instruction NAME: the fields as GIVEN (:n 3 ...), else at random, a register written one
     of R0 to R7"
    (let* ((s (intern (symbol-name name) :isa.sh)) (insn (or (find-insn 'isa.sh::sh4 s) (error "no instruction ~A" name))))
      (cons s (loop for (f nil w) in (insn-fields insn)
                    for k = (intern (symbol-name f) :keyword)
                    collect (cond ((getf given k)) ((eq k :n) (lcg 8)) (t (lcg (ash 1 w))))))))

  (defparameter *plain*
    (let ((not-these (append (rec-sh-end-indices) (rec-sh-no-slot-indices))))
      (loop for i in (core::isa-insn-list 'isa.sh::sh4)
            for s = (symbol-name (insn-name i))
            unless (or (member (core::insn-index i) not-these)
                       (some (lambda (x) (search x s))
                             '(".AT" ".PIM" ".PIN" ".PDN" "R0N" "R0M" "DISP" "GBR" "VBR" "FPSCR" "LDTLB" "N.PR")))
              collect (insn-name i)))
    "the instructions of registers alone")

  (defun random-mem (slot)
    "a load or store; in a delay SLOT none that reads at the PC. R12 and R13 are the data's cached and uncached
     address, R15 the stack's"
    (let ((base (one-of 12 13)))
      (case (lcg 12)
        (0 (sh-form (one-of 'mov.b.atm.n 'mov.w.atm.n 'mov.l.atm.n) :m base))
        (1 (sh-form 'mov.l.dispm.n :m base))
        (2 (sh-form (one-of 'mov.b.dispm.r0 'mov.w.dispm.r0) :m base))
        (3 (sh-form (one-of 'mov.b.m.atn 'mov.w.m.atn 'mov.l.m.atn) :n base))
        (4 (sh-form 'mov.l.m.dispn :n base))
        (5 (sh-form (one-of 'mov.b.r0.dispm 'mov.w.r0.dispm) :m base))
        (6 (sh-form (one-of 'mov.b.dispgbr.r0 'mov.w.dispgbr.r0 'mov.l.dispgbr.r0)))
        (7 (sh-form (one-of 'mov.b.r0.dispgbr 'mov.w.r0.dispgbr 'mov.l.r0.dispgbr)))
        (8 (if slot (sh-form 'mov.l.atm.n :m base) (sh-form 'mov.l.disppc.n :d (lcg 16))))
        (9 (sh-form 'mov.l.m.pdn :n 15))
        (10 (sh-form 'mov.l.pim.n :m 15))
        (t (sh-form (one-of 'fmov.atm.frn 'fmov.frm.atn) :m base :n base)))))

  (defun random-plain (&optional slot) (if (= (lcg 4) 0) (random-mem slot) (sh-form (nth (lcg (length *plain*)) *plain*))))

  (defun random-forms (sleeps)
    "the next instructions of a program: one, or some that belong together"
    (let ((d (if (= (lcg 8) 0) (- -2 (lcg 6)) (lcg 5))))
      (case (lcg 40)
        ((0 1) (list (sh-form (one-of 'bt.d 'bf.d) :d d)))
        ((2 3) (list (sh-form (one-of 'bt.s.d 'bf.s.d) :d d) (random-plain t)))
        ((4 5) (list (sh-form (one-of 'bra.d 'bsr.d) :d (lcg 5)) (random-plain t)))
        (6 (list (one-of (sh-form 'jmp.atn :n 14) (sh-form 'jsr.atn :n 14) (sh-form 'rts)) (random-plain t)))
        (7 (list (sh-form 'trapa.i)))
        (8 (list (sh-form 'ldc.n.sr :n (one-of 8 10))))                     ; interrupts let in, or not
        (9 (if sleeps (list (sh-form 'ldc.n.sr :n 8) (sh-form 'sleep)) (list (sh-form 'nop))))
        ((10 11) (list (sh-form 'add.i.n :n 9 :i 1) (sh-form 'mov.w.m.atn :n 11 :m 9))) ; the instruction at R11 anew
        (t (list (random-plain))))))

  (defun random-program (k)
    "+PLEN+ words that go back to their start"
    (let ((forms nil) (n 0))
      (loop while (< n (- +plen+ 4))
            do (dolist (f (random-forms (/= (mod k 4) 3))) (push f forms) (incf n)))
      (loop while (< n (- +plen+ 2)) do (push (sh-form 'nop) forms) (incf n))
      (isa.sh::sh-assemble :sh4 `(isa.sh::start ,@(nreverse forms) ,(sh-form 'bra.d :d 'isa.sh::start) ,(sh-form 'nop)) 0)))

  (defun count-forms (at)
    "the word at AT, a label, one more; R0 and R1 are the other bank's here"
    (list (sh-form 'mov.l.disppc.n :n 0 :d at) (sh-form 'mov.l.atm.n :n 1 :m 0) (sh-form 'add.i.n :n 1 :i 1)
          (sh-form 'mov.l.m.atn :n 0 :m 1) (sh-form 'rte) (sh-form 'nop)))

  (defparameter *handlers*
    (list (isa.sh::sh-assemble :sh4 `(,@(count-forms 'isa.sh::traps) (isa.sh::.align4)
                                      isa.sh::traps (isa.sh::.long ,(+ #x8C000004 +counts+)))
                               #x100)
          ;; an interrupt: the picture's line said to be seen (ISTNRM bit 5)
          (isa.sh::sh-assemble :sh4 `(,(sh-form 'mov.l.disppc.n :n 0 :d 'isa.sh::ist) ,(sh-form 'mov.i.n :n 1 :i #x20)
                                      ,(sh-form 'mov.l.m.atn :n 0 :m 1) ,@(count-forms 'isa.sh::ints) (isa.sh::.align4)
                                      isa.sh::ist (isa.sh::.long #xA05F6900) isa.sh::ints (isa.sh::.long ,(+ #x8C000000 +counts+)))
                               #x600))
    "the words at VBR + 100h, and at VBR + 600h"))

(defmacro define-programs ()
  (let* ((progs (loop for k below +nprogs+ collect (random-program k)))
         (words (append (apply #'append progs) (first *handlers*) (second *handlers*)))
         (random (loop repeat (* 64 +nprogs+) collect (lcg (ash 1 32)))))
    (dolist (p progs) (unless (= (length p) +plen+) (error "a program of ~D words, not ~D" (length p) +plen+)))
    `(progn
       (defconstant +ntraph+ ,(length (first *handlers*)))
       (defconstant +ninth+ ,(length (second *handlers*)))
       (declaim (type (simple-array u16 (,(length words))) *words*) (type (simple-array u32 (,(length random))) *random*))
       (defparameter *words* (make-array ,(length words) :element-type 'u16 :initial-contents ',words))
       (defparameter *random* (make-array ,(length random) :element-type 'u32 :initial-contents ',random)))))
(define-programs)

;; not compared: REC-SPILL, the blocks' own scratch, and SLOT, which the interpreter writes at the start of each step
;; before anything reads it (src/isa/sh/exec.lisp), so that what the last instruction left there says nothing
(define-state-mirror sh-copy sh-same isa.sh::sh :unchecked (rec-spill slot))
(defvar *fresh* (isa.sh::make-sh))
(defvar *ref* (isa.sh::make-sh))
(declaim (type u64 *ref-now* *ref-insns* *ref-next* *native* *entered* *dropped* *interrupts* *traps*)
         (type u32 *ref-hash* *ref-line* *ref-ist* *fails*))
(defparameter *ref-now* 0)
(defparameter *ref-insns* 0)
(defparameter *ref-next* 0)
(defparameter *ref-hash* 0)
(defparameter *ref-line* 0)
(defparameter *ref-ist* 0)
(defparameter *fails* 0)
(defparameter *native* 0)
(defparameter *entered* 0)
(defparameter *dropped* 0)
(defparameter *interrupts* 0)
(defparameter *traps* 0)

(defun put-words (off from n)
  "the N words of *WORDS* from FROM at offset OFF of the RAM"
  (declare (type u32 off from n))
  (dotimes (i n) (mem-write 16 (+ sys.dreamcast::+ram+ off (* 2 i)) (aref *words* (+ from i)) :le))
  nil)

(defun ram-hash ()
  "FNV-1a of the RAM that the programs, the handlers and the data have"
  (let ((h #x811C9DC5))
    (declare (type u32 h))
    (loop for off of-type u32 from +vbr+ below (+ +counts+ 16) by 4
          do (setq h (wrap 32 (* (logxor h (mem-read 32 (+ sys.dreamcast::+ram+ off) :le)) #x01000193))))
    h))

(defun run-program (k mode)
  "the machine from its reset, program K in it, +STEPS+ instructions; MODE 1 with blocks"
  (declare (type u32 k) (type u8 mode))
  (let* ((cpu sys.dreamcast::*cpu*) (off (+ +code+ (* #x200 k)))
         (at (+ off (case (mod k 3) (0 #x8C000000) (1 #xAC000000) (t #x0C000000))))
         (mapped (if (= (mod k 6) 5) +page+ 0)))
    (declare (type isa.sh::sh cpu) (type u32 off at mapped))
    (sh-copy cpu *fresh*)
    (setq sys.dreamcast::*entry* at sys.dreamcast::*bios-size* 0)
    (sys.dreamcast::dreamcast-reset)
    (rec-reset)
    (sys.dreamcast::dreamcast-boot)
    (loop for a of-type u32 from +vbr+ below (+ +counts+ 16) by 4
          do (mem-write 32 (+ sys.dreamcast::+ram+ a) (wrap 32 (* (+ a k 1) #x9E3779B9)) :le))
    (dotimes (i 4) (mem-write 32 (+ sys.dreamcast::+ram+ +counts+ (* 4 i)) 0 :le))
    (dotimes (i +nprogs+) (put-words (+ +code+ (* #x200 i)) (* i +plen+) +plen+))
    (unless (= mapped 0)
      (put-words (+ mapped off) (* k +plen+) +plen+)
      (put-words off (* (mod (+ k 1) +nprogs+) +plen+) +plen+))
    (put-words (+ +vbr+ #x100) (* +nprogs+ +plen+) +ntraph+)
    (put-words (+ +vbr+ #x600) (+ (* +nprogs+ +plen+) +ntraph+) +ninth+)
    (macrolet ((draw (i) `(aref *random* (+ (* 64 k) ,i))))
      (dotimes (i 8)
        (setf (aref (isa.sh::sh-r cpu) i) (draw i) (aref (isa.sh::sh-rbank cpu) i) (draw (+ 8 i))))
      ;; numbers of 2^-15 to 2^16, either sign
      (dotimes (i 16)
        (setf (aref (isa.sh::sh-fr cpu) i) (+ (logand (draw (+ 16 i)) #x80FFFFFF) #x38000000)
              (aref (isa.sh::sh-xf cpu) i) (+ (logand (draw (+ 32 i)) #x80FFFFFF) #x38000000)))
      (setf (isa.sh::sh-sr cpu) #x40000000
            (isa.sh::sh-vbr cpu) (+ #x8C000000 +vbr+)
            (isa.sh::sh-gbr cpu) (+ #x8C000000 +data+)
            (isa.sh::sh-pr cpu) at
            (aref (isa.sh::sh-r cpu) 8) #x40000000
            (aref (isa.sh::sh-r cpu) 9) #x7001
            (aref (isa.sh::sh-r cpu) 10) #x400000F0
            (aref (isa.sh::sh-r cpu) 11) (+ #x8C000000 mapped off (* 2 (mod (draw 48) (- +plen+ 4))))
            (aref (isa.sh::sh-r cpu) 12) (+ #x8C000000 +data+)
            (aref (isa.sh::sh-r cpu) 13) (+ #xAC000000 +data+)
            (aref (isa.sh::sh-r cpu) 14) (+ at (* 2 (mod (draw 49) 32)))
            (aref (isa.sh::sh-r cpu) 15) (+ #x8C002000 +data+))
      ;; the UTLB's first entry: V, 1 MiB, read and write for both modes, C, D, for every ASID (src/isa/sh/mmu.lisp)
      (unless (= mapped 0)
        (setf (aref (isa.sh::sh-utlbh cpu) 0) #x0C000000 (aref (isa.sh::sh-utlbl cpu) 0) (+ #x0C0001FE mapped)
              (isa.sh::sh-mmucr cpu) 1))
      (setq sys.dreamcast::*sb-iml4nrm* (if (= (mod k 4) 3) 0 #x20)
            sys.dreamcast::*cpi* (+ 1 (mod k 5))
            sys.dreamcast::*now* (- sys.dreamcast::*next-event* (min sys.dreamcast::*next-event* (mod (draw 50) 900)))
            sys.dreamcast::*insn-limit* +steps+ sys.dreamcast::*frame-limit* 0
            *rec-enabled* mode))
    (sys.dreamcast::dreamcast-run))
  nil)

(defun differ (what a b)
  "say that WHAT is A with blocks and B in the interpreter, when it is"
  (declare (type string what) (type u64 a b))
  (when (/= a b)
    (host-write-string what) (host-write-string " ") (host-write-hex a 16) (host-write-string " / ") (host-write-hex b 16)
    (host-newline))
  (/= a b))

(defun compare-program (k)
  "program K in the interpreter, then with blocks; the first differences"
  (declare (type u32 k))
  (run-program k 0)
  (sh-copy *ref* sys.dreamcast::*cpu*)
  (setq *ref-now* sys.dreamcast::*now* *ref-insns* sys.dreamcast::*insns* *ref-next* sys.dreamcast::*next-event*
        *ref-line* sys.dreamcast::*pvr-line* *ref-ist* sys.dreamcast::*sb-istnrm* *ref-hash* (ram-hash))
  (run-program k 1)
  (let ((bad (not (sh-same sys.dreamcast::*cpu* *ref*))))
    (when (differ "time" sys.dreamcast::*now* *ref-now*) (setq bad t))
    (when (differ "instructions" sys.dreamcast::*insns* *ref-insns*) (setq bad t))
    (when (differ "next event" sys.dreamcast::*next-event* *ref-next*) (setq bad t))
    (when (differ "line" sys.dreamcast::*pvr-line* *ref-line*) (setq bad t))
    (when (differ "interrupts pending" sys.dreamcast::*sb-istnrm* *ref-ist*) (setq bad t))
    (when (differ "RAM" (ram-hash) *ref-hash*) (setq bad t))
    (let ((ints (mem-read 32 (+ sys.dreamcast::+ram+ +counts+) :le))
          (traps (mem-read 32 (+ sys.dreamcast::+ram+ +counts+ 4) :le)))
      (declare (type u32 ints traps))
      (setq *interrupts* (+ *interrupts* ints) *traps* (+ *traps* traps)
            *native* (rec-ran-native) *entered* (+ (rec-entered) *rec-entered*) *dropped* *rec-dropped*) ; of the whole run
      (host-write-string "program ") (host-write-udec k)
      (host-write-string (if bad ": DIFFERS, " ": the same, "))
      (host-write-udec *ref-insns*) (host-write-string " instructions, time ") (host-write-udec *ref-now*)
      (host-write-string ", ") (host-write-udec ints) (host-write-string " interrupts, ")
      (host-write-udec traps) (host-write-string " traps, RAM ") (host-write-hex *ref-hash* 8) (host-newline))
    (when bad (setq *fails* (+ *fails* 1))))
  nil)

(defun need (what n)
  "a test that never met WHAT proves nothing of it"
  (declare (type string what) (type u64 n))
  (when (= n 0) (host-write-string "FAIL: no ") (host-write-string what) (host-newline) (setq *fails* (+ *fails* 1)))
  nil)

(define-entry main "main" ()
  (dotimes (k +nprogs+) (compare-program k))
  (need "native instruction" *native*)
  (need "block entered" *entered*)
  (need "block dropped by a store" *dropped*)
  (need "interrupt" *interrupts*)
  (need "trap" *traps*)
  (host-write-udec *fails*) (host-write-string " failures") (host-newline)
  (if (= *fails* 0) 0 1))
