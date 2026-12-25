;;;; gcdiff.lisp - differential test of the GameCube's Gekko -> x86-64 recompiler against its interpreter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The same programs run by the machine's own GC-RUN with *REC-ENABLED* 0 (the interpreter) and 1 (blocks), from the
;;;; same state, for the same count of instructions: every slot of the CPU's state (DEFINE-STATE-MIRROR), the time, the
;;;; instructions run, the next event, the VI's half-line, the interrupts pending and the RAM that the programs hold and
;;;; write must end the same.
;;;;
;;;; A program is drawn from the description: any instruction of the Gekko that reaches no memory, changes neither where
;;;; the CPU goes on nor its supervisor's state and has a described result; loads and stores through the cached and the
;;;; uncached view, with update, indexed, paired and reserved ones; branches forward, counted loops, calls and returns;
;;;; sc, a trap, an unknown word; reads of the time base, of the decrementer and of the VI's place in its line; the
;;;; decrementer written, so that its interrupt comes before the event a block was entered for; MSR[EE] and the PI's mask
;;;; switched, so that an interrupt already pending is taken; and a store that writes an instruction of the program itself
;;;; anew, each time another one. The VI interrupts at each of its first half-lines.
;;;;
;;;; By K mod 6 a program runs through the cached view (0, 3 and 5), the uncached one (1) or untranslated (2 and 4). In 3 an
;;;; IBAT is switched under it: the cached view then has a like program in its place, with other numbers, and a
;;;; subroutine beyond becomes another. In 5 a DBAT is: the data's cached view is elsewhere then. No block may outlive either.

(in-package :rec)

(defconstant +nprogs+ 32)
(defconstant +plen+ 96 "words of a program")
(defconstant +steps+ 4000 "instructions each program runs")
(defconstant +code+ #x10000 "the first program's place in RAM; each has 200h bytes")
(defconstant +data+ #x20000 "64 KiB of data, reached from its middle")
(defconstant +counts+ #x30000 "the handlers' counts: interrupts, the decrementer's, system calls, other traps")
(defconstant +subs+ #x40000 "a subroutine, and 20000h further another")
(defconstant +else+ #x100000 "what an IBAT switched has in the programs' place")
(defconstant +away+ #x1000000 "what a DBAT switched has in the data's")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *seed* 20261224)
  (defun lcg (n)
    "a deterministic pseudo-random integer below N (the same in every Lisp)"
    (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
    (mod (ash *seed* -24) n))
  (defun one-of (&rest l) (nth (lcg (length l)) l))

  (defun gc-word (name &rest given)
    "instruction NAME: the fields as GIVEN (:rt 3 ...), else at random, a register that may be written one of r0 to r10"
    (let ((insn (or (find-insn 'isa.ppc::ppu (intern (symbol-name name) :isa.ppc)) (error "no instruction ~A" name))))
      (apply #'isa-encode 'isa.ppc::ppu (insn-name insn)
             (loop for (f nil w) in (insn-fields insn)
                   for k = (intern (symbol-name f) :keyword)
                   append (list k (cond ((and (eq k :spr) (getf given k)) ; its halves are the other way round in the word
                                         (logior (ash (logand (getf given k) 31) 5) (ash (getf given k) -5)))
                                        ((getf given k))
                                        ((member k '(:rt :ra :rs)) (lcg 11))
                                        (t (lcg (ash 1 w)))))))))

  (defparameter *memory*
    (loop for i in (isa-insn-list 'isa.ppc::ppu)
          when (some (lambda (w) (and (consp (car w)) (eq (caar w) :effect) (eql (search "PPC-BUS-" (symbol-name (second (car w)))) 0)))
                     (ppu-writes i))
            collect i)
    "what loads or stores")
  (defparameter *plain*
    (loop for i in (isa-insn-list 'isa.ppc::ppu)
          unless (or (member i *memory*)
                     (member (symbol-name (insn-name i))
                             '("MTMSR" "RFI" "MTSR" "MTSRIN" "TWI" "TW" "SC" "B" "BC" "BCLR" "BCCTR" "MFSPR" "MTSPR" "MFTB"
                               "LMW" "STMW" "LSWI" "LSWX" "STSWI" "STSWX")
                             :test #'string=))
            collect i)
    "the instructions of registers alone")

  (defun random-mem ()
    "a load or store: r26 the base that an update moves, r28 and r29 the data's cached and uncached address, r11 an index"
    (let* ((insn (nth (lcg (length *memory*)) *memory*)) (name (symbol-name (insn-name insn)))
           (update (and (char= (char (string-right-trim "X" name) (1- (length (string-right-trim "X" name)))) #\U) t)))
      (gc-word (insn-name insn) :ra (if update 26 (one-of 28 28 29)) :rb 11
                                :d (if update (one-of 4 8 #xFFF0) (ldb (byte (if (search "PSQ" name) 12 16) 0) (- (* (lcg 256) (one-of 1 4 4)) 512)))
                                :rs (lcg 32))))

  (defun random-plain () (gc-word (insn-name (nth (lcg (length *plain*)) *plain*))))

  (defun random-forms (k)
    "the next words of program K: one, or some that belong together; (AHEAD FIELD NAME ...), a branch to the words that
     come AHEAD such lists later, its displacement in FIELD"
    (let ((n (lcg 48)))
     (case n
      ((0 1 2) (list (list* (+ 1 (lcg 5)) :bd 'bc :aa 0 :lk (if (= (lcg 4) 0) 1 0) nil)))
      (3 (list (gc-word 'addi :rt 9 :ra 0 :si (+ 1 (lcg 12))) (gc-word 'mtspr :rs 9 :spr 9) ; a few times back
               (random-plain) (random-mem) (gc-word 'bc :bo #x10 :bd (- #x4000 2) :aa 0 :lk 0)))
      ((4 5) (list (list* (+ 1 (lcg 5)) :li 'b :aa 0 nil)))
      ((6 7) (list (gc-word 'b :li 1 :aa 0 :lk 1) (gc-word 'mfspr :rt 9 :spr 8) (gc-word 'addi :rt 9 :ra 9 :si (* 4 (+ 4 (lcg 6)))) ; ahead, by LR or CTR
                   (gc-word 'mtspr :rs 9 :spr (if (= n 6) 8 9)) (if (= n 6) (gc-word 'bclr :lk (lcg 2)) (gc-word 'bcctr :bo #x14 :lk (lcg 2)))))
      (8 (list (gc-word 'mtspr :rs 24 :spr 9) (gc-word 'bcctr :bo #x14 :lk 1))) ; the subroutine
      (9 (list (gc-word 'sc)))
      (10 (list (if (= (lcg 2) 0) 0 (gc-word 'tw :to 31))))
      ((11 12) (list (gc-word 'mftb :tbr (one-of #x188 #x1A8))))
      (13 (list (gc-word 'mfspr :spr (one-of 22 1 8 9 26 27))))
      ((14 15) (list (gc-word 'lhz :ra 25 :d #x202E)))                 ; the VI's place in its line
      ((16 17) (list (gc-word 'mtspr :rs (one-of 14 14 14 15) :spr 22))) ; the decrementer
      ((18 19) (list (gc-word 'mtmsr :rs (one-of 20 20 21))))
      ((20 21) (list (gc-word 'stw :rs (one-of 18 19 19) :ra 25 :d #x3004))) ; the PI's mask
      ((22 23) (list (gc-word 'addi :rt 31 :ra 31 :si 1) (gc-word 'stw :rs 31 :ra 30 :d 0))) ; the instruction at r30 anew
      (24 (case (mod k 6)
            (3 (list (if (= (lcg 2) 0)
                         (gc-word 'mtspr :rs (one-of 22 23) :spr 529)               ; IBAT0L: the programs
                         (gc-word 'mtspr :rs (one-of 12 13) :spr 533))))            ; IBAT2L: the subroutine
            (5 (list (gc-word 'mtspr :rs (one-of 22 17) :spr 537)))              ; DBAT0L
            (t (list (gc-word 'isync)))))
      ((25 26 27 28 29 30 31 32 33 34) (list (random-mem)))
      (t (list (random-plain))))))

  (defun random-program (k)
    "+PLEN+ words that go back to their start: the update forms' base set first"
    (let ((groups (list (list (gc-word 'or :rs 28 :ra 26 :rb 28 :rc 0)))) (starts (list 0)) (n 1))
      (flet ((add (g) (push g groups) (push n starts) (incf n (length g))))
        (loop while (< n (- +plen+ 6))
              do (add (random-forms k))
                 (when (= (lcg 5) 0) (add (list (gc-word 'addi :rt (lcg 9))))))
        (loop while (< n (- +plen+ 1)) do (add (list (gc-word 'ori :rs 0 :ra 0 :ui 0))))
        (add (list (gc-word 'b :li (ldb (byte 24 0) (- 1 +plen+)) :aa 0 :lk 0))))
      (setq starts (nreverse starts))
      (loop for g in (nreverse groups) for i from 0
            append (loop for w in g for at from (nth i starts)
                         collect (if (consp w)
                                     (destructuring-bind (ahead field name &rest given) w
                                       (apply #'gc-word name field (- (or (nth (+ i ahead) starts) (1- +plen+)) at) given))
                                     w)))))

  (defun count-words (at)
    "the word at +COUNTS+ + AT one more, and back; r16 and r17 are the handlers'"
    (list (gc-word 'addis :rt 16 :ra 0 :si (ash +counts+ -16)) (gc-word 'lwz :rt 17 :ra 16 :d at)
          (gc-word 'addi :rt 17 :ra 17 :si 1) (gc-word 'stw :rs 17 :ra 16 :d at) (gc-word 'rfi)))
  (defun skip-words ()
    "SRR0 at the next instruction, then the last count"
    (append (list (gc-word 'mfspr :rt 17 :spr 26) (gc-word 'addi :rt 17 :ra 17 :si 4) (gc-word 'mtspr :rs 17 :spr 26))
            (count-words 12)))

  (defparameter *handlers*
    `((#x500 ,(gc-word 'addis :rt 16 :ra 0 :si #x0C00) ,(gc-word 'ori :rs 16 :ra 16 :ui #x2000)
             ;; each display interrupt of the VI said to be seen (bit 15), its line kept
             ,@(loop for at in '(#x30 #x34 #x38 #x3C)
                     collect (gc-word 'lhz :rt 17 :ra 16 :d at)
                     collect (gc-word 'rlwinm :rs 17 :ra 17 :sh 0 :mb 17 :me 31 :rc 0)
                     collect (gc-word 'sth :rs 17 :ra 16 :d at))
             ,@(count-words 0))
      (#x900 ,@(count-words 4)) (#xC00 ,@(count-words 8))
      (#x600 ,@(skip-words)) (#x700 ,@(skip-words)) (#x800 ,@(skip-words))
      (,+subs+ ,(gc-word 'addi :rt 6 :ra 6 :si 1) ,(gc-word 'bclr :bo #x14 :lk 0))
      (,(+ +subs+ #x20000) ,(gc-word 'xori :rs 7 :ra 7 :ui #x5A5A) ,(gc-word 'addi :rt 6 :ra 6 :si 3)
                           ,(gc-word 'bclr :bo #x14 :lk 0)))
    "an address, and the words there")

  (defun free-word-p (w)
    "an ADDI whose number nothing else in its program rests on"
    (and (= (ash w -26) 14) (< (ldb (byte 5 21) w) 9)))
  (defun instruction-at (words from)
    "the index of a free ADDI among WORDS, from FROM on if there is one, that a store may write anew"
    (or (position-if #'free-word-p words :start from) (position-if #'free-word-p words) (error "no ADDI in a program"))))

(defmacro define-programs ()
  (let* ((progs (loop for k below +nprogs+ collect (random-program k)))
         (words (apply #'append progs))
         (at (loop for p in progs collect (instruction-at p (lcg 40))))
         (random (loop repeat (* 128 +nprogs+) collect (lcg (ash 1 32)))))
    (dolist (p progs) (unless (= (length p) +plen+) (error "a program of ~D words, not ~D" (length p) +plen+)))
    `(progn
       (declaim (type (simple-array u32 (,(length words))) *words*) (type (simple-array u32 (,(length random))) *random*)
                (type (simple-array u8 (,+nprogs+)) *anew*))
       (defparameter *words* (make-array ,(length words) :element-type 'u32 :initial-contents ',words))
       (defparameter *random* (make-array ,(length random) :element-type 'u32 :initial-contents ',random))
       (defparameter *anew* (make-array ,+nprogs+ :element-type 'u8 :initial-contents ',at)
         "by program: the index of the instruction that it writes anew")
       (defun free-word-p (w)
         (declare (type u32 w))
         (and (= (ash w -26) 14) (< (ldb (byte 5 21) w) 9)))
       (defun put-handlers ()
         ,@(loop for (at . ws) in *handlers*
                 append (loop for w in ws for a from at by 4 collect `(mem-write 32 ,a ,w)))
         nil))))
(define-programs)

(define-state-mirror ppu-copy ppu-same isa.ppc::ppu :unchecked (rec-spill)) ; the recompiler's scratch, no guest state
(defvar *fresh* (isa.ppc::make-ppu))
(defvar *ref* (isa.ppc::make-ppu))
(declaim (type u64 *ref-now* *ref-insns* *ref-next* *native* *entered* *dropped* *elsewhere*)
         (type u32 *ref-hash* *ref-line* *ref-cause* *ref-dec* *fails*) (type (simple-array u64 (4)) *met*))
(defparameter *ref-now* 0)
(defparameter *ref-insns* 0)
(defparameter *ref-next* 0)
(defparameter *ref-hash* 0)
(defparameter *ref-line* 0)
(defparameter *ref-cause* 0)
(defparameter *ref-dec* 0)
(defparameter *fails* 0)
(defparameter *native* 0)
(defparameter *entered* 0)
(defparameter *dropped* 0)
(defparameter *elsewhere* 0)
(defparameter *met* (make-array 4 :element-type 'u64 :initial-element 0) "the handlers' counts of all programs")

(defun put-program (at k other)
  "program K at AT; with OTHER 4, its free ADDIs with another number"
  (declare (type u32 at k other))
  (dotimes (i +plen+)
    (let ((w (aref *words* (+ (* k +plen+) i))))
      (declare (type u32 w))
      (mem-write 32 (+ at (* 4 i)) (if (free-word-p w) (logxor w other) w))))
  nil)

(defun hash-words (h from bytes)
  "FNV-1a of the BYTES of RAM from FROM, after H"
  (declare (type u32 h from bytes))
  (loop for a of-type u32 from from below (+ from bytes) by 4
        do (setq h (wrap 32 (* (logxor h (mem-read 32 a)) #x01000193))))
  h)

(defun ram-hash ()
  "of the RAM that the programs, the data in both places, the handlers' counts and the subroutines have"
  (hash-words (hash-words (hash-words #x811C9DC5 +code+ #x20010) (+ +away+ +data+) #x10000) +else+ #x4000))

(defun run-program (k mode)
  "the machine from its reset, program K in it, +STEPS+ instructions; MODE 1 with blocks"
  (declare (type u32 k) (type u8 mode))
  (let* ((cpu sys.gc::*cpu*) (off (+ +code+ (* #x200 k))) (kind (mod k 6))
         (view (case kind ((0 3 5) #x80000000) (1 #xC0000000) (t 0)))
         (msr (if (= view 0) #x2010 #x2030))) ; FP, DR, and IR but for the untranslated ones
    (declare (type ppu cpu) (type u32 off kind view msr))
    (ppu-copy cpu *fresh*)
    (sys.gc::gc-reset)
    (rec-reset)
    (loop for a of-type u32 from +data+ below (+ +data+ #x10010) by 4
          do (mem-write 32 a (wrap 32 (* (+ a k 1) #x9E3779B9)))
             (mem-write 32 (+ +away+ a) (wrap 32 (* (+ a k 7) #x85EBCA6B))))
    (dotimes (i 4) (mem-write 32 (+ +counts+ (* 4 i)) 0))
    (dotimes (i +nprogs+)
      (put-program (+ +code+ (* #x200 i)) i 0)
      (put-program (+ +else+ (* #x200 i)) i 4))
    (put-handlers)
    (macrolet ((draw (i) `(aref *random* (+ (* 128 k) ,i))))
      (dotimes (i 11) (setf (aref (ppu-gpr cpu) i) (draw i)))
      ;; numbers of 2^-15 to 2^16, either sign
      (dotimes (i 32)
        (setf (aref (ppu-fpr cpu) i)
              (logior (ash (the u64 (+ (logand (draw (+ 16 i)) #x801FFFFF) #x3F000000)) 32) (logand (draw (+ 48 i)) #xE0000000))
              (aref (ppu-ps1 cpu) i)
              (logior (ash (the u64 (+ (logand (draw (+ 80 i)) #x801FFFFF) #x3F000000)) 32) (logand (draw (+ 48 i)) #xE0000000))))
      ;; the registers that no program writes but as its header says
      (macrolet ((set-gprs (&rest l) `(setf ,@(loop for (r v) on l by #'cddr append `((aref (ppu-gpr cpu) ,r) ,v))))
                 (set-sprs (&rest l) `(setf ,@(loop for (r v) on l by #'cddr append `((aref (ppu-spr cpu) ,r) ,v)))))
        (set-gprs 11 (* 4 (mod (draw 11) 64))
                  12 (+ +subs+ 2)
                  13 (+ +subs+ #x20002)
                  14 (+ 5 (mod (draw 14) 200))
                  15 #xFFFFFFFF
                  17 (+ +away+ 2)
                  18 0
                  19 #x100
                  20 (+ msr #x8000)
                  21 msr
                  22 2
                  23 (+ +else+ 2)
                  24 (if (= view 0) +subs+ (+ #x81000000 (logand +subs+ #x1FFFF)))
                  25 #xCC000000
                  26 (+ #x80008000 +data+)
                  28 (+ #x80008000 +data+)
                  29 (+ #xC0008000 +data+)
                  30 (+ #x80000000 off (* 4 (aref *anew* k)))
                  31 (aref *words* (+ (* k +plen+) (aref *anew* k))))
        ;; the cached view by IBAT0 (128 KiB for the kind that switches it, else 16 MiB) and DBAT0 and 2 (16 and 8 MiB),
        ;; the uncached one by the second pairs; the subroutine's 128 KiB by IBAT2
        (set-sprs 528 (if (= kind 3) #x80000003 #x800001FF) 529 2
                  530 #xC0001FFF 531 #x2A
                  532 #x81000003 533 (+ +subs+ 2)
                  536 #x800001FF 537 2
                  538 #xC0001FFF 539 #x2A
                  540 #x810000FF 541 (+ #x01000000 2)
                  912 0 913 #x00040004 914 #x00050005 915 #x00060006 916 #x00070007 917 #x04060206 918 #x3F043F04 919 #x01050305))
      (setf (ppu-msr cpu) (+ msr (if (= (mod k 5) 4) 0 #x8000)) (ppu-pc cpu) (+ view off) (ppu-npc cpu) (+ view off)
            (ppu-lr cpu) (+ view off) (ppu-ctr cpu) (draw 112)
            (isa.ppc::ppu-hid2 cpu) #xA0000000)  ; HID2: the paired singles, and their loads and stores
      ;; the display interrupts, at each half-line from the first on
      (dotimes (i 4)
        (setf (aref sys.gc::*vi-regs* (+ #x18 (* 2 i))) (+ #x1000 1 (ash (+ i 1) -1))
              (aref sys.gc::*vi-regs* (+ #x19 (* 2 i))) (if (= (logand i 1) 0) 500 1)))
      (setq sys.gc::*pi-mask* #x100
            sys.gc::*cpi* (+ 1 (mod k 5))
            sys.gc::*now* (- sys.gc::*next-event* (min sys.gc::*next-event* (mod (draw 113) 900)))
            sys.gc::*insn-limit* +steps+ sys.gc::*frame-limit* 0
            *rec-enabled* mode))
    (sys.gc::gc-run))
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
  (ppu-copy *ref* sys.gc::*cpu*)
  (setq *ref-now* sys.gc::*now* *ref-insns* sys.gc::*insns* *ref-next* sys.gc::*next-event* *ref-line* sys.gc::*vi-half-line*
        *ref-cause* sys.gc::*pi-cause* *ref-dec* sys.gc::*dec-pending* *ref-hash* (ram-hash))
  (run-program k 1)
  (let ((bad (not (ppu-same sys.gc::*cpu* *ref*))))
    (when (differ "time" sys.gc::*now* *ref-now*) (setq bad t))
    (when (differ "instructions" sys.gc::*insns* *ref-insns*) (setq bad t))
    (when (differ "next event" sys.gc::*next-event* *ref-next*) (setq bad t))
    (when (differ "half-line" sys.gc::*vi-half-line* *ref-line*) (setq bad t))
    (when (differ "interrupts pending" sys.gc::*pi-cause* *ref-cause*) (setq bad t))
    (when (differ "decrementer's pending" sys.gc::*dec-pending* *ref-dec*) (setq bad t))
    (when (differ "RAM" (ram-hash) *ref-hash*) (setq bad t))
    (when (/= sys.gc::*gc-stop* 1) (host-write-string "stopped by a fault") (host-newline) (setq bad t))
    ;; of the whole run; blocks that link count their runs in the host's counters, those that do not (IA-32) in *REC-ENTERED*
    (setq *native* (rec-ran-native) *entered* (+ (rec-entered) *rec-entered*)
          *dropped* *rec-dropped* *elsewhere* *rec-unmapped-steps*)
    (host-write-string "program ") (host-write-udec k)
    (host-write-string (if bad ": DIFFERS, " ": the same, "))
    (host-write-udec *ref-insns*) (host-write-string " instructions, time ") (host-write-udec *ref-now*)
    (host-write-string "; interrupts, decrementer's, system calls, traps:")
    (dotimes (i 4)
      (let ((n (mem-read 32 (+ +counts+ (* 4 i)))))
        (declare (type u32 n))
        (setf (aref *met* i) (+ (aref *met* i) n))
        (host-write-string " ") (host-write-udec n)))
    (host-write-string ", RAM ") (host-write-hex *ref-hash* 8) (host-newline)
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
  (need "step because the data's view was elsewhere" *elsewhere*)
  (need "interrupt" (aref *met* 0))
  (need "interrupt of the decrementer" (aref *met* 1))
  (need "system call" (aref *met* 2))
  (need "trap" (aref *met* 3))
  (host-write-udec *fails*) (host-write-string " failures") (host-newline)
  (if (= *fails* 0) 0 1))
