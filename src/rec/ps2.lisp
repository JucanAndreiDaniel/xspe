;;;; ps2.lisp - the PS2's R5900 and its IOP's R3000A recompiled: their code and RAM in the map, the step entries, the run loops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#4379): a machine's glue to its recompiler. Wanted: one form, as DEFINE-REC-M68K-MACHINE is.
;;;;
;;;; The machine's part of the EE's recompiler (the MIPS glue is mips.lisp,
;;;; loaded before this). The EE's time is its instructions (sys.ps2's
;;;; run.lisp: a slice of them at +ee-cpi+ cycles each, the events and
;;;; interrupts between two slices), so a block runs when it fits in what is
;;;; left of the slice, and a recompiled run is the interpreted one
;;;; instruction for instruction:
;;;;
;;;;  - Code. A block runs from RAM through the user segment's first 32 MiB
;;;;    (00000000h) or kseg0 (80000000h), never within a block's length of
;;;;    RAM's end (REC-PHYS), and marks the 256-byte lines it read (sys.ps2's
;;;;    *CODE-LINES*): any write into one (the EE's stores, DMA, the IPU, the
;;;;    SIF, the IOP's modules, the kernel: mem.lisp) drops the blocks that
;;;;    may hold it before the next block runs (REC-CODE-CHECK), and a block
;;;;    that stores into one leaves.
;;;;  - Loads. A load whose address is in RAM through the segments 00000000h
;;;;    and 20000000h (any of RAM's mirrors there, sys.ps2's EE bus map) or in the
;;;;    scratchpad reads it natively (REC-MEM-READ); the registers and the
;;;;    other segments are the interpreter's, inside the block.
;;;;  - Stores. A store to the scratchpad or to RAM where a load reads it
;;;;    writes it natively (REC-MEM-WRITE); a store to RAM first tests its
;;;;    code line, and one that a block holds code of is the interpreter's,
;;;;    as a store elsewhere is, inside the block.
;;;;  - The clock in a slice. The step counts each instruction in
;;;;    mips-retired, which the machine's clock reads in the middle of a slice
;;;;    (sys.ps2's EE-NOW: a timer's register, COP0's Count): before each
;;;;    instruction the interpreter runs in a block, and at its end, the
;;;;    count is the run's start's plus the instructions the run ran before
;;;;    it, which the block hands the step (block.lisp's REC-STEP-POS-P): a
;;;;    run goes on from block to block through their links.
;;;;  - VU0. After VCALLMS, the next 32-bit read of the bus runs VU0's
;;;;    program first (sys.ps2's vu.lisp); a block leaves after an interpreted
;;;;    instruction that starts one, and none starts while one waits.
;;;;
;;;; The run loop's steps (sys.ps2's CPU-STEPS, redefined here) run blocks one
;;;; after another while they fit, and step the instructions no block holds.
;;;; The blocks link (block.lisp's header): a block's normal end goes on into
;;;; the next within what is left of the slice, as the run loop would run it
;;;; there, since a normal end leaves what the loop asks of a block's start
;;;; (REC-MAY-RUN-P): no delay slot (the branch's slot ran in the block), no
;;;; VU0 program waiting (an interpreted VCALLMS leaves), a stored line (a
;;;; store into code leaves; its blocks are dropped and unlinked before the
;;;; next run), RAM code (a linked block was made at the loop's pc).
;;;;
;;;; The IOP's R3000A is the machine's second CPU (mips.lisp, "A second CPU of the machine"), in a build whose
;;;; :rec-also names it: its part is the end of this file.

(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ps2-iop-p ()
    "does this build make blocks of the IOP's code?"
    (and (member 'isa.mips::r3000a (cdr (rec-mips-isas))) t)))

(defun rec-phys (pc)
  "the physical address of PC when a block may start there: aligned code in
   RAM through 00000000h or 80000000h (no mirror), a whole block's length
   (+rec-max-insns+ words) before its end, else #xFFFFFFFF"
  (declare (type u64 pc))
  (let ((p (logand pc #x7FFFFFFF)))
    (if (and (or (< pc #x2000000) (and (>= pc #x80000000) (< pc #x82000000)))
             (< p (- #x2000000 (* 4 +rec-max-insns+))) (= (logand pc 3) 0))
        p
        #xFFFFFFFF)))

(defun ee-fetch (addr)
  "the EE's instruction word at ADDR (a block's: RAM, REC-PHYS); its line marked"
  (declare (type u64 addr))
  (let ((p (logand addr #x1FFFFFC)))
    (sys.ps2::code-mark p)
    (bswap 32 (mem-read 32 p))))

;;; A load from RAM. The machine's map (src/sys/ps2/mem.lisp): an address of
;;; the segments 00000000h and 20000000h (bits 31, 30 and 28 clear) is RAM,
;;; mirrored every 32 MiB, at guest memory's host address + the address AND
;;; 1FFFFFFh (REC-X86-MEM's operand), its bytes in the guest's order, which
;;; is the host's (little-endian). The scratchpad, 16 KiB at 70000000h, is
;;; held in guest memory at that same address (mem.lisp, +SPR-FLAT+): a load
;;; there reads it natively too (the window step). The read is zero-extended,
;;; as the value's plans take it (:reg +LOADED-REG+).
(define-rec-ram-read-of ee :align (:window #x70000000 #x4000) (:clear #xD0000000) (:mask #x1FFFFFF))
;; A store is written natively where a load is read (mips.lisp, DEFINE-REC-RAM-WRITE): the EE's bus writes RAM
;; and the scratchpad as guest memory, nothing else but RAM's code lines (mem.lisp, EE-BUS-WRITE, CODE-WRITE).
;; No block runs from the scratchpad (REC-PHYS: RAM only), so a store there changes no code; a store to RAM
;; tests the line it writes (the code step: a line a block holds code of goes the interpreter's way, which drops
;; the blocks). Any other address is the interpreter's, inside the block.
(define-rec-lines-at :sys.ps2)
(define-rec-ram-write-of ee :align (:window #x70000000 #x4000) (:clear #xD0000000) (:mask #x1FFFFFF) (:code :sys.ps2))

;;; ---- the step entry ----------------------------------------------------------------------------------

(declaim (type u64 *rec-blk-retired*))
(defparameter *rec-blk-retired* 0 "mips-retired as the running run of blocks started")

(defmacro rec-vu0-waits-p (cpu)
  "is a VU0 program started by VCALLMS waiting for the next read of the bus (sys.ps2's MIPS-BUS-READ32)?"
  `(logbitp 0 (aref (isa.mips::mips-cop2c ,cpu) 29)))

;; the interpreter for one instruction, called from recompiled code: FORM, a
;; step of it at (mips-pc cpu) (pc, npc and nnpc made exact by the block),
;; the instructions retired before it counted, POS of them in the run
;; (header); true when the block must be left: an exception, the
;; instruction went elsewhere than the next one, it wrote translated code,
;; or it started a VU0 program
(defmacro ee-step-body (form)
  `(let ((pc (isa.mips::mips-pc cpu)))
     (declare (type u32 pc))
     (setf (isa.mips::mips-retired cpu) (wrap 64 (+ *rec-blk-retired* pos)))
     (setq *rec-calls-run* (+ *rec-calls-run* 1))
     ,form
     (or (/= (isa.mips::mips-exc cpu) 0) (/= (isa.mips::mips-pc cpu) (wrap 32 (+ pc 4)))
         ;; a store into translated code (the next instruction may be new)
         (/= sys.ps2::*code-ndirty* 0) (/= sys.ps2::*code-overflow* 0)
         (rec-vu0-waits-p cpu))))

;; the whole step, which fetches INSN again and decodes it: for a word no
;; instruction decodes, and for the reference (below)
(define-entry rec-step "rec_step" (cpu insn pos)
  (declare (type isa.mips::mips cpu) (type u32 insn pos) (ignore insn))
  (ee-step-body (isa.mips::r5900-step cpu)))

;; each instruction's own entry, its word decoded when the block was made
;; (mips.lisp, DEFINE-MIPS-REC-STEPS: no fetch, no decoding switch)
(define-mips-rec-steps :r5900 rec-step ee-step-body :address ee-step-address)

;; a block of R5900 code: uint32_t (*)(mips *cpu, uint8_t *mem, chain *c) ->
;; the instructions run (hosts.lisp). The blocks link (the header), and an
;; interpreted instruction's entry takes its place in the run. A Lisp runs
;; no machine code: the reference interprets the instructions the blocks
;; were made from, with their exit rules.
(defun rec-links-p () t)
(defun rec-link-ways () 2)
(defun rec-step-pos-p () t)
;; a jump through a register whose cells name other blocks goes on through the table (the table probe,
;; hosts.lisp): the run loop's key is the pc, its budget instructions, and a normal end leaves what a block's
;; start asks, so it would enter any block the table holds there. The IOP's keys are more than the pc: none
(defun rec-link-probe-p () (= *rec-cpu* 0))

(define-rec-reference-links isa.mips::mips (isa.mips::mips-pc cpu)
  (rec-step cpu (ee-fetch (isa.mips::mips-pc cpu)) n))

;;; ---- the PS2's run loop ------------------------------------------------------------------------

;; sys.ps2's CPU-STEPS: blocks one after another, and those they link to, while they fit in MAX, else one
;; step, until an exception -> the instructions run (block.lisp, DEFINE-REC-SLICE-STEPS)
(define-rec-slice-steps sys.ps2::cpu-steps isa.mips::mips :run isa.mips::r5900-run :step isa.mips::r5900-step :retired (isa.mips::mips-retired cpu))

;; the drop of the blocks of a written code line, from the machine's DEFINE-CODE-WATCH (block.lisp)
(define-rec-code-check :sys.ps2 isa.mips::mips)

(defun rec-may-run-p (cpu)
  "may a block run at the pc (header)?"
  (declare (type isa.mips::mips cpu))
  (and (= *rec-enabled* 1) (rec-boundary-clear-p isa.mips::mips cpu) (not (rec-vu0-waits-p cpu))
       (/= (rec-phys (isa.mips::mips-pc cpu)) #xFFFFFFFF)))

(defun rec-summary ()
  "the EE's recompiler's counts, after the run's summary"
  (rec-say-blocks) (rec-say-mips-code)
  (host-write-string "; ") (rec-say-chains)
  (host-write-string "), interpreter calls ") (host-write-udec *rec-calls-run*)
  (host-write-string ", stepped ") (host-write-udec (- sys.ps2::*ee-insns* (rec-ran)))
  (host-write-string " (a block too long for the slice's rest ") (host-write-udec *rec-fit-steps*)
  (host-write-string ")")
  (host-newline)
  nil)

;;; ---- the IOP's R3000A --------------------------------------------------------------------------
;;;
;;; The machine runs it between two slices of the EE (sys.ps2's IOP-RUN), a cycle an instruction. A recompiled run is the
;;; interpreter's, instruction for instruction:
;;;
;;;  - Code. A block runs from the IOP's RAM through KUSEG, KSEG0 or KSEG1, above the kernel's own part (its traps are
;;;    addresses there, which the run loop dispatches) and never within a block's length of the RAM's end (IOP-PHYS).
;;;    Its lines are marked in a code memory of their own (SYS.PS2.IOPRAM: mem.lisp), as every writer of guest memory
;;;    may write the IOP's modules (the loader, the SIF, the EE).
;;;  - Loads and stores. Those in the RAM's 2 MiB are native, a store after the test of its code line. The RAM's
;;;    mirrors, the scratchpad and the registers are the interpreter's, inside the block.
;;;  - Time. The IOP's clock is right before each instruction that the interpreter runs in a block (the clock as the
;;;    run started and the instructions the run ran before it), so a register reads what it would. A run is no longer than
;;;    the time to the next thing due (*ICNT-NEXT*: a counter, the SPU2, the USB), and the block leaves after an
;;;    instruction that moved it.
;;;  - Interrupts and exceptions. A block starts with none to take, no load in flight and no delay slot, and leaves after
;;;    an instruction that makes one pending.
;;;  - Links. An exit's cell is filled by a run of a block that comes next with no step between (REC-LINK-FORGET), so
;;;    never where the block's last instruction puts a load in flight: it does so each time, and the run loop steps after
;;;    it. An exit needs no test of its own for that.
;;;
;;; SR.IsC is not asked: the IOP's bus has no cache to isolate (iopcpu.lisp).

(defmacro define-ps2-iop-rec ()
  (when (ps2-iop-p)
    '(progn
       (defconstant +iop-key+ #x100000000 "the IOP's bit in a block's key (REC-KEY-CPU)")

       (defun iop-phys (pc)
         "the RAM address of the IOP's PC when a block may start there (above), else #xFFFFFFFF"
         (declare (type u32 pc))
         (let ((seg (logand pc #xE0000000)) (p (logand pc #x1FFFFFFF)))
           (declare (type u32 seg p))
           (if (and (or (= seg 0) (= seg #x80000000) (= seg #xA0000000))
                    (>= p sys.ps2::+iop-trap-end+) (< p (- sys.ps2::+iop-size+ (* 4 +rec-max-insns+)))
                    (= (logand pc 3) 0))
               p
               #xFFFFFFFF)))

       (defun iop-fetch (addr)
         "the IOP's instruction word at ADDR (a block's: RAM, IOP-PHYS); its line marked"
         (declare (type u64 addr))
         (let ((p (+ sys.ps2::+iop-flat+ (logand addr #x1FFFFC))))
           (declare (type u32 p))
           (sys.ps2.iopram::code-mark p)
           (bswap 32 (mem-read 32 p))))

       ;; the RAM is #x1C000000 into guest memory (sys.ps2's +IOP-FLAT+): the offset is the physical address and that
       (define-rec-ram-read-of iop :align (:range #x1FFFFFFF #xE4000000 #x1C200000))
       (define-rec-lines-at :sys.ps2.iopram :host host-rec-also-lines-at)
       (define-rec-ram-write-of iop :align (:range #x1FFFFFFF #xE4000000 #x1C200000) (:code :sys.ps2.iopram))

       (declaim (type u64 *iop-rec-clock* *iop-rec-next* *iop-rec-ran* *iop-rec-native* *iop-rec-entered*
                      *iop-rec-linked* *iop-rec-calls* *iop-rec-fit-steps* *iop-rec-steps*))
       (defparameter *iop-rec-clock* 0 "the IOP's clock as the running run of blocks started")
       (defparameter *iop-rec-next* 0 "and the next thing due then (*ICNT-NEXT*)")
       (defparameter *iop-rec-ran* 0 "instructions the IOP's blocks ran")
       (defparameter *iop-rec-native* 0 "of those, natively")
       (defparameter *iop-rec-entered* 0 "runs of blocks")
       (defparameter *iop-rec-linked* 0 "of those, gone on through a link")
       (defparameter *iop-rec-calls* 0 "interpreter calls the blocks made")
       (defparameter *iop-rec-steps* 0 "steps of the interpreter between them")
       (defparameter *iop-rec-fit-steps* 0 "of those, because a block did not fit in the time left")

       ;; the interpreter for one instruction, called from the IOP's code: as the EE's (above); true when the block
       ;; must be left (the header)
       (defmacro iop-step-body (form)
         `(let ((pc (isa.mips::mips-pc cpu)))
            (declare (type u32 pc))
            (setq sys.ps2::*iop-cycles* (wrap 64 (+ *iop-rec-clock* pos))
                  *iop-rec-calls* (+ *iop-rec-calls* 1))
            ,form
            (or (/= (isa.mips::mips-exc cpu) 0) (/= (isa.mips::mips-pc cpu) (wrap 32 (+ pc 4)))
                ;; a store into translated code (the next instruction may be new)
                (/= sys.ps2.iopram::*code-ndirty* 0) (/= sys.ps2.iopram::*code-overflow* 0)
                (/= sys.ps2::*icnt-next* *iop-rec-next*)
                (isa.mips::r3000a-interrupt-pending-p cpu))))

       (define-entry iop-step "iop_step" (cpu insn pos)
         (declare (type isa.mips::mips cpu) (type u32 insn pos) (ignore insn))
         (iop-step-body (isa.mips::r3000a-step cpu)))

       (define-mips-rec-steps :r3000a iop-step iop-step-body :prefix "IOP-STEP")

       (define-rec-reference-links isa.mips::mips (isa.mips::mips-pc cpu)
         (iop-step cpu (iop-fetch (isa.mips::mips-pc cpu)) n)
         nil k iop-reference-links (logior +iop-key+ (isa.mips::mips-pc cpu)))

       (define-rec-code-check :sys.ps2.iopram isa.mips::mips :prefix iop :at 0 :key #x100000000)

       (defun iop-may-run-p (cpu)
         "may a block of the IOP's run at its pc (the header)?"
         (declare (type isa.mips::mips cpu))
         (and (rec-boundary-clear-p isa.mips::mips cpu)
              ;; lfv is the step's copy of ldv: they differ only after a load to r0, which the next step evens
              (rec-load-boundary cpu)
              (/= (iop-phys (isa.mips::mips-pc cpu)) #xFFFFFFFF)
              (not (isa.mips::r3000a-interrupt-pending-p cpu))))

       (defun iop-run-blocks (cpu max)
         "the block at the IOP's pc and those it links to, at most MAX instructions -> how many ran; 0, none: it does
          not fit, or the instruction there is one no block holds"
         (declare (type isa.mips::mips cpu) (type u32 max))
         (iop-code-check)
         (let* ((pc (isa.mips::mips-pc cpu)) (key (logior +iop-key+ pc)) (slot (rec-lookup-key pc key))
                (len (aref *rec-len* slot)))
           (declare (type u32 pc slot len) (type u64 key))
           (setq *rec-cpu* 0)
           (rec-link-after pc slot len key)
           (cond ((= len 0) 0)
                 ((> len max) (setq *iop-rec-fit-steps* (+ *iop-rec-fit-steps* 1)) 0)
                 (t
                  (setq *iop-rec-clock* sys.ps2::*iop-cycles* *iop-rec-next* sys.ps2::*icnt-next*
                        *iop-rec-entered* (+ *iop-rec-entered* 1))
                  (let ((n (host-code-run-chain (aref *rec-entry* slot) cpu max)))
                    (declare (type u32 n))
                    (setq sys.ps2::*iop-cycles* *iop-rec-clock*
                          *iop-rec-ran* (+ *iop-rec-ran* n)
                          *iop-rec-native* (+ *iop-rec-native* (host-code-chain-native)))
                    (when (> n len) (setq *iop-rec-linked* (+ *iop-rec-linked* 1)))
                    (rec-link-pend (logior +iop-key+ (isa.mips::mips-pc cpu)))
                    (unless (= (isa.mips::mips-exc cpu) 0) (isa.mips::r3000a-take-exception cpu))
                    n)))))

       ;; sys.ps2's IOP-BLOCK-STEPS (iopcpu.lisp): blocks where one may run; where none may, the run loop steps
       (defun sys.ps2::iop-block-steps (cpu max)
         (declare (type isa.mips::mips cpu) (type u32 max))
         (let ((n (if (iop-may-run-p cpu) (iop-run-blocks cpu max) 0)))
           (declare (type u32 n))
           (when (= n 0)
             (setq *iop-rec-steps* (+ *iop-rec-steps* 1))
             (rec-link-forget))
           n))

       (defun iop-rec-options (enabled)
         "the IOP through blocks (ENABLED 1) or the interpreter"
         (declare (type u8 enabled))
         (setq sys.ps2::*iop-blocks* enabled)
         nil)

       (defun iop-rec-summary ()
         "the IOP's recompiler's counts, after the EE's"
         (when (/= (+ *iop-rec-ran* *iop-rec-steps*) 0)
           (host-write-string "rec: iop entered blocks ") (host-write-udec *iop-rec-entered*)
           (host-write-string " times (") (host-write-udec *iop-rec-linked*)
           (host-write-string " went on through links), ran ") (host-write-udec *iop-rec-ran*)
           (host-write-string " instructions (") (host-write-udec *iop-rec-native*)
           (host-write-string " native), interpreter calls ") (host-write-udec *iop-rec-calls*)
           (host-write-string ", stepped ") (host-write-udec *iop-rec-steps*)
           (host-write-string " (a block too long for the time left ") (host-write-udec *iop-rec-fit-steps*)
           (host-write-string ")")
           (rec-say-mips-code :cpu 1 :dropped *iop-dropped*)
           (host-newline))
         nil))))

(define-ps2-iop-rec)

;; the hooks of the translator, each the CPU's whose block is being written (mips.lisp, DEFINE-REC-BY-CPU)
(define-rec-by-cpu rec-fetch (ee-fetch iop-fetch) (addr) (declare (type u64 addr)))
(define-rec-by-cpu rec-step-address (ee-step-address iop-step-address) (insn) (declare (type u32 insn)))
(define-rec-by-cpu rec-mem-read (ee-mem-read iop-mem-read) (n high) (declare (type u32 n high)))
(define-rec-by-cpu rec-mem-write (ee-mem-write iop-mem-write) (n high) (declare (type u32 n high)))
(define-rec-by-cpu rec-ram-writes-p (ee-ram-writes-p iop-ram-writes-p) ())
(define-rec-by-cpu rec-ram-write-temps (ee-ram-write-temps iop-ram-write-temps) ())

(defmacro rec-reference-run-chain ()
  (if (ps2-iop-p)
      '(if (= sys.ps2::*iop-bus* 1) (iop-reference-links entry cpu left) (rec-reference-links entry cpu left))
      '(rec-reference-links entry cpu left)))

(defhost host-code-run-chain ((entry u32) (cpu isa.mips::mips) (left u32)) u32
  (rec-reference-run-chain))
