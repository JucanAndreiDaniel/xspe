;;;; sys.lisp - Intel iAPX 432 system objects: Context, Process, Processor, Port/Carrier, Fault & IPC dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [I432-GDP] chapters 5 & 9 (System Objects, Context Call/Return, Port/Carrier Communication,
;;;; Process Scheduling, Fault Handling, Interprocessor Communication IPC):
;;;;
;;;;   System Object layouts (data part bytes / access part 4-byte AD slots; exact offsets *(unverified)*):
;;;;   - Context Object (+stype-context+):
;;;;       Data:   +0: IP (u32), +4: SP (u32), +8: Status (u32), +12: Fault Code (u32), +16: Fault Detail (u32)
;;;;       Access: [0]: Current Instruction Object AD, [1]: Operand Stack Object AD,
;;;;               [2]: Previous Context AD, [3]: Fault Handler Context AD,
;;;;               [4..7]: Environment 0..3 Access Segment ADs
;;;;   - Process Object (+stype-process+):
;;;;       Data:   +0: Status (u32: bit0=running, bit1=blocked, bit2=faulted), +4: Priority (u32),
;;;;               +8: Fault Code (u32), +12: Fault Detail (u32)
;;;;       Access: [0]: Current Context AD, [1]: Process Carrier AD, [2]: Dispatching Port AD,
;;;;               [3]: Process Fault Port AD
;;;;   - Processor Object (+stype-processor+):
;;;;       Data:   +0: Status (u32), +4: Processor ID (u32), +8: Fault Code (u32), +12: Fault Detail (u32)
;;;;       Access: [0]: Current Process AD, [1]: Processor Carrier AD, [2]: Dispatching Port AD,
;;;;               [3]: Processor Fault Port AD
;;;;   - Port Object (+stype-port+):
;;;;       Data:   +0: Status (u32), +4: Msg Count (u32), +8: Msg Max (u32),
;;;;               +12: Msg Head (u32), +16: Carrier Count (u32), +20: Carrier Head (u32)
;;;;       Access: [0..15]: Message Queue ADs (up to 16), [16..31]: Waiting Carrier Queue ADs (up to 16)
;;;;   - Carrier Object (+stype-carrier+):
;;;;       Data:   +0: Status (u32: bit0=waiting-msg, bit1=has-msg), +4: Priority (u32)
;;;;       Access: [0]: Owner Process/Processor AD, [1]: Delivered Message AD, [2]: Return/Dispatch Port AD

(in-package :isa.i432)

;;; ---- Interprocessor Communication (IPC) message opcodes ([I432-GDP] ch. 9) -

(defconstant +ipc-none+      0)
(defconstant +ipc-wakeup+    1) ; Wake idle processor to poll Dispatching Port
(defconstant +ipc-dispatch+  2) ; Re-dispatch / preempt current process
(defconstant +ipc-requalify+ 3) ; Re-evaluate process priority / time-slice
(defconstant +ipc-stop+      4) ; Halt processor
(defconstant +ipc-flush+     5) ; Flush cached AD / Object Table entries

;;; ---- Context Object activation, call and return ----------------------------

(defun i432-save-context (cpu ctx-ad)
  "Save live IP and SP back into Context Object CTX-AD -> 1 on ok, 0 on fault."
  (declare (type gdp cpu) (type (unsigned-byte 32) ctx-ad))
  (when (= (logand ctx-ad +ad-valid+) 0)
    (return-from i432-save-context 0))
  (when (= (i432-resolve-ad cpu ctx-ad +ad-write+ +stype-context+) 0)
    (return-from i432-save-context 0))
  (when (< (gdp-res-dlen cpu) 8)
    (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) 8)
    (return-from i432-save-context 0))
  (with-isa (i432)
    (let ((db (gdp-res-dbase cpu)))
      (set-mem 32 db (gdp-ip cpu))
      (set-mem 32 (wrap 32 (+ db 4)) (gdp-sp cpu))))
  1)

(defun i432-load-context (cpu ctx-ad)
  "Activate Context Object CTX-AD: load IP, SP, Instruction Object, Operand Stack, and ENV 0..3."
  (declare (type gdp cpu) (type (unsigned-byte 32) ctx-ad))
  (when (= (i432-resolve-ad cpu ctx-ad +ad-read+ +stype-context+) 0)
    (return-from i432-load-context 0))
  (when (or (< (gdp-res-dlen cpu) 12) (< (gdp-res-alen cpu) 32))
    (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) ctx-ad)
    (return-from i432-load-context 0))
  (let ((db (gdp-res-dbase cpu))
        (ab (gdp-res-abase cpu)))
    (declare (type (unsigned-byte 32) db ab))
    (with-isa (i432)
      (let ((ip (mem 32 db))
            (sp (mem 32 (wrap 32 (+ db 4))))
            (insn-ad (mem 32 ab))
            (stk-ad (mem 32 (wrap 32 (+ ab 4))))
            (e0 (mem 32 (wrap 32 (+ ab 16))))
            (e1 (mem 32 (wrap 32 (+ ab 20))))
            (e2 (mem 32 (wrap 32 (+ ab 24))))
            (e3 (mem 32 (wrap 32 (+ ab 28)))))
        (declare (type (unsigned-byte 32) ip sp insn-ad stk-ad e0 e1 e2 e3))
        ;; Resolve Instruction Object (must be +stype-instruction+)
        (when (= (i432-resolve-ad cpu insn-ad +ad-read+ +stype-instruction+) 0)
          (return-from i432-load-context 0))
        (let ((ibase (gdp-res-dbase cpu)) (ilen (gdp-res-dlen cpu)))
          ;; Resolve Operand Stack Object (requires read+write rights)
          (when (= (i432-resolve-ad cpu stk-ad (logior +ad-read+ +ad-write+) #xFF) 0)
            (return-from i432-load-context 0))
          (setf (gdp-context-ad cpu) ctx-ad
                (gdp-ip cpu) ip
                (gdp-nip cpu) ip
                (gdp-sp cpu) sp
                (gdp-ibase cpu) ibase
                (gdp-ilen cpu) ilen
                (gdp-stkbase cpu) (gdp-res-dbase cpu)
                (gdp-stklen cpu) (gdp-res-dlen cpu)))
        (i432-enter-env cpu 0 e0)
        (i432-enter-env cpu 1 e1)
        (i432-enter-env cpu 2 e2)
        (i432-enter-env cpu 3 e3))))
  1)

(defun i432-call-context (cpu new-ctx-ad)
  "Inter-context CALL: save current context, link Previous Context slot [2], activate NEW-CTX-AD."
  (declare (type gdp cpu) (type (unsigned-byte 32) new-ctx-ad))
  (let ((old-ctx (gdp-context-ad cpu)))
    (when (/= (logand old-ctx +ad-valid+) 0)
      (i432-save-context cpu old-ctx))
    (when (= (i432-write-obj-ad cpu new-ctx-ad 2 old-ctx) 0)
      (return-from i432-call-context 0))
    (i432-load-context cpu new-ctx-ad)))

(defun i432-return-context (cpu)
  "Inter-context RETURN: restore caller Context from current Context's Previous Context slot [2]."
  (declare (type gdp cpu))
  (let ((cur-ctx (gdp-context-ad cpu)))
    (when (= (logand cur-ctx +ad-valid+) 0)
      (setf (gdp-exc cpu) +exc-ad-invalid+ (gdp-fault cpu) cur-ctx)
      (return-from i432-return-context 0))
    (let ((prev-ctx (i432-read-obj-ad cpu cur-ctx 2)))
      (when (= (gdp-exc cpu) +exc-none+)
        (i432-save-context cpu cur-ctx)
        (return-from i432-return-context (i432-load-context cpu prev-ctx)))))
  0)

;;; ---- Port & Carrier Communication ([I432-GDP] ch. 9) -----------------------

(defun i432-port-send (cpu port-ad msg-ad)
  "SEND message MSG-AD to Port PORT-AD: delivers to waiting Carrier if present, else enqueues message.
Follows Carrier->Dispatching-Port handoffs iteratively (max 8 hops, preventing unbounded recursion).
Returns 1 on delivery/enqueue, 0 on fault or full port."
  (declare (type gdp cpu) (type (unsigned-byte 32) port-ad msg-ad))
  (let ((cur-port port-ad)
        (cur-msg msg-ad)
        (hops 0))
    (declare (type (unsigned-byte 32) cur-port cur-msg) (type (unsigned-byte 8) hops))
    (loop
      (when (>= hops 8)
        (setf (gdp-exc cpu) +exc-port-fault+ (gdp-fault cpu) cur-port)
        (return-from i432-port-send 0))
      (when (= (i432-resolve-ad cpu cur-port (logior +ad-read+ +ad-write+ +ad-tr-send+) +stype-port+) 0)
        (return-from i432-port-send 0))
      (when (or (< (gdp-res-dlen cpu) 24) (< (gdp-res-alen cpu) 128))
        (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) cur-port)
        (return-from i432-port-send 0))
      (let ((db (gdp-res-dbase cpu))
            (ab (gdp-res-abase cpu)))
        (declare (type (unsigned-byte 32) db ab))
        (with-isa (i432)
          (let ((mcnt (mem 32 (wrap 32 (+ db 4))))
                (mmax (mem 32 (wrap 32 (+ db 8))))
                (mhead (mem 32 (wrap 32 (+ db 12))))
                (ccnt (mem 32 (wrap 32 (+ db 16))))
                (chead (mem 32 (wrap 32 (+ db 20)))))
            (declare (type (unsigned-byte 32) mcnt mmax mhead ccnt chead))
            (cond
              ;; Case 1: A waiting Carrier is queued at this Port -> hand off message & wake owner
              ((> ccnt 0)
               (let* ((cslot (+ 16 (logand chead 15)))
                      (carrier-ad (mem 32 (wrap 32 (+ ab (ash cslot 2))))))
                 (declare (type (unsigned-byte 32) cslot carrier-ad))
                 (set-mem 32 (wrap 32 (+ db 16)) (- ccnt 1))
                 (set-mem 32 (wrap 32 (+ db 20)) (logand (+ chead 1) 15))
                 ;; Deliver message AD into Carrier slot [1] and mark Carrier has-msg (bit 1)
                 (when (= (i432-resolve-ad cpu carrier-ad (logior +ad-read+ +ad-write+) +stype-carrier+) 0)
                   (return-from i432-port-send 1))
                 (when (or (< (gdp-res-dlen cpu) 4) (< (gdp-res-alen cpu) 12))
                   (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) carrier-ad)
                   (return-from i432-port-send 0))
                 (let ((cdb (gdp-res-dbase cpu))
                       (cab (gdp-res-abase cpu)))
                   (set-mem 32 cdb (logior (logandc2 (mem 32 cdb) 1) 2))
                   (set-mem 32 (wrap 32 (+ cab 4)) cur-msg)
                   ;; If Carrier has a Dispatching Port AD in slot [2], enqueue owner Process iteratively
                   (let ((owner-ad (mem 32 cab))
                         (dport-ad (mem 32 (wrap 32 (+ cab 8)))))
                     (if (and (/= (logand owner-ad +ad-valid+) 0)
                              (/= (logand dport-ad +ad-valid+) 0)
                              (/= dport-ad cur-port))
                         (progn
                           (when (and (/= (i432-resolve-ad cpu owner-ad +ad-write+ +stype-process+) 0)
                                      (>= (gdp-res-dlen cpu) 4))
                             (let ((pdb (gdp-res-dbase cpu)))
                               (set-mem 32 pdb (logandc2 (mem 32 pdb) 2))))
                           (setq cur-port dport-ad
                                 cur-msg owner-ad
                                 hops (+ hops 1)))
                         (return-from i432-port-send 1))))))
              ;; Case 2: Space available in Port message FIFO (max 16 slots) -> enqueue MSG-AD
              ((< mcnt (min mmax 16))
               (let ((mslot (logand (+ mhead mcnt) 15)))
                 (set-mem 32 (wrap 32 (+ ab (ash mslot 2))) cur-msg)
                 (set-mem 32 (wrap 32 (+ db 4)) (+ mcnt 1))
                 (return-from i432-port-send 1)))
              (t
               (setf (gdp-exc cpu) +exc-port-fault+ (gdp-fault cpu) cur-port)
               (return-from i432-port-send 0)))))))))

(defun i432-port-receive (cpu port-ad carrier-ad)
  "RECEIVE from Port PORT-AD: returns dequeued message AD if present, or 0 after queueing CARRIER-AD."
  (declare (type gdp cpu) (type (unsigned-byte 32) port-ad carrier-ad))
  (when (= (i432-resolve-ad cpu port-ad (logior +ad-read+ +ad-write+ +ad-tr-recv+) +stype-port+) 0)
    (return-from i432-port-receive 0))
  (when (or (< (gdp-res-dlen cpu) 24) (< (gdp-res-alen cpu) 128))
    (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) port-ad)
    (return-from i432-port-receive 0))
  (let ((db (gdp-res-dbase cpu))
        (ab (gdp-res-abase cpu)))
    (declare (type (unsigned-byte 32) db ab))
    (with-isa (i432)
      (let ((mcnt (mem 32 (wrap 32 (+ db 4))))
            (mhead (mem 32 (wrap 32 (+ db 12))))
            (ccnt (mem 32 (wrap 32 (+ db 16))))
            (chead (mem 32 (wrap 32 (+ db 20)))))
        (declare (type (unsigned-byte 32) mcnt mhead ccnt chead))
        (cond
          ;; Message available -> pop from Port message FIFO
          ((> mcnt 0)
           (let* ((mslot (logand mhead 15))
                  (msg-ad (mem 32 (wrap 32 (+ ab (ash mslot 2))))))
             (set-mem 32 (wrap 32 (+ db 4)) (- mcnt 1))
             (set-mem 32 (wrap 32 (+ db 12)) (logand (+ mhead 1) 15))
             msg-ad))
          ;; No message -> enqueue Carrier onto waiting Carrier FIFO if provided
          ((and (/= (logand carrier-ad +ad-valid+) 0) (< ccnt 16))
           (let ((cslot (+ 16 (logand (+ chead ccnt) 15))))
             (set-mem 32 (wrap 32 (+ ab (ash cslot 2))) carrier-ad)
             (set-mem 32 (wrap 32 (+ db 16)) (+ ccnt 1))
             (when (/= (i432-resolve-ad cpu carrier-ad +ad-write+ +stype-carrier+) 0)
               (if (< (gdp-res-dlen cpu) 4)
                   (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) carrier-ad)
                   (let ((cdb (gdp-res-dbase cpu)))
                     (set-mem 32 cdb (logior (logandc2 (mem 32 cdb) 2) 1))))))
           0)
          (t 0))))))

;;; ---- Process Dispatching ---------------------------------------------------

(defun i432-dispatch-process (cpu)
  "Select next ready Process from Dispatching Port and load its Context -> 1 if dispatched, 0 if idle."
  (declare (type gdp cpu))
  (let ((dport (gdp-dispatch-port-ad cpu)))
    (when (= (logand dport +ad-valid+) 0)
      (setf (gdp-halted cpu) 1)
      (return-from i432-dispatch-process 0))
    ;; Save current context before switching out
    (when (/= (logand (gdp-context-ad cpu) +ad-valid+) 0)
      (i432-save-context cpu (gdp-context-ad cpu)))
    (let ((next-proc (i432-port-receive cpu dport 0)))
      (when (= (logand next-proc +ad-valid+) 0)
        (setf (gdp-halted cpu) 1)
        (return-from i432-dispatch-process 0))
      (when (= (i432-resolve-ad cpu next-proc (logior +ad-read+ +ad-write+) +stype-process+) 0)
        (return-from i432-dispatch-process 0))
      (when (or (< (gdp-res-dlen cpu) 4) (< (gdp-res-alen cpu) 16))
        (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) next-proc)
        (return-from i432-dispatch-process 0))
      (let ((pdb (gdp-res-dbase cpu))
            (pab (gdp-res-abase cpu)))
        (with-isa (i432)
          (let ((ctx-ad (mem 32 pab))
                (fport-ad (mem 32 (wrap 32 (+ pab 12)))))
            (set-mem 32 pdb (logior (logandc2 (mem 32 pdb) 2) 1))
            (setf (gdp-process-ad cpu) next-proc
                  (gdp-halted cpu) 0)
            (when (/= (logand fport-ad +ad-valid+) 0)
              (setf (gdp-fault-port-ad cpu) fport-ad))
            (i432-load-context cpu ctx-ad)))))))

;;; ---- Fault Information Area (FIA) & Fault Dispatch ([I432-GDP] ch. 9) ------

(defun i432-deliver-fault (cpu)
  "Deliver pending GDP-EXC via Context Fault Handler, Process/Processor Fault Port, or halt -> 1 if handled."
  (declare (type gdp cpu))
  (let ((exc (gdp-exc cpu))
        (detail (gdp-fault cpu)))
    (when (or (= exc +exc-none+) (= exc +exc-refused+))
      (return-from i432-deliver-fault 0))
    (setf (gdp-exc cpu) +exc-none+)
    (let ((ctx-ad (gdp-context-ad cpu)))
      ;; 1. Record fault code & detail into current Context FIA and try Context Fault Handler [3]
      (when (and (/= (logand ctx-ad +ad-valid+) 0)
                 (/= (i432-resolve-ad cpu ctx-ad (logior +ad-read+ +ad-write+) +stype-context+) 0))
        (let ((db (gdp-res-dbase cpu))
              (ab (gdp-res-abase cpu)))
          (with-isa (i432)
            (when (>= (gdp-res-dlen cpu) 20)
              (set-mem 32 (wrap 32 (+ db 12)) exc)
              (set-mem 32 (wrap 32 (+ db 16)) detail))
            (let ((handler-ad (if (>= (gdp-res-alen cpu) 16)
                                  (mem 32 (wrap 32 (+ ab 12)))
                                  0)))
              (when (/= (logand handler-ad +ad-valid+) 0)
                (when (/= (i432-call-context cpu handler-ad) 0)
                  (return-from i432-deliver-fault 1)))))))
      ;; 2. Escalate to Process / Processor Fault Port if configured
      (let ((proc-ad (gdp-process-ad cpu))
            (fport (gdp-fault-port-ad cpu)))
        (when (and (/= (logand proc-ad +ad-valid+) 0)
                   (/= (i432-resolve-ad cpu proc-ad +ad-write+ +stype-process+) 0))
          (let ((pdb (gdp-res-dbase cpu)))
            (with-isa (i432)
              (set-mem 32 pdb (logior (mem 32 pdb) 4)) ; mark faulted
              (when (>= (gdp-res-dlen cpu) 16)
                (set-mem 32 (wrap 32 (+ pdb 8)) exc)
                (set-mem 32 (wrap 32 (+ pdb 12)) detail)))))
        (when (/= (logand fport +ad-valid+) 0)
          (i432-port-send cpu fport (if (/= (logand proc-ad +ad-valid+) 0) proc-ad ctx-ad))
          (i432-dispatch-process cpu)
          (return-from i432-deliver-fault 1))))
    ;; 3. Unhandled processor-level fault: leave exc set and halt
    (setf (gdp-exc cpu) exc
          (gdp-fault cpu) detail
          (gdp-halted cpu) 1)
    0))

;;; ---- Interprocessor Communication (IPC) Dispatch ([I432-GDP] ch. 9) --------

(defun i432-ipc-send (cpu cmd arg)
  "Enqueue an Interprocessor Communication message (CMD in +ipc-*, 24-bit ARG) onto CPU's IPC queue."
  (declare (type gdp cpu) (type (unsigned-byte 8) cmd) (type (unsigned-byte 32) arg))
  (let ((cnt (gdp-ipc-pending cpu)))
    (when (< cnt 16)
      (let ((tail (gdp-ipc-tail cpu)))
        (setf (aref (gdp-ipc-queue cpu) tail) (logior (ash cmd 24) (logand arg #x00FFFFFF))
              (gdp-ipc-tail cpu) (logand (+ tail 1) 15)
              (gdp-ipc-pending cpu) (+ cnt 1)))))
  nil)

(defun i432-ipc-dispatch (cpu)
  "Dequeue and service one pending IPC message -> opcode handled (0 if queue empty)."
  (declare (type gdp cpu))
  (when (= (gdp-ipc-pending cpu) 0)
    (return-from i432-ipc-dispatch 0))
  (let* ((head (gdp-ipc-head cpu))
         (msg (aref (gdp-ipc-queue cpu) head))
         (cmd (bit-field msg 24 8)))
    (declare (type (unsigned-byte 8) head cmd) (type (unsigned-byte 32) msg))
    (setf (gdp-ipc-head cpu) (logand (+ head 1) 15)
          (gdp-ipc-pending cpu) (- (gdp-ipc-pending cpu) 1))
    (cond
      ((= cmd +ipc-wakeup+)
       (setf (gdp-halted cpu) 0)
       (when (= (logand (gdp-context-ad cpu) +ad-valid+) 0)
         (i432-dispatch-process cpu)))
      ((= cmd +ipc-dispatch+)
       (i432-dispatch-process cpu))
      ((= cmd +ipc-requalify+)
       (when (/= (logand (gdp-process-ad cpu) +ad-valid+) 0)
         (let ((dport (gdp-dispatch-port-ad cpu)))
           (when (/= (logand dport +ad-valid+) 0)
             (i432-port-send cpu dport (gdp-process-ad cpu))))
         (i432-dispatch-process cpu)))
      ((= cmd +ipc-stop+)
       (setf (gdp-halted cpu) 1))
      ((= cmd +ipc-flush+)
       ;; Refresh all 4 entered environments from OTD/OT
       (dotimes (e 4)
         (let ((ead (aref (gdp-env-ad cpu) e)))
           (when (/= (logand ead +ad-valid+) 0)
             (i432-enter-env cpu e ead))))))
    cmd))

;;; ---- System Mode Reset, Step and Run Loop ----------------------------------

(defun i432-reset-sys (cpu otd-base otd-len processor-ad)
  "Initialise iAPX 432 GDP in full object-based system mode from OTD-BASE and PROCESSOR-AD."
  (declare (type gdp cpu) (type (unsigned-byte 32) otd-base otd-len processor-ad))
  (setf (gdp-otd-base cpu) (logand otd-base #x00FFFFFF)
        (gdp-otd-len cpu) otd-len
        (gdp-processor-ad cpu) processor-ad
        (gdp-process-ad cpu) 0
        (gdp-context-ad cpu) 0
        (gdp-dispatch-port-ad cpu) 0
        (gdp-fault-port-ad cpu) 0
        (gdp-ipc-pending cpu) 0
        (gdp-ipc-head cpu) 0
        (gdp-ipc-tail cpu) 0
        (gdp-exc cpu) +exc-none+
        (gdp-fault cpu) 0
        (gdp-halted cpu) 0
        (gdp-sys-mode cpu) 1)
  (when (/= (i432-resolve-ad cpu processor-ad +ad-read+ +stype-processor+) 0)
    (let ((db (gdp-res-dbase cpu))
          (ab (gdp-res-abase cpu)))
      (with-isa (i432)
        (when (>= (gdp-res-dlen cpu) 8)
          (setf (gdp-proc-id cpu) (wrap 8 (mem 32 (wrap 32 (+ db 4))))))
        (when (>= (gdp-res-alen cpu) 16)
          (let ((proc-ad (mem 32 ab))
                (dport-ad (mem 32 (wrap 32 (+ ab 8))))
                (fport-ad (mem 32 (wrap 32 (+ ab 12)))))
            (setf (gdp-dispatch-port-ad cpu) dport-ad
                  (gdp-fault-port-ad cpu) fport-ad)
            (cond
              ((/= (logand proc-ad +ad-valid+) 0)
               (setf (gdp-process-ad cpu) proc-ad)
               (let ((ctx-ad (i432-read-obj-ad cpu proc-ad 0)))
                 (when (/= (logand ctx-ad +ad-valid+) 0)
                   (i432-load-context cpu ctx-ad))))
              ((/= (logand dport-ad +ad-valid+) 0)
               (i432-dispatch-process cpu))))))))
  nil)

(defun i432-step-sys (cpu)
  "Execute one iAPX 432 system-mode step (IPC polling, rights-checked step, fault dispatch)."
  (declare (type gdp cpu))
  (when (/= (gdp-ipc-pending cpu) 0)
    (i432-ipc-dispatch cpu))
  (when (/= (gdp-halted cpu) 0)
    (return-from i432-step-sys nil))
  (i432-step cpu)
  (when (/= (gdp-exc cpu) +exc-none+)
    (i432-deliver-fault cpu))
  nil)

(defun i432-run-sys (cpu max)
  "Run iAPX 432 in system mode until halted, refused/unhandled fault, or MAX steps -> steps run."
  (declare (type gdp cpu) (type (unsigned-byte 32) max))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (loop
      (when (or (/= (gdp-halted cpu) 0) (/= (gdp-exc cpu) +exc-none+) (>= n max))
        (return n))
      (i432-step-sys cpu)
      (setq n (+ n 1)))))
