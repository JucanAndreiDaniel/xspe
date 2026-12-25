;;;; pal.lisp - CALL_PAL, PAL mode (PC<0>), and the PALcode hardware opcodes (HW_MFPR, HW_LD, HW_MTPR, HW_REI, HW_ST).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PALcode (privileged architecture library) is the software of a
;;;; machine's firmware or operating system that runs in PAL mode (PC<0> = 1)
;;;; with the chip's own instructions (HW_MFPR, HW_LD, HW_MTPR, HW_REI, HW_ST)
;;;; and internal processor registers [AAH] 6 [EV4HRM] [EV5HRM] [EV6HRM].
;;;; Its OS interface differs by operating system (OpenVMS, Tru64 UNIX, Linux,
;;;; Windows NT); the description hard-wires no OS PALcode.
;;;;
;;;; CALL_PAL fn [AAH] 6: a function of 0-#x3F (privileged) or #x80-#xBF
;;;; (unprivileged) raises :call-pal with palfn set; any other function raises
;;;; :illegal (OPCDEC). In an HLE build the step advances pc and calls
;;;; (alpha-pal-hook cpu); in an LLE build (or without a build model) the
;;;; exception stays pending for the machine.
;;;;
;;;; PAL-only opcodes (#x19, #x1B, #x1D, #x1E, #x1F):
;;;;   Outside PAL mode (PC<0> = 0): each raises :illegal (OPCDEC).
;;;;   Inside PAL mode (PC<0> = 1), resolved per model generation (:implver):
;;;;
;;;;   0x19 HW_MFPR (pal19):
;;;;     EV4 (21064): Ra <- IPR[palfn<7:0>]  (bits <7:5> = /p /a /i bank, <4:0> = index)
;;;;     EV5 (21164): Ra <- IPR[palfn<15:0>] (Ibox #x100.., PALtemp #x140..#x157, Mbox #x200..)
;;;;     EV6 (21264): Ra <- IPR[palfn<15:8>] (bits <7:0> = scoreboard mask)
;;;;
;;;;   0x1D HW_MTPR (pal1d):
;;;;     EV4: IPR[palfn<7:0>]  <- Rb  (binutils encodes Ra = Rb)
;;;;     EV5: IPR[palfn<15:0>] <- Rb  (binutils encodes Ra = Rb)
;;;;     EV6: IPR[palfn<15:8>] <- Rb  (Ra = R31)
;;;;
;;;;   0x1B HW_LD (pal1b) / 0x1F HW_ST (pal1f):
;;;;     EV4: 12-bit signed disp <11:0>, bit 12 = quad, bit 13 = /r, bit 14 = /a, bit 15 = /p
;;;;     EV5: 10-bit signed disp <9:0>, bit 10 = lock/cond, bit 11 = /v, bit 12 = quad,
;;;;          bit 13 = /w, bit 14 = /a, bit 15 = /p
;;;;     EV6: 12-bit signed disp <11:0>, bit 12 = quad, bits <15:13> = mode
;;;;          (0 phys, 1 phys-lock/cond, 2 vpte/virt, 4 virt, 5 virt/w, 6 virt/a, 7 virt/wa)
;;;;
;;;;   0x1E HW_REI / HW_RET (pal1e):
;;;;     Clears the lock flag and branches to target with bit 1 cleared (bit 0 sets new PAL mode):
;;;;     EV4: target = IPR[+ev4-ipr-exc-addr+] (#x24)
;;;;     EV5: target = IPR[+ev5-ipr-exc-addr+] (#x10B)  (bit 14 = /stall)
;;;;     EV6: target = Rb                               (bits <15:14> = hint, bit 13 = /stall)

(in-package :isa.alpha)

;; (alpha-ipr-read, alpha-ipr-write, alpha-ipr-read-gen, alpha-ipr-write-gen live in sys.lisp)

(defmacro pal-mode-guard (&body body)
  "run BODY only when PC<0> = 1 (PAL mode); otherwise raise :illegal (OPCDEC)"
  `(if (= (logand (insn-pc) 1) 0)
       (raise :illegal)
       (progn ,@body)))

(defmacro hw-ld-body (ra va quad locked phys alt)
  "load 32-bit sign-extended or 64-bit value from VA into RA (physical when PHYS, else MMU-translated), setting lock when LOCKED"
  `(let ((a ,va))
     (if ,quad (aligned-check 64 a :load) (aligned-check 32 a :load))
     (let ((pa (if (or ,phys (= (alpha-mmu-en cpu) 0))
                   a
                   (let ((cm (if ,alt (alpha-dtb-alt-cm cpu) (bit-field (alpha-ps cpu) 3 2))))
                     (alpha-mmu-translate cpu a 0 cm 1)))))
       (when (/= (alpha-exc cpu) 0) (return-from alpha-sem 0))
       (if ,quad
           (let ((v (mem 64 pa)))
             (when ,locked
               (set-reg lock 1)
               (set-reg lock-addr (logandc2 pa (- (model-value :lock-range) 1))))
             (set-reg r ,ra v))
           (let ((v (mem 32 pa)))
             (when ,locked
               (set-reg lock 1)
               (set-reg lock-addr (logandc2 pa (- (model-value :lock-range) 1))))
             (set-reg-ext r ,ra 32 v :sign))))))

(defmacro hw-st-body (ra va quad cond phys alt)
  "store 32-bit or 64-bit RA to VA (physical when PHYS, else MMU-translated), or conditional store when COND"
  `(let ((a ,va))
     (if ,quad (aligned-check 64 a :store) (aligned-check 32 a :store))
     (let ((pa (if (or ,phys (= (alpha-mmu-en cpu) 0))
                   a
                   (let ((cm (if ,alt (alpha-dtb-alt-cm cpu) (bit-field (alpha-ps cpu) 3 2))))
                     (alpha-mmu-translate cpu a 1 cm 1)))))
       (when (/= (alpha-exc cpu) 0) (return-from alpha-sem 0))
       (if ,cond
           (progn
             (if (and (= (reg lock) 1)
                      (= (logandc2 pa (- (model-value :lock-range) 1)) (reg lock-addr)))
                 (progn
                   (if ,quad
                       (set-mem 64 pa (reg r ,ra))
                       (set-mem 32 pa (wrap 32 (reg r ,ra))))
                   (set-reg r ,ra 1))
                 (set-reg r ,ra 0))
             (set-reg lock 0))
           (progn
             (when (and (= (reg lock) 1)
                        (= (logandc2 pa (- (model-value :lock-range) 1)) (reg lock-addr)))
               (set-reg lock 0))
             (if ,quad
                 (set-mem 64 pa (reg r ,ra))
                 (set-mem 32 pa (wrap 32 (reg r ,ra)))))))))

(defalpha call_pal (:doc "Call Privileged Architecture Library") (:shadow-end t)
  (if (or (< palfn #x40) (and (>= palfn #x80) (< palfn #xC0)))
      (progn (setf (alpha-palfn cpu) palfn)
             (raise :call-pal))
      (raise :illegal)))

(defalpha pal19 (:doc "Move From Processor Register (HW_MFPR, PAL mode only)")
  (pal-mode-guard
    (let ((ra (ldb (byte 5 21) palfn))
          (idx (model-case
                 ((:ev4 :ev45) (ldb (byte 8 0) palfn))
                 ((:ev5 :ev56 :pca56) (ldb (byte 16 0) palfn))
                 (t (ldb (byte 8 8) palfn)))))
      (set-reg r ra (alpha-ipr-read-gen cpu (model-value :implver) idx)))))

(defalpha pal1b (:doc "Hardware Load (HW_LD, PAL mode only)")
  (pal-mode-guard
    (let ((ra (ldb (byte 5 21) palfn))
          (rb (ldb (byte 5 16) palfn))
          (quad (/= (logand palfn #x1000) 0)))
      (model-case
        ((:ev4 :ev45)
         (hw-ld-body ra (wrap 64 (+ (reg r rb) (sext 12 (ldb (byte 12 0) palfn)))) quad nil
                     (/= (logand palfn #x8000) 0) (/= (logand palfn #x4000) 0)))
        ((:ev5 :ev56 :pca56)
         (hw-ld-body ra (wrap 64 (+ (reg r rb) (sext 10 (ldb (byte 10 0) palfn)))) quad
                     (/= (logand palfn #x0400) 0)
                     (/= (logand palfn #x8000) 0) (/= (logand palfn #x4000) 0)))
        (t
         (let ((mode (ldb (byte 3 13) palfn)))
           (hw-ld-body ra (wrap 64 (+ (reg r rb) (sext 12 (ldb (byte 12 0) palfn)))) quad
                       (= mode 1) (< mode 2) (>= mode 6))))))))

(defalpha pal1d (:doc "Move To Processor Register (HW_MTPR, PAL mode only)")
  (pal-mode-guard
    (let ((rb (ldb (byte 5 16) palfn))
          (idx (model-case
                 ((:ev4 :ev45) (ldb (byte 8 0) palfn))
                 ((:ev5 :ev56 :pca56) (ldb (byte 16 0) palfn))
                 (t (ldb (byte 8 8) palfn)))))
      (alpha-ipr-write-gen cpu (model-value :implver) idx (reg r rb)))))

(defalpha pal1e (:doc "Return from Exception or Interrupt / PALcode (HW_REI / HW_RET, PAL mode only)")
  (:shadow-end t)
  (pal-mode-guard
    (let ((target (model-case
                    ((:ev4 :ev45) (alpha-ipr-read-gen cpu 0 +ev4-ipr-exc-addr+))
                    ((:ev5 :ev56 :pca56) (alpha-ipr-read-gen cpu 1 +ev5-ipr-exc-addr+))
                    (t (reg r (ldb (byte 5 16) palfn))))))
      (set-reg lock 0)
      (branch-to (logandc2 target 2)))))

(defalpha pal1f (:doc "Hardware Store (HW_ST, PAL mode only)")
  (pal-mode-guard
    (let ((ra (ldb (byte 5 21) palfn))
          (rb (ldb (byte 5 16) palfn))
          (quad (/= (logand palfn #x1000) 0)))
      (model-case
        ((:ev4 :ev45)
         (hw-st-body ra (wrap 64 (+ (reg r rb) (sext 12 (ldb (byte 12 0) palfn)))) quad nil
                     (/= (logand palfn #x8000) 0) (/= (logand palfn #x4000) 0)))
        ((:ev5 :ev56 :pca56)
         (hw-st-body ra (wrap 64 (+ (reg r rb) (sext 10 (ldb (byte 10 0) palfn)))) quad
                     (/= (logand palfn #x0400) 0)
                     (/= (logand palfn #x8000) 0) (/= (logand palfn #x4000) 0)))
        (t
         (let ((mode (ldb (byte 3 13) palfn)))
           (hw-st-body ra (wrap 64 (+ (reg r rb) (sext 12 (ldb (byte 12 0) palfn)))) quad
                       (= mode 1) (< mode 2) (>= mode 6))))))))

;; the machine's PAL hook (header): defined again by a machine's HLE layer
(declaim (notinline alpha-pal-hook))
(defun alpha-pal-hook (cpu)
  "the PALcode function (alpha-palfn cpu) on CPU; this one, without a machine, refuses"
  (declare (type alpha cpu))
  (setf (alpha-refused cpu) +refused-no-pal+
        (alpha-stop cpu) 3)
  0)
