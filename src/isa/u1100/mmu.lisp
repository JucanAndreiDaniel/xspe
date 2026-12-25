;;;; mmu.lisp - UNIVAC 1108 Storage Limits Register (SLR) and Unisys 2200 Base Register / BDT addressing.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Basic Mode ([U1108-R1] ch. 9, "Storage Limits and Relocation"):
;;;;   - 36-bit Storage Limits Register (SLR) loaded by LSL (072-16):
;;;;       bits 35..27: I-bank lower limit (in 512-word blocks, << 9)
;;;;       bits 26..18: I-bank upper limit (in 512-word blocks, << 9 | #o777)
;;;;       bits 17..9:  D-bank lower limit (in 512-word blocks, << 9)
;;;;       bits 8..0:   D-bank upper limit (in 512-word blocks, << 9 | #o777)
;;;;     When D7 (absolute addressing) is clear and D5 (relative mode) or D3
;;;;     (guard mode) is set, relative address U is bounds-checked against
;;;;     [ilow..ihi] (instruction fetch) or [dlow..dhi] (data read/write), then
;;;;     relocated by BI (I-bank base) or BD (D-bank base). Out-of-limits raises
;;;;     :limit (Storage Limits Violation -> MSR+0240).
;;;;
;;;; Extended Mode (Unisys 2200 Architecture, *(unverified)*):
;;;;   - 32 Base Registers B0..B31 (B0 = current code bank, B1..B15 = user data
;;;;     banks, B16..B31 = executive banks). Each holds Base Address, Lower Limit,
;;;;     Upper Limit, Access Ring, GAP (R/W/X) and SAP (R/W/X) permissions, and
;;;;     Void bit.
;;;;   - Bank Descriptor Tables (BDT) at levels L0..L7 (8 words per Bank Descriptor):
;;;;       word 0: GAP(2..0) | SAP(5..3) | Ring(9..8) | Void(0? bit 35)
;;;;       word 1: Lower Limit (bits 35..18) | Upper Limit (bits 17..0)
;;;;       word 2: 36-bit Physical Base Address (word address)

(in-package :isa.u1100)

;;; ---- Basic Mode SLR (UNIVAC 1108) ------------------------------------------

(defun u1100-load-slr (cpu word)
  "Decode 36-bit Storage Limits Register WORD into I-bank and D-bank word bounds ([U1108-R1] 9-15)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) word))
  (let* ((w (wrap 36 word))
         (il (ash (bit-field w 27 9) 9))
         (iu (logior (ash (bit-field w 18 9) 9) #o777))
         (dl (ash (bit-field w 9 9) 9))
         (du (logior (ash (bit-field w 0 9) 9) #o777)))
    (declare (type (unsigned-byte 64) w) (type (unsigned-byte 32) il iu dl du))
    (setf (u1100-slr cpu) w
          (u1100-ilow cpu) il
          (u1100-ihi cpu) iu
          (u1100-dlow cpu) dl
          (u1100-dhi cpu) du))
  nil)

(defun u1100-set-bases (cpu bi bd bs)
  "Set Basic Mode I-bank (BI), D-bank (BD), and shared/alternate (BS) relocation bases."
  (declare (type u1100 cpu) (type (unsigned-byte 32) bi bd bs))
  (setf (u1100-bi cpu) bi
        (u1100-bd cpu) bd
        (u1100-bs cpu) bs)
  nil)

(defun u1100-basic-translate (cpu u access abits)
  "Translate Basic Mode address U (ACCESS: 0=fetch, 1=read, 2=write) using SLR and BI/BD bases.
Returns physical word address, or raises :limit and returns 0."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u) (type (unsigned-byte 8) access abits))
  (let ((addr (bit-field u 0 abits))
        (psr (u1100-psr cpu)))
    (declare (type (unsigned-byte 32) addr psr))
    ;; D7 = 1 (absolute addressing) bypasses SLR checks & relocation ([U1108-R1] 9-16)
    (when (or (/= (logand psr +d-abs+) 0)
              (and (= (logand psr +d-guard+) 0) (= (logand psr +d-rel+) 0)))
      (return-from u1100-basic-translate addr))
    (let ((lo (if (= access 0) (u1100-ilow cpu) (u1100-dlow cpu)))
          (hi (if (= access 0) (u1100-ihi cpu) (u1100-dhi cpu)))
          (base (if (= access 0) (u1100-bi cpu) (u1100-bd cpu))))
      (declare (type (unsigned-byte 32) lo hi base))
      (if (or (< addr lo) (> addr hi))
          (progn
            (with-u1100 (raise :limit :address u))
            0)
          (wrap 32 (+ base (- addr lo)))))))

;;; ---- Extended Mode Base Registers B0..B31 & BDT (Unisys 2200) --------------

(defun u1100-set-bdt (cpu level base limit)
  "Configure Bank Descriptor Table level LEVEL (0..7) at physical word BASE with LIMIT entries."
  (declare (type u1100 cpu) (type (unsigned-byte 8) level) (type (unsigned-byte 32) base limit))
  (let ((lv (logand level 7)))
    (declare (type (unsigned-byte 8) lv))
    (setf (aref (u1100-bdt-base cpu) lv) base
          (aref (u1100-bdt-limit cpu) lv) limit))
  nil)

(defun u1100-set-breg (cpu breg base low hi attr)
  "Directly load Extended Mode Base Register BREG (0..31)."
  (declare (type u1100 cpu) (type (unsigned-byte 8) breg)
           (type (unsigned-byte 64) base) (type (unsigned-byte 32) low hi attr))
  (let ((b (logand breg 31)))
    (declare (type (unsigned-byte 8) b))
    (setf (aref (u1100-b-base cpu) b) base
          (aref (u1100-b-low cpu) b) low
          (aref (u1100-b-hi cpu) b) hi
          (aref (u1100-b-attr cpu) b) attr))
  nil)

(defun u1100-load-breg-bdt (cpu breg level bdi)
  "Load Base Register BREG (0..31) from 8-word Bank Descriptor at BDT[LEVEL][BDI].
Raises :bdt on invalid level/index or void descriptor. *(unverified)*"
  (declare (type u1100 cpu) (type (unsigned-byte 8) breg level) (type (unsigned-byte 32) bdi))
  (let* ((lv (logand level 7))
         (b (logand breg 31))
         (lim (aref (u1100-bdt-limit cpu) lv)))
    (declare (type (unsigned-byte 8) lv b) (type (unsigned-byte 32) lim))
    (when (or (= lim 0) (>= bdi lim))
      (with-u1100 (raise :bdt :address (logior (ash (the (unsigned-byte 64) lv) 18) bdi)))
      (return-from u1100-load-breg-bdt 0))
    (let* ((addr (wrap 32 (+ (aref (u1100-bdt-base cpu) lv) (* bdi 8))))
           (w0 (u1100-word cpu addr))
           (w1 (u1100-word cpu (+ addr 1)))
           (w2 (u1100-word cpu (+ addr 2)))
           (void-bit (bit-at w0 35))
           (gap (bit-field w0 0 3))
           (sap (bit-field w0 3 3))
           (ring (bit-field w0 8 2))
           (low (bit-field w1 18 18))
           (hi (bit-field w1 0 18))
           (attr (logior void-bit
                         (ash gap 1)
                         (ash sap 4)
                         (ash ring 8))))
      (declare (type (unsigned-byte 32) addr low hi attr)
               (type (unsigned-byte 64) w0 w1 w2)
               (type (unsigned-byte 8) void-bit gap sap ring))
      (when (/= void-bit 0)
        (setf (aref (u1100-b-attr cpu) b) +battr-void+)
        (with-u1100 (raise :bdt :address addr))
        (return-from u1100-load-breg-bdt 0))
      (setf (aref (u1100-b-base cpu) b) w2
            (aref (u1100-b-low cpu) b) low
            (aref (u1100-b-hi cpu) b) hi
            (aref (u1100-b-attr cpu) b) attr)
      1)))

(defun u1100-ext-translate (cpu breg offset access)
  "Translate Extended Mode (BREG, OFFSET) with ACCESS (0=exec, 1=read, 2=write) -> physical word address.
Checks Void bit, [lower..upper] bank limits, and GAP/SAP permissions against Processor Privilege (PP)."
  (declare (type u1100 cpu) (type (unsigned-byte 8) breg access) (type (unsigned-byte 32) offset))
  (let* ((b (logand breg 31))
         (attr (aref (u1100-b-attr cpu) b))
         (pp (bit-field (u1100-desig cpu) 20 2))
         (ring (bit-field attr 8 2)))
    (declare (type (unsigned-byte 8) b pp ring) (type (unsigned-byte 32) attr))
    ;; Void base register -> addressing exception
    (when (/= (logand attr +battr-void+) 0)
      (with-u1100 (raise :bdt :address (logior (ash (the (unsigned-byte 64) b) 18) offset)))
      (return-from u1100-ext-translate 0))
    ;; Executive banks B16..B31 require PP=0
    (when (and (>= b 16) (/= pp 0))
      (with-u1100 (raise :guard :address (logior (ash (the (unsigned-byte 64) b) 18) offset)))
      (return-from u1100-ext-translate 0))
    ;; Bounds check
    (let ((lo (aref (u1100-b-low cpu) b))
          (hi (aref (u1100-b-hi cpu) b)))
      (declare (type (unsigned-byte 32) lo hi))
      (when (or (< offset lo) (> offset hi))
        (with-u1100 (raise :limit :address (logior (ash (the (unsigned-byte 64) b) 18) offset)))
        (return-from u1100-ext-translate 0)))
    ;; Permission check: SAP applies when PP <= ring, else GAP
    (let* ((use-sap (<= pp ring))
           (perm-bit (case access
                       (0 (if use-sap +battr-sap-x+ +battr-gap-x+))
                       (1 (if use-sap +battr-sap-r+ +battr-gap-r+))
                       (t (if use-sap +battr-sap-w+ +battr-gap-w+)))))
      (declare (type (unsigned-byte 32) perm-bit))
      (when (and (/= pp 0) (= (logand attr perm-bit) 0))
        (with-u1100 (raise :guard :address (logior (ash (the (unsigned-byte 64) b) 18) offset)))
        (return-from u1100-ext-translate 0)))
    (wrap 32 (+ (wrap 32 (aref (u1100-b-base cpu) b)) offset))))

;;; ---- Unified System-Mode Translation & Access ------------------------------

(defun u1100-basic-mode-p (cpu)
  "Non-zero when CPU is in Basic Mode (always true if DB16=1 or legacy mode)."
  (declare (type u1100 cpu))
  (if (= (u1100-sys-mode cpu) 0)
      1
      (bit-at (u1100-desig cpu) 19)))

(defun u1100-translate (cpu u access abits)
  "Translate virtual address U (ACCESS: 0=fetch, 1=read, 2=write) in Basic or Extended Mode."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u) (type (unsigned-byte 8) access abits))
  (if (= (u1100-sys-mode cpu) 0)
      (bit-field u 0 abits)
      (if (/= (u1100-basic-mode-p cpu) 0)
          (u1100-basic-translate cpu u access abits)
          (let ((breg (if (= access 0) 0 (u1100-cur-breg cpu)))
                (off (bit-field u 0 abits)))
            (declare (type (unsigned-byte 8) breg) (type (unsigned-byte 32) off))
            (u1100-ext-translate cpu breg off access)))))

(defun u1100-sys-fetch (cpu pc abits)
  "Fetch 36-bit instruction word at PC through Basic SLR or Extended B0."
  (declare (type u1100 cpu) (type (unsigned-byte 32) pc) (type (unsigned-byte 8) abits))
  (let ((pa (u1100-translate cpu (the (unsigned-byte 64) pc) 0 abits)))
    (declare (type (unsigned-byte 32) pa))
    (if (/= (u1100-exc cpu) 0)
        0
        (u1100-word cpu pa))))
