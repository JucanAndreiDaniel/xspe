;;;; kernel.lisp - the HLE BIOS's kernel: its memory, the call traps, threads, events, the exception handler.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PS1 BIOS's kernel as the games see it, from [PSXSPX] "Kernel
;;;; (BIOS)" ("BIOS Function Summary", "BIOS Memory Map", "BIOS Event
;;;; Functions", "BIOS Thread Functions", "BIOS Interrupt/Exception
;;;; Handling") and [XPS1EMU]'s hle.c (which follows psx-spx and
;;;; psxhlebios); its behaviour, not its code. Games call the BIOS through
;;;; three tables, "A(nn)" by jumping to A0h with the function number in
;;;; t1, B(nn) to B0h, C(nn) to C0h, and enter it on exceptions at 80h.
;;;; Those vectors hold small jumps (lui/ori/jr, as the real kernel's) into
;;;; the trap range BFC10000h-BFC1FFFFh of the ROM's addresses, which the
;;;; machine's run loop hands to PS1-HLE-TRAP (src/sys/ps1/sched.lisp):
;;;;
;;;;   BFC10080h  the exception handler        BFC100A0h/B0h/C0h  the dispatchers:
;;;;   BFC10100h  return from an Exec'd program   they jump to the entry of
;;;;   BFC10104h  the boot program ended         the table in RAM (games
;;;;   BFC12000h + 4n  A(n)  BFC13000h + 4n  B(n)  patch them)
;;;;   BFC14000h + 4n  C(n)  BFC1FFF0h  a guest function called by the HLE returned
;;;;
;;;; Kernel memory (RAM 0000h-FFFFh, "BIOS Memory Map"): 00h-FFh the vectors,
;;;; 100h the table of tables (handlers, process, threads, events), 200h
;;;; the A table, 674h the C table, 874h the B table, 1000h-5FEFh the
;;;; kernel stack for interrupt handlers, 6000h the four ExCB priority
;;;; chains, 6040h the PCB (the current TCB), 7000h-7EFFh kernel memory,
;;;; 7F00h a copy of the exception entry (C(06h) points there: games patch
;;;; it), 7F80h the boot executable's header, E000h the TCBs then the
;;;; EvCBs. A TCB is C0h bytes: its status, the 32 registers at 8h, EPC
;;;; 88h, HI LO SR Cause; an EvCB 1Ch: class, status, spec, mode, func.
;;;;
;;;; Interrupts: the handler saves the current thread's registers, delivers
;;;; the vblank and timer events (acknowledging the IRQs unless told not
;;;; to, C(0Ah) ChangeClearRCnt), updates the pad buffers (B(12h) InitPAD),
;;;; calls the four priority chains' handlers (C(02h) SysEnqIntRP: elements
;;;; next, func2, func1) as guest functions, and returns to the thread
;;;; (or to SetCustomExitFromException's jmp_buf). Syscalls: 1
;;;; EnterCriticalSection, 2 ExitCriticalSection, 3 ChangeThreadSubFunction.

(in-package :sys.ps1.bios)

;;; ---- the layout -----------------------------------------------------------------------------

(defconstant k-handlers #x0100)
(defconstant k-process #x0108)
(defconstant k-threads #x0110)
(defconstant k-events #x0120)
(defconstant k-table-a0 #x0200)
(defconstant k-table-c0 #x0674)
(defconstant k-table-b0 #x0874)
(defconstant k-stack-top #x80005FF0)
(defconstant k-excb #x6000)
(defconstant k-pcb #x6040)
(defconstant k-kheap #x7000)
(defconstant k-kheap-end #x7F00)
(defconstant k-pseudo-exc #x7F00)
(defconstant k-exehdr #x7F80)
(defconstant k-tcb #xE000)
(defconstant k-end #x10000)
(defconstant sizeof-tcb #xC0)
(defconstant sizeof-evcb #x1C)
(defconstant tcb-free #x1000)
(defconstant tcb-used #x4000)

(defconstant trap-exc #xBFC10080)
(defconstant trap-a0 #xBFC100A0)
(defconstant trap-b0 #xBFC100B0)
(defconstant trap-c0 #xBFC100C0)
(defconstant trap-execret #xBFC10100)
(defconstant trap-exit #xBFC10104)
(defconstant trap-a-base #xBFC12000)
(defconstant trap-b-base #xBFC13000)
(defconstant trap-c-base #xBFC14000)

(defconstant evst-free 0)
(defconstant evst-disabled #x1000)
(defconstant evst-enabled #x2000)
(defconstant evst-ready #x4000)
(defconstant evmd-callback #x1000)
(defconstant evmd-ready #x2000)
(defconstant evclass-hwcard #xF0000011)
(defconstant evclass-exc #xF0000010)
(defconstant evclass-rcnt #xF2000000)
(defconstant evclass-swcard #xF4000001)
(defconstant evspec-int 2)
(defconstant evspec-ioe 4)
(defconstant evspec-timeout #x100)
(defconstant evspec-syscall #x4000)

(defconstant r-v0 2) (defconstant r-a0 4) (defconstant r-a1 5) (defconstant r-a2 6) (defconstant r-a3 7)
(defconstant r-t1 9) (defconstant r-s0 16) (defconstant r-k0 26) (defconstant r-gp 28)
(defconstant r-sp 29) (defconstant r-fp 30) (defconstant r-ra 31)

;;; ---- the kernel's state ---------------------------------------------------------------------

(declaim (type u32 *tcb-count* *evcb-count* *evcb-base* *custom-exit* *clear-pad* *pad-started*
               *pad-buf1* *pad-buf2* *pad-buf-old* *heap-start* *heap-end* *kheap-ptr* *exec-hdr*
               *rand-seed* *conf-tcb* *conf-ev* *conf-sp* *async-n* *strtok-save*)
         (type (simple-array (unsigned-byte 32) (4)) *autoack*)
         (type (simple-array (unsigned-byte 32) (32)) *async*)
         (type u8 *bios-log*) (type u64 *bios-unknown* *bios-calls*))
(defparameter *tcb-count* 4)
(defparameter *evcb-count* 16)
(defparameter *evcb-base* 0)
(defparameter *custom-exit* 0)         ; SetCustomExitFromException's jmp_buf, 0 none
(defparameter *autoack* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 1))
(defparameter *clear-pad* 1)
(defparameter *pad-started* 0)
(defparameter *pad-buf1* 0)
(defparameter *pad-buf2* 0)
(defparameter *pad-buf-old* 0)
(defparameter *heap-start* 0)
(defparameter *heap-end* 0)
(defparameter *kheap-ptr* k-kheap)
(defparameter *exec-hdr* 0)
(defparameter *rand-seed* #x24040001)
(defparameter *conf-tcb* 4)
(defparameter *conf-ev* 16)
(defparameter *conf-sp* #x801FFFF0)
(defparameter *async* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *async-n* 0)             ; events raised by synchronous work, delivered at the next interrupt
(defparameter *strtok-save* 0)
(defparameter *bios-log* 1)            ; 0 quiet, 1 boot, 2 every call not done
(defparameter *bios-unknown* 0)        ; calls of functions the HLE does not have
(defparameter *bios-calls* 0)

;;; ---- guest memory and registers ---------------------------------------------------------------

(defmacro rd32 (a) `(ram-read32 (logand ,a #x1FFFFC)))
(defmacro rd16 (a) `(ram-read16 (logand ,a #x1FFFFE)))
(defmacro rd8 (a) `(ram-read8 (logand ,a #x1FFFFF)))
(defmacro wr32 (a v) `(ram-write32 (logand ,a #x1FFFFC) (wrap 32 ,v)))
(defmacro wr8 (a v) `(ram-write8 (logand ,a #x1FFFFF) (wrap 8 ,v)))

(defmacro reg (n) `(wrap 32 (aref (mips-gpr *cpu*) ,n)))
(defmacro set-reg (n v) `(setf (aref (mips-gpr *cpu*) ,n) (wrap 32 ,v)))
(defmacro cop0r (n) `(aref (mips-cop0 *cpu*) ,n))

(defun set-pc (pc)
  (declare (type u32 pc))
  (mips-reset *cpu* pc)
  nil)

(defun ret (v)
  "return V to the caller: v0, pc from ra"
  (declare (type u32 v))
  (set-reg r-v0 v)
  (set-pc (reg r-ra)))

(defun ret-void () (set-pc (reg r-ra)))

(defun arg (n)
  "argument N of a guest call (o32: a0-a3, then the stack)"
  (declare (type u32 n))
  (if (< n 4) (reg (+ r-a0 n)) (rd32 (+ (reg r-sp) (* n 4)))))

(defun flush-load-delay ()
  "a load still in flight lands (the HLE runs between instructions)"
  (let ((r (mips-ldr *cpu*)))
    (unless (= r 0)
      (setf (aref (mips-gpr *cpu*) r) (mips-ldv *cpu*)))
    (setf (mips-ldr *cpu*) 0))
  nil)

(defun set-call (func a0 a1)
  "the CPU calls the guest function FUNC with A0 A1; it returns to +HLE-TRAP-RET+,
   where the continuation on top of the stack goes on (below)"
  (declare (type u32 func a0 a1))
  (set-reg r-a0 a0) (set-reg r-a1 a1)
  (set-reg r-ra +hle-trap-ret+)
  (set-pc func)
  nil)

;;; ---- threads ---------------------------------------------------------------------------------

(defun cur-tcb () (logand (rd32 (rd32 k-process)) #x1FFFFF))

(defun save-context (tcb epc)
  (declare (type u32 tcb epc))
  (dotimes (i 32) (wr32 (+ tcb 8 (* 4 i)) (reg i)))
  (wr32 (+ tcb #x88) epc)
  (wr32 (+ tcb #x8C) (mips-hi *cpu*))
  (wr32 (+ tcb #x90) (mips-lo *cpu*))
  (wr32 (+ tcb #x94) (cop0r 12))
  (wr32 (+ tcb #x98) (cop0r 13))
  nil)

(defun sr-rfe (sr) (declare (type u32 sr)) (logior (logand sr #xFFFFFFF0) (logand (ash sr -2) 15)))
(defun sr-push (sr) (declare (type u32 sr)) (logior (logand sr #xFFFFFFC0) (logand (ash sr 2) #x3F)))

(defun restore-context (tcb)
  "resume the thread at TCB as rfe would: its registers, SR's mode stack popped, its EPC"
  (declare (type u32 tcb))
  (loop for i from 1 below 32 do (set-reg i (rd32 (+ tcb 8 (* 4 i)))))
  (setf (mips-hi *cpu*) (rd32 (+ tcb #x8C)) (mips-lo *cpu*) (rd32 (+ tcb #x90)))
  (setf (cop0r 12) (sr-rfe (rd32 (+ tcb #x94))))
  (irq-update)
  (set-pc (rd32 (+ tcb #x88)))
  ;; the real kernel returns through jr k0
  (set-reg r-k0 (mips-pc *cpu*))
  nil)

(defun return-from-exception () (restore-context (cur-tcb)))

;;; ---- events ----------------------------------------------------------------------------------

(defun evcb (slot) (declare (type u32 slot)) (+ *evcb-base* (* slot sizeof-evcb)))

(defun ev-slot (handle)
  "the EvCB of HANDLE, or -1"
  (declare (type u32 handle))
  (let ((s (logand handle #xFFFF))) (if (< s *evcb-count*) s -1)))

(defun ev-scan (cls spec from)
  "the enabled events of CLS and SPEC from EvCB FROM on: those without a
   callback become ready; -> the first with a callback (its slot), or -1"
  (declare (type u32 cls spec from))
  (loop for i from from below *evcb-count* do
    (let ((e (evcb i)))
      (when (and (= (rd32 (+ e 4)) evst-enabled) (= (rd32 e) cls) (= (rd32 (+ e 8)) spec))
        (if (= (rd32 (+ e 12)) evmd-callback)
            (return-from ev-scan i)
            (wr32 (+ e 4) evst-ready)))))
  -1)

(defun post-event (cls spec)
  "an event raised by synchronous work: delivered at the next interrupt"
  (declare (type u32 cls spec))
  (when (< *async-n* 16)
    (setf (aref *async* (* 2 *async-n*)) cls (aref *async* (+ 1 (* 2 *async-n*))) spec)
    (setq *async-n* (+ *async-n* 1)))
  nil)

;;; ---- continuations ------------------------------------------------------------------------------
;;;
;;; The BIOS calls guest functions (interrupt handlers, event callbacks,
;;; qsort's comparison) the way the real one does: it sets the CPU up to
;;; call one (SET-CALL) and the machine runs it; its return lands at
;;; +HLE-TRAP-RET+, which resumes the BIOS function from the frame on top
;;; of a small stack (*FRAMES*: a kind and seven words each). Calls nest
;;; (a handler may call DeliverEvent, whose callbacks run on top of it);
;;; the host never recurses into the machine.

(defconstant fr-irq 1)
(defconstant fr-deliver 2)
(defconstant fr-qsort 3)
(defconstant fr-max 16)

(declaim (type (simple-array (unsigned-byte 32) (128)) *conts*) (type u32 *nframes*))
(defparameter *conts* (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *nframes* 0)

(defmacro fr (k) `(aref *conts* (+ (* 8 (- *nframes* 1)) ,k)))

(defun fr-push (kind)
  "a new frame of KIND on top -> 0, or 1 when the stack is full"
  (declare (type u32 kind))
  (if (>= *nframes* fr-max)
      (progn (say 1 "bios: guest calls nest too deep") 1)
      (progn
        (setq *nframes* (+ *nframes* 1))
        (dotimes (k 8) (setf (fr k) 0))
        (setf (fr 0) kind)
        0)))

(defun fr-pop () (setq *nframes* (- *nframes* 1)) nil)

;; DeliverEvent: frame 1 class, 2 spec, 3 the next EvCB, 4 the caller's ra, 5 its sp
(defun deliver-resume ()
  "the next callback of a DeliverEvent, or its return"
  (let ((i (ev-scan (fr 1) (fr 2) (fr 3))))
    (if (< i 0)
        (let ((ra (fr 4)) (sp (fr 5)))
          (fr-pop)
          (set-reg r-sp sp) (set-reg r-v0 0) (set-pc ra))
        (progn
          (setf (fr 3) (+ i 1))
          (set-call (rd32 (+ (evcb i) 16)) 0 0))))
  0)

(defun deliver-event (cls spec ra)
  "DeliverEvent: the events of CLS and SPEC become ready, or their
   callbacks are called; then the CPU returns to RA"
  (declare (type u32 cls spec ra))
  (if (/= (fr-push fr-deliver) 0)
      (set-pc ra)
      (progn
        (setf (fr 1) cls (fr 2) spec (fr 3) 0 (fr 4) ra (fr 5) (reg r-sp))
        (set-reg r-sp (- (reg r-sp) #x20))
        (deliver-resume))))
;;; ---- pads ------------------------------------------------------------------------------------

(defun pad-switches (port)
  "pad PORT's switch halfword (active low), #xFFFF when absent -> + #x10000 when connected"
  (declare (type u32 port))
  (let ((s (host-pad-state port)))
    (if (logbitp 32 s)
        (logior #x10000 (logand (lognot s) #xFFFF))
        #xFFFF)))

(defun pad-poll-buf (port buf)
  (declare (type u32 port buf))
  (let ((sw (pad-switches port)))
    (if (logbitp 16 sw)
        (progn (wr8 buf 0) (wr8 (+ buf 1) #x41) (wr8 (+ buf 2) (logand sw #xFF)) (wr8 (+ buf 3) (ash (logand sw #xFF00) -8)))
        (progn (wr8 buf #xFF) (wr8 (+ buf 1) #xFF))))
  nil)

(defun pad-vblank ()
  (when (= *pad-started* 1)
    (unless (= *pad-buf-old* 0)
      (let ((p0 (logand (pad-switches 0) #xFFFF)) (p1 (logand (pad-switches 1) #xFFFF)))
        (wr32 *pad-buf-old* (logior (ash (logand p0 #xFF) 8) (ash p0 -8)
                                    (ash (logand p1 #xFF) 24) (ash (ash p1 -8) 16)))))
    (unless (= *pad-buf1* 0) (pad-poll-buf 0 *pad-buf1*))
    (unless (= *pad-buf2* 0) (pad-poll-buf 1 *pad-buf2*)))
  nil)

;;; ---- the exception handler ---------------------------------------------------------------------

(defun irq-ack (mask)
  (declare (type u32 mask))
  (io-write32 #x1F801070 (logand (lognot mask) #xFFFFFFFF)))

;; the interrupt: frame 1 the phase, 2 the async event (phase 0) or the
;; priority (phase 5), 3 the next EvCB or the chain element, 4 pending
;; IRQs, 5 func2 of the element whose func1 runs, 6 1 once the chain's head is read
(defun irq-events-done (bit)
  "the events of an IRQ delivered: acknowledged unless ChangeClearRCnt said not"
  (declare (type u32 bit))
  (let ((p (fr 4)))
    (case bit
      (0 (when (or (/= (aref *autoack* 3) 0) (and (= *pad-started* 1) (/= *clear-pad* 0)))
           (irq-ack 1)))
      (t (unless (= (aref *autoack* (- bit 4)) 0) (irq-ack (ash 1 bit)))))
    p)
  nil)

(defun irq-resume ()
  "go on with the interrupt: events, then the four priority chains, then back to the thread"
  (loop
    (let ((phase (fr 1)) (pending (fr 4)))
      (case phase
        ;; events raised by synchronous work (post-event)
        (0 (if (>= (fr 2) *async-n*)
               (setf (fr 1) 1 (fr 2) 0 (fr 3) 0 *async-n* 0)
               (let* ((k (fr 2)) (i (ev-scan (aref *async* (* 2 k)) (aref *async* (+ 1 (* 2 k))) (fr 3))))
                 (if (< i 0)
                     (setf (fr 2) (+ k 1) (fr 3) 0)
                     (progn (setf (fr 3) (+ i 1)) (set-call (rd32 (+ (evcb i) 16)) 0 0) (return))))))
        ;; vblank (IRQ0): the pads, root counter 3's events; timers 0-2 (IRQ4-6)
        ((1 2 3 4)
         (let* ((bit (if (= phase 1) 0 (+ phase 2)))
                (cls (+ evclass-rcnt (if (= phase 1) 3 (- phase 2)))))
           (if (not (logbitp bit pending))
               (setf (fr 1) (+ phase 1) (fr 3) 0)
               (progn
                 (when (and (= phase 1) (= (fr 3) 0)) (pad-vblank))
                 (let ((i (ev-scan cls evspec-int (fr 3))))
                   (if (< i 0)
                       (progn (irq-events-done bit) (setf (fr 1) (+ phase 1) (fr 3) 0))
                       (progn (setf (fr 3) (+ i 1)) (set-call (rd32 (+ (evcb i) 16)) 0 0) (return))))))))
        ;; the chains: an element is next, func2, func1 (6 says the chain's head was read)
        (5 (let ((prio (fr 2)) (elem (fr 3)))
             (cond ((>= prio 4) (setf (fr 1) 7))
                   ((= (fr 6) 0) (setf (fr 3) (rd32 (+ k-excb (* prio 8))) (fr 6) 1))
                   ((= elem 0) (setf (fr 2) (+ prio 1) (fr 6) 0))
                   (t
                    (let ((func1 (rd32 (+ elem 8))))
                      (setf (fr 3) (rd32 elem) (fr 5) (rd32 (+ elem 4)))
                      (unless (= func1 0)
                        (setf (fr 1) 6)
                        (set-call func1 0 0)
                        (return)))))))
        ;; func1 returned: its result goes to func2 when both are there
        (6 (let ((r (reg r-v0)) (func2 (fr 5)))
             (setf (fr 1) 5)
             (when (and (/= r 0) (/= func2 0))
               (set-call func2 r 0)
               (return))))
        (t
         (fr-pop)
         (if (/= *custom-exit* 0)
             (let ((jb *custom-exit*))
               (set-reg r-ra (rd32 jb)) (set-reg r-sp (rd32 (+ jb 4))) (set-reg r-fp (rd32 (+ jb 8)))
               (dotimes (i 8) (set-reg (+ r-s0 i) (rd32 (+ jb 12 (* 4 i)))))
               (set-reg r-gp (rd32 (+ jb #x2C)))
               (set-reg r-v0 1)
               ;; still in the exception (interrupts off): the hook's code
               ;; ends it with ReturnFromException, B(17h)
               (set-pc (reg r-ra)))
             (return-from-exception))
         (return)))))
  0)

(defun handle-interrupt ()
  (if (/= (fr-push fr-irq) 0)
      (return-from-exception)
      (progn
        (setf (fr 1) 0 (fr 2) 0 (fr 3) 0 (fr 4) (logand (io-read32 #x1F801070) (io-read32 #x1F801074)))
        (irq-resume)))
  nil)

(defun handle-syscall (tcb)
  (declare (type u32 tcb))
  (let ((sr (rd32 (+ tcb #x94))))
    (wr32 (+ tcb #x88) (+ (rd32 (+ tcb #x88)) 4))
    (case (rd32 (+ tcb 8 (* 4 r-a0)))
      (0 nil)
      (1 (wr32 (+ tcb 8 (* 4 r-v0)) (if (= (logand sr #x404) #x404) 1 0))     ; EnterCriticalSection
         (wr32 (+ tcb #x94) (logand sr (lognot #x404))))
      (2 (wr32 (+ tcb #x94) (logior sr #x404)))                                ; ExitCriticalSection
      (3 (wr32 (+ tcb 8 (* 4 r-v0)) 1)                                         ; ChangeThreadSubFunction
         (wr32 (logand (rd32 k-process) #x1FFFFF) (rd32 (+ tcb 8 (* 4 r-a1)))))
      (t (post-event evclass-exc evspec-syscall)))
    (return-from-exception)))

(defun hle-exception ()
  (let* ((cause (cop0r 13)) (epc (cop0r 14)) (code (logand (ash cause -2) 31)) (tcb (cur-tcb)))
    ;; a GTE command interrupted by an IRQ has executed already: skip it on
    ;; return, as the real kernel does ([PSXSPX] "Interrupts vs GTE Commands")
    (when (and (= code 0) (not (logbitp 31 cause)))
      (let ((op (rd32 epc)))
        (when (and (= (ash op -26) #x12) (logbitp 25 op))
          (setq epc (+ epc 4)))))
    (save-context tcb epc)
    (case code
      (0 (set-reg r-sp (- k-stack-top #x20)) (handle-interrupt))
      (8 (handle-syscall tcb))
      (9 (wr32 (+ tcb #x88) (+ epc 4)) (return-from-exception))
      (t (say 1 "bios: exception " (dec code) " at " (hex epc 8) " badvaddr " (hex (cop0r 8) 8))
         (wr32 (+ tcb #x88) (+ epc 4))
         (return-from-exception))))
  nil)

;;; ---- dispatch -----------------------------------------------------------------------------------

(declaim (notinline call-a call-b call-c))
(defun call-a (n) (declare (type u32 n) (ignore n)) (ret 0) 0)
(defun call-b (n) (declare (type u32 n) (ignore n)) (ret 0) 0)
(defun call-c (n) (declare (type u32 n) (ignore n)) (ret 0) 0)

(defun dispatch-table (table count)
  (declare (type u32 table count))
  (let ((n (logand (reg r-t1) #xFF)))
    (if (>= n count)
        (ret 0)
        (let ((entry (rd32 (+ table (* n 4)))))
          (if (= entry 0) (ret 0) (set-pc entry)))))
  0)

(defun exec-return ()
  "an Exec'd program returned: the caller's registers back, 1 returned"
  (let ((hdr *exec-hdr*))
    (set-reg r-ra (rd32 (+ hdr #x34))) (set-reg r-sp (rd32 (+ hdr #x28))) (set-reg r-fp (rd32 (+ hdr #x2C)))
    (set-reg r-gp (rd32 (+ hdr #x30))) (set-reg r-s0 (rd32 (+ hdr #x38)))
    (ret 1))
  0)

(declaim (notinline qsort-resume))
(defun qsort-resume () 0)               ; calls.lisp

(defun hle-resume ()
  "a guest function the BIOS called returned: the frame on top goes on"
  (if (= *nframes* 0)
      (progn (say 1 "bios: a return with no call") (ret 0) 0)
      (case (fr 0)
        (1 (irq-resume))
        (2 (deliver-resume))
        (t (qsort-resume)))))

(defun ps1-hle-trap ()
  (let ((pc (mips-pc *cpu*)))
    (flush-load-delay)
    (setq *bios-calls* (+ *bios-calls* 1))
    (when (and (>= *bios-log* 3) (>= pc trap-a-base) (< pc (+ trap-c-base #x80)))
      (say 3 "bios: call " (hex pc 8) " a0 " (hex (reg r-a0) 8) " a1 " (hex (reg r-a1) 8) " ra " (hex (reg r-ra) 8)))
    (the u8
     (cond ((and (>= pc trap-a-base) (< pc (+ trap-a-base #x300))) (call-a (ash (- pc trap-a-base) -2)))
          ((and (>= pc trap-b-base) (< pc (+ trap-b-base #x180))) (call-b (ash (- pc trap-b-base) -2)))
          ((and (>= pc trap-c-base) (< pc (+ trap-c-base #x80))) (call-c (ash (- pc trap-c-base) -2)))
          ((= pc trap-exc) (hle-exception) 0)
          ((= pc trap-a0) (dispatch-table k-table-a0 #xC0))
          ((= pc trap-b0) (dispatch-table k-table-b0 #x60))
          ((= pc trap-c0) (dispatch-table k-table-c0 #x20))
          ((= pc trap-execret) (exec-return))
          ((= pc trap-exit) 2)
          ((= pc +hle-trap-ret+) (hle-resume))
          (t (say 1 "bios: a jump to " (hex pc 8) " (ra " (hex (reg r-ra) 8) ")")
             (ret 0)
             0)))))
