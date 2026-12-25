;;;; mmu.lisp - CLIPPER C100/C300/C400 dual CAMMU (I-CAMMU & D-CAMMU) 2-level page walk and TLB.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [DS100] pp.38-45 (CAMMU architecture, HTLB, 2-level dynamic translation, protection levels),
;;;; [DS300] (C300 CAMMU & ATE alignment trap), [C400S] (C400 CAMMU register access *(unverified)*):
;;;;   - Dual independent CAMMUs: I-CAMMU (instruction fetch) and D-CAMMU (data load/store).
;;;;   - 4 KiB pages (12-bit offset VA[11:0]); 64-set x 2-way (128-entry) TLB per CAMMU with LRU.
;;;;   - Mapped mode enabled by SSW.M = 1; when SSW.M = 0, PA = VA (unmapped identity translation).
;;;;   - Hardwired pages in mapped mode ([DS100] p.41):
;;;;       Pages 0..3 (#x00000000..#x00003FFF): supervisor-only unmapped low memory (vector table at page 0).
;;;;       Pages 4..7 (#x00004000..#x00007FFF): supervisor-only unmapped I/O space (CAMMU regs at #x4800).
;;;;   - 2-level page table walk (4 KiB aligned tables, 1024 x 4-byte entries each):
;;;;       PDO = S-PDO (supervisor) or U-PDO (user, or supervisor data when SSW.UU = 1).
;;;;       PDE at (PDO & #xFFFFF000) + (VA[31:22] << 2): bit 0 = F (1 = fault/invalid), bits 31:12 = PTO.
;;;;       PTE at (PTO << 12) + (VA[21:12] << 2):
;;;;         bit 0 = F (1 = page fault), bit 1 = R (referenced), bit 2 = D (dirty),
;;;;         bits 6:3 = PL (4-bit protection level), bits 11:9 = ST (system tag), bits 31:12 = RA (PPN).

(in-package :isa.clipper)

;;; ---- CAMMU register indices (memory-mapped CAMMU I/O at #x4800) ---

(defconstant +cammu-d-spdo+  #x00)
(defconstant +cammu-d-updo+  #x01)
(defconstant +cammu-d-fault+ #x02)
(defconstant +cammu-d-ctrl+  #x03)
(defconstant +cammu-d-reset+ #x04)
(defconstant +cammu-i-spdo+  #x08)
(defconstant +cammu-i-updo+  #x09)
(defconstant +cammu-i-fault+ #x0A)
(defconstant +cammu-i-ctrl+  #x0B)
(defconstant +cammu-i-reset+ #x0C)

;;; ---- Protection Level (PL) permission table ([DS100] Table 9) ---------------
;;; Bitmask per PL (0..15): bit 0 = S-R, bit 1 = S-W, bit 2 = S-X,
;;;                         bit 3 = U-R, bit 4 = U-W, bit 5 = U-X.
;;; Entries 14..15 are reserved/implementation-defined *(unverified)*.

(defparameter *clipper-pl-perms*
  (make-array 16 :element-type '(unsigned-byte 8)
                 :initial-contents
                 '(#b000111  ; 0:  S:RWX  U:---
                   #b100111  ; 1:  S:RWX  U:--X
                   #b101111  ; 2:  S:RWX  U:R-X
                   #b111111  ; 3:  S:RWX  U:RWX
                   #b000101  ; 4:  S:R-X  U:---
                   #b100101  ; 5:  S:R-X  U:--X
                   #b101101  ; 6:  S:R-X  U:R-X
                   #b000011  ; 7:  S:RW-  U:---
                   #b001011  ; 8:  S:RW-  U:R--
                   #b011011  ; 9:  S:RW-  U:RW-
                   #b000001  ; 10: S:R--  U:---
                   #b001001  ; 11: S:R--  U:R--
                   #b100100  ; 12: S:--X  U:--X
                   #b000000  ; 13: S:---  U:---
                   #b100011  ; 14: S:RW-  U:--X *(unverified)*
                   #b001111))) ; 15: S:RWX  U:R-- *(unverified)*
(declaim (type (simple-array (unsigned-byte 8) (16)) *clipper-pl-perms*))

(defun clipper-pl-allow-p (pl user-p access)
  "Check Clipper 4-bit PL for USER-P (0=S, 1=U) and ACCESS (0=read, 1=write, 2=exec) -> 1 or 0."
  (declare (type (unsigned-byte 8) pl user-p access))
  (let* ((mask (aref *clipper-pl-perms* (logand pl 15)))
         (bit (+ (if (/= user-p 0) 3 0) access)))
    (declare (type (unsigned-byte 8) mask bit))
    (if (/= (logand mask (ash 1 bit)) 0) 1 0)))

;;; ---- Macro-generated I-CAMMU and D-CAMMU TLB + 2-level walk -----------------

(defmacro defclipper-cammu (kind tag-acc pte-acc ptea-acc lru-acc spdo-acc updo-acc fault-acc
                                 pf-kind rprot-kind wprot-kind is-dcammu)
  "Generate flush, 2-level page walk, and translate routines for I-CAMMU or D-CAMMU."
  (let ((flush-fn (intern (format nil "CLIPPER-~ACAMMU-FLUSH" kind) :isa.clipper))
        (xlate-fn (intern (format nil "CLIPPER-~ACAMMU-TRANSLATE" kind) :isa.clipper)))
    `(progn
       (defun ,flush-fn (cpu user-only)
         "Invalidate CAMMU TLB entries (USER-ONLY=0 flushes all, 1 flushes user-space entries only)."
         (declare (type clipper cpu) (type (unsigned-byte 8) user-only))
         (let ((tags (,tag-acc cpu))
               (ptes (,pte-acc cpu))
               (pteas (,ptea-acc cpu)))
           (dotimes (i 128)
             (when (or (= user-only 0) (/= (logand (aref tags i) 2) 0))
               (setf (aref tags i) 0
                     (aref ptes i) 0
                     (aref pteas i) 0))))
         nil)

       (defun ,xlate-fn (cpu va access)
         "Translate 32-bit VA through CAMMU (ACCESS: 0=read, 1=write, 2=exec) -> 32-bit PA."
         (declare (type clipper cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) access))
         (let* ((ssw (clipper-ssw cpu))
                (mapped (/= (logand ssw +ssw-m+) 0))
                (u-bit (bit-at ssw 30))
                (user-p ,(if is-dcammu
                             `(if (or (/= u-bit 0) (/= (logand ssw +ssw-uu+) 0)) 1 0)
                             `u-bit)))
           (declare (type (unsigned-byte 32) ssw) (type (unsigned-byte 8) u-bit user-p))
           ;; Unmapped mode (SSW.M = 0): direct physical addressing
           (unless mapped
             (return-from ,xlate-fn va))
           ;; Hardwired low pages 0..7 (#x00000000..#x00007FFF): supervisor-only unmapped
           (when (< va #x8000)
             (if (/= user-p 0)
                 (progn
                   (setf (,fault-acc cpu) va)
                   (with-isa (clipper)
                     (if (= access 1)
                         (raise ,wprot-kind :address va)
                         (raise ,rprot-kind :address va)))
                   (return-from ,xlate-fn 0))
                 (return-from ,xlate-fn va)))
           ;; TLB lookup: 64-set x 2-way associative
           (let* ((set (bit-field va 12 6))
                  (base (ash set 1))
                  (want-tag (logior (logand va #xFFFFF000) (if (/= user-p 0) 2 0) 1))
                  (hit-slot -1)
                  (pte 1)
                  (pte-addr 0))
             (declare (type (unsigned-byte 32) set base want-tag pte pte-addr)
                      (type (signed-byte 32) hit-slot))
             (cond
               ((= (aref (,tag-acc cpu) base) want-tag)
                (setq hit-slot base
                      pte (aref (,pte-acc cpu) base)
                      pte-addr (aref (,ptea-acc cpu) base))
                (setf (aref (,lru-acc cpu) set) 1))
               ((= (aref (,tag-acc cpu) (+ base 1)) want-tag)
                (setq hit-slot (+ base 1)
                      pte (aref (,pte-acc cpu) (+ base 1))
                      pte-addr (aref (,ptea-acc cpu) (+ base 1)))
                (setf (aref (,lru-acc cpu) set) 0))
               (t
                ;; 2-level page table walk without side effects until PL check passes
                (with-isa (clipper)
                  (let* ((pdo (logand (if (/= user-p 0) (,updo-acc cpu) (,spdo-acc cpu)) #xFFFFF000))
                         (pde-idx (bit-field va 22 10))
                         (pde-addr (wrap 32 (+ pdo (ash pde-idx 2))))
                         (pde (mem 32 pde-addr)))
                    (declare (type (unsigned-byte 32) pdo pde-idx pde-addr pde))
                    (when (= (logand pde 1) 0)
                      (let* ((pto (logand pde #xFFFFF000))
                             (pte-idx (bit-field va 12 10)))
                        (declare (type (unsigned-byte 32) pto pte-idx))
                        (setq pte-addr (wrap 32 (+ pto (ash pte-idx 2)))
                              pte (mem 32 pte-addr))))))))
             ;; Check page fault (F = 1)
             (when (/= (logand pte 1) 0)
               (setf (,fault-acc cpu) va
                     (clipper-psw cpu) (dpb ,(if is-dcammu 1 4) (byte 4 28) (clipper-psw cpu)))
               (with-isa (clipper) (raise ,pf-kind :address va))
               (return-from ,xlate-fn 0))
             ;; Check protection level (PL in PTE bits 6:3) BEFORE marking R/D or filling TLB
             (let ((pl (bit-field pte 3 4)))
               (declare (type (unsigned-byte 8) pl))
               (when (= (clipper-pl-allow-p pl user-p access) 0)
                 (setf (,fault-acc cpu) va
                       (clipper-psw cpu) (dpb (if (= access 1) 3 2) (byte 4 28) (clipper-psw cpu)))
                 (with-isa (clipper)
                   (if (= access 1)
                       (raise ,wprot-kind :address va)
                       (raise ,rprot-kind :address va)))
                 (return-from ,xlate-fn 0)))
             ;; Update Referenced (bit 1) and Dirty (bit 2, on write) in page table & TLB
             (let ((npte (logior pte 2 (if (= access 1) 4 0))))
               (declare (type (unsigned-byte 32) npte))
               (when (/= npte pte)
                 (with-isa (clipper) (set-mem 32 pte-addr npte))
                 (setq pte npte))
               (if (>= hit-slot 0)
                   ;; Update existing TLB slot in place (no duplicate entry in opposite LRU way)
                   (setf (aref (,pte-acc cpu) hit-slot) pte)
                   (let* ((way (aref (,lru-acc cpu) set))
                          (slot (+ base (logand way 1))))
                     (declare (type (unsigned-byte 8) way) (type (unsigned-byte 32) slot))
                     (setf (aref (,tag-acc cpu) slot) want-tag
                           (aref (,pte-acc cpu) slot) pte
                           (aref (,ptea-acc cpu) slot) pte-addr
                           (aref (,lru-acc cpu) set) (logxor (logand way 1) 1)))))
             (logior (logand pte #xFFFFF000) (logand va #x00000FFF))))))))

(defclipper-cammu d clipper-dtlb-tag clipper-dtlb-pte clipper-dtlb-ptea clipper-dtlb-lru
                  clipper-dc-spdo clipper-dc-updo clipper-dc-fault
                  :d-page-fault :d-rprot :d-wprot t)

(defclipper-cammu i clipper-itlb-tag clipper-itlb-pte clipper-itlb-ptea clipper-itlb-lru
                  clipper-ic-spdo clipper-ic-updo clipper-ic-fault
                  :i-page-fault :i-xprot :i-xprot nil)

;;; ---- CAMMU Control Register Interface (Memory-Mapped at #x4800) ------------

(defun clipper-cammu-read (cpu reg)
  "Read 32-bit CAMMU register REG (0..4 = D-CAMMU, 8..12 = I-CAMMU)."
  (declare (type clipper cpu) (type (unsigned-byte 8) reg))
  (case (logand reg #x0F)
    (#x00 (clipper-dc-spdo cpu))
    (#x01 (clipper-dc-updo cpu))
    (#x02 (clipper-dc-fault cpu))
    (#x03 (clipper-dc-ctrl cpu))
    (#x04 (clipper-dc-reset cpu))
    (#x08 (clipper-ic-spdo cpu))
    (#x09 (clipper-ic-updo cpu))
    (#x0A (clipper-ic-fault cpu))
    (#x0B (clipper-ic-ctrl cpu))
    (#x0C (clipper-ic-reset cpu))
    (t 0)))

(defun clipper-cammu-write (cpu reg val)
  "Write 32-bit VAL to CAMMU register REG; flushes TLB on PDO/Reset writes ([DS100] p.42)."
  (declare (type clipper cpu) (type (unsigned-byte 8) reg) (type (unsigned-byte 32) val))
  (let ((v (wrap 32 val)))
    (case (logand reg #x0F)
      (#x00 (setf (clipper-dc-spdo cpu) (logand v #xFFFFF000))
            (clipper-dcammu-flush cpu 0))
      (#x01 (setf (clipper-dc-updo cpu) (logand v #xFFFFF000))
            (clipper-dcammu-flush cpu 1))
      (#x02 (setf (clipper-dc-fault cpu) v))
      (#x03 (setf (clipper-dc-ctrl cpu) v))
      (#x04 (setf (clipper-dc-reset cpu) v)
            (clipper-dcammu-flush cpu 0))
      (#x08 (setf (clipper-ic-spdo cpu) (logand v #xFFFFF000))
            (clipper-icammu-flush cpu 0))
      (#x09 (setf (clipper-ic-updo cpu) (logand v #xFFFFF000))
            (clipper-icammu-flush cpu 1))
      (#x0A (setf (clipper-ic-fault cpu) v))
      (#x0B (setf (clipper-ic-ctrl cpu) v))
      (#x0C (setf (clipper-ic-reset cpu) v)
            (clipper-icammu-flush cpu 0))
      (t nil)))
  nil)

;;; ---- System-Mode CAMMU-Translated Memory Accessors --------------------------

(defun clipper-sys-load (cpu bits va)
  "System-mode little-endian load of BITS (8/16/32/64) from VA via D-CAMMU (and C300 ATE check)."
  (declare (type clipper cpu) (type (unsigned-byte 8) bits) (type (unsigned-byte 32) va))
  (when (/= (clipper-exc cpu) +exc-none+)
    (return-from clipper-sys-load 0))
  (let ((bytes (ash bits -3)))
    (when (and (> bytes 1)
               (/= (logand (clipper-dc-ctrl cpu) +cammu-ctrl-ate+) 0)
               (/= (logand va (- bytes 1)) 0))
      (setf (clipper-dc-fault cpu) va)
      (with-isa (clipper) (raise :align :address va))
      (return-from clipper-sys-load 0))
    (let ((pa (clipper-dcammu-translate cpu va 0)))
      (if (/= (clipper-exc cpu) +exc-none+)
          0
          ;; Memory-mapped CAMMU register window at #x00004800..#x000048FF
          (if (and (= bits 32) (>= pa #x4800) (< pa #x4840))
              (clipper-cammu-read cpu (wrap 8 (ash (- pa #x4800) -2)))
              (with-isa (clipper)
                (case bits
                  (8  (mem 8 pa))
                  (16 (mem 16 pa))
                  (32 (mem 32 pa))
                  (t  (mem 64 pa)))))))))

(defun clipper-sys-store (cpu bits va val)
  "System-mode little-endian store of BITS (8/16/32/64) VAL to VA via D-CAMMU (and C300 ATE check)."
  (declare (type clipper cpu) (type (unsigned-byte 8) bits)
           (type (unsigned-byte 32) va) (type (unsigned-byte 64) val))
  (when (/= (clipper-exc cpu) +exc-none+)
    (return-from clipper-sys-store nil))
  (let ((bytes (ash bits -3)))
    (when (and (> bytes 1)
               (/= (logand (clipper-dc-ctrl cpu) +cammu-ctrl-ate+) 0)
               (/= (logand va (- bytes 1)) 0))
      (setf (clipper-dc-fault cpu) va)
      (with-isa (clipper) (raise :align :address va))
      (return-from clipper-sys-store nil))
    (let ((pa (clipper-dcammu-translate cpu va 1)))
      (when (= (clipper-exc cpu) +exc-none+)
        (if (and (= bits 32) (>= pa #x4800) (< pa #x4840))
            (clipper-cammu-write cpu (wrap 8 (ash (- pa #x4800) -2)) (wrap 32 val))
            (with-isa (clipper)
              (case bits
                (8  (set-mem 8 pa (wrap 8 val)))
                (16 (set-mem 16 pa (wrap 16 val)))
                (32 (set-mem 32 pa (wrap 32 val)))
                (t  (set-mem 64 pa val))))))))
  nil)

(defun clipper-sys-fetch16 (cpu va)
  "Fetch 16-bit instruction parcel at VA through I-CAMMU."
  (declare (type clipper cpu) (type (unsigned-byte 32) va))
  (let ((pa (clipper-icammu-translate cpu va 2)))
    (if (/= (clipper-exc cpu) +exc-none+)
        0
        (with-isa (clipper) (mem 16 pa)))))
