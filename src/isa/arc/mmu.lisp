;;;; mmu.lisp - Synopsys ARC MMUv3/v4 JTLB translation and TLBCOMMAND operations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [ARCISA] ARCv2 / ARC 700 MMUv3/v4 Programmer's Reference:
;;;;   - PID (#x409): T (bit 31) MMU enable, ASID[7:0].
;;;;   - TLBPD0 (#x405): VPN[31:shift], SZ (bit 10: 0=normal 8KiB/4KiB, 1=2MiB superpage),
;;;;                     V (bit 9: valid), G (bit 8: global), ASID[7:0].
;;;;   - TLBPD1 (#x406): PPN[31:shift], R_K(6), W_K(5), X_K(4), R_U(3), W_U(2), X_U(1), FC(0).
;;;;   - TLBINDEX (#x407): E (bit 31: lookup error), RC (bit 30: duplicate), INDEX[7:0].
;;;;   - TLBCOMMAND (#x408): 1=TLBWrite, 2=TLBRead, 3=TLBGetIndex, 4=TLBProbe,
;;;;                         5=TLBWriteNI, 6=TLBIVUTLB.
;;;;   - 256-entry JTLB organised as 64 sets x 4 ways; kernel addresses >= #x80000000
;;;;     are direct-mapped in kernel mode and fault in user mode.

(in-package :isa.arc)

(defconstant +tlbpd0-g+ #x00000100)
(defconstant +tlbpd0-v+ #x00000200)
(defconstant +tlbpd0-sz+ #x00000400)
(defconstant +tlbpd1-xu+ #x00000002)
(defconstant +tlbpd1-wu+ #x00000004)
(defconstant +tlbpd1-ru+ #x00000008)
(defconstant +tlbpd1-xk+ #x00000010)
(defconstant +tlbpd1-wk+ #x00000020)
(defconstant +tlbpd1-rk+ #x00000040)
(defconstant +tlbidx-err+ #x80000000)
(defconstant +tlbidx-dup+ #x40000000)
(defconstant +pid-enable+ #x80000000)

(defun arc-mmu-flush (cpu)
  "Invalidate all 256 JTLB entries."
  (declare (type arc cpu))
  (let ((pd0 (arc-tlb-pd0 cpu))
        (pd1 (arc-tlb-pd1 cpu)))
    (dotimes (i 256)
      (setf (aref pd0 i) 0
            (aref pd1 i) 0)))
  (setf (arc-tlb-rr cpu) 0)
  0)

(defun arc-tlb-entry-match-p (entry-pd0 vpn-va asid page-shift)
  "Return 1 if valid JTLB ENTRY-PD0 matches VPN-VA and ASID (or G=1), else 0."
  (declare (type (unsigned-byte 32) entry-pd0 vpn-va)
           (type (unsigned-byte 8) asid page-shift))
  (if (= (logand entry-pd0 +tlbpd0-v+) 0)
      0
      (let* ((super (/= (logand entry-pd0 +tlbpd0-sz+) 0))
             (sh (if super 21 page-shift))
             (vpn-mask (wrap 32 (ash #xFFFFFFFF sh)))
             (asid-ok (or (/= (logand entry-pd0 +tlbpd0-g+) 0)
                          (= (logand entry-pd0 #xFF) asid))))
        (declare (type (unsigned-byte 8) sh)
                 (type (unsigned-byte 32) vpn-mask))
        (if (and asid-ok (= (logand entry-pd0 vpn-mask) (logand vpn-va vpn-mask)))
            1
            0))))

(defun arc-tlb-exec-cmd (cpu cmd)
  "Execute MMUv3/v4 TLBCOMMAND value CMD (1..6)."
  (declare (type arc cpu) (type (unsigned-byte 32) cmd))
  (let* ((op (logand cmd #xFF))
         (shift (arc-mmu-page-shift cpu))
         (pd0-arr (arc-tlb-pd0 cpu))
         (pd1-arr (arc-tlb-pd1 cpu))
         (idx (logand (arc-tlbindex cpu) #xFF)))
    (declare (type (unsigned-byte 8) op shift)
             (type (unsigned-byte 32) idx))
    (cond
      ;; TLBWrite (1) / TLBWriteNI (5)
      ((or (= op +tlb-cmd-write+) (= op +tlb-cmd-writeni+))
       (setf (aref pd0-arr idx) (arc-tlbpd0 cpu)
             (aref pd1-arr idx) (arc-tlbpd1 cpu)))
      ;; TLBRead (2)
      ((= op +tlb-cmd-read+)
       (setf (arc-tlbpd0 cpu) (aref pd0-arr idx)
             (arc-tlbpd1 cpu) (aref pd1-arr idx)))
      ;; TLBGetIndex (3): find matching entry in set, else allocate via round-robin
      ((= op +tlb-cmd-getindex+)
       (let* ((qpd0 (arc-tlbpd0 cpu))
              (asid (logand qpd0 #xFF))
              (set-idx (logand (ash qpd0 (- shift)) #x3F))
              (base (ash set-idx 2))
              (found -1))
         (declare (type (unsigned-byte 32) qpd0 set-idx base)
                  (type (unsigned-byte 8) asid)
                  (type (signed-byte 32) found))
         (dotimes (w 4)
           (let ((slot (+ base w)))
             (when (= (arc-tlb-entry-match-p (aref pd0-arr slot) qpd0 asid shift) 1)
               (setq found slot))))
         (if (>= found 0)
             (setf (arc-tlbindex cpu) (wrap 32 found))
             (let* ((way (logand (arc-tlb-rr cpu) 3))
                    (slot (+ base way)))
               (setf (arc-tlb-rr cpu) (logand (+ way 1) 3)
                     (arc-tlbindex cpu) slot)))))
      ;; TLBProbe (4): search set for VPN + ASID/G match
      ((= op +tlb-cmd-probe+)
       (let* ((qpd0 (arc-tlbpd0 cpu))
              (asid (logand qpd0 #xFF))
              (set-idx (logand (ash qpd0 (- shift)) #x3F))
              (base (ash set-idx 2))
              (hits 0)
              (last-hit 0))
         (declare (type (unsigned-byte 32) qpd0 set-idx base last-hit)
                  (type (unsigned-byte 8) asid hits))
         (dotimes (w 4)
           (let ((slot (+ base w)))
             (when (= (arc-tlb-entry-match-p (aref pd0-arr slot) qpd0 asid shift) 1)
               (setq hits (+ hits 1)
                     last-hit slot))))
         (cond
           ((= hits 1) (setf (arc-tlbindex cpu) last-hit))
           ((> hits 1) (setf (arc-tlbindex cpu) (logior +tlbidx-err+ +tlbidx-dup+ last-hit)))
           (t          (setf (arc-tlbindex cpu) +tlbidx-err+)))))
      ;; TLBIVUTLB (6): uTLBs are not separately cached
      ((= op +tlb-cmd-ivutlb+) nil)
      (t nil)))
  0)

(defun arc-mmu-perm-ok-p (pd1 user-p access)
  "Check TLBPD1 permission bits for USER-P (0=kernel, 1=user) and ACCESS (0=read, 1=write, 2=exec)."
  (declare (type (unsigned-byte 32) pd1) (type (unsigned-byte 8) user-p access))
  (let ((bit (if (/= user-p 0)
                 (cond ((= access 2) +tlbpd1-xu+)
                       ((= access 1) +tlbpd1-wu+)
                       (t +tlbpd1-ru+))
                 (cond ((= access 2) +tlbpd1-xk+)
                       ((= access 1) +tlbpd1-wk+)
                       (t +tlbpd1-rk+)))))
    (declare (type (unsigned-byte 32) bit))
    (if (/= (logand pd1 bit) 0) 1 0)))

(defun arc-mmu-translate (cpu va access)
  "Translate virtual address VA for ACCESS (0=read, 1=write, 2=exec).
   When PID.T=0 returns VA unchanged. On miss/fault sets EFA=VA and raises :itlb-miss/:dtlb-miss/:protection."
  (declare (type arc cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) access))
  (let ((pid (arc-pid cpu)))
    (declare (type (unsigned-byte 32) pid))
    (if (= (logand pid +pid-enable+) 0)
        va
        (let ((user-p (bit-at (arc-status cpu) 7)))
          (declare (type (unsigned-byte 8) user-p))
          (if (>= va #x80000000)
              ;; Untranslated kernel direct window [0x80000000, 0xFFFFFFFF]
              (if (/= user-p 0)
                  (progn
                    (setf (arc-efa cpu) va
                          (arc-trap-param cpu) access)
                    (with-isa (arc32) (raise :protection))
                    0)
                  va)
              ;; Translated window [0x00000000, 0x7FFFFFFF]: search set in 256-entry JTLB
              (let* ((shift (arc-mmu-page-shift cpu))
                     (asid (logand pid #xFF))
                     (set-idx (logand (ash va (- shift)) #x3F))
                     (base (ash set-idx 2))
                     (pd0-arr (arc-tlb-pd0 cpu))
                     (pd1-arr (arc-tlb-pd1 cpu))
                     (found -1)
                     (hit-pd0 0)
                     (hit-pd1 0))
                (declare (type (unsigned-byte 8) shift asid)
                         (type (unsigned-byte 32) set-idx base hit-pd0 hit-pd1)
                         (type (signed-byte 32) found))
                ;; First probe indexed set for normal pages
                (dotimes (w 4)
                  (let* ((slot (+ base w))
                         (epd0 (aref pd0-arr slot)))
                    (when (= (arc-tlb-entry-match-p epd0 va asid shift) 1)
                      (setq found slot hit-pd0 epd0 hit-pd1 (aref pd1-arr slot)))))
                ;; Fallback scan for 2 MiB superpages (SZ=1) placed in any set
                (when (< found 0)
                  (let ((i 0))
                    (declare (type (unsigned-byte 32) i))
                    (loop while (and (< i 256) (< found 0))
                          do (let ((epd0 (aref pd0-arr i)))
                               (when (and (/= (logand epd0 +tlbpd0-sz+) 0)
                                          (= (arc-tlb-entry-match-p epd0 va asid shift) 1))
                                 (setq found i hit-pd0 epd0 hit-pd1 (aref pd1-arr i))))
                             (setq i (+ i 1)))))
                (cond
                  ((< found 0)
                   (setf (arc-efa cpu) va
                         (arc-trap-param cpu) access)
                   (with-isa (arc32)
                     (if (= access 2) (raise :itlb-miss) (raise :dtlb-miss)))
                   0)
                  ((= (arc-mmu-perm-ok-p hit-pd1 user-p access) 0)
                   (setf (arc-efa cpu) va
                         (arc-trap-param cpu) access)
                   (with-isa (arc32) (raise :protection))
                   0)
                  (t
                   (let* ((sh (if (/= (logand hit-pd0 +tlbpd0-sz+) 0) 21 shift))
                          (off-mask (wrap 32 (- (ash 1 sh) 1)))
                          (ppn-mask (wrap 32 (lognot off-mask))))
                     (logior (logand hit-pd1 ppn-mask) (logand va off-mask)))))))))))
