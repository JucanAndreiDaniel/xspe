;;;; sys.lisp - CLIPPER page-0 trap/interrupt vector table, prioritized IRQs, NMI and system reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [DS100] pp.32-35 (Table 7, Interrupt and Trap Vector Table at Page 0):
;;;;   Each vector entry is 8 bytes: +0 = new PC, +4 = new SSW.
;;;;   #x0000         Reset (Hard Reset)
;;;;   #x0008         Non-Maskable Interrupt (NMI) *(unverified)*
;;;;   #x0100..#x0128 Data memory traps (uncorrected #x108, page fault #x118, rprot #x120, wprot #x128)
;;;;   #x0130..#x0148 Instruction memory traps (page fault #x140, xprot #x148)
;;;;   #x0180..#x01A0 Floating-point traps (FX #x180, FU #x188, FD #x190, FV #x198, FI #x1A0)
;;;;   #x0208         Integer divide by zero
;;;;   #x0300         Illegal operation
;;;;   #x0308         Privileged instruction
;;;;   #x0310         Trace trap
;;;;   #x0318         C300 Alignment trap
;;;;   #x0400 + 8*n   Supervisor calls (CALLS n, n = 0..127)
;;;;   #x0800 + 8*(16*L + N)  Prioritized external interrupts (level L = 0..15, number N = 0..15)

(in-package :isa.clipper)

(defun clipper-fp-trap-vector (psw)
  "Select highest-priority enabled FP trap vector (#x180..#x1A0) from PSW ([DS100] p.32)."
  (declare (type (unsigned-byte 32) psw))
  (let ((active (logand (ash psw -4) (ash psw -9) #x1F)))
    (declare (type (unsigned-byte 32) active))
    (cond
      ((/= (logand active #x10) 0) #x01A0) ; FI invalid operation
      ((/= (logand active #x08) 0) #x0198) ; FV overflow
      ((/= (logand active #x04) 0) #x0190) ; FD divide by zero
      ((/= (logand active #x02) 0) #x0188) ; FU underflow
      (t                           #x0180)))) ; FX inexact

(defun clipper-exc-vector (cpu exc)
  "Map pending CLIPPER-EXC to its Page-0 vector address ([DS100] Table 7)."
  (declare (type clipper cpu) (type (unsigned-byte 8) exc))
  (cond
    ((= exc +exc-bus-err+)      #x0108)
    ((= exc +exc-d-page-fault+) #x0118)
    ((= exc +exc-d-rprot+)      #x0120)
    ((= exc +exc-d-wprot+)      #x0128)
    ((= exc +exc-i-page-fault+) #x0140)
    ((= exc +exc-i-xprot+)      #x0148)
    ((= exc +exc-float+)        (clipper-fp-trap-vector (clipper-psw cpu)))
    ((= exc +exc-divide+)       #x0208)
    ((= exc +exc-illegal+)      #x0300)
    ((= exc +exc-privileged+)   #x0308)
    ((= exc +exc-trace+)        #x0310)
    ((= exc +exc-align+)        #x0318)
    ((= exc +exc-svc+)          (wrap 32 (+ #x0400 (ash (logand (clipper-code cpu) #x7F) 3))))
    (t                          #x0300)))

(defun clipper-exc-cts (exc)
  "Return 4-bit PSW.CTS (CPU Trap Status) code for exception EXC ([DS100] p.32)."
  (declare (type (unsigned-byte 8) exc))
  (cond
    ((= exc +exc-divide+)     1)
    ((= exc +exc-illegal+)    2)
    ((= exc +exc-privileged+) 3)
    ((= exc +exc-trace+)      4)
    ((= exc +exc-svc+)        5)
    ((= exc +exc-float+)      6)
    ((= exc +exc-align+)      7)
    (t                        0)))

(defun clipper-raise-irq (cpu level number)
  "Assert external interrupt at priority LEVEL (0..15) and interrupt NUMBER (0..15)."
  (declare (type clipper cpu) (type (unsigned-byte 8) level number))
  (let ((lvl (logand level 15))
        (num (logand number 15)))
    (setf (aref (clipper-irq-pending cpu) lvl)
          (logior (aref (clipper-irq-pending cpu) lvl) (wrap 16 (ash 1 num)))))
  nil)

(defun clipper-clear-irq (cpu level number)
  "Clear external interrupt at priority LEVEL (0..15) and interrupt NUMBER (0..15)."
  (declare (type clipper cpu) (type (unsigned-byte 8) level number))
  (let ((lvl (logand level 15))
        (num (logand number 15)))
    (setf (aref (clipper-irq-pending cpu) lvl)
          (logandc2 (aref (clipper-irq-pending cpu) lvl) (wrap 16 (ash 1 num)))))
  nil)

(defun clipper-raise-nmi (cpu)
  "Assert Non-Maskable Interrupt (NMI)."
  (declare (type clipper cpu))
  (setf (clipper-nmi-pending cpu) 1)
  nil)

(defun clipper-deliver-exception (cpu)
  "Deliver pending CLIPPER-EXC through Page-0 vector table via CLIPPER-INTRAP -> 1 if taken, 0 else."
  (declare (type clipper cpu))
  (let ((exc (clipper-exc cpu)))
    (when (or (= exc +exc-none+) (= exc +exc-refused+))
      (return-from clipper-deliver-exception 0))
    (when (= exc +exc-wait+)
      (setf (clipper-halted cpu) 1
            (clipper-exc cpu) +exc-none+)
      (return-from clipper-deliver-exception 0))
    (let* ((vec (clipper-exc-vector cpu exc))
           (cts (clipper-exc-cts exc))
           ;; CALLS, trace and completed traps push NPC (next instruction); faulting insns push PC
           (ret-pc (if (or (= exc +exc-svc+) (= exc +exc-trace+))
                       (clipper-npc cpu)
                       (clipper-pc cpu))))
      (declare (type (unsigned-byte 32) vec ret-pc) (type (unsigned-byte 8) cts))
      (setf (clipper-halted cpu) 0)
      (clipper-intrap cpu vec ret-pc cts)
      1)))

(defun clipper-check-interrupts (cpu)
  "Check NMI and prioritized external interrupts (SSW.EI=1); deliver via Page-0 vector -> 1 or 0.
Priority direction (15 highest, 0 lowest) and equal-level masking (lvl > SSW.IL for SSW.IL > 0;
all levels enabled at base SSW.IL = 0) are *(unverified against [DS100] p.32-33)*."
  (declare (type clipper cpu))
  ;; Non-maskable interrupt takes priority over maskable interrupts and wakes WAIT
  (when (/= (clipper-nmi-pending cpu) 0)
    (setf (clipper-nmi-pending cpu) 0
          (clipper-halted cpu) 0)
    (clipper-intrap cpu #x0008 (clipper-pc cpu) 0)
    (return-from clipper-check-interrupts 1))
  ;; Maskable external interrupts require SSW.EI = 1
  (let ((ssw (clipper-ssw cpu)))
    (when (= (logand ssw +ssw-ei+) 0)
      (return-from clipper-check-interrupts 0))
    ;; Scan priority levels from 15 down; mask lvl <= SSW.IL when SSW.IL > 0 (base SSW.IL = 0 allows 0..15)
    (let* ((cur-lvl (bit-field ssw 4 4))
           (stop-lvl (if (= cur-lvl 0) 0 (+ cur-lvl 1)))
           (lvl 15))
      (declare (type (unsigned-byte 8) cur-lvl stop-lvl) (type (signed-byte 16) lvl))
      (loop while (>= lvl stop-lvl) do
        (let ((mask (aref (clipper-irq-pending cpu) lvl)))
          (declare (type (unsigned-byte 16) mask))
          (when (/= mask 0)
            (let ((num 0))
              (declare (type (unsigned-byte 8) num))
              (loop while (and (< num 16) (= (logand mask (ash 1 num)) 0)) do
                (setq num (+ num 1)))
              (when (< num 16)
                (setf (aref (clipper-irq-pending cpu) lvl) (logandc2 mask (wrap 16 (ash 1 num)))
                      (clipper-halted cpu) 0)
                (let ((vec (wrap 32 (+ #x0800 (ash (+ (ash lvl 4) num) 3)))))
                  (clipper-intrap cpu vec (clipper-pc cpu) 0)
                  ;; Record taken interrupt level and number in SSW.IL / SSW.IN
                  (setf (clipper-ssw cpu)
                        (dpb lvl (byte 4 4) (dpb num (byte 4 0) (clipper-ssw cpu)))))
                (return-from clipper-check-interrupts 1)))))
        (setq lvl (- lvl 1)))))
  0)

(defun clipper-reset-sys (cpu)
  "Hard reset CLIPPER CPU into unmapped Supervisor Mode via Page-0 Reset vector (#x0000/#x0004)."
  (declare (type clipper cpu))
  (with-isa (clipper)
    (dotimes (i 16)
      (setf (aref (clipper-r cpu) i) 0
            (aref (clipper-ralt cpu) i) 0
            (aref (clipper-irq-pending cpu) i) 0))
    (dotimes (i 8) (setf (aref (clipper-f cpu) i) 0))
    (clipper-icammu-flush cpu 0)
    (clipper-dcammu-flush cpu 0)
    (setf (clipper-psw cpu) 0
          (clipper-ssw cpu) (logand (mem 32 #x0004) #x3FFFFFFF) ; supervisor mode (U=0, P=0)
          (clipper-pc cpu) (mem 32 #x0000)
          (clipper-npc cpu) (clipper-pc cpu)
          (clipper-exc cpu) +exc-none+
          (clipper-code cpu) 0
          (clipper-halted cpu) 0
          (clipper-nmi-pending cpu) 0
          (clipper-ic-spdo cpu) 0 (clipper-ic-updo cpu) 0 (clipper-ic-fault cpu) 0
          (clipper-ic-ctrl cpu) 0 (clipper-ic-reset cpu) 0
          (clipper-dc-spdo cpu) 0 (clipper-dc-updo cpu) 0 (clipper-dc-fault cpu) 0
          (clipper-dc-ctrl cpu) 0 (clipper-dc-reset cpu) 0
          (clipper-sys-mode cpu) 1))
  nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun clipper-form-uses-mem-p (form)
    "True when FORM contains any MEM or SET-MEM access."
    (cond ((atom form) nil)
          ((member (car form) '(mem set-mem)) t)
          (t (or (clipper-form-uses-mem-p (car form))
                 (clipper-form-uses-mem-p (cdr form)))))))

(defmacro define-clipper-sys-executor ()
  "Generate CLIPPER-EXECUTE-SYS routing all data MEM/SET-MEM accesses through D-CAMMU with precise fault abort."
  (let ((insns (isa-insn-list 'clipper)))
    `(defun clipper-execute-sys (cpu insn)
       "Execute one CLIPPER instruction in system mode with D-CAMMU data translation and precise fault abort."
       (declare (type clipper cpu) (type (unsigned-byte 64) insn))
       (let ((idx (clipper-decode insn)))
         (declare (type (signed-byte 32) idx))
         (macrolet ((mem (n a)
                      (let ((v (gensym "V")))
                        `(let ((,v (clipper-sys-load cpu ,n ,a)))
                           (declare (type (unsigned-byte 64) ,v))
                           (when (/= (clipper-exc cpu) +exc-none+)
                             (return-from clipper-execute-sys nil))
                           (wrap ,n ,v))))
                    (set-mem (n a v)
                      `(progn
                         (clipper-sys-store cpu ,n ,a ,v)
                         (when (/= (clipper-exc cpu) +exc-none+)
                           (return-from clipper-execute-sys nil))
                         nil)))
           (case idx
             ,@(loop for i in insns
                     collect (if (clipper-form-uses-mem-p (insn-body i))
                                 `(,(insn-index i)
                                   (let ,(mapcar (lambda (f) `(,(first f) (ldb (byte ,(third f) ,(second f)) insn)))
                                                 (insn-fields i))
                                     (declare ,@(mapcar (lambda (f) `(type (unsigned-byte ,(third f)) ,(first f)))
                                                        (insn-fields i))
                                              (ignorable ,@(mapcar #'first (insn-fields i))))
                                     (with-isa (clipper) ,@(insn-body i))))
                                 `(,(insn-index i) (,(insn-fn i) cpu insn))))
             (t (clipper-illegal cpu insn)))))
       nil)))

(define-clipper-sys-executor)

(defun clipper-step-sys (cpu)
  "Execute one CLIPPER instruction in system mode (I-CAMMU fetch, NMI/IRQ polling, trace & Page-0 trap dispatch)."
  (declare (type clipper cpu))
  (when (/= (clipper-check-interrupts cpu) 0)
    (return-from clipper-step-sys nil))
  (when (/= (clipper-halted cpu) 0)
    (return-from clipper-step-sys nil))
  (with-isa (clipper)
    (let* ((pc (clipper-pc cpu))
           (p0 (clipper-sys-fetch16 cpu pc)))
      (declare (type (unsigned-byte 32) pc) (type (unsigned-byte 16) p0))
      (when (/= (clipper-exc cpu) +exc-none+)
        (clipper-deliver-exception cpu)
        (return-from clipper-step-sys nil))
      (let* ((len (aref *clipper-lengths* (ash p0 -4)))
             (p1 (if (>= len 4) (clipper-sys-fetch16 cpu (wrap 32 (+ pc 2))) 0))
             (p2 (if (>= len 6) (clipper-sys-fetch16 cpu (wrap 32 (+ pc 4))) 0))
             (p3 (if (>= len 8) (clipper-sys-fetch16 cpu (wrap 32 (+ pc 6))) 0)))
        (declare (type (unsigned-byte 8) len) (type (unsigned-byte 16) p1 p2 p3))
        (when (/= (clipper-exc cpu) +exc-none+)
          (clipper-deliver-exception cpu)
          (return-from clipper-step-sys nil))
        (let ((w (logior (ash p0 48) (ash p1 32) (ash p2 16) p3))
              (trace-arm (/= (logand (clipper-psw cpu) #x00800000) 0)))
          (declare (type (unsigned-byte 64) w))
          (step-begin len)
          (clipper-execute-sys cpu w)
          (if (= (clipper-exc cpu) +exc-none+)
              (progn
                (step-end)
                (setf (clipper-steps cpu) (+ (clipper-steps cpu) 1))
                ;; Trace trap when PSW.T was set before instruction execution
                (when trace-arm
                  (if (/= (logand (clipper-ssw cpu) +ssw-tp+) 0)
                      (progn
                        (setf (clipper-ssw cpu) (logandc2 (clipper-ssw cpu) +ssw-tp+)
                              (clipper-exc cpu) +exc-trace+)
                        (clipper-deliver-exception cpu))
                      (setf (clipper-ssw cpu) (logior (clipper-ssw cpu) +ssw-tp+)))))
              (clipper-deliver-exception cpu))))))
  nil)

(define-isa-run-loop clipper-run-sys :state clipper :step clipper-step-sys :stop-pc (clipper-pc cpu)
  :max-type (unsigned-byte 64) :until (= (clipper-exc cpu) +exc-refused+))

