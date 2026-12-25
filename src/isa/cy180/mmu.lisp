;;;; mmu.lisp - CDC Cyber 180 Virtual State MMU: Ring 1..15 protection, Key/Lock access, Segment Descriptor & Page Table walker, and 64-entry TLB.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C180VS] ch. 2 (Ring-based protection 1..15, Access Key vs Segment Lock)
;;;;     and ch. 3 (48-bit PVA -> Segment Descriptor -> Page Table -> Real Address).
;;;;   - Exact descriptor/PTE bit field positions are normalized for xspe *(unverified
;;;;     against internal Cyber 180 model-specific hardware page table hash formats)*:
;;;;     Segment Descriptor (16 bytes at stba + seg*16):
;;;;       Word 0: Valid[63] | Paged[62] | Lock[61:46] | ReadRing[43:40] |
;;;;               WriteRing[39:36] | ExecRing[35:32] | Limit[31:0]
;;;;       Word 1: Base[47:0] (physical base if Paged=0, or Page Table phys base if Paged=1)
;;;;     Page Table Entry (8 bytes at pt_base + vpn*8):
;;;;       Word 0: Valid[63] | Dirty[62] | Accessed[61] | R[60] | W[59] | X[58] | PPN[47:12]

(in-package :isa.cy180)

;;; ---- TLB Management --------------------------------------------------------

(defun cy180-tlb-flush (cpu)
  "Invalidate all 64 entries of the Cyber 180 virtual-address TLB."
  (declare (type cy180 cpu))
  (let ((tags (cy180-tlb-tag cpu))
        (vals (cy180-tlb-val cpu))
        (locks (cy180-tlb-lock cpu))
        (lims (cy180-tlb-lim cpu))
        (perms (cy180-tlb-perm cpu))
        (ptes (cy180-tlb-pte cpu)))
    (dotimes (i +cy180-tlb-sets+)
      (setf (aref tags i) 0
            (aref vals i) 0
            (aref locks i) 0
            (aref lims i) 0
            (aref perms i) 0
            (aref ptes i) 0)))
  nil)

(defun cy180-tlb-inv (cpu pva)
  "Invalidate the TLB entry matching 48-bit PVA."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pva))
  (let* ((sh (cy180-page-shift cpu))
         (seg (cy180-pva-seg pva))
         (off (cy180-pva-off pva))
         (idx (logand (logxor seg (ash off (- sh))) 63)))
    (declare (type (unsigned-byte 8) sh) (type (unsigned-byte 16) seg)
             (type (unsigned-byte 32) off idx))
    (setf (aref (cy180-tlb-tag cpu) idx) 0))
  nil)

;;; ---- Ring & Key/Lock Helpers ([C180VS] ch. 2) ------------------------------

(defun cy180-cur-ring (cpu)
  "Current executing ring (1..15 from P[47:44]; Monitor mode or ring 0 treated as Ring 1)."
  (declare (type cy180 cpu))
  (let ((r (cy180-pva-ring (cy180-p cpu))))
    (declare (type (unsigned-byte 8) r))
    (if (or (/= (cy180-mon cpu) 0) (= r 0))
        (the (unsigned-byte 8) +cy180-ring-mon+)
        (the (unsigned-byte 8) r))))

(defun cy180-effective-ring (cpu pva)
  "Effective access ring = max(current ring, PVA ring), preventing privilege escalation via pointer."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pva))
  (let ((cr (cy180-cur-ring cpu))
        (pr (cy180-pva-ring pva)))
    (declare (type (unsigned-byte 8) cr pr))
    (when (= pr 0) (setq pr +cy180-ring-mon+))
    (the (unsigned-byte 8) (if (> cr pr) cr pr))))

(defun cy180-make-seg-desc (valid paged lock r-ring w-ring x-ring limit)
  "Build Word 0 of a 128-bit Cyber 180 Segment Descriptor."
  (declare (type (unsigned-byte 8) valid paged r-ring w-ring x-ring)
           (type (unsigned-byte 16) lock) (type (unsigned-byte 32) limit))
  (the (unsigned-byte 64)
       (logior (ash (logand valid 1) 63)
               (ash (logand paged 1) 62)
               (ash (logand lock #xFFFF) 46)
               (ash (logand r-ring 15) 40)
               (ash (logand w-ring 15) 36)
               (ash (logand x-ring 15) 32)
               (wrap 32 limit))))

(defun cy180-make-pte (valid r-ok w-ok x-ok ppn-addr)
  "Build a 64-bit Cyber 180 Page Table Entry with PPN aligned to 4 KiB+."
  (declare (type (unsigned-byte 8) valid r-ok w-ok x-ok)
           (type (unsigned-byte 64) ppn-addr))
  (the (unsigned-byte 64)
       (logior (ash (logand valid 1) 63)
               (ash (logand r-ok 1) 60)
               (ash (logand w-ok 1) 59)
               (ash (logand x-ok 1) 58)
               (logand ppn-addr #x0000FFFFFFFFF000))))

;;; ---- Segment Descriptor & Page Table Walker ([C180VS] ch. 3) ---------------

(defun cy180-mmu-fault (cpu pva exc-kind)
  "Record faulting PVA and raise segment/page/protection exception."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pva) (type (unsigned-byte 8) exc-kind))
  (setf (cy180-fault-pva cpu) (wrap 48 pva)
        (cy180-exc cpu) exc-kind)
  nil)

(defun cy180-mmu-translate (cpu pva access)
  "Translate 48-bit PVA for ACCESS (0=read, 1=write, 2=exec) -> 32-bit physical byte address.
Enforces segment bounds, 16-bit Key/Lock matching, Ring 1..15 brackets, and 2-stage
Segment Descriptor + Page Table walk with 64-entry TLB caching."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pva) (type (unsigned-byte 8) access))
  (let* ((seg (cy180-pva-seg pva))
         (off (cy180-pva-off pva))
         (sh (cy180-page-shift cpu))
         (page-mask (- (ash 1 sh) 1))
         (ppn-mask (logand #x0000FFFFFFFFFFFF (lognot (the (unsigned-byte 64) page-mask))))
         (eff-ring (cy180-effective-ring cpu pva))
         (mon (cy180-mon cpu))
         (vpn (ash off (- sh)))
         (tlb-idx (logand (logxor seg vpn) 63))
         (want-tag (logior (ash 1 63)
                           (ash (logand (cy180-asid cpu) #x7FFF) 48)
                           (ash (logand seg #xFFF) 36)
                           (logand vpn #xFFFFFFFFF)))
         (tag (aref (cy180-tlb-tag cpu) tlb-idx)))
    (declare (type (unsigned-byte 16) seg)
             (type (unsigned-byte 32) off page-mask vpn tlb-idx)
             (type (unsigned-byte 8) sh eff-ring mon)
             (type (unsigned-byte 64) ppn-mask want-tag tag))
    ;; Fast path: 64-entry TLB hit (verifies segment limit, 16-bit Key/Lock, Ring brackets, and Dirty bit)
    (when (= tag want-tag)
      (let* ((base-pa (aref (cy180-tlb-val cpu) tlb-idx))
             (lock (aref (cy180-tlb-lock cpu) tlb-idx))
             (lim (aref (cy180-tlb-lim cpu) tlb-idx))
             (perm (aref (cy180-tlb-perm cpu) tlb-idx))
             (rr (bit-field perm 8 4))
             (wr (bit-field perm 4 4))
             (xr (bit-field perm 0 4)))
        (declare (type (unsigned-byte 64) base-pa)
                 (type (unsigned-byte 16) lock perm)
                 (type (unsigned-byte 32) lim)
                 (type (unsigned-byte 8) rr wr xr))
        (when (> off lim)
          (cy180-mmu-fault cpu pva +exc-seg-fault+)
          (return-from cy180-mmu-translate (the (unsigned-byte 32) 0)))
        (when (and (= mon 0) (/= lock 0) (/= lock (cy180-key cpu)))
          (cy180-mmu-fault cpu pva +exc-prot-fault+)
          (return-from cy180-mmu-translate (the (unsigned-byte 32) 0)))
        (let ((ok (or (/= mon 0)
                      (cond ((= access +cy180-acc-read+)  (<= eff-ring rr))
                            ((= access +cy180-acc-write+) (<= eff-ring wr))
                            (t                            (<= eff-ring xr))))))
          (unless ok
            (cy180-mmu-fault cpu pva +exc-prot-fault+)
            (return-from cy180-mmu-translate (the (unsigned-byte 32) 0))))
        ;; On write hit to a clean paged TLB entry, write Dirty (and Accessed) back to in-memory PTE
        (when (and (= access +cy180-acc-write+) (= (bit-at perm 12) 0))
          (let* ((pte-addr (aref (cy180-tlb-pte cpu) tlb-idx))
                 (pte (with-isa (cy180) (mem 64 pte-addr)))
                 (new-pte (logior pte (ash 1 61) (ash 1 62))))
            (declare (type (unsigned-byte 32) pte-addr) (type (unsigned-byte 64) pte new-pte))
            (when (/= new-pte pte)
              (with-isa (cy180) (set-mem 64 pte-addr new-pte)))
            (setf (aref (cy180-tlb-perm cpu) tlb-idx) (logior perm (ash 1 12)))))
        (return-from cy180-mmu-translate
          (the (unsigned-byte 32) (wrap 32 (+ base-pa (logand off page-mask)))))))
    ;; Stage 1: Segment Descriptor lookup at stba + seg * 16
    (when (and (> (cy180-stlen cpu) 0) (>= seg (cy180-stlen cpu)))
      (cy180-mmu-fault cpu pva +exc-seg-fault+)
      (return-from cy180-mmu-translate (the (unsigned-byte 32) 0)))
    (let* ((sd-addr (wrap 32 (+ (cy180-stba cpu) (* seg 16))))
           (sd0 (with-isa (cy180) (mem 64 sd-addr)))
           (sd1 (with-isa (cy180) (mem 64 (wrap 32 (+ sd-addr 8)))))
           (valid (bit-at sd0 63))
           (paged (bit-at sd0 62))
           (lock (bit-field sd0 46 16))
           (rr (bit-field sd0 40 4))
           (wr (bit-field sd0 36 4))
           (xr (bit-field sd0 32 4))
           (limit (wrap 32 sd0))
           (base (wrap 48 sd1)))
      (declare (type (unsigned-byte 32) sd-addr limit)
               (type (unsigned-byte 64) sd0 sd1 base)
               (type (unsigned-byte 8) valid paged rr wr xr)
               (type (unsigned-byte 16) lock))
      (when (or (= valid 0) (> off limit))
        (cy180-mmu-fault cpu pva +exc-seg-fault+)
        (return-from cy180-mmu-translate (the (unsigned-byte 32) 0)))
      ;; Key/Lock protection check (Monitor mode bypasses lock)
      (when (and (= mon 0) (/= lock 0) (/= lock (cy180-key cpu)))
        (cy180-mmu-fault cpu pva +exc-prot-fault+)
        (return-from cy180-mmu-translate (the (unsigned-byte 32) 0)))
      ;; Ring bracket check (1 = most privileged, 15 = least privileged)
      (let ((ring-ok (or (/= mon 0)
                         (cond ((= access +cy180-acc-read+)  (<= eff-ring rr))
                               ((= access +cy180-acc-write+) (<= eff-ring wr))
                               (t                            (<= eff-ring xr))))))
        (unless ring-ok
          (cy180-mmu-fault cpu pva +exc-prot-fault+)
          (return-from cy180-mmu-translate (the (unsigned-byte 32) 0))))
      ;; Stage 2: Direct segment vs Page Table walk
      (if (= paged 0)
          (let ((pa (wrap 32 (+ base off)))
                (page-base (wrap 48 (+ base (logand off (logxor #xFFFFFFFF page-mask))))))
            (declare (type (unsigned-byte 32) pa) (type (unsigned-byte 64) page-base))
            ;; Store exact unmasked byte base for this page so non-page-aligned segment bases stay exact
            (setf (aref (cy180-tlb-tag cpu) tlb-idx) want-tag
                  (aref (cy180-tlb-val cpu) tlb-idx) page-base
                  (aref (cy180-tlb-lock cpu) tlb-idx) lock
                  (aref (cy180-tlb-lim cpu) tlb-idx) limit
                  (aref (cy180-tlb-perm cpu) tlb-idx) (logior (ash 1 12) (ash rr 8) (ash wr 4) xr)
                  (aref (cy180-tlb-pte cpu) tlb-idx) 0)
            (the (unsigned-byte 32) pa))
          (let* ((pt-base (if (/= base 0) base (cy180-ptba cpu)))
                 (pte-addr (wrap 32 (+ pt-base (* vpn 8))))
                 (pte (with-isa (cy180) (mem 64 pte-addr)))
                 (p-valid (bit-at pte 63))
                 (p-r (bit-at pte 60))
                 (p-w (bit-at pte 59))
                 (p-x (bit-at pte 58))
                 (ppn (logand pte ppn-mask)))
            (declare (type (unsigned-byte 64) pt-base pte ppn)
                     (type (unsigned-byte 32) pte-addr)
                     (type (unsigned-byte 8) p-valid p-r p-w p-x))
            (when (or (= p-valid 0)
                      (and (> (cy180-ptlen cpu) 0) (>= vpn (cy180-ptlen cpu))))
              (cy180-mmu-fault cpu pva +exc-page-fault+)
              (return-from cy180-mmu-translate (the (unsigned-byte 32) 0)))
            (let ((perm-ok (or (/= mon 0)
                               (cond ((= access +cy180-acc-read+)  (/= p-r 0))
                                     ((= access +cy180-acc-write+) (/= p-w 0))
                                     (t                            (/= p-x 0))))))
              (unless perm-ok
                (cy180-mmu-fault cpu pva +exc-prot-fault+)
                (return-from cy180-mmu-translate (the (unsigned-byte 32) 0))))
            ;; Mark Accessed (and Dirty on write) in PTE
            (let ((new-pte (logior pte (ash 1 61) (if (= access +cy180-acc-write+) (ash 1 62) 0))))
              (when (/= new-pte pte)
                (with-isa (cy180) (set-mem 64 pte-addr new-pte)))
              ;; Refill TLB (effective ring brackets constrained by PTE R/W/X; bit 12 = Dirty)
              (let ((eff-rr (if (/= p-r 0) rr 0))
                    (eff-wr (if (/= p-w 0) wr 0))
                    (eff-xr (if (/= p-x 0) xr 0))
                    (dirty (bit-at new-pte 62)))
                (setf (aref (cy180-tlb-tag cpu) tlb-idx) want-tag
                      (aref (cy180-tlb-val cpu) tlb-idx) ppn
                      (aref (cy180-tlb-lock cpu) tlb-idx) lock
                      (aref (cy180-tlb-lim cpu) tlb-idx) limit
                      (aref (cy180-tlb-perm cpu) tlb-idx) (logior (ash dirty 12) (ash eff-rr 8) (ash eff-wr 4) eff-xr)
                      (aref (cy180-tlb-pte cpu) tlb-idx) pte-addr)))
            (the (unsigned-byte 32) (wrap 32 (+ ppn (logand off page-mask)))))))))

;;; ---- Translated System-Mode Loads, Stores & Fetch --------------------------

(defun cy180-sys-load (cpu bits pva)
  "Translated big-endian load of BITS (8/16/32/64) from 48-bit PVA."
  (declare (type cy180 cpu) (type (unsigned-byte 8) bits) (type (unsigned-byte 64) pva))
  (when (/= (cy180-exc cpu) 0)
    (return-from cy180-sys-load (the (unsigned-byte 64) 0)))
  (let ((pa (cy180-mmu-translate cpu pva +cy180-acc-read+)))
    (declare (type (unsigned-byte 32) pa))
    (if (/= (cy180-exc cpu) 0)
        (the (unsigned-byte 64) 0)
        (with-isa (cy180)
          (case bits
            (8  (mem 8 pa))
            (16 (mem 16 pa))
            (32 (mem 32 pa))
            (t  (mem 64 pa)))))))

(defun cy180-sys-store (cpu bits pva val)
  "Translated big-endian store of BITS (8/16/32/64) VAL to 48-bit PVA."
  (declare (type cy180 cpu) (type (unsigned-byte 8) bits)
           (type (unsigned-byte 64) pva val))
  (when (/= (cy180-exc cpu) 0)
    (return-from cy180-sys-store nil))
  (let ((pa (cy180-mmu-translate cpu pva +cy180-acc-write+)))
    (declare (type (unsigned-byte 32) pa))
    (when (= (cy180-exc cpu) 0)
      (with-isa (cy180)
        (case bits
          (8  (set-mem 8 pa (wrap 8 val)))
          (16 (set-mem 16 pa (wrap 16 val)))
          (32 (set-mem 32 pa (wrap 32 val)))
          (t  (set-mem 64 pa (wrap 64 val)))))))
  nil)

(defun cy180-sys-fetch16 (cpu pva)
  "Translated big-endian 16-bit instruction parcel fetch from 48-bit PVA."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pva))
  (let ((pa (if (/= (cy180-mmu-en cpu) 0)
                (cy180-mmu-translate cpu pva +cy180-acc-exec+)
                (wrap 32 pva))))
    (declare (type (unsigned-byte 32) pa))
    (if (/= (cy180-exc cpu) 0)
        (the (unsigned-byte 16) 0)
        (the (unsigned-byte 16) (with-isa (cy180) (mem 16 pa))))))
