;;;; sys.lisp - Alpha AXP Internal Processor Registers (EV4/EV5/EV6 & architectural), PS stack banking, and PALcode trap dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AAH] Part II-A ch. 2 & 6, [EV4HRM] ch. 5, [EV5HRM] ch. 5, [EV6HRM] ch. 5,
;;;; [QEMU] target/alpha/sys_helper.c & helper.c (facts only).

(in-package :isa.alpha)

;;; ---- Canonical Architectural IPR indices -----------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +ipr-ps+       #x00)
  (defconstant +ipr-ipl+      #x01)
  (defconstant +ipr-vptb+     #x02)
  (defconstant +ipr-asn+      #x03)
  (defconstant +ipr-palbr+    #x04)
  (defconstant +ipr-exc-addr+ #x05)
  (defconstant +ipr-exc-sum+  #x06)
  (defconstant +ipr-exc-mask+ #x07)
  (defconstant +ipr-mm-stat+  #x08)
  (defconstant +ipr-va+       #x09)
  (defconstant +ipr-va-form+  #x0A)
  (defconstant +ipr-ptbr+     #x0B)
  (defconstant +ipr-ksp+      #x0C)
  (defconstant +ipr-esp+      #x0D)
  (defconstant +ipr-ssp+      #x0E)
  (defconstant +ipr-usp+      #x0F)
  (defconstant +ipr-unique+   #x10)
  (defconstant +ipr-whami+    #x11)
  (defconstant +ipr-sysvalue+ #x12)
  (defconstant +ipr-mces+     #x13)
  (defconstant +ipr-sirr+     #x14)
  (defconstant +ipr-astrr+    #x15)
  (defconstant +ipr-aster+    #x16)
  (defconstant +ipr-fen+      #x17))

;;; ---- PS mode switching & SP banking (KSP/ESP/SSP/USP) ----------------------

(defun alpha-save-sp (cpu cm)
  "Save R30 (SP) into the stack pointer register of mode CM (0=K,1=E,2=S,3=U)."
  (declare (type alpha cpu) (type u8 cm))
  (let ((sp (aref (alpha-r cpu) 30)))
    (case (logand cm 3)
      (0 (setf (alpha-ksp cpu) sp))
      (1 (setf (alpha-esp cpu) sp))
      (2 (setf (alpha-ssp cpu) sp))
      (t (setf (alpha-usp cpu) sp))))
  0)

(defun alpha-load-sp (cpu cm)
  "Load R30 (SP) from the stack pointer register of mode CM (0=K,1=E,2=S,3=U)."
  (declare (type alpha cpu) (type u8 cm))
  (setf (aref (alpha-r cpu) 30)
        (case (logand cm 3)
          (0 (alpha-ksp cpu))
          (1 (alpha-esp cpu))
          (2 (alpha-ssp cpu))
          (t (alpha-usp cpu))))
  0)

(defun alpha-set-ps (cpu new-ps)
  "Update PS (and IPL from bits [2:0] when OSF/generic), banking R30 across CM[4:3] transitions."
  (declare (type alpha cpu) (type u64 new-ps))
  (let ((old-cm (bit-field (alpha-ps cpu) 3 2))
        (new-cm (bit-field new-ps 3 2)))
    (when (/= old-cm new-cm)
      (alpha-save-sp cpu old-cm)
      (alpha-load-sp cpu new-cm))
    (setf (alpha-ps cpu) (logand new-ps #x3F)))
  0)

(defun alpha-va-form (cpu va)
  "Compute Alpha VA_FORM virtual page-table entry address from VPTB and VA."
  (declare (type alpha cpu) (type u64 va))
  (if (= (alpha-va-48 cpu) 0)
      (logior (logand (alpha-vptb cpu) #xFFFFFFFE00000000)
              (logand (ash va -10) #x00000001FFFFFFF8))
      (logior (logand (alpha-vptb cpu) #xFFFFFFC000000000)
              (logand (ash va -10) #x0000003FFFFFFFF8))))

;;; ---- Macro-driven Canonical & Per-Generation (EV4/EV5/EV6) IPR Dispatch ----

(defmacro defalpha-ipr-table (rd-name wr-name fallback-rd fallback-wr &rest entries)
  "Generate IPR read and write functions from (idx read-expr write-expr) descriptors."
  (let ((resolved (mapcar (lambda (e)
                            (list (if (symbolp (first e)) (symbol-value (first e)) (first e))
                                  (second e) (third e)))
                          entries)))
    `(progn
       (defun ,rd-name (cpu idx)
         (declare (type alpha cpu) (type u32 idx))
         (case idx
           ,@(mapcar (lambda (e) `(,(first e) ,(second e))) resolved)
           (t ,fallback-rd)))
       (defun ,wr-name (cpu idx v)
         (declare (type alpha cpu) (type u32 idx) (type u64 v))
         (case idx
           ,@(remove nil (mapcar (lambda (e) (when (third e) `(,(first e) ,(third e)))) resolved))
           (t ,fallback-wr))
         0))))

(defalpha-ipr-table alpha-arch-ipr-read alpha-arch-ipr-write
  (if (< idx +alpha-ipr-count+) (aref (alpha-ipr cpu) idx) 0)
  (when (< idx +alpha-ipr-count+) (setf (aref (alpha-ipr cpu) idx) v))
  (+ipr-ps+       (logior (logandc2 (alpha-ps cpu) 7) (logand (alpha-ipl cpu) 7))
                  (progn (alpha-set-ps cpu v) (setf (alpha-ipl cpu) (logand v 7))))
  (+ipr-ipl+      (alpha-ipl cpu)      (setf (alpha-ipl cpu) (logand v #x1F)))
  (+ipr-vptb+     (alpha-vptb cpu)     (setf (alpha-vptb cpu) v))
  (+ipr-asn+      (alpha-asn cpu)      (setf (alpha-asn cpu) (wrap 8 v)))
  (+ipr-palbr+    (alpha-palbr cpu)    (setf (alpha-palbr cpu) (logandc2 v #x3FFF)))
  (+ipr-exc-addr+ (alpha-exc-addr cpu) (setf (alpha-exc-addr cpu) v))
  (+ipr-exc-sum+  (alpha-exc-sum cpu)  (setf (alpha-exc-sum cpu) 0))
  (+ipr-exc-mask+ (alpha-exc-mask cpu) (setf (alpha-exc-mask cpu) 0))
  (+ipr-mm-stat+  (alpha-mm-stat cpu)  (setf (alpha-mm-stat cpu) v))
  (+ipr-va+       (alpha-va cpu)       (setf (alpha-va cpu) v))
  (+ipr-va-form+  (alpha-va-form cpu (alpha-va cpu)) nil)
  (+ipr-ptbr+     (alpha-ptbr cpu)     (setf (alpha-ptbr cpu) v))
  (+ipr-ksp+      (if (= (bit-field (alpha-ps cpu) 3 2) 0) (aref (alpha-r cpu) 30) (alpha-ksp cpu))
                  (progn (setf (alpha-ksp cpu) v)
                         (when (= (bit-field (alpha-ps cpu) 3 2) 0) (setf (aref (alpha-r cpu) 30) v))))
  (+ipr-esp+      (if (= (bit-field (alpha-ps cpu) 3 2) 1) (aref (alpha-r cpu) 30) (alpha-esp cpu))
                  (progn (setf (alpha-esp cpu) v)
                         (when (= (bit-field (alpha-ps cpu) 3 2) 1) (setf (aref (alpha-r cpu) 30) v))))
  (+ipr-ssp+      (if (= (bit-field (alpha-ps cpu) 3 2) 2) (aref (alpha-r cpu) 30) (alpha-ssp cpu))
                  (progn (setf (alpha-ssp cpu) v)
                         (when (= (bit-field (alpha-ps cpu) 3 2) 2) (setf (aref (alpha-r cpu) 30) v))))
  (+ipr-usp+      (if (= (bit-field (alpha-ps cpu) 3 2) 3) (aref (alpha-r cpu) 30) (alpha-usp cpu))
                  (progn (setf (alpha-usp cpu) v)
                         (when (= (bit-field (alpha-ps cpu) 3 2) 3) (setf (aref (alpha-r cpu) 30) v))))
  (+ipr-unique+   (alpha-unique cpu)   (setf (alpha-unique cpu) v))
  (+ipr-whami+    (alpha-whami cpu)    (setf (alpha-whami cpu) v))
  (+ipr-sysvalue+ (alpha-sysvalue cpu) (setf (alpha-sysvalue cpu) v))
  (+ipr-mces+     (alpha-mces cpu)     (setf (alpha-mces cpu) (logandc2 (alpha-mces cpu) (logand v #x7))))
  (+ipr-sirr+     (alpha-sirr cpu)     (setf (alpha-sirr cpu) (wrap 32 v)))
  (+ipr-astrr+    (alpha-astrr cpu)    (setf (alpha-astrr cpu) (logand v #xF)))
  (+ipr-aster+    (alpha-aster cpu)    (setf (alpha-aster cpu) (logand v #xF)))
  (+ipr-fen+      (alpha-fen cpu)      (setf (alpha-fen cpu) (logand v 1))))

;; Default flat IPR hooks (redefinable by an LLE machine)
(declaim (notinline alpha-ipr-read alpha-ipr-write))
(defun alpha-ipr-read (cpu idx)
  "Read internal processor register IDX on CPU (flat backing store)."
  (declare (type alpha cpu) (type u32 idx))
  (if (< idx +alpha-ipr-count+)
      (aref (alpha-ipr cpu) idx)
      0))

(defun alpha-ipr-write (cpu idx v)
  "Write V to internal processor register IDX on CPU (flat backing store)."
  (declare (type alpha cpu) (type u32 idx) (type u64 v))
  (when (< idx +alpha-ipr-count+)
    (setf (aref (alpha-ipr cpu) idx) v))
  0)

;; EV4 (21064) hardware IPR bank ([EV4HRM] ch. 5)
(defalpha-ipr-table alpha-ev4-ipr-read alpha-ev4-ipr-write
  (alpha-ipr-read cpu idx)
  (alpha-ipr-write cpu idx v)
  (#x00 (alpha-itb-tag-reg cpu) (setf (alpha-itb-tag-reg cpu) v))
  (#x01 0                       (alpha-itb-insert cpu (alpha-itb-tag-reg cpu) v (alpha-asn cpu)))
  (#x04 (alpha-exc-addr cpu)    (setf (alpha-exc-addr cpu) v))
  (#x06 0                       (alpha-itb-ia cpu))
  (#x07 0                       (alpha-itb-iap cpu))
  (#x08 0                       (alpha-itb-is cpu v))
  (#x09 (alpha-ps cpu)          (alpha-set-ps cpu v))
  (#x0A (alpha-exc-sum cpu)     (setf (alpha-exc-sum cpu) 0))
  (#x0B (alpha-palbr cpu)       (setf (alpha-palbr cpu) (logandc2 v #x3FFF)))
  (#x0D (alpha-sirr cpu)        (setf (alpha-sirr cpu) (wrap 32 v)))
  (#x0E (alpha-astrr cpu)       (setf (alpha-astrr cpu) (logand v #xF)))
  (#x12 (alpha-aster cpu)       (setf (alpha-aster cpu) (logand v #xF)))
  (#x24 (alpha-exc-addr cpu)    (progn (setf (alpha-exc-addr cpu) v) (alpha-ipr-write cpu idx v)))
  (#x28 (alpha-mm-stat cpu)     (setf (alpha-mm-stat cpu) v))
  (#x29 (alpha-va cpu)          (setf (alpha-va cpu) v))
  (#x2A 0                       (alpha-dtb-insert cpu (alpha-dtb-tag-reg cpu) v (alpha-asn cpu)))
  (#x2C (alpha-dtb-tag-reg cpu) (setf (alpha-dtb-tag-reg cpu) v))
  (#x2D 0                       (alpha-dtb-ia cpu))
  (#x2E 0                       (alpha-dtb-iap cpu))
  (#x2F 0                       (alpha-dtb-is cpu v))
  (#x31 (alpha-dtb-alt-cm cpu)  (setf (alpha-dtb-alt-cm cpu) (bit-field v 3 2)))
  (#x34 (alpha-va-form cpu (alpha-va cpu)) nil))

;; EV5 (21164) hardware IPR bank ([EV5HRM] ch. 5)
(defalpha-ipr-table alpha-ev5-ipr-read alpha-ev5-ipr-write
  (alpha-ipr-read cpu idx)
  (alpha-ipr-write cpu idx v)
  (#x101 (alpha-itb-tag-reg cpu) (setf (alpha-itb-tag-reg cpu) v))
  (#x102 0                       (alpha-itb-insert cpu (alpha-itb-tag-reg cpu) v (alpha-asn cpu)))
  (#x103 (ash (alpha-asn cpu) 4) (setf (alpha-asn cpu) (bit-field v 4 7)))
  (#x105 0                       (alpha-itb-ia cpu))
  (#x106 0                       (alpha-itb-iap cpu))
  (#x107 0                       (alpha-itb-is cpu v))
  (#x108 (alpha-sirr cpu)        (setf (alpha-sirr cpu) (wrap 32 v)))
  (#x109 (alpha-astrr cpu)       (setf (alpha-astrr cpu) (logand v #xF)))
  (#x10A (alpha-aster cpu)       (setf (alpha-aster cpu) (logand v #xF)))
  (#x10B (alpha-exc-addr cpu)    (progn (setf (alpha-exc-addr cpu) v) (alpha-ipr-write cpu idx v)))
  (#x10C (alpha-exc-sum cpu)     (setf (alpha-exc-sum cpu) 0))
  (#x10D (alpha-exc-mask cpu)    (setf (alpha-exc-mask cpu) 0))
  (#x10E (alpha-palbr cpu)       (setf (alpha-palbr cpu) (logandc2 v #x3FFF)))
  (#x10F (alpha-ps cpu)          (alpha-set-ps cpu v))
  (#x110 (alpha-ipl cpu)         (setf (alpha-ipl cpu) (logand v #x1F)))
  (#x112 (alpha-va-form cpu (alpha-va cpu)) nil)
  (#x113 (alpha-vptb cpu)        (setf (alpha-vptb cpu) v))
  (#x200 (let ((a64 (alpha-asn cpu))) (declare (type u64 a64)) (ash a64 57))
         (setf (alpha-asn cpu) (bit-field v 57 7)))
  (#x201 (alpha-ps cpu)          (alpha-set-ps cpu v))
  (#x202 (alpha-dtb-tag-reg cpu) (setf (alpha-dtb-tag-reg cpu) v))
  (#x203 0                       (alpha-dtb-insert cpu (alpha-dtb-tag-reg cpu) v (alpha-asn cpu)))
  (#x205 (alpha-mm-stat cpu)     (setf (alpha-mm-stat cpu) v))
  (#x206 (alpha-va cpu)          (setf (alpha-va cpu) v))
  (#x207 (alpha-va-form cpu (alpha-va cpu)) nil)
  (#x208 (alpha-vptb cpu)        (setf (alpha-vptb cpu) v))
  (#x209 0                       (alpha-dtb-iap cpu))
  (#x20A 0                       (alpha-dtb-ia cpu))
  (#x20B 0                       (alpha-dtb-is cpu v))
  (#x20C (alpha-dtb-alt-cm cpu)  (setf (alpha-dtb-alt-cm cpu) (bit-field v 3 2))))

;; EV6 (21264) hardware IPR bank ([EV6HRM] ch. 5)
(defalpha-ipr-table alpha-ev6-ipr-read alpha-ev6-ipr-write
  (alpha-ipr-read cpu idx)
  (alpha-ipr-write cpu idx v)
  (#x00 (alpha-itb-tag-reg cpu) (setf (alpha-itb-tag-reg cpu) v))
  (#x01 0                       (alpha-itb-insert cpu (alpha-itb-tag-reg cpu) v (alpha-asn cpu)))
  (#x02 0                       (alpha-itb-iap cpu))
  (#x03 0                       (alpha-itb-ia cpu))
  (#x04 0                       (alpha-itb-is cpu v))
  (#x08 (alpha-exc-addr cpu)    (progn (setf (alpha-exc-addr cpu) v) (alpha-ipr-write cpu idx v)))
  (#x09 (alpha-va-form cpu (alpha-va cpu)) nil)
  (#x0B (alpha-ps cpu)          (alpha-set-ps cpu v))
  (#x0E (alpha-sirr cpu)        (setf (alpha-sirr cpu) (wrap 32 v)))
  (#x0F (alpha-exc-addr cpu)    (progn (setf (alpha-exc-addr cpu) v) (alpha-ipr-write cpu idx v)))
  (#x10 (alpha-palbr cpu)       (setf (alpha-palbr cpu) (logandc2 v #x3FFF)))
  (#x20 (alpha-dtb-tag-reg cpu) (setf (alpha-dtb-tag-reg cpu) v))
  (#x21 0                       (alpha-dtb-insert cpu (alpha-dtb-tag-reg cpu) v (alpha-asn cpu)))
  (#x24 0                       (alpha-dtb-is cpu v))
  (#x25 (let ((a64 (alpha-asn cpu))) (declare (type u64 a64)) (ash a64 56))
        (setf (alpha-asn cpu) (bit-field v 56 8)))
  (#x26 (alpha-dtb-alt-cm cpu)  (setf (alpha-dtb-alt-cm cpu) (bit-field v 3 2)))
  (#x27 (alpha-mm-stat cpu)     (setf (alpha-mm-stat cpu) v))
  (#x2A (alpha-dtb-tag-reg cpu) (setf (alpha-dtb-tag-reg cpu) v))
  (#x2B 0                       (alpha-dtb-insert cpu (alpha-dtb-tag-reg cpu) v (alpha-asn cpu)))
  (#x2C 0                       (alpha-dtb-iap cpu))
  (#x2D 0                       (alpha-dtb-ia cpu))
  (#x2E 0                       (alpha-dtb-is cpu v))
  (#x2F (let ((a64 (alpha-asn cpu))) (declare (type u64 a64)) (ash a64 56))
        (setf (alpha-asn cpu) (bit-field v 56 8))))

(defun alpha-ipr-read-gen (cpu iv idx)
  "Read hardware IPR IDX for chip generation IV (0=EV4, 1=EV5, 2=EV6)."
  (declare (type alpha cpu) (type u8 iv) (type u32 idx))
  (case iv
    (0 (alpha-ev4-ipr-read cpu idx))
    (1 (alpha-ev5-ipr-read cpu idx))
    (t (alpha-ev6-ipr-read cpu idx))))

(defun alpha-ipr-write-gen (cpu iv idx v)
  "Write V to hardware IPR IDX for chip generation IV (0=EV4, 1=EV5, 2=EV6)."
  (declare (type alpha cpu) (type u8 iv) (type u32 idx) (type u64 v))
  (case iv
    (0 (alpha-ev4-ipr-write cpu idx v))
    (1 (alpha-ev5-ipr-write cpu idx v))
    (t (alpha-ev6-ipr-write cpu idx v))))

;;; ---- PALcode Trap & Exception Vector Dispatch ------------------------------

(defmacro defalpha-pal-vectors (&rest pairs)
  `(defun alpha-pal-vector (cpu exc)
     "Return PALcode entry offset from PALBR for pending exception EXC ([AAH] II-A, [QEMU] target/alpha/helper.c)."
     (declare (type alpha cpu) (type u16 exc))
     (case exc
       ,@(mapcar (lambda (p)
                   `(,(if (symbolp (first p)) (symbol-value (first p)) (first p)) ,(second p)))
                 pairs)
       (t #x0E00))))

(defalpha-pal-vectors
  (+exc-mchk+            #x0400)
  (+exc-arith+           #x0500)
  (+exc-interrupt+       #x0600)
  (+exc-acv+             #x0700)
  (+exc-for+             #x0700)
  (+exc-fow+             #x0700)
  (+exc-foe+             #x0700)
  (+exc-dtb-miss-single+ #x0800)
  (+exc-dtb-miss-double+ (if (= (alpha-va-48 cpu) 0) #x0900 #x0A00))
  (+exc-unalign-load+    #x0B00)
  (+exc-unalign-store+   #x0B00)
  (+exc-itb-miss+        #x0C00)
  (+exc-opcdec+          #x0E00)
  (+exc-fen+             #x0F00)
  (+exc-call-pal+
   (let ((fn (alpha-palfn cpu)))
     (if (< fn #x40)
         (+ #x2000 (ash fn 6))
         (+ #x3000 (ash (logand fn #x3F) 6))))))

(defun alpha-deliver-exception (cpu)
  "Deliver pending (ALPHA-EXC CPU) into PALcode: save EXC_ADDR, clear lock, enter PAL mode at PALBR + vector | 1.
Returns 1 if delivered, 0 if no exception was pending."
  (declare (type alpha cpu))
  (let ((exc (alpha-exc cpu)))
    (when (or (= exc 0) (= exc +exc-refused+))
      (return-from alpha-deliver-exception 0))
    (let* ((pc (alpha-pc cpu))
           ;; CALL_PAL and arithmetic traps save PC + 4 as return EXC_ADDR; faults save faulting PC
           (ret-pc (cond ((= exc +exc-call-pal+) (wrap 64 (+ pc 4)))
                         ((= exc +exc-arith+) (alpha-faddr cpu))
                         (t pc)))
           (off (alpha-pal-vector cpu exc))
           (target (logior (wrap 64 (+ (logandc2 (alpha-palbr cpu) #x3FFF) off)) 1)))
      (declare (type u64 pc ret-pc target) (type u32 off))
      (setf (alpha-exc-addr cpu) ret-pc
            (aref (alpha-ipr cpu) +ev4-ipr-exc-addr+) ret-pc
            (aref (alpha-ipr cpu) +ev5-ipr-exc-addr+) ret-pc
            (aref (alpha-ipr cpu) +ev6-ipr-exc-addr+) ret-pc
            (alpha-lock cpu) 0
            (alpha-pc cpu) target
            (alpha-npc cpu) target
            (alpha-exc cpu) 0)
      1)))

(defun alpha-check-interrupts (cpu)
  "Deliver a pending interrupt when outside PAL mode and irq-level > IPL -> 1, else 0."
  (declare (type alpha cpu))
  (if (and (= (logand (alpha-pc cpu) 1) 0)
           (> (alpha-irq-level cpu) (alpha-ipl cpu)))
      (progn
        (setf (alpha-exc cpu) +exc-interrupt+)
        (alpha-deliver-exception cpu))
      0))

(defun alpha-reset-sys (cpu pc palbr)
  "Reset Alpha CPU for system-mode execution at PC with PALcode base PALBR."
  (declare (type alpha cpu) (type u64 pc palbr))
  (setf (alpha-pc cpu) pc
        (alpha-npc cpu) pc
        (alpha-palbr cpu) (logandc2 palbr #x3FFF)
        (alpha-ps cpu) 0
        (alpha-ipl cpu) 7
        (alpha-asn cpu) 0
        (alpha-exc cpu) 0
        (alpha-stop cpu) 0
        (alpha-refused cpu) 0
        (alpha-lock cpu) 0
        (alpha-shadow cpu) 0
        (alpha-fen cpu) 1
        (alpha-mmu-en cpu) 0
        (alpha-irq-level cpu) 0
        (alpha-irq-pending cpu) 0)
  (alpha-itb-ia cpu)
  (alpha-dtb-ia cpu)
  0)
