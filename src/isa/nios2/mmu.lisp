;;;; mmu.lisp - Nios II control register dispatch, software-managed TLB MMU and MPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NIOS2PRG] chapter 3 (Control Registers, MMU, MPU) and QEMU's documented
;;;; Nios II MMU/MPU behaviour [QEMU]:
;;;;   - MMU (active when nios2-mmu-en != 0):
;;;;       0x00000000-0x7FFFFFFF  User partition (user/supervisor, TLB-translated)
;;;;       0x80000000-0xBFFFFFFF  Kernel partition (supervisor only, TLB-translated)
;;;;       0xC0000000-0xDFFFFFFF  Kernel unmapped cached (supervisor only, PA = VA & #x1FFFFFFF)
;;;;       0xE0000000-0xFFFFFFFF  Kernel unmapped IO (supervisor only, PA = VA & #x1FFFFFFF)
;;;;     Software-managed 256-entry (16 sets x 16 ways) 4 KiB page TLB controlled via
;;;;     PTEADDR (ctl8), TLBACC (ctl9) and TLBMISC (ctl10).
;;;;   - MPU (active when nios2-mmu-en == 0 and CONFIG.PE [ctl13 bit 0] == 1):
;;;;     32 instruction regions (D=0) + 32 data regions (D=1) configured via MPUBASE (ctl14)
;;;;     and MPUACC (ctl15), matched by (VA & MASK) == (BASE & MASK) with highest index priority.

(in-package :isa.nios2)

;;; ---- TLB & MPU management helpers -----------------------------------------

(defun n2-tlb-flush (cpu)
  "Invalidate all 256 Nios II TLB entries."
  (declare (type nios2 cpu))
  (dotimes (i 256)
    (setf (aref (nios2-tlb-tag cpu) i) 0
          (aref (nios2-tlb-pid cpu) i) 0
          (aref (nios2-tlb-data cpu) i) 0))
  nil)

(defun n2-tlb-write (cpu tlbacc)
  "Write TLB[set][way] from PTEADDR.VPN, TLBMISC.PID/WAY and TLBACC; auto-increment WAY."
  (declare (type nios2 cpu) (type (unsigned-byte 32) tlbacc))
  (let* ((ctl (nios2-ctl cpu))
         (pteaddr (aref ctl +ctl-pteaddr+))
         (tlbmisc (aref ctl +ctl-tlbmisc+))
         (vpn (bit-field pteaddr 2 20))
         (set (logand vpn 15))
         (way (bit-field tlbmisc 20 4))
         (pid (bit-field tlbmisc 4 14))
         (idx (logior (ash set 4) way))
         (next-way (logand (+ way 1) 15)))
    (declare (type (unsigned-byte 32) pteaddr tlbmisc vpn)
             (type (unsigned-byte 16) pid idx)
             (type (unsigned-byte 8) set way next-way))
    ;; tlb-tag stores (VPN << 12) | 1 (bit 0 = valid)
    (setf (aref (nios2-tlb-tag cpu) idx) (logior (ash vpn 12) 1)
          (aref (nios2-tlb-pid cpu) idx) pid
          (aref (nios2-tlb-data cpu) idx) (logand tlbacc #x01FFFFFF)
          (aref ctl +ctl-tlbmisc+) (dpb next-way (byte 4 20) tlbmisc)))
  nil)

(defun n2-tlb-read (cpu tlbmisc-val)
  "Read TLB[set][way] into TLBACC, PTEADDR.VPN and TLBMISC.PID (on WRCTL TLBMISC with RD=1)."
  (declare (type nios2 cpu) (type (unsigned-byte 32) tlbmisc-val))
  (let* ((ctl (nios2-ctl cpu))
         (pteaddr (aref ctl +ctl-pteaddr+))
         (vpn (bit-field pteaddr 2 20))
         (set (logand vpn 15))
         (way (bit-field tlbmisc-val 20 4))
         (idx (logior (ash set 4) way))
         (tag (aref (nios2-tlb-tag cpu) idx))
         (epn (bit-field tag 12 20))
         (pid (aref (nios2-tlb-pid cpu) idx))
         (data (aref (nios2-tlb-data cpu) idx)))
    (declare (type (unsigned-byte 32) pteaddr vpn tag epn data)
             (type (unsigned-byte 16) pid idx)
             (type (unsigned-byte 8) set way))
    (setf (aref ctl +ctl-tlbacc+) data
          (aref ctl +ctl-pteaddr+) (logior (logand pteaddr #xFFC00000) (ash epn 2))
          ;; Clear RD (bit 19) and write entry PID into bits [17:4]
          (aref ctl +ctl-tlbmisc+) (dpb pid (byte 14 4) (logandc2 tlbmisc-val #x00080000))))
  nil)

(defun n2-mpu-rw (cpu acc-val)
  "Handle WRCTL MPUACC: WR(bit 0) writes region INDEX; RD(bit 1) reads region INDEX."
  (declare (type nios2 cpu) (type (unsigned-byte 32) acc-val))
  (let* ((ctl (nios2-ctl cpu))
         (mpubase (aref ctl +ctl-mpubase+))
         (is-data (bit-at mpubase 0))
         (idx (bit-field mpubase 1 5))
         (base-bits (logand mpubase #xFFFFFFC0)))
    (declare (type (unsigned-byte 32) mpubase base-bits)
             (type (unsigned-byte 8) is-data idx))
    (cond
      ((/= (bit-at acc-val 0) 0)
       (let ((mask-bits (logand acc-val #xFFFFFFFC)))
         (if (/= is-data 0)
             (setf (aref (nios2-mpu-dbase cpu) idx) base-bits
                   (aref (nios2-mpu-dmask cpu) idx) mask-bits)
             (setf (aref (nios2-mpu-ibase cpu) idx) base-bits
                   (aref (nios2-mpu-imask cpu) idx) mask-bits))
         (setf (aref ctl +ctl-mpuacc+) (logandc2 acc-val 3))))
      ((/= (bit-at acc-val 1) 0)
       (let ((rb (if (/= is-data 0) (aref (nios2-mpu-dbase cpu) idx) (aref (nios2-mpu-ibase cpu) idx)))
             (rm (if (/= is-data 0) (aref (nios2-mpu-dmask cpu) idx) (aref (nios2-mpu-imask cpu) idx))))
         (setf (aref ctl +ctl-mpubase+) (logior (logand rb #xFFFFFFC0) (logand mpubase #x3F))
               (aref ctl +ctl-mpuacc+) (logandc2 rm 3))))
      (t
       (setf (aref ctl +ctl-mpuacc+) (logandc2 acc-val 3)))))
  nil)

;;; ---- Declarative control register table macro (RDCTL / WRCTL) -------------

(defmacro def-n2-ctl-table (&body entries)
  "Generate N2-CTL-READ and N2-CTL-WRITE from a declarative control register table.
   Each entry is (idx-const &key read write mask ro)."
  `(progn
     (defun n2-ctl-read (cpu idx)
       "Read Nios II control register ctl[IDX] ([NIOS2PRG] RDCTL)."
       (declare (type nios2 cpu) (type (unsigned-byte 8) idx))
       (let ((i (logand idx 31))
             (ctl (nios2-ctl cpu)))
         (declare (type (unsigned-byte 8) i))
         (cond
           ,@(loop for e in entries
                   for rf = (getf (rest e) :read)
                   when rf
                     collect `((= i ,(first e)) ,rf))
           (t (aref ctl i)))))
     (defun n2-ctl-write (cpu idx val)
       "Write VAL to Nios II control register ctl[IDX] ([NIOS2PRG] WRCTL)."
       (declare (type nios2 cpu) (type (unsigned-byte 8) idx) (type (unsigned-byte 32) val))
       (let ((i (logand idx 31))
             (v (wrap 32 val))
             (ctl (nios2-ctl cpu)))
         (declare (type (unsigned-byte 8) i) (type (unsigned-byte 32) v))
         (cond
           ,@(loop for e in entries
                   for pl = (rest e)
                   for wf = (getf pl :write)
                   for m = (getf pl :mask)
                   for ro = (getf pl :ro)
                   collect `((= i ,(first e))
                             ,(cond
                                (ro nil)
                                (wf wf)
                                (m `(setf (aref ctl i) (logand v ,m)))
                                (t `(setf (aref ctl i) v)))))
           (t (setf (aref ctl i) v))))
       nil)))

(def-n2-ctl-table
  (+ctl-status+    :mask #x00FFFFFF)
  (+ctl-estatus+   :mask #x00FFFFFF)
  (+ctl-bstatus+   :mask #x00FFFFFF)
  (+ctl-ienable+)
  (+ctl-ipending+  :ro t)
  (+ctl-cpuid+     :ro t)
  (+ctl-exception+ :ro t)
  (+ctl-pteaddr+   :mask #xFFFFFFFC)
  (+ctl-tlbacc+    :write (let ((masked (logand v #x01FFFFFF)))
                            (setf (aref ctl +ctl-tlbacc+) masked)
                            (when (/= (bit-at (aref ctl +ctl-tlbmisc+) 18) 0)
                              (n2-tlb-write cpu masked))))
  (+ctl-tlbmisc+   :write (if (/= (bit-at v 19) 0)
                              (n2-tlb-read cpu (logand v #x00FFFFFF))
                              (setf (aref ctl +ctl-tlbmisc+) (logand v #x00F7FFF0))))
  (+ctl-badaddr+   :ro t)
  (+ctl-config+    :mask #x00000003)
  (+ctl-mpubase+   :mask #xFFFFFFFF)
  (+ctl-mpuacc+    :write (n2-mpu-rw cpu v)))

;;; ---- MMU & MPU translation ------------------------------------------------

(defun n2-record-tlb-fault (cpu va acc perm-p code)
  "Populate BADADDR, PTEADDR.VPN, TLBMISC.{D,PERM,BAD,DBL} and set nios2-exc = CODE."
  (declare (type nios2 cpu) (type (unsigned-byte 32) va)
           (type (unsigned-byte 8) acc perm-p code))
  (let* ((ctl (nios2-ctl cpu))
         (status (aref ctl +ctl-status+))
         (eh (bit-at status 2))
         (pteaddr (aref ctl +ctl-pteaddr+))
         (tlbmisc (aref ctl +ctl-tlbmisc+))
         (vpn (bit-field va 12 20)))
    (declare (type (unsigned-byte 32) status pteaddr tlbmisc vpn)
             (type (unsigned-byte 8) eh))
    (setf (aref ctl +ctl-badaddr+) va)
    ;; Update PTEADDR.VPN and TLBMISC flags when not already in EH (or record DBL on miss)
    (if (= eh 0)
        (setf (aref ctl +ctl-pteaddr+) (logior (logand pteaddr #xFFC00000) (ash vpn 2))
              (aref ctl +ctl-tlbmisc+)
              (logior (logandc2 tlbmisc #x0F)
                      (if (= acc 2) 0 1)           ; D
                      (if (/= perm-p 0) 2 0)       ; PERM
                      4))                           ; BAD
        (setf (aref ctl +ctl-tlbmisc+)
              (logior (logandc2 tlbmisc #x0F)
                      (if (= acc 2) 0 1)
                      (if (/= perm-p 0) 2 0)
                      4
                      (if (= perm-p 0) 8 0))))     ; DBL
    (setf (nios2-exc cpu) code))
  nil)

(defun n2-mpu-perm-ok (is-data perm user acc)
  "Check 3-bit Nios II MPU permission PERM for USER (0/1) and ACC (0=load, 1=store, 2=fetch) -> 1/0."
  (declare (type (unsigned-byte 8) is-data perm user acc))
  (if (= is-data 0)
      ;; Instruction regions: 0=none, 1=S:X, 2=S:X/U:X
      (case perm
        (1 (b2i (= user 0)))
        (2 1)
        (t 0))
      ;; Data regions: 0=none, 1=S:R, 2=S:RW, 4=S:R/U:R, 5=S:RW/U:R, 6=S:RW/U:RW
      (if (= user 0)
          (case perm
            ((1 4) (b2i (= acc 0)))
            ((2 5 6) 1)
            (t 0))
          (case perm
            ((4 5) (b2i (= acc 0)))
            (6 1)
            (t 0)))))

(defun n2-mpu-check (cpu va acc)
  "Check Nios II MPU regions for VA and ACC (0=load, 1=store, 2=fetch). Sets nios2-exc on fault."
  (declare (type nios2 cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) acc))
  (let* ((is-data (if (= acc 2) 0 1))
         (user (bit-at (aref (nios2-ctl cpu) +ctl-status+) 1))
         (bases (if (/= is-data 0) (nios2-mpu-dbase cpu) (nios2-mpu-ibase cpu)))
         (masks (if (/= is-data 0) (nios2-mpu-dmask cpu) (nios2-mpu-imask cpu)))
         (found 32)
         (perm 0))
    (declare (type (unsigned-byte 8) is-data user found perm))
    ;; Highest-numbered matching region wins ([NIOS2PRG] MPU region priority)
    (dotimes (i 32)
      (let* ((mword (aref masks i))
             (m (logand mword #xFFFFFFC0))
             (b (logand (aref bases i) #xFFFFFFC0)))
        (declare (type (unsigned-byte 32) mword m b))
        (when (and (/= m 0) (= (logand va m) (logand b m)))
          (setq found i
                perm (bit-field mword 2 3)))))
    (if (and (< found 32) (/= (n2-mpu-perm-ok is-data perm user acc) 0))
        va
        (progn
          (setf (aref (nios2-ctl cpu) +ctl-badaddr+) va
                (nios2-exc cpu) (if (= acc 2) +exc-mpu-insn+ +exc-mpu-data+))
          0))))

(defun n2-mmu-translate (cpu va acc)
  "Translate virtual address VA for ACC (0=load, 1=store, 2=fetch).
   Uses software-managed TLB when mmu-en != 0, MPU when CONFIG.PE = 1, else flat."
  (declare (type nios2 cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) acc))
  (let ((ctl (nios2-ctl cpu)))
    (cond
      ((/= (nios2-mmu-en cpu) 0)
       (let ((user (bit-at (aref ctl +ctl-status+) 1)))
         (declare (type (unsigned-byte 8) user))
         (cond
           ;; Kernel unmapped partitions (kseg0/kseg1: 0xC0000000..0xFFFFFFFF)
           ((>= va #xC0000000)
            (if (/= user 0)
                (progn
                  (setf (aref ctl +ctl-badaddr+) va
                        (nios2-exc cpu) (if (= acc 2) +exc-sup-insn+ +exc-sup-data+))
                  0)
                (logand va #x1FFFFFFF)))
           ;; Kernel paged partition (0x80000000..0xBFFFFFFF): supervisor only
           ((and (>= va #x80000000) (/= user 0))
            (setf (aref ctl +ctl-badaddr+) va
                  (nios2-exc cpu) (if (= acc 2) +exc-sup-insn+ +exc-sup-data+))
            0)
           ;; TLB lookup in 16-set x 16-way table (4 KiB pages)
           (t
            (let* ((vpn (bit-field va 12 20))
                   (set (logand vpn 15))
                   (pid (bit-field (aref ctl +ctl-tlbmisc+) 4 14))
                   (want-tag (logior (ash vpn 12) 1))
                   (hit 16))
              (declare (type (unsigned-byte 32) vpn want-tag)
                       (type (unsigned-byte 16) pid)
                       (type (unsigned-byte 8) set hit))
              (dotimes (w 16)
                (when (= hit 16)
                  (let* ((idx (logior (ash set 4) w))
                         (tag (aref (nios2-tlb-tag cpu) idx))
                         (data (aref (nios2-tlb-data cpu) idx)))
                    (when (and (= tag want-tag)
                               (or (/= (bit-at data 20) 0)
                                   (= (aref (nios2-tlb-pid cpu) idx) pid)))
                      (setq hit w)))))
              (if (= hit 16)
                  (progn
                    (n2-record-tlb-fault cpu va acc 0 +exc-tlb-miss+)
                    0)
                  (let* ((idx (logior (ash set 4) hit))
                         (data (aref (nios2-tlb-data cpu) idx))
                         (ok (case acc
                               (0 (bit-at data 23))   ; R
                               (1 (bit-at data 22))   ; W
                               (t (bit-at data 21))))) ; X
                    (if (= ok 0)
                        (progn
                          (n2-record-tlb-fault cpu va acc 1
                            (case acc
                              (0 +exc-tlb-rperm+)
                              (1 +exc-tlb-wperm+)
                              (t +exc-tlb-xperm+)))
                          0)
                        (logior (wrap 32 (ash (logand data #xFFFFF) 12))
                                (logand va #xFFF))))))))))
      ;; MPU mode (CONFIG.PE = bit 0)
      ((/= (logand (aref ctl +ctl-config+) 1) 0)
       (n2-mpu-check cpu va acc))
      ;; Flat physical memory
      (t va))))

;;; ---- Virtual memory load/store/fetch wrappers -----------------------------

(defmacro define-n2-vmem (bits)
  (let ((ld (intern (format nil "N2-VLOAD~D" bits) :isa.nios2))
        (st (intern (format nil "N2-VSTORE~D" bits) :isa.nios2))
        (align-mask (1- (/ bits 8))))
    `(progn
       (defun ,ld (cpu va)
         (declare (type nios2 cpu) (type (unsigned-byte 32) va))
         ,@(when (> align-mask 0)
             `((when (/= (logand va ,align-mask) 0)
                 (setf (aref (nios2-ctl cpu) +ctl-badaddr+) va
                       (nios2-exc cpu) +exc-unaligned+)
                 (return-from ,ld 0))))
         (let ((pa (n2-mmu-translate cpu va 0)))
           (if (= (nios2-exc cpu) 0)
               (n2-load ,bits pa)
               0)))
       (defun ,st (cpu va val)
         (declare (type nios2 cpu) (type (unsigned-byte 32) va val))
         ,@(when (> align-mask 0)
             `((when (/= (logand va ,align-mask) 0)
                 (setf (aref (nios2-ctl cpu) +ctl-badaddr+) va
                       (nios2-exc cpu) +exc-unaligned+)
                 (return-from ,st nil))))
         (let ((pa (n2-mmu-translate cpu va 1)))
           (when (= (nios2-exc cpu) 0)
             (n2-store ,bits pa (wrap ,bits val))))
         nil))))

(define-n2-vmem 8)
(define-n2-vmem 16)
(define-n2-vmem 32)

(defun n2-vfetch16 (cpu va)
  "Fetch 16-bit halfword at VA through MMU/MPU."
  (declare (type nios2 cpu) (type (unsigned-byte 32) va))
  (when (/= (logand va 1) 0)
    (setf (aref (nios2-ctl cpu) +ctl-badaddr+) va
          (nios2-exc cpu) +exc-unaligned-dst+)
    (return-from n2-vfetch16 0))
  (let ((pa (n2-mmu-translate cpu va 2)))
    (if (= (nios2-exc cpu) 0)
        (n2-load 16 pa)
        0)))

(defun n2-vfetch32 (cpu va)
  "Fetch 32-bit word at VA through MMU/MPU."
  (declare (type nios2 cpu) (type (unsigned-byte 32) va))
  (when (/= (logand va 3) 0)
    (setf (aref (nios2-ctl cpu) +ctl-badaddr+) va
          (nios2-exc cpu) +exc-unaligned-dst+)
    (return-from n2-vfetch32 0))
  (let ((pa (n2-mmu-translate cpu va 2)))
    (if (= (nios2-exc cpu) 0)
        (n2-load 32 pa)
        0)))
