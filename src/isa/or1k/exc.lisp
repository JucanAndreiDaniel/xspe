;;;; exc.lisp - OpenRISC 1000 exception vector dispatch, PIC/Tick interrupts, and system reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [OR1KARCH] chapter 6 (Exceptions), [QEMU] target/openrisc/interrupt.c (facts only):
;;;;   Vectors (relative to EVBAR, or #xF0000000 + EVBAR when SR.EPH = 1):
;;;;     #x0100 Reset        #x0200 Bus Error   #x0300 Data Page Fault  #x0400 Insn Page Fault
;;;;     #x0500 Tick Timer   #x0600 Alignment   #x0700 Illegal Insn     #x0800 External Interrupt
;;;;     #x0900 DTLB Miss    #x0A00 ITLB Miss   #x0B00 Range            #x0C00 System Call
;;;;     #x0D00 FP Exception #x0E00 Trap

(in-package :isa.or1k)

(defmacro defor1k-exc-vectors (&rest pairs)
  `(defun or1k-exc-vector (cpu exc)
     "Return 32-bit target handler address for exception code EXC (applying EVBAR and SR.EPH)."
     (declare (type or1k cpu) (type u8 exc))
     (let* ((off (case exc
                   ,@(mapcar (lambda (p)
                               `(,(if (symbolp (first p)) (symbol-value (first p)) (first p)) ,(second p)))
                             pairs)
                   (t #x0700)))
            (eph (if (/= (logand (or1k-sr cpu) +sr-eph+) 0) #xF0000000 0))
            (base (logior eph (logand (or1k-evbar cpu) #xFFFFE000))))
       (wrap 32 (+ base off)))))

(defor1k-exc-vectors
  (+exc-reset+     #x0100)
  (+exc-buserr+    #x0200)
  (+exc-dpf+       #x0300)
  (+exc-ipf+       #x0400)
  (+exc-tick+      #x0500)
  (+exc-align+     #x0600)
  (+exc-illegal+   #x0700)
  (+exc-int+       #x0800)
  (+exc-dtlb-miss+ #x0900)
  (+exc-itlb-miss+ #x0A00)
  (+exc-range+     #x0B00)
  (+exc-sys+       #x0C00)
  (+exc-fpe+       #x0D00)
  (+exc-trap+      #x0E00))

(defun or1k-deliver-exception (cpu)
  "Deliver pending (OR1K-EXC CPU): save ESR/EPCR, enter Supervisor Mode, disable MMU/IRQs, jump to vector.
Returns 1 if delivered, 0 if no exception was pending."
  (declare (type or1k cpu))
  (let ((exc (or1k-exc cpu)))
    (when (= exc 0)
      (return-from or1k-deliver-exception 0))
    (let* ((sr (logior (or1k-sr cpu) +sr-fo+))
           (in-slot (/= (or1k-jmp cpu) 0))
           (pc (or1k-pc cpu))
           ;; EPCR: l.sys returns to pc+4 (or branch pc-4 if in delay slot);
           ;; faulting instructions return to pc (or branch pc-4 if in delay slot).
           (epcr (cond
                   (in-slot (wrap 32 (- pc 4)))
                   ((= exc +exc-sys+) (wrap 32 (+ pc 4)))
                   (t pc)))
           ;; Update SR: SM=1, FO=1; clear DME, IME, IEE, TEE, OVE; DSX = in-slot
           (clear-mask (logior +sr-dme+ +sr-ime+ +sr-iee+ +sr-tee+ +sr-ove+ +sr-dsx+))
           (nsr (logior (logandc2 sr clear-mask)
                        +sr-sm+
                        +sr-fo+
                        (if in-slot +sr-dsx+ 0)))
           (vec (or1k-exc-vector cpu exc)))
      (setf (or1k-esr cpu) sr
            (or1k-epcr cpu) epcr
            (or1k-sr cpu) nsr
            (or1k-pc cpu) vec
            (or1k-npc cpu) (wrap 32 (+ vec 4))
            (or1k-nnpc cpu) (wrap 32 (+ vec 8))
            (or1k-jmp cpu) 0
            (or1k-lr-valid cpu) 0
            (or1k-exc cpu) 0)
      1)))

(defun or1k-check-interrupts (cpu)
  "Poll PIC external interrupts (SR.IEE) and Tick Timer (SR.TEE); deliver if pending -> 1, else 0."
  (declare (type or1k cpu))
  (let ((sr (or1k-sr cpu)))
    (cond
      ((and (/= (logand sr +sr-iee+) 0)
            (/= (logand (or1k-picmr cpu) (or1k-picsr cpu)) 0))
       (setf (or1k-exc cpu) +exc-int+)
       (or1k-deliver-exception cpu))
      ((and (/= (logand sr +sr-tee+) 0)
            (/= (bit-at (or1k-ttmr cpu) 28) 0))
       (setf (or1k-exc cpu) +exc-tick+)
       (or1k-deliver-exception cpu))
      (t 0))))

(defun or1k-reset-sys (cpu pc)
  "Reset OpenRISC 1000 CPU into Supervisor Mode at reset vector PC (typically #x00000100)."
  (declare (type or1k cpu) (type u32 pc))
  (setf (or1k-sr cpu) (logior +sr-fo+ +sr-sm+)
        (or1k-esr cpu) (logior +sr-fo+ +sr-sm+)
        (or1k-epcr cpu) 0
        (or1k-eear cpu) 0
        (or1k-ppc cpu) 0
        (or1k-evbar cpu) 0
        (or1k-dmmucr cpu) 0
        (or1k-immucr cpu) 0
        (or1k-picmr cpu) 0
        (or1k-picsr cpu) 0
        (or1k-ttmr cpu) 0
        (or1k-ttcr cpu) 0
        (or1k-lr-valid cpu) 0
        (or1k-sys-mode cpu) 1
        (or1k-pc cpu) (wrap 32 pc)
        (or1k-npc cpu) (wrap 32 (+ pc 4))
        (or1k-nnpc cpu) (wrap 32 (+ pc 8))
        (or1k-jmp cpu) 0
        (or1k-exc cpu) 0)
  (dotimes (i +or1k-tlb-sets+)
    (setf (aref (or1k-dtlbmr cpu) i) 0
          (aref (or1k-dtlbtr cpu) i) 0
          (aref (or1k-itlbmr cpu) i) 0
          (aref (or1k-itlbtr cpu) i) 0))
  nil)
