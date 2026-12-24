;;;; mem.lisp - the XPS H266's physical memory: the SIMM rows the 82441FX decodes, PAM, SMRAM, the holes, A20, the flash.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The DRAM ([440FX] 3.2.19, 4.3.3; the board [XPSHJMP] "DRAM CONFIGURATION").
;;;; The board has two banks of two 72-pin EDO SIMMs (x32, no parity), 64 bits
;;;; a bank. Bank 0 is the 82441FX's rows 0 and 1 (RAS0#, RAS1#: a SIMM's front
;;;; and back), bank 1 rows 2 and 3; rows 4-7 have no socket. -m chooses the
;;;; SIMMs from the board's table (+SIMM-TABLE+); each SIMM is built of DRAMs
;;;; of this geometry (rows x columns of the multiplexed address) *(this
;;;; description's choice: the usual 72-pin parts of 1997)*:
;;;;
;;;;   1M x 32  one side, 10 x 10     (a bank:  8 MiB, one row)
;;;;   2M x 32  two sides, 10 x 10    (16 MiB, two rows of 8)
;;;;   4M x 32  one side, 11 x 11     (32 MiB, one row)
;;;;   8M x 32  two sides, 11 x 11    (64 MiB, two rows of 32)
;;;;
;;;; A row is selected by the DRBs (60h-67h: the top of row N in 8 MiB, rows
;;;; with no DRAM equal to the last). Within it, the DRAMs see the multiplexed
;;;; address MA[11:0] the 82441FX drives from the host address ([440FX] Table
;;;; 6): the row address A24 A23 A21..A12, the column address A26 A24/A25 A22
;;;; A11..A3 (column MA10 is A25 for 12 x 11 and 12 x 12 addressing, chosen
;;;; "dynamically": here A25 for a row the DRBs make 64 MiB or more, else A24).
;;;; A DRAM decodes only its own row and column bits, so the others alias:
;;;; the BIOS's sizing ([440FX] 4.3.4, Table 8) finds each row's size so. A
;;;; row with no DRAM (an empty socket, the missing back of a one-sided SIMM)
;;;; reads all ones *(unverified: the floating data bus)* and drops writes.
;;;; Each row's cells are a 128 MiB window of the wide space (params.lisp):
;;;; cell (row << columns | column) x 8 + the byte (A2..A0). The low 12 bits
;;;; of an address are its cell's, so a 4 KiB page is a page of a window too.
;;;;
;;;; The map below 4 GiB ([440FX] 3.2.18, 3.2.20, 3.2.23; [PIIX3] 3.1.3):
;;;;
;;;;   0 - DRB7 x 8 MiB      the DRAM, but for the holes FDHC (68h) enables:
;;;;                         512-640 KiB or 15-16 MiB go to PCI
;;;;   A0000h-BFFFFh         PCI (the VGA card's legacy window); the DRAM
;;;;                         under it is SMRAM, by SMRAM (72h) and Table 4
;;;;   C0000h-FFFFFh         13 PAM segments (59h-5Fh): reads and writes each
;;;;                         to the DRAM (RE, WE) or to PCI
;;;;   above the DRAM        PCI: the functions' BARs, the local APIC; else
;;;;                         the PIIX3 passes it to ISA (board.lisp)
;;;;
;;;; On ISA (the PIIX3's subtractive decode) the flash answers BIOSCS#: the
;;;; top 64 KiB at F0000h and FFFF0000h always, E0000h and FFFE0000h with XBCS
;;;; bit 6, FFF80000h-FFFDFFFFh with XBCS bit 7; writes reach it only with XBCS
;;;; bit 2 ([PIIX3] 2.2.9, 3.1.3). The 2-Mbit flash sees the low 18 address
;;;; bits (+FLASH-BYTES+). The A20 gate (port 92h, the i8042) masks address bit
;;;; 20 while closed.
;;;;
;;;; The CPU's decode cache keeps an instruction while its page's version is
;;;; unchanged (cpu.lisp): a write to a DRAM page code was read from changes
;;;; the page's count; PAM, SMRAM, the DRBs, A20 or the flash changing the map
;;;; change the global one.

(in-package :sys.xpsh266)

;; the board's DRAM table ([XPSHJMP]): (MiB bank0 bank1), a bank's SIMMs as their depth in M (1, 2, 4, 8) or 0
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter +simm-table+
    '((8 1 0) (16 2 0) (24 2 1) (32 4 0) (40 4 1) (48 4 2) (64 8 0) (72 8 1) (80 8 2) (96 8 4) (128 8 8))))

(declaim (type u32 *opt-mem* *a20-mask* *flash-ea* *flash-size* *code-gen* *dram-top* *fdhc* *smram* *xbcs*)
         (type (simple-array u8 (8)) *row-r* *row-c* *drb*)
         (type (simple-array u32 (8)) *row-top*)
         (type (simple-array u8 (13)) *pam*))
(defparameter *opt-mem* 64)
(defparameter *a20-mask* #xFFFFFFFF)
(defparameter *flash-ea* 0)               ; the flash's contents in the staging area (dev.storage.pflash's)
(defparameter *flash-size* 0)
(defparameter *code-gen* 1)
(defparameter *row-r* (make-array 8 :element-type 'u8 :initial-element 0))   ; a row's DRAM row bits, 0 none
(defparameter *row-c* (make-array 8 :element-type 'u8 :initial-element 0))   ; and column bits
(defparameter *drb* (make-array 8 :element-type 'u8 :initial-element 1))
(defparameter *row-top* (make-array 8 :element-type 'u32 :initial-element #x800000))
(defparameter *dram-top* #x800000)
(defparameter *fdhc* 0)
(defparameter *smram* 2)
(defparameter *xbcs* 3)                    ; the PIIX3's XBCS (piix3.lisp writes it)
(defparameter *pam* (make-array 13 :element-type 'u8 :initial-element 0))

(declaim (type dev.storage.pflash:pflash *flash*))
(defparameter *flash* (dev.storage.pflash:make-pflash))

;;; ---- the SIMMs ---------------------------------------------------------------------------------------

(defmacro simm-case (mib)
  "the -m table as a CASE: MIB -> the banks' SIMM depths, bank 0 in bits 3:0, bank 1 in 7:4; 0 for no such size"
  `(case ,mib
     ,@(mapcar (lambda (e) `(,(first e) ,(logior (second e) (ash (third e) 4)))) +simm-table+)
     (otherwise 0)))

(defun mem-size-p (mib) (declare (type u32 mib)) (/= (simm-case mib) 0))

(defun bank-fill (bank depth)
  "bank BANK's two rows for two SIMMs of DEPTH M x 32 (0: none)"
  (declare (type u32 bank depth))
  (let ((r0 (* 2 bank)) (r1 (+ (* 2 bank) 1)))
    (declare (type u32 r0 r1))
    (multiple-value-bind (r c two)
        (case depth (1 (values 10 10 0)) (2 (values 10 10 1)) (4 (values 11 11 0)) (8 (values 11 11 1))
          (otherwise (values 0 0 0)))
      (declare (type u32 r c two))
      (setf (aref *row-r* r0) r (aref *row-c* r0) c
            (aref *row-r* r1) (if (= two 1) r 0) (aref *row-c* r1) (if (= two 1) c 0))))
  nil)

(defun simms-fill (mib)
  "the rows' DRAMs for MIB MiB, as the board's table builds it (+SIMM-TABLE+)"
  (declare (type u32 mib))
  (let ((v (simm-case mib)))
    (declare (type u32 v))
    (dotimes (k 8) (setf (aref *row-r* k) 0 (aref *row-c* k) 0))
    (bank-fill 0 (logand v 15))
    (bank-fill 1 (ash v -4)))
  nil)

;;; ---- the DRBs and the cells --------------------------------------------------------------------------

(defun map-changed ()
  "the map changed under the CPU's decode cache: every page's version changes"
  (setq *code-gen* (wrap 32 (+ *code-gen* 1)))
  nil)

(defun drb-set (n v)
  "DRB N written V: the rows' tops again"
  (declare (type u32 n v))
  (setf (aref *drb* n) (logand v #xFF))
  (dotimes (k 8) (setf (aref *row-top* k) (* (aref *drb* k) #x800000)))
  (setq *dram-top* (aref *row-top* 7))
  (map-changed)
  nil)

(defun dram-row (pa)
  "the row the DRBs select for PA, 8 for none (above DRB7)"
  (declare (type u32 pa))
  (let ((r 8))
    (declare (type u32 r))
    (loop for k from 7 downto 0 do (when (< pa (aref *row-top* k)) (setq r k)))
    r))

(defconstant +no-cell+ #xFFFFFFFFFFFFFFFF)

(defun dram-cell (pa row)
  "the wide-space address of PA's byte in ROW ([440FX] Table 6), or +NO-CELL+ when the row has no DRAM"
  (declare (type u32 pa row))
  (let ((r (aref *row-r* row)) (c (aref *row-c* row)))
    (declare (type u32 r c))
    (if (= r 0)
        +no-cell+
        (let* ((base (if (= row 0) 0 (aref *row-top* (- row 1))))
               (big (>= (- (aref *row-top* row) base) #x4000000))
               (ra (logior (ldb (byte 10 12) pa) (ash (ldb (byte 1 23) pa) 10) (ash (ldb (byte 1 24) pa) 11)))
               (ca (logior (ldb (byte 9 3) pa) (ash (ldb (byte 1 22) pa) 9)
                           (ash (if big (ldb (byte 1 25) pa) (ldb (byte 1 24) pa)) 10) (ash (ldb (byte 1 26) pa) 11)))
               (cell (logior (ash (logand ra (- (ash 1 r) 1)) c) (logand ca (- (ash 1 c) 1)))))
          (declare (type u32 base ra ca cell))
          (+ (* row +row-span+) (* cell 8) (logand pa 7))))))

(defun code-version (w)
  "the version of the DRAM page at wide-space address W, the page marked as holding code"
  (declare (type u64 w))
  (let* ((a (+ +ver-base+ (* 4 (ash w -12)))) (v (wmem-read 32 a :le)))
    (declare (type u64 a) (type u32 v))
    (unless (logbitp 31 v) (wmem-write 32 a (logior v #x80000000) :le))
    (logand v #xFFFFFF)))

(defun code-touched (w)
  "a write at wide-space address W: its page's version changes when code was read from it"
  (declare (type u64 w))
  (let* ((a (+ +ver-base+ (* 4 (ash w -12)))) (v (wmem-read 32 a :le)))
    (declare (type u64 a) (type u32 v))
    (when (logbitp 31 v) (wmem-write 32 a (logior #x80000000 (logand (+ v 1) #xFFFFFF)) :le)))
  nil)

(defun dram-read (pa size)
  "SIZE bytes (1, 2, 4) of the DRAM at PA (in a row), little-endian"
  (declare (type u32 pa size))
  (let ((row (dram-row pa)))
    (declare (type u32 row))
    (if (<= (+ (logand pa 7) size) 8)
        (let ((w (dram-cell pa row)))
          (declare (type u64 w))
          (cond ((= w +no-cell+) (ldb (byte (* 8 size) 0) #xFFFFFFFF))
                ((= size 1) (wmem-read 8 w))
                ((= size 2) (wmem-read 16 w :le))
                (t (wmem-read 32 w :le))))
        (let ((v 0))
          (declare (type u32 v))
          (dotimes (k size)
            (let ((w (dram-cell (wrap 32 (+ pa k)) (dram-row (wrap 32 (+ pa k))))))
              (declare (type u64 w))
              (setq v (logior v (ash (if (= w +no-cell+) #xFF (wmem-read 8 w)) (* 8 k))))))
          v))))

(defun dram-write (pa size v)
  (declare (type u32 pa size v))
  (let ((row (dram-row pa)))
    (declare (type u32 row))
    (if (<= (+ (logand pa 7) size) 8)
        (let ((w (dram-cell pa row)))
          (declare (type u64 w))
          (unless (= w +no-cell+)
            (code-touched w)
            (cond ((= size 1) (wmem-write 8 w (wrap 8 v)))
                  ((= size 2) (wmem-write 16 w (wrap 16 v) :le))
                  (t (wmem-write 32 w v :le)))))
        (dotimes (k size)
          (let ((w (dram-cell (wrap 32 (+ pa k)) (dram-row (wrap 32 (+ pa k))))))
            (declare (type u64 w))
            (unless (= w +no-cell+)
              (code-touched w)
              (wmem-write 8 w (ldb (byte 8 (* 8 k)) v)))))))
  nil)

;;; ---- SMRAM and PAM ------------------------------------------------------------------------------------

(defun smram-dram-p (fetch)
  "A0000h-BFFFFh goes to the DRAM for this access ([440FX] Table 4): FETCH 1 a code fetch, else a data reference"
  (declare (type u32 fetch))
  (let* ((s *smram*) (smm (= (i386-smm *cpu*) 1)) (lck (logbitp 4 s)) (cls (logbitp 5 s)) (opn (logbitp 6 s)))
    (and (logbitp 3 s) (= (ldb (byte 3 0) s) 2)
         (cond ((and opn (not lck)) (not cls))
               ((not smm) nil)
               (cls (= fetch 1))
               (t t)))))

(defun smram-set (v)
  "SMRAM (72h) written: DLCK, once set, holds and clears DOPEN ([440FX] 3.2.23)"
  (declare (type u32 v))
  (setq *smram* (cond ((logbitp 4 *smram*) (logior #x10 (logand v #x2F)))   ; locked: DLCK stays, DOPEN 0
                      ((logbitp 4 v) (logand v #x3F))                      ; locking now: DOPEN cleared
                      (t (logand v #x7F))))
  (map-changed)
  nil)

(defun pam-set (i v)
  "PAM register I (0-6, 59h-5Fh) written V ([440FX] Table 3: PAM0's high nibble is F0000h, its low one reserved)"
  (declare (type u32 i v))
  (if (= i 0)
      (setf (aref *pam* 12) (ldb (byte 2 4) v))
      (setf (aref *pam* (* 2 (- i 1))) (ldb (byte 2 0) v)
            (aref *pam* (+ (* 2 (- i 1)) 1)) (ldb (byte 2 4) v)))
  (map-changed)
  nil)

(defun pam-get (i)
  (declare (type u32 i))
  (if (= i 0)
      (ash (aref *pam* 12) 4)
      (logior (aref *pam* (* 2 (- i 1))) (ash (aref *pam* (+ (* 2 (- i 1)) 1)) 4))))

;;; ---- the flash on ISA ---------------------------------------------------------------------------------

(defun flash-read (pa size)
  (declare (type u32 pa size))
  (dev.storage.pflash:pflash-read *flash* (logand pa (- +flash-bytes+ 1)) size))

(defun flash-write (pa size v)
  "a write the flash sees only while XBCS bit 2 lets BIOSCS# through for writes"
  (declare (type u32 pa size v))
  (when (logbitp 2 *xbcs*)
    (dev.storage.pflash:pflash-write *flash* (logand pa (- +flash-bytes+ 1)) size v)
    (map-changed))
  nil)

(defun mem-reset ()
  "the map at power-on ([440FX] defaults): PAM all to PCI, every DRB 01h, no hole, SMRAM 02h, A20 open. The DRAM's
   contents stay"
  (dotimes (k 13) (setf (aref *pam* k) 0))
  (dotimes (k 8) (drb-set k 1))
  (setq *fdhc* 0 *smram* 2 *xbcs* 3 *a20-mask* #xFFFFFFFF)
  (dev.storage.pflash:pflash-reset *flash*)
  (map-changed)
  nil)
