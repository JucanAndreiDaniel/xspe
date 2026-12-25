;;;; mmu.lisp - CDC Cyber 200 / Model 205 (STAR-100) 16-entry Associative Page Table, Space Table walker, space/bounds traps, and bit-addressed memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C205HR] ch. 2 (Virtual Memory, 16 Associative Registers, Small/Large Pages,
;;;;     Space Table walk, Monitor direct real-addressing vs Job virtual-addressing,
;;;;     Read/Write/Execute access rights, Space/Bounds traps).
;;;;   - Associative / Space Table entry bit layout is normalized for xspe *(unverified
;;;;     against Cyber 205 hardware associative register field bit numbers)*:
;;;;       Word 0 (VA Key): Valid[63] | LargePage[62] | ASID[61:48] | VPN_ByteBase[47:12]
;;;;       Word 1 (PA/Perm): PPN_ByteBase[47:12] | Lock[11:4] | Read[2] | Write[1] | Exec[0]
;;;;     Small Page = (1 << page-shift) (default 4 KiB); Large Page = (1 << (page-shift + 4)) (64 KiB).

(in-package :isa.cy200)

;;; ---- Associative Page Table (APT) Helpers ----------------------------------

(defun cy200-apt-flush (cpu)
  "Invalidate all 16 Associative Page Table (APT) registers."
  (declare (type cy200 cpu))
  (let ((va (cy200-apt-va cpu))
        (pa (cy200-apt-pa cpu)))
    (dotimes (i +cy200-apt-size+)
      (setf (aref va i) 0
            (aref pa i) 0)))
  (setf (cy200-apt-rr cpu) 0)
  nil)

(defun cy200-make-apt-va (valid large asid byte-addr)
  "Build 64-bit APT / Space Table virtual key word."
  (declare (type (unsigned-byte 8) valid large) (type (unsigned-byte 16) asid)
           (type (unsigned-byte 64) byte-addr))
  (the (unsigned-byte 64)
       (logior (ash (logand valid 1) 63)
               (ash (logand large 1) 62)
               (ash (logand asid #x3FFF) 48)
               (logand byte-addr #x0000FFFFFFFFF000))))

(defun cy200-make-apt-pa (phys-addr lock r-ok w-ok x-ok)
  "Build 64-bit APT / Space Table physical frame & access rights word."
  (declare (type (unsigned-byte 64) phys-addr) (type (unsigned-byte 8) lock r-ok w-ok x-ok))
  (the (unsigned-byte 64)
       (logior (logand phys-addr #x0000FFFFFFFFF000)
               (ash (logand lock #xFF) 4)
               (ash (logand r-ok 1) 2)
               (ash (logand w-ok 1) 1)
               (logand x-ok 1))))

(defun cy200-apt-load (cpu slot va-word pa-word)
  "Explicitly load APT register SLOT (0..15) with VA-WORD and PA-WORD."
  (declare (type cy200 cpu) (type (unsigned-byte 8) slot)
           (type (unsigned-byte 64) va-word pa-word))
  (let ((i (logand slot 15)))
    (setf (aref (cy200-apt-va cpu) i) va-word
          (aref (cy200-apt-pa cpu) i) pa-word))
  nil)

(defun cy200-apt-match-p (va-word asid byte-addr small-shift)
  "Return 1 if valid APT/Space-Table entry VA-WORD matches ASID and BYTE-ADDR."
  (declare (type (unsigned-byte 64) va-word byte-addr)
           (type (unsigned-byte 16) asid) (type (unsigned-byte 8) small-shift))
  (when (= (bit-at va-word 63) 0)
    (return-from cy200-apt-match-p (the (unsigned-byte 8) 0)))
  (let ((e-asid (bit-field va-word 48 14)))
    (when (and (/= e-asid 0) (/= e-asid (logand asid #x3FFF)))
      (return-from cy200-apt-match-p (the (unsigned-byte 8) 0))))
  (let* ((sh (if (/= (bit-at va-word 62) 0) (+ small-shift 4) small-shift))
         (mask (logxor #xFFFFFFFFFFFF (- (ash 1 sh) 1))))
    (declare (type (unsigned-byte 8) sh) (type (unsigned-byte 64) mask))
    (the (unsigned-byte 8)
         (if (= (logand va-word mask) (logand byte-addr mask)) 1 0))))

(defun cy200-apt-lookup (cpu byte-addr)
  "Search 16 Associative Page Table registers for BYTE-ADDR; returns slot 0..15 or 255 on miss."
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr))
  (let ((va-arr (cy200-apt-va cpu))
        (asid (cy200-asid cpu))
        (sh (cy200-page-shift cpu)))
    (dotimes (i +cy200-apt-size+)
      (when (/= (cy200-apt-match-p (aref va-arr i) asid byte-addr sh) 0)
        (return-from cy200-apt-lookup (the (unsigned-byte 8) i)))))
  (the (unsigned-byte 8) 255))

(defun cy200-pt-walk (cpu byte-addr)
  "Walk in-memory Cyber 205 Space Table at PTB (length PTL, 16B entries).
On hit, refills round-robin APT slot and returns slot index 0..15; returns 255 on miss."
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr))
  (let ((ptb (cy200-ptb cpu))
        (ptl (cy200-ptl cpu))
        (asid (cy200-asid cpu))
        (sh (cy200-page-shift cpu)))
    (declare (type (unsigned-byte 64) ptb) (type (unsigned-byte 32) ptl)
             (type (unsigned-byte 16) asid) (type (unsigned-byte 8) sh))
    (when (or (= ptb 0) (= ptl 0))
      (return-from cy200-pt-walk (the (unsigned-byte 8) 255)))
    (let ((limit (min ptl 4096)))
      (declare (type (unsigned-byte 32) limit))
      (dotimes (i limit)
        (let* ((ea (wrap 32 (+ ptb (* i 16))))
               (va-w (with-isa (cy200) (mem 64 ea))))
          (declare (type (unsigned-byte 32) ea) (type (unsigned-byte 64) va-w))
          (when (/= (cy200-apt-match-p va-w asid byte-addr sh) 0)
            (let ((pa-w (with-isa (cy200) (mem 64 (wrap 32 (+ ea 8)))))
                  (slot (logand (cy200-apt-rr cpu) 15)))
              (declare (type (unsigned-byte 64) pa-w) (type (unsigned-byte 8) slot))
              (setf (aref (cy200-apt-va cpu) slot) va-w
                    (aref (cy200-apt-pa cpu) slot) pa-w
                    (cy200-apt-rr cpu) (logand (+ slot 1) 15))
              (return-from cy200-pt-walk (the (unsigned-byte 8) slot))))))))
  (the (unsigned-byte 8) 255))

(defun cy200-mmu-translate (cpu byte-addr access)
  "Translate Job-mode virtual BYTE-ADDR for ACCESS (0=read, 1=write, 2=exec) -> 32-bit physical byte addr.
Monitor mode (mon=1) or mmu-en=0 bypasses translation directly.
Enforces space-lo/space-hi bounds (:vec-bound), APT/Space-Table presence (:page-fault),
and R/W/X access permissions (:prot-fault)."
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr) (type (unsigned-byte 8) access))
  (when (or (/= (cy200-mon cpu) 0) (= (cy200-mmu-en cpu) 0))
    (return-from cy200-mmu-translate (the (unsigned-byte 32) (wrap 32 byte-addr))))
  ;; Job virtual address space / bounds check
  (let ((lo (cy200-space-lo cpu))
        (hi (cy200-space-hi cpu)))
    (declare (type (unsigned-byte 64) lo hi))
    (when (and (> hi lo) (or (< byte-addr lo) (>= byte-addr hi)))
      (setf (cy200-faddr cpu) (wrap 48 (ash byte-addr 3))
            (cy200-exc cpu) +exc-vec-bound+)
      (return-from cy200-mmu-translate (the (unsigned-byte 32) 0))))
  ;; Associative Page Table lookup -> Space Table walk on miss
  (let ((slot (cy200-apt-lookup cpu byte-addr)))
    (declare (type (unsigned-byte 8) slot))
    (when (= slot 255)
      (setq slot (cy200-pt-walk cpu byte-addr))
      (when (= slot 255)
        (setf (cy200-faddr cpu) (wrap 48 (ash byte-addr 3))
              (cy200-exc cpu) +exc-page-fault+)
        (return-from cy200-mmu-translate (the (unsigned-byte 32) 0))))
    (let* ((va-w (aref (cy200-apt-va cpu) slot))
           (pa-w (aref (cy200-apt-pa cpu) slot))
           (sh (if (/= (bit-at va-w 62) 0) (+ (cy200-page-shift cpu) 4) (cy200-page-shift cpu)))
           (off-mask (- (ash 1 sh) 1))
           (base-mask (logxor #xFFFFFFFFFFFF off-mask))
           (lock (bit-field pa-w 4 8))
           (perm-ok (and (or (= lock 0) (= lock (logand (cy200-asid cpu) #xFF)))
                         (cond ((= access +cy200-acc-read+)  (/= (bit-at pa-w 2) 0))
                               ((= access +cy200-acc-write+) (/= (bit-at pa-w 1) 0))
                               (t                            (/= (bit-at pa-w 0) 0))))))
      (declare (type (unsigned-byte 64) va-w pa-w off-mask base-mask)
               (type (unsigned-byte 8) sh lock))
      (unless perm-ok
        (setf (cy200-faddr cpu) (wrap 48 (ash byte-addr 3))
              (cy200-exc cpu) +exc-prot-fault+)
        (return-from cy200-mmu-translate (the (unsigned-byte 32) 0)))
      (the (unsigned-byte 32)
           (wrap 32 (logior (logand pa-w base-mask) (logand byte-addr off-mask)))))))

;;; ---- Bit-Addressed Memory (Flat, Bus, or Translated Job-Mode MMU) ----------

(defun cy200-sys-read8 (cpu byte-addr)
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr))
  (when (/= (cy200-exc cpu) 0) (return-from cy200-sys-read8 0))
  (let ((pa (cy200-mmu-translate cpu byte-addr +cy200-acc-read+)))
    (if (/= (cy200-exc cpu) 0) 0 (cy200-load-b8 pa))))

(defun cy200-sys-write8 (cpu byte-addr val)
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr) (type (unsigned-byte 8) val))
  (when (/= (cy200-exc cpu) 0) (return-from cy200-sys-write8 nil))
  (let ((pa (cy200-mmu-translate cpu byte-addr +cy200-acc-write+)))
    (when (= (cy200-exc cpu) 0) (cy200-store-b8 pa val)))
  nil)

(defun cy200-sys-read32 (cpu byte-addr)
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr))
  (when (/= (cy200-exc cpu) 0) (return-from cy200-sys-read32 0))
  (let ((pa (cy200-mmu-translate cpu byte-addr +cy200-acc-read+)))
    (if (/= (cy200-exc cpu) 0) 0 (cy200-load-b32 pa))))

(defun cy200-sys-write32 (cpu byte-addr val)
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr) (type (unsigned-byte 32) val))
  (when (/= (cy200-exc cpu) 0) (return-from cy200-sys-write32 nil))
  (let ((pa (cy200-mmu-translate cpu byte-addr +cy200-acc-write+)))
    (when (= (cy200-exc cpu) 0) (cy200-store-b32 pa val)))
  nil)

(defun cy200-sys-read64 (cpu byte-addr)
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr))
  (when (/= (cy200-exc cpu) 0) (return-from cy200-sys-read64 0))
  (let ((pa (cy200-mmu-translate cpu byte-addr +cy200-acc-read+)))
    (if (/= (cy200-exc cpu) 0) 0 (cy200-load-b64 pa))))

(defun cy200-sys-write64 (cpu byte-addr val)
  (declare (type cy200 cpu) (type (unsigned-byte 64) byte-addr) (type (unsigned-byte 64) val))
  (when (/= (cy200-exc cpu) 0) (return-from cy200-sys-write64 nil))
  (let ((pa (cy200-mmu-translate cpu byte-addr +cy200-acc-write+)))
    (when (= (cy200-exc cpu) 0) (cy200-store-b64 pa val)))
  nil)

(defun cy200-sys-fetch32 (cpu bit-addr)
  "Translated 32-bit big-endian instruction parcel fetch at 32-bit-aligned BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr))
  (let* ((ba (logand (ash (wrap 48 bit-addr) -3) #xFFFFFFFFFFFC))
         (pa (cy200-mmu-translate cpu ba +cy200-acc-exec+)))
    (declare (type (unsigned-byte 64) ba) (type (unsigned-byte 32) pa))
    (if (/= (cy200-exc cpu) 0) 0 (cy200-load-b32 pa))))

(defun cy200-read-byte (cpu bit-addr)
  "Read 8-bit byte at bit address BIT-ADDR (byte index = bit-addr >> 3)."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr))
  (let ((ba (ash (wrap 48 bit-addr) -3)))
    (if (and (= (cy200-mon cpu) 0) (/= (cy200-mmu-en cpu) 0))
        (cy200-sys-read8 cpu ba)
        (cy200-load-b8 ba))))

(defun cy200-write-byte (cpu bit-addr val)
  "Write 8-bit byte VAL at bit address BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr) (type (unsigned-byte 8) val))
  (let ((ba (ash (wrap 48 bit-addr) -3)))
    (if (and (= (cy200-mon cpu) 0) (/= (cy200-mmu-en cpu) 0))
        (cy200-sys-write8 cpu ba val)
        (cy200-store-b8 ba val)))
  nil)

(defun cy200-read-32 (cpu bit-addr)
  "Read 32-bit big-endian halfword at 32-bit-aligned BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr))
  (let ((ba (logand (ash (wrap 48 bit-addr) -3) #xFFFFFFFFFFFC)))
    (if (and (= (cy200-mon cpu) 0) (/= (cy200-mmu-en cpu) 0))
        (cy200-sys-read32 cpu ba)
        (cy200-load-b32 ba))))

(defun cy200-write-32 (cpu bit-addr val)
  "Write 32-bit big-endian halfword VAL at 32-bit-aligned BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr) (type (unsigned-byte 32) val))
  (let ((ba (logand (ash (wrap 48 bit-addr) -3) #xFFFFFFFFFFFC)))
    (if (and (= (cy200-mon cpu) 0) (/= (cy200-mmu-en cpu) 0))
        (cy200-sys-write32 cpu ba val)
        (cy200-store-b32 ba val)))
  nil)

(defun cy200-read-64 (cpu bit-addr)
  "Read 64-bit big-endian full word at 64-bit-aligned BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr))
  (let ((ba (logand (ash (wrap 48 bit-addr) -3) #xFFFFFFFFFFF8)))
    (if (and (= (cy200-mon cpu) 0) (/= (cy200-mmu-en cpu) 0))
        (cy200-sys-read64 cpu ba)
        (cy200-load-b64 ba))))

(defun cy200-write-64 (cpu bit-addr val)
  "Write 64-bit big-endian full word VAL at 64-bit-aligned BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr) (type (unsigned-byte 64) val))
  (let ((ba (logand (ash (wrap 48 bit-addr) -3) #xFFFFFFFFFFF8)))
    (if (and (= (cy200-mon cpu) 0) (/= (cy200-mmu-en cpu) 0))
        (cy200-sys-write64 cpu ba val)
        (cy200-store-b64 ba val)))
  nil)

(defun cy200-read-bit (cpu bit-addr)
  "Read single bit (0 or 1) at big-endian bit address BIT-ADDR (bit 0 = MSB of byte 0)."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr))
  (let* ((bi (- 7 (logand bit-addr 7)))
         (b (cy200-read-byte cpu bit-addr)))
    (declare (type (unsigned-byte 8) bi b))
    (if (= (cy200-exc cpu) 0) (bit-at b bi) 0)))

(defun cy200-write-bit (cpu bit-addr bitval)
  "Write single bit (BITVAL & 1) at big-endian bit address BIT-ADDR (bit 0 = MSB of byte 0)."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-addr) (type (unsigned-byte 8) bitval))
  (let* ((bi (- 7 (logand bit-addr 7)))
         (b (cy200-read-byte cpu bit-addr)))
    (declare (type (unsigned-byte 8) bi b))
    (when (= (cy200-exc cpu) 0)
      (let* ((mask (ash 1 bi))
             (nb (if (/= (logand bitval 1) 0)
                     (logior b mask)
                     (logand b (logxor #xFF mask)))))
        (declare (type (unsigned-byte 8) mask nb))
        (cy200-write-byte cpu bit-addr nb))))
  nil)
