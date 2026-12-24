;;;; trap.lisp - the IOP kernel's traps, guest calls and exception handler (HLE).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; On the IOP's R3000A and its memory map (src/sys/ps2/iopcpu.lisp).
;;;;
;;;; The kernel is HLE, called through traps, as the PS1's HLE BIOS
;;;; (src/os/ps1/bios/kernel.lisp): a pc in #x00001000-#x00008FFF, the
;;;; kernel's own RAM below the modules, is a call into it, one word per
;;;; trap (IOP-TRAP):
;;;;
;;;;   #x1000  the exception handler: the vector #x80000080 jumps there
;;;;   #x1004  a guest function the kernel called returned (IOP-CALL-GUEST)
;;;;   #x1008  a thread's function returned: it exits (iopthr.lisp)
;;;;   #x100C  a module's entry returned (iopk.lisp)
;;;;   #x1010  an RPC server's func returned in sceSifRpcLoop, #x1014 in
;;;;           sceSifExecRequest (iopsif.lisp)
;;;;   #x1018  cdvdman's interrupt handler of the CDVD line (iopk2.lisp)
;;;;   #x101C  timrman's interrupt handler of a counter (iopk2.lisp)
;;;;   #x1020  intrman's handler of the DMA line, which calls the channels'
;;;;           handlers (iopk.lisp)
;;;;   #x1024  sifman's handler of SIF0's channel, #x1028 sifcmd's of SIF1's
;;;;           (iopsif.lisp)
;;;;   #x102C  vblank's handler of the VBLANK start line, #x1030 of its end
;;;;           (iopk2.lisp)
;;;;   #x1040  on: the kernel's library functions, a slot each: 16 + 128
;;;;           (library - 1) + function (iopk.lisp)
;;;;
;;;; A trap runs its function in Lisp, with a load in flight landed first, and
;;;; goes on where the function says: a library function returns to ra with
;;;; its result in v0. Exceptions: an interrupt acknowledges each pending
;;;; line in I_STAT and calls its handler (*IOP-INTR-FUNC*, what intrman's
;;;; RegisterIntrHandler sets) as a guest function, its argument in a0, on the
;;;; kernel's interrupt stack, as Play!'s IopBios.cpp does (a line with no
;;;; handler is counted, said once); then the interrupted code goes on with
;;;; its registers as they were, unless a handler readied a thread of a
;;;; higher priority, which then runs (iopthr.lisp). A syscall returns after
;;;; itself with its code noted (no IOP library calls the kernel that way
;;;; here).

(in-package :sys.ps2)

;;; ---- traps and guest calls ---------------------------------------------------------------------

(defun iop-set-gpr (r v)
  (declare (type (unsigned-byte 8) r) (type (unsigned-byte 32) v))
  (unless (= r 0) (setf (aref (mips-gpr *iop*) r) v))
  nil)

(defun iop-land-load ()
  "a load in flight lands, as the next instruction would see it"
  (let ((r (mips-ldr *iop*)))
    (unless (= r 0)
      (setf (aref (mips-gpr *iop*) r) (mips-ldv *iop*) (mips-ldr *iop*) 0)))
  nil)

(defun iop-return (v)
  "a kernel function returns V to its caller: v0, then the pc at ra"
  (declare (type (unsigned-byte 32) v))
  (iop-set-gpr 2 v)
  (mips-reset *iop* (iop-gpr 31))
  nil)

;; the guest functions the kernel is calling, innermost last: what to do when each returns (IOP-GUEST-RETURNED)
(defconstant +iop-cont-intr+ 1)          ; an interrupt handler: the next line's, or back to the interrupted code
(defconstant +iop-cont-test+ 2)          ; a call of a test or of IOP-CALL: the IOP stops (*IOP-HALT*)
(defconstant +iop-cont-timer+ 4)         ; a hard timer's handler, called by timrman's (iopk2.lisp)
(defconstant +iop-cont-cdcb+ 5)          ; the CD callback, called by cdvdman's handler (iopk2.lisp)
(defconstant +iop-cont-alarm+ 6)         ; an alarm's handler, called by the kernel's timer (iopthr.lisp)
(defconstant +iop-cont-dmach+ 7)         ; a DMA channel's handler, called by intrman's of the DMA line (iopk.lisp)
(defconstant +iop-cont-sifcmd+ 8)        ; a module's SIF command handler, called by sifcmd's (iopsif.lisp)
(defconstant +iop-cont-sifdma+ 9)        ; sceSifSetDmaIntr's function, called by sifman's (iopsif.lisp)
;; 10: a module's VBLANK handler, called by vblank's of a VBLANK line (iopk2.lisp's +IOP-CONT-VBLANK+)
;; 11: a call's end_function, called by sifcmd's handler at the EE's RPC_END (iopsif.lisp's +IOP-CONT-RPCEND+)
(declaim (type (simple-array (unsigned-byte 8) (8)) *iop-cont*)
         (type (unsigned-byte 8) *iop-cont-depth* *iop-halt* *iop-idle* *iop-intr-idle*)
         (type (unsigned-byte 32) *iop-result*))
(defparameter *iop-cont* (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *iop-cont-depth* 0)
(defparameter *iop-halt* 0)              ; 1: the IOP stops (a test's call returned, or a fault): IOP-RUN returns
(defparameter *iop-idle* 1)              ; 1: no thread runs and no handler: the CPU waits for an interrupt
(defparameter *iop-intr-idle* 0)         ; 1: the interrupt being served came while the IOP idled
(defparameter *iop-result* 0)            ; what the last call of IOP-CALL returned

(defun iop-call-guest (addr a0 a1 sp kind)
  "the kernel calls the guest function at ADDR (a0, a1, its stack at SP; 0: the current one), returning to the
   return trap, where KIND says what follows"
  (declare (type (unsigned-byte 32) addr a0 a1 sp) (type (unsigned-byte 8) kind))
  (when (>= *iop-cont-depth* 8)
    (say 0 "iop: the kernel's guest calls nest deeper than 8: the call of " (hex addr 8) " is not made")
    (return-from iop-call-guest nil))
  (setf (aref *iop-cont* *iop-cont-depth*) kind)
  (setq *iop-cont-depth* (+ *iop-cont-depth* 1) *iop-idle* 0)
  (iop-set-gpr 4 a0) (iop-set-gpr 5 a1) (iop-set-gpr 31 +iop-trap-return+)
  (unless (= sp 0) (iop-set-gpr 29 sp))
  (mips-reset *iop* addr)
  nil)

;;; ---- exceptions --------------------------------------------------------------------------------

;; what an exception interrupted: the registers, hi and lo, EPC and SR as the exception left them
(declaim (type (simple-array (unsigned-byte 32) (36)) *iop-exc-ctx*)
         (type (simple-array (unsigned-byte 32) (48)) *iop-intr-func* *iop-intr-arg*)
         (type (unsigned-byte 32) *iop-intr-lines*))
(defparameter *iop-exc-ctx* (make-array 36 :element-type '(unsigned-byte 32) :initial-element 0))
;; by intrman's interrupt code: the lines 0-31, then the DMA channels' #x20-#x2D (IOP-DMA-IRQ)
(defparameter *iop-intr-func* (make-array 48 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-intr-arg* (make-array 48 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *iop-intr-lines* 0)        ; the lines still to serve in this interrupt
(declaim (type (unsigned-byte 32) *iop-intr-line*))
(defparameter *iop-intr-line* 0)         ; the line whose handler runs
(declaim (type (unsigned-byte 32) *iop-intr-nohandler* *iop-intr-said*))
(defparameter *iop-intr-nohandler* 0)    ; interrupts of a line with no handler
(defparameter *iop-intr-said* 0)         ; the lines with no handler already said (a bit each)

(defun iop-exc-save ()
  (dotimes (r 32) (setf (aref *iop-exc-ctx* r) (iop-gpr r)))
  (setf (aref *iop-exc-ctx* 32) (ldb (byte 32 0) (mips-hi *iop*))
        (aref *iop-exc-ctx* 33) (ldb (byte 32 0) (mips-lo *iop*))
        (aref *iop-exc-ctx* 34) (aref (mips-cop0 *iop*) 14)
        (aref *iop-exc-ctx* 35) (aref (mips-cop0 *iop*) 12))
  nil)

(defun iop-exc-return (pc)
  "back from an exception to PC: the saved registers, and SR's mode stack popped (rfe)"
  (declare (type (unsigned-byte 32) pc))
  (dotimes (r 32) (iop-set-gpr r (aref *iop-exc-ctx* r)))
  (setf (mips-hi *iop*) (aref *iop-exc-ctx* 32) (mips-lo *iop*) (aref *iop-exc-ctx* 33))
  (let ((sr (aref (mips-cop0 *iop*) 12)))
    (setf (aref (mips-cop0 *iop*) 12) (logior (logand sr #xFFFFFFF0) (logand (ash sr -2) #xF))))
  (mips-reset *iop* pc)
  nil)

(defun iop-intr-end ()
  "the interrupt's handlers are done: a thread readied by them of a higher priority than the interrupted one runs
   (it goes on later from where it was), else the interrupted code goes on; from idle, the IOP idles again and
   the run loop takes the best ready thread"
  (setq *iop-in-intr* 0)
  (if (= *iop-intr-idle* 1)
      (setq *iop-intr-idle* 0 *iop-idle* 1 *iop-cur* 0)
      (let ((b (iop-best-ready)) (c *iop-cur*))
        (if (and (/= b 0) (/= c 0) (< (aref *ithr-prio* b) (aref *ithr-prio* c)))
            (progn (iop-thr-save-exc c) (iop-ready c 1) (iop-thr-load b))
            (iop-exc-return (aref *iop-exc-ctx* 34)))))
  nil)

(defun iop-intr-next ()
  "the next pending line of this interrupt: acknowledged in I_STAT, its handler called (the kernel's own, for its
   timer, in Lisp, which calls the alarms' handlers); with none left, the interrupt ends. A guest handler runs with its line masked, which its result
   0 leaves so ([PS2SDK] intrman.c's exception handler)"
  (loop
    (when (= *iop-intr-lines* 0)
      (iop-intr-end)
      (return))
    (let ((line 0))
      (declare (type (unsigned-byte 8) line))
      (loop while (not (logbitp line *iop-intr-lines*)) do (setq line (+ line 1)))
      (setq *iop-intr-lines* (logand *iop-intr-lines* (lognot (ash 1 line)))
            *iop-istat* (logand *iop-istat* (lognot (ash 1 line))))
      (iop-intc-update)
      (cond ((= line +iop-kernel-timer-line+)
             (when (= (iop-kernel-timer) 1) (return)))                ; an alarm's handler runs
            ((= (aref *iop-intr-func* line) 0)
             (setq *iop-intr-nohandler* (+ *iop-intr-nohandler* 1))
             (unless (logbitp line *iop-intr-said*)
               (setq *iop-intr-said* (logior *iop-intr-said* (ash 1 line)))
               (say 0 "iop: interrupt line " (udec line) " has no handler: acknowledged, nothing called (said once)")))
            ;; intrman's dispatcher masks the line while its handler runs; the handler's result puts it back
            (t (setq *iop-in-intr* 1 *iop-intr-line* line *iop-imask* (logand *iop-imask* (lognot (ash 1 line))))
               (iop-intc-update)
               (iop-call-guest (aref *iop-intr-func* line) (aref *iop-intr-arg* line) 0 +iop-intr-stack+
                               +iop-cont-intr+)
               (return)))))
  nil)

(defun iop-idle-interrupt ()
  "an interrupt while the IOP idles: its handlers run from the kernel's stack, interrupts off at the CPU"
  (setq *iop-intrs* (+ *iop-intrs* 1) *iop-intr-idle* 1 *iop-idle* 0
        *iop-intr-lines* (logand *iop-istat* *iop-imask*))
  (setf (aref (mips-cop0 *iop*) 12) 0)
  (iop-intr-next)
  nil)

(defun iop-exception ()
  "the exception handler (the vector's trap): Cause says which"
  (let ((code (ldb (byte 5 2) (aref (mips-cop0 *iop*) 13))))
    (iop-exc-save)
    (case code
      (0 (setq *iop-intrs* (+ *iop-intrs* 1)
               *iop-intr-lines* (if (logbitp 0 *iop-ictrl*) (logand *iop-istat* *iop-imask*) 0))
         (iop-intr-next))
      (8 (let* ((epc (aref *iop-exc-ctx* 34)) (insn (iop-bus-read 32 epc)))
           (setq *iop-syscalls* (+ *iop-syscalls* 1) *iop-last-syscall* (ldb (byte 20 6) insn))
           (say 1 "iop: syscall " (hex *iop-last-syscall* 5) " at " (hex epc 8) ": the kernel here takes no call that way")
           (iop-exc-return (wrap 32 (+ epc 4)))))
      (t (say 0 "iop: exception " (udec code) " at " (hex (aref *iop-exc-ctx* 34) 8) " (Cause "
              (hex (aref (mips-cop0 *iop*) 13) 8) "): the IOP stops")
         (setq *iop-halt* 1))))
  nil)

(defun iop-guest-returned ()
  "the return trap: the innermost guest call of the kernel returned"
  (if (= *iop-cont-depth* 0)
      (progn (say 0 "iop: a return to the kernel with no call of it: the IOP stops") (setq *iop-halt* 1))
      (let ((kind (aref *iop-cont* (- *iop-cont-depth* 1))))
        (setq *iop-cont-depth* (- *iop-cont-depth* 1))
        (case kind
          (1 (unless (= (iop-gpr 2) 0)
               (setq *iop-imask* (logior *iop-imask* (ash 1 *iop-intr-line*)))
               (iop-intc-update))
             (iop-intr-next))
          (4 (iop-timer-handler-returned (iop-gpr 2)))
          (5 (iop-cdvdman-intr-end))
          (6 (iop-alarm-returned (iop-gpr 2)))
          (7 (iop-dma-handler-returned (iop-gpr 2)))
          (8 (iop-sifcmd-intr-end))
          (9 (iop-sifman-intr))
          (10 (iop-vblank-returned (iop-gpr 2)))
          (11 (iop-rpcc-ended *cli-ending*))
          (t (setq *iop-result* (iop-gpr 2) *iop-halt* 1 *iop-idle* 1)))))
  nil)

(defun iop-trap (pc)
  "a trap at physical PC: the kernel runs"
  (declare (type (unsigned-byte 32) pc))
  (iop-land-load)
  (cond ((= pc +iop-trap-exception+) (iop-exception))
        ((= pc +iop-trap-return+) (iop-guest-returned))
        ((= pc +iop-trap-thread-exit+) (iop-thread-ended 0))
        ((= pc +iop-trap-start-return+) (iop-module-started (iop-gpr 2)))
        ((= pc +iop-trap-cdvdman+) (iop-cdvdman-intr))
        ((= pc +iop-trap-timrman+) (iop-timrman-intr (iop-gpr 4)))
        ((= pc +iop-trap-intrman-dma+) (iop-intrman-dma))
        ((= pc +iop-trap-sifman+) (iop-sifman-intr))
        ((= pc +iop-trap-sifcmd+) (iop-sifcmd-intr))
        ((= pc +iop-trap-vblank-start+) (iop-vblank-intr 0))
        ((= pc +iop-trap-vblank-end+) (iop-vblank-intr 1))
        ((= pc #x1010) (iop-rpc-done))                    ; iopsif.lisp's traps
        ((= pc #x1014) (iop-exec-returned))
        (t (let ((k (- (ash (- pc +iop-trap-base+) -2) +iop-trap-first-lib+)))
             ;; slot 16 + 128 (library - 1) + function (iopk.lisp's IOP-LIB-TRAP)
             (if (< k 0)
                 (progn (say 0 "iop: a jump to the kernel's unused trap " (hex pc 8) ": the IOP stops")
                        (setq *iop-halt* 1))
                 (iop-library-call (+ 1 (ash k -7)) (logand k 127))))))
  nil)
