;; The PS1's R3000A recompiled (src/rec/mips.lisp, ps1.lisp: blocks of x86-64 code from the isel's plans,
;; src/isel/mipsx86.lisp) against its interpreter, on the PS1 machine itself (src/sys/ps1): the same programs
;; run by the machine's run loop with the recompiler off (every instruction stepped, as an interpreted build) and
;; on, from the same state, must end in the same state and at the same time: the CPU (its registers, the load in
;; flight, the delay slot's marks, COP0's SR, Cause and EPC), the clock (*NOW*, the multiplier's and the GTE's busy
;; times), the instruction count, the instruction cache's tags and the data the programs wrote.
;;
;; The programs: straight code at 80010000h (KSEG0, cached) or A0010000h (KSEG1, uncached: 7 cycles a fetch, so the
;; event bound refuses more blocks), ending in a jump back to its start, run for a fixed count of instructions
;; with the machine's events (the video beam, the timers) between. Draw from the R3000A description, with
;; loads at r29 (RAM, 80040000h, aligned and at times not: an address
;; error) and at r28 (the scratchpad, 1F800000h: the interpreter's way), I_STAT at r27 (1F801000h: a device, which
;; the block leaves before), stores at r29, LWL and LWR (they merge with the load in flight), the multiplier (its
;; waits), ADD, ADDI and SUB (an overflow at times), forward branches and jumps of 1 to 4 words (never in a delay
;; slot), random register fields (r0 among them, and equal fields) of r1 to r25, random immediates. The registers
;; start as random 32-bit values. The exception handler at 80000080h returns past the instruction that raised
;; (its MFC0 lands after the NOP, its ADDIU then reads it), with RFE in JR's delay slot. Then a program that
;; rewrites an instruction of its own loop each time round (a store into translated code: the block leaves, its
;; line's blocks are dropped and made again from the new word), and one whose loop rewrites a block that a block of
;; another line goes on into (the blocks link: the cell that names the dropped block is emptied, or the old code
;; runs). Each line says how many times blocks were entered from the run loop and how many of those runs went on
;; into another block through a link: a run of linked blocks is charged its cycles block after block, the cache's
;; tags as they go, and an interpreted instruction in a later block of the run finds them charged before it.
;; The programs are r3kprog.lisp's, loaded before this.
(in-package :rec)

(defun machine-start (pc k)
  "the machine reset, the handler, the data and the scratchpad written, the CPU at PC with program K's registers
   (K -1: zero), HI, LO, the load in flight, COP0's BadVAddr, Cause and EPC and the last step's charge zero,
   kernel mode, interrupts off, the instruction cache on"
  (declare (type u32 pc) (type s32 k))
  (let ((cpu sys.ps1::*cpu*))
    (sys.ps1::ps1-reset)
    (rec-reset)
    (setq sys.ps1::*cache-ctl* #x804)
    (put-handler)
    (dotimes (i 256) (isa.mips::mips-bus-write32 (+ #x80000000 +data+ (* 4 i)) (wrap 32 (* (+ i 1) #x9E3779B9))))
    (dotimes (i 256) (isa.mips::mips-bus-write32 (+ #x1F800000 (* 4 i)) (wrap 32 (* (+ i 7) #x7F4A7C15))))
    (isa.mips::mips-reset cpu pc)
    ;; what neither reset sets: each arm starts from the same state, not the one the run before it left
    ;; Enable the GTE for random programs so its instructions run instead of trapping.
    (setf (aref (isa.mips::mips-cop0 cpu) 12) (if (< k 0) 0 #x40000000)
          (aref (isa.mips::mips-cop0 cpu) 8) 0 (aref (isa.mips::mips-cop0 cpu) 13) 0 (aref (isa.mips::mips-cop0 cpu) 14) 0
          (isa.mips::mips-hi cpu) 0 (isa.mips::mips-lo cpu) 0 (isa.mips::mips-ldv cpu) 0 (isa.mips::mips-lfv cpu) 0)
    ;; the last step's charge, which each step sets anew (sched.lisp PS1-CPU-STEP): as a step leaves it
    (setq sys.ps1::*fetch-cycles* 1 sys.ps1::*data-cycles* 0 sys.ps1::*fetch-word* 0)
    (dotimes (i 32)
      (setf (aref (isa.mips::mips-cop2d cpu) i) 0 (aref (isa.mips::mips-cop2c cpu) i) 0
            (aref (isa.mips::mips-gpr cpu) i) (if (< k 0) 0 (aref *init* (+ (* 32 k) i)))))
    (setf (aref (isa.mips::mips-gpr cpu) 0) 0
          (aref (isa.mips::mips-gpr cpu) 26) 0
          (aref (isa.mips::mips-gpr cpu) 27) #x1F801000
          (aref (isa.mips::mips-gpr cpu) 28) #x1F800000
          (aref (isa.mips::mips-gpr cpu) 29) (+ #x80000000 +data+))
    nil))

(defun machine-run (n)
  "the machine's run loop (sys.ps1's PS1-RUN, without its HLE) until the first event due after N instructions ran:
   where its instruction limit stops it (PS1-LIMITS)"
  (declare (type u64 n))
  (loop
    (when (>= sys.ps1::*now* sys.ps1::*next-event*)
      (sys.ps1::run-events)
      (when (>= sys.ps1::*insns* n) (return)))
    (sys.ps1::ps1-cpu-run sys.ps1::*cpu*))
  nil)

(defun mix (h x)
  (declare (type u64 h x))
  (wrap 64 (+ (* h 31) (logxor x (ash h -17)))))

;; the state compared, a part a value: the CPU's registers, its other slots, the clock, the cache's tags, the data
(defconstant +parts+ 60)
(declaim (type (simple-array u64 (60)) *got* *was*))
(defparameter *got* (make-array 60 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *was* (make-array 60 :element-type '(unsigned-byte 64) :initial-element 0))
;; each arm's state as it starts, which must be the same: what an arm leaves must not reach the next
(declaim (type (simple-array u64 (60)) *start-was* *start-got*))
(defparameter *start-was* (make-array 60 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *start-got* (make-array 60 :element-type '(unsigned-byte 64) :initial-element 0))

(defun state-parts ()
  "*GOT* = the state, a part a value: 0-31 the GPRs, then hi lo pc npc nnpc ldr ldv lfr lfv bd bt jmp exc, COP0's 8
   12 13 14, now insns muldiv-free gte-free fetch-cycles data-cycles fetch-word, the tags, the data, the scratchpad, the GTE"
  (let ((cpu sys.ps1::*cpu*) (h 0))
    (declare (type u64 h))
    (dotimes (i 32) (setf (aref *got* i) (aref (isa.mips::mips-gpr cpu) i)))
    (setf (aref *got* 32) (isa.mips::mips-hi cpu) (aref *got* 33) (isa.mips::mips-lo cpu)
          (aref *got* 34) (isa.mips::mips-pc cpu) (aref *got* 35) (isa.mips::mips-npc cpu)
          (aref *got* 36) (isa.mips::mips-nnpc cpu) (aref *got* 37) (isa.mips::mips-ldr cpu)
          (aref *got* 38) (isa.mips::mips-ldv cpu) (aref *got* 39) (isa.mips::mips-lfr cpu)
          (aref *got* 40) (isa.mips::mips-lfv cpu) (aref *got* 41) (isa.mips::mips-bd cpu)
          (aref *got* 42) (isa.mips::mips-bt cpu) (aref *got* 43) (isa.mips::mips-jmp cpu)
          (aref *got* 44) (isa.mips::mips-exc cpu) (aref *got* 45) (aref (isa.mips::mips-cop0 cpu) 8)
          (aref *got* 46) (aref (isa.mips::mips-cop0 cpu) 12) (aref *got* 47) (aref (isa.mips::mips-cop0 cpu) 13)
          (aref *got* 48) (aref (isa.mips::mips-cop0 cpu) 14) (aref *got* 49) sys.ps1::*now*
          (aref *got* 50) sys.ps1::*insns* (aref *got* 51) sys.ps1::*muldiv-free*
          (aref *got* 52) sys.ps1::*gte-free* (aref *got* 53) sys.ps1::*fetch-cycles*
          (aref *got* 54) sys.ps1::*data-cycles* (aref *got* 55) sys.ps1::*fetch-word*)
    (dotimes (i 256) (setq h (mix h (aref sys.ps1::*itag* i))))
    (setf (aref *got* 56) h h 0)
    (dotimes (i 256) (setq h (mix h (isa.mips::mips-bus-read32 (+ #x80000000 +data+ (* 4 i))))))
    (setf (aref *got* 57) h h 0)
    (dotimes (i 256) (setq h (mix h (isa.mips::mips-bus-read32 (+ #x1F800000 (* 4 i))))))
    (setf (aref *got* 58) h h 0)
    (dotimes (i 32)
      (setq h (mix h (aref (isa.mips::mips-cop2d cpu) i)))
      (setq h (mix h (aref (isa.mips::mips-cop2c cpu) i))))
    (setf (aref *got* 59) h))
  nil)

(defun parts-hash (a)
  (declare (type (simple-array u64 (60)) a))
  (let ((h 0))
    (declare (type u64 h))
    (dotimes (i +parts+) (setq h (mix h (aref a i))))
    h))

(defun say-part (i)
  "the name of part I (STATE-PARTS)"
  (declare (type u32 i))
  (cond ((< i 32) (host-write-string "r") (host-write-dec i))
        ((= i 32) (host-write-string "hi")) ((= i 33) (host-write-string "lo")) ((= i 34) (host-write-string "pc"))
        ((= i 35) (host-write-string "npc")) ((= i 36) (host-write-string "nnpc")) ((= i 37) (host-write-string "ldr"))
        ((= i 38) (host-write-string "ldv")) ((= i 39) (host-write-string "lfr")) ((= i 40) (host-write-string "lfv"))
        ((= i 41) (host-write-string "bd")) ((= i 42) (host-write-string "bt")) ((= i 43) (host-write-string "jmp"))
        ((= i 44) (host-write-string "exc")) ((= i 45) (host-write-string "badvaddr")) ((= i 46) (host-write-string "sr"))
        ((= i 47) (host-write-string "cause")) ((= i 48) (host-write-string "epc")) ((= i 49) (host-write-string "now"))
        ((= i 50) (host-write-string "insns")) ((= i 51) (host-write-string "muldiv-free"))
        ((= i 52) (host-write-string "gte-free")) ((= i 53) (host-write-string "fetch-cycles"))
        ((= i 54) (host-write-string "data-cycles")) ((= i 55) (host-write-string "fetch-word"))
        ((= i 56) (host-write-string "tags")) ((= i 57) (host-write-string "data"))
        ((= i 58) (host-write-string "scratchpad")) (t (host-write-string "gte")))
  nil)

(defun arm (pc from n k on)
  "the program of the N words of *WORDS* from FROM at PC, with program K's registers, run with the recompiler ON
   or off: its state in *GOT*"
  (declare (type u32 pc from n on) (type s32 k))
  (machine-start pc k)
  (put-program pc from n)
  (state-parts)
  (dotimes (i +parts+) (setf (aref (if (= on 0) *start-was* *start-got*) i) (aref *got* i)))
  (setq *rec-enabled* on)
  (machine-run +steps+)
  (setq *rec-enabled* 1)
  (state-parts))

(defun compare (pc from n k)
  "the program (ARM's) interpreted, then recompiled: the state's hash, and whether they agree, else each part that
   differs, interpreted then recompiled; first each part they started with that differs (START DIFFERS)"
  (declare (type u32 pc from n) (type s32 k))
  (arm pc from n k 0)
  (dotimes (i +parts+) (setf (aref *was* i) (aref *got* i)))
  (let ((e0 (rec-entered)) (l0 (rec-linked)) (same t))
    (declare (type u64 e0 l0))
    (arm pc from n k 1)
    (dotimes (i +parts+) (unless (= (aref *was* i) (aref *got* i)) (setq same nil)))
    (dotimes (i +parts+)
      (unless (= (aref *start-was* i) (aref *start-got* i))
        (setq same nil)
        (host-write-string ": START DIFFERS ") (say-part i) (host-write-string " ")
        (host-write-hex (aref *start-was* i) 8) (host-write-string "/") (host-write-hex (aref *start-got* i) 8)))
    (host-write-string ": state ")
    (host-write-hex (parts-hash *was*) 16)
    (host-write-string ", pc ") (host-write-hex (aref *was* 34) 8)
    (host-write-string ", insns ") (host-write-udec (aref *was* 50))
    (host-write-string ", now ") (host-write-udec (aref *was* 49))
    (if same
        (progn (host-write-string ": same, entered ") (host-write-udec (- (rec-entered) e0))
               (host-write-string " times, ") (host-write-udec (- (rec-linked) l0)) (host-write-string " through links"))
        (progn
          (host-write-string ": DIFFER")
          (dotimes (i +parts+)
            (unless (= (aref *was* i) (aref *got* i))
              (host-write-string " ") (say-part i) (host-write-string " ")
              (host-write-hex (aref *was* i) 8) (host-write-string "/") (host-write-hex (aref *got* i) 8)))))
    (host-newline)))

(defun check-slot-ovf-prog (name pc words n r6 r9 r15)
  "run a short program catching dirty-register flush and EPC/Cause.BD on a trapping delay slot
   both interpreted and recompiled, stopping at the exception vector (#x80000080) and comparing
   all 60 state parts (all 32 GPRs, EPC, Cause, SR, clock, tags, data); silent on match, 1 on diff"
  (declare (type string name) (type u32 pc n r6 r9 r15) (type (simple-array u32 (8)) words))
  (let ((cpu sys.ps1::*cpu*) (ok 0))
    (declare (type u32 ok))
    (dotimes (arm-i 2)
      (machine-start pc -1)
      ;; Loop at #x80000080 so EPC, Cause.BD/ExcCode, SR, and all GPRs stay intact at trap entry
      (isa.mips::mips-bus-write32 #x80000080 #x08000020)
      (isa.mips::mips-bus-write32 #x80000084 0)
      (dotimes (i n) (isa.mips::mips-bus-write32 (+ pc (* 4 i)) (aref words i)))
      (setf (aref (isa.mips::mips-gpr cpu) 6) r6
            (aref (isa.mips::mips-gpr cpu) 9) r9
            (aref (isa.mips::mips-gpr cpu) 15) r15)
      (setq *rec-enabled* arm-i)
      (machine-run 10)
      (setq *rec-enabled* 1)
      (state-parts)
      (when (= arm-i 0)
        (dotimes (i +parts+) (setf (aref *was* i) (aref *got* i)))))
    (unless (= (logand (aref *got* 47) #x8000007C) #x80000030)
      (setq ok 1)
      (host-write-string "slot-ovf ") (host-write-string name)
      (host-write-string " cause ") (host-write-hex (aref *got* 47) 8) (host-newline))
    (dotimes (i +parts+)
      (unless (= (aref *was* i) (aref *got* i))
        (setq ok 1)
        (host-write-string "slot-ovf ") (host-write-string name) (host-write-string " DIFFER ")
        (say-part i) (host-write-string " ") (host-write-hex (aref *was* i) 8)
        (host-write-string "/") (host-write-hex (aref *got* i) 8) (host-newline)))
    ok))

(defun check-slot-overflow-flush ()
  "regression checks for delay-slot overflow register flush + EPC/Cause.BD on x86-64 and i386"
  (let ((w (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
        (rc 0))
    (declare (type (simple-array u32 (8)) w) (type u32 rc))
    ;; 1. LB r14, 0x1DE(r29); BLTZAL r14, +3; ADD r14, r31, r6 (slot reads new r31, writes branch reg, overflows)
    (setf (aref w 0) #x83AE01DE (aref w 1) #x05D00003 (aref w 2) #x03E67020
          (aref w 3) 0 (aref w 4) #x08004000 (aref w 5) 0 (aref w 6) 0 (aref w 7) 0)
    (setq rc (logior rc (check-slot-ovf-prog "bltzal" #x80010000 w 6 #x80000001 0 0)))
    ;; 2. JAL +4; NOP; J .; NOP; ORI r11, r11, 0xFFFD; JR r31; ADD r9, r9, r15 (dirty r11 flush + JR slot overflow)
    (setf (aref w 0) #x0C004004 (aref w 1) 0 (aref w 2) #x08004002 (aref w 3) 0
          (aref w 4) #x356BFFFD (aref w 5) #x03E00008 (aref w 6) #x012F4820 (aref w 7) 0)
    (setq rc (logior rc (check-slot-ovf-prog "jal-jr" #x80010000 w 8 0 #x80000003 #x80000001)))
    rc))

(define-entry main "main" ()
  ;; The decoded NOP must have an entry of its own, even on a model with slot state.
  (when (= (rec-step-address 0) (entry-address rec-step))
    (host-write-string "decoded instruction uses the full step")
    (return-from main 1))
  ;; a call into C from a block on a misaligned stack stops at its INT3 (emit.lisp), whatever the C compiler
  (setq *rec-stack-check* 1)
  (dotimes (k +nprogs+)
    (host-write-string "prog ") (host-write-dec k)
    (compare (if (= (mod k 3) 2) (+ #xA0000000 +org+) (+ #x80000000 +org+)) (* k +rlen+) +rlen+ k))
  (host-write-string "self-modifying loop")
  (compare #x80012000 +selfmod-at+ +selfmod-len+ -1)
  (host-write-string "a loop rewritten from another line")
  (compare #x80014000 +selfmod-far-at+ +selfmod-far-len+ -1)
  (host-write-string "the stack")
  (compare #x80016000 +stack-at+ +stack-len+ -1)
  (host-write-string "both sides of a branch")
  (compare #x80018000 +two-ways-at+ +two-ways-len+ -1)
  (host-write-string "the cache isolated")
  (compare #x8001A000 +isolated-at+ +isolated-len+ -1)
  (host-write-string "interrupts")
  (compare #xA001C000 +interrupts-at+ +interrupts-len+ -1)
  (host-write-string "loads after a DMA burst")
  (compare #x8001E000 +burst-at+ +burst-len+ -1)
  (host-write-string "the ends of the plain memory")
  (compare #x80020000 +edges-at+ +edges-len+ -1)
  (host-write-string "blocks ") (host-write-udec *rec-blocks*)
  (host-newline)
  (host-write-string "instructions native ") (host-write-udec *rec-native*)
  (host-newline)
  (host-write-string "instructions fallback ") (host-write-udec *rec-fallback*)
  (host-newline)
  (host-write-string "branches ") (host-write-udec *rec-branches*)
  (host-write-string " (native slots ") (host-write-udec *rec-slots-native*) (host-write-string ")")
  (host-write-string "; device exits ") (host-write-udec *rec-io-exits*)
  (host-write-string ", lines dropped ") (host-write-udec *rec-dropped*)
  (host-write-string ", stepped for an event ") (host-write-udec *rec-worst-steps*)
  (host-write-string ", cells emptied for a dropped block ") (host-write-udec *rec-unlinked*)
  (host-newline)
  (host-write-string "through sp: loads ") (host-write-udec *rec-sp-loads*)
  (host-write-string ", stores ") (host-write-udec *rec-sp-stores*)
  (host-write-string " direct, ") (host-write-udec *rec-sp-generic*)
  (host-write-string " generic; sp ranges changed ") (host-write-udec *rec-sp-switches*)
  (host-newline)
  (unless (= (check-slot-overflow-flush) 0)
    (return-from main 1)))

#-ctil (main)
