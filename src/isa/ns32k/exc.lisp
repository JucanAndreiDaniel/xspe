;;;; exc.lisp - NS32000 trap and exception delivery.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; When INTBASE is non-zero, non-fatal traps dispatch through the Series 32000
;;;; Interrupt Dispatch Table at INTBASE + 4*vector (pushing PSR, MOD, PC and
;;;; loading the external procedure descriptor). When INTBASE is 0 (the default
;;;; in standalone tests), traps stop the CPU with the exception code recorded
;;;; in NS32K-EXC.

(in-package :isa.ns32k)

(defun ns32k-exc-vector (code)
  "Series 32000 trap vector index in INTBASE table (slots 4..10)"
  (declare (type (unsigned-byte 8) code))
  (cond ((= code +exc-fpu+)     4)  ; FPU
        ((= code +exc-priv+)    5)  ; ILL (privileged in user mode)
        ((= code +exc-svc+)     6)  ; SVC
        ((= code +exc-dvz+)     7)  ; DVZ
        ((= code +exc-flg+)     8)  ; FLG
        ((= code +exc-bpt+)     9)  ; BPT
        ((= code +exc-illegal+) 11) ; UND
        (t                      11)))

(defun ns32k-sys-vector (cpu code)
  "Hardware Series 32000 Interrupt Dispatch Table slot index ([NS32KPRM]):
  0=INT, 1=NMI, 2=ABT, 3=SLV(FPU), 4=ILL(priv), 5=SVC, 6=DVZ, 7=FLG, 8=BPT, 9=TRC, 10=UND, 14=DBG, 16..255=vectored IRQ."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) code))
  (cond ((= code +exc-int+)     (ns32k-irq-vec cpu))
        ((= code +exc-nmi+)     1)
        ((= code +exc-abt+)     2)
        ((= code +exc-fpu+)     3)
        ((= code +exc-priv+)    4)
        ((= code +exc-svc+)     5)
        ((= code +exc-dvz+)     6)
        ((= code +exc-flg+)     7)
        ((= code +exc-bpt+)     8)
        ((= code +exc-trc+)     9)
        ((= code +exc-illegal+) 10)
        ((= code +exc-dbg+)     14)
        (t                      10)))

(defmacro define-ns32k-exc-model (m)
  (let ((del-sys (ns32k-sym m 'deliver-sys-exc))
        (del     (ns32k-sym m 'deliver-exc)))
    `(with-ns32k-model-mem ,m
       (defun ,del-sys (cpu code)
         "Deliver Series 32000 trap/interrupt CODE through Interrupt Dispatch Table at INTBASE + 4*vec.
Switches to Supervisor Mode and ISP (SP0), pushes PSR/MOD/PC, loads handler MOD/SB/PC."
         (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) code))
         (let ((ib (ns32k-intbase cpu)))
           (declare (type (unsigned-byte 32) ib))
           (if (= code +exc-refused+)
               (setf (ns32k-stop cpu) 2)
               (let* ((vec (ns32k-sys-vector cpu code))
                      (old-psr (ns32k-psr cpu))
                      (old-mod (ns32k-mod cpu))
                      ;; TRC, INT, NMI save next PC; synchronous faults/traps save PC
                      (save-pc (if (or (= code +exc-trc+) (= code +exc-int+) (= code +exc-nmi+))
                                   (ns32k-npc cpu)
                                   (ns32k-pc cpu))))
                 (declare (type (unsigned-byte 8) vec) (type (unsigned-byte 16) old-psr old-mod)
                          (type (unsigned-byte 32) save-pc))
                 ;; Switch to Supervisor Mode (U=0), ISP (S=0), clear T, P, I before pushing and reading IDT
                 (setf (ns32k-psr cpu)
                       (logand old-psr (logand #xFFFF (lognot (logior +psr-u+ +psr-s+ +psr-t+ +psr-p+ +psr-i+))))
                       (ns32k-stop cpu) 0
                       (ns32k-exc cpu) 0)
                 (ns32k-push16 cpu old-psr)
                 (ns32k-push16 cpu old-mod)
                 (ns32k-push32 cpu save-pc)
                 (let* ((desc (ns32k-r32 cpu (n32 (+ ib (n32 (* (the (unsigned-byte 32) vec) 4))))))
                        (new-mod (logand desc #xFFFF))
                        (off (logand (ash desc -16) #xFFFF))
                        (new-sb (ns32k-r32 cpu (the (unsigned-byte 32) new-mod)))
                        (new-pb (ns32k-r32 cpu (n32 (+ (the (unsigned-byte 32) new-mod) 8)))))
                   (declare (type (unsigned-byte 32) desc new-sb new-pb) (type (unsigned-byte 16) new-mod off))
                   (setf (ns32k-mod cpu) new-mod
                         (ns32k-sb cpu) new-sb
                         (ns32k-pc cpu) (n32 (+ new-pb off))
                         (ns32k-npc cpu) (ns32k-pc cpu))))))
         0)

       (defun ,del (cpu code)
         (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) code))
         (let ((ib (ns32k-intbase cpu)))
           (if (or (= code +exc-refused+) (= ib 0))
               (setf (ns32k-stop cpu) (if (= code +exc-refused+) 2 1))
               (let* ((vec (ns32k-exc-vector code))
                      (desc (ns32k-r32 cpu (n32 (+ ib (n32 (* vec 4))))))
                      (new-mod (logand desc #xFFFF))
                      (off (logand (ash desc -16) #xFFFF))
                      (old-psr (ns32k-psr cpu))
                      (old-mod (ns32k-mod cpu))
                      (save-pc (ns32k-pc cpu)))
                 (setf (ns32k-psr cpu) (logand old-psr (logand #xFFFF (lognot (logior +psr-u+ +psr-s+ +psr-t+ +psr-p+ +psr-i+)))))
                 (ns32k-push16 cpu old-psr)
                 (ns32k-push16 cpu old-mod)
                 (ns32k-push32 cpu save-pc)
                 (setf (ns32k-mod cpu) new-mod
                       (ns32k-sb cpu) (ns32k-r32 cpu (the (unsigned-byte 32) new-mod))
                       (ns32k-pc cpu) (n32 (+ (ns32k-r32 cpu (n32 (+ new-mod 8))) off))
                       (ns32k-npc cpu) (ns32k-pc cpu)
                       (ns32k-exc cpu) 0))))
         0))))

(defmacro define-ns32k-excs ()
  `(progn ,@(mapcar (lambda (m) `(define-ns32k-exc-model ,m)) (ns32k-models))))
(define-ns32k-excs)
