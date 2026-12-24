;;;; mem.lisp - the PS3's real address space as two maps: XDR, and the units behind it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A real address (what the PPU's translation gives: [PPCISA] Book III
;;;; 4.4, 4.5) below +XDR-SIZE+ is XDR, big-endian bytes in the wide space
;;;; at the same offset (the map HW-REAL). Every other real address goes, under
;;;; the hardware's lock, to a unit of the Cell, the Southbridge or the RSX by
;;;; the lines of the map HW-UNIT. An address that no line covers is not
;;;; described yet: a read gives 0 and a write is dropped, and each one is counted
;;;; and named once (address, size, the thread's pc) so that a run shows
;;;; which unit LV1 needs next (CLAUDE.md: refuse, count or name).

(in-package :sys.ps3.hw)

(defconstant +unassigned-max+ 4096)        ; the distinct addresses named; the rest are only counted

(declaim (type u64 *unassigned*) (type u32 *unassigned-n*)
         (type (simple-array u64 (4096)) *unassigned-at*))
(defparameter *unassigned* 0)              ; accesses to an address no unit answers
(defparameter *unassigned-n* 0)
(defparameter *unassigned-at* (make-array 4096 :element-type 'u64 :initial-element 0))

(declaim (type u64 *unassigned-last* *unassigned-last-pc*))
(defparameter *unassigned-last* 0)            ; the last such access, for the summary: a poll shows there
(defparameter *unassigned-last-pc* 0)

(declaim (type u32 *reserved*))
(defparameter *reserved* 0)

;;; ---- O(1) per-page code invalidation for the recompiler (src/rec/ppc.lisp) -----------------------
;;; Marks each 256-byte physical line of XDR from which a recompiled block fetched an instruction.
;;; Any phys-write into a marked line clears its mark and increments the 4 KiB page's generation in
;;; *hw-page-gen* (O(1), zero scanning, zero full cache resets). Zero overhead when built with :interp.

(defconstant +hw-code-lines+ (ash +xdr-size+ -8))
(defconstant +hw-code-pages+ (ash +xdr-size+ -12))

(declaim (type (simple-array u8 (#x100000)) *hw-code-lines*)
         (type (simple-array u32 (#x10000)) *hw-page-gen*)
         (type (simple-array u32 (256)) *hw-dirty-pgs*)
         (type u32 *hw-dirty-pgn*)
         (type u8 *hw-mmio-written* *hw-code-dirty* *hw-dirty-pg-ovf*)
         (type u64 *hw-rec-page-pa* *hw-code-writes*))
(define-tls *hw-mmio-written* *hw-rec-page-pa*)
(defparameter *hw-code-lines* (make-array #x100000 :element-type 'u8 :initial-element 0))
(defparameter *hw-page-gen* (make-array #x10000 :element-type 'u32 :initial-element 1))
(defparameter *hw-dirty-pgs* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *hw-dirty-pgn* 0)
(defparameter *hw-mmio-written* 0)
(defparameter *hw-code-dirty* 0)
(defparameter *hw-dirty-pg-ovf* 0)
(defparameter *hw-rec-page-pa* 0)
(defparameter *hw-code-writes* 0)

(defun hw-code-clear-lines ()
  (dotimes (i +hw-code-lines+) (setf (aref *hw-code-lines* i) 0))
  (dotimes (i +hw-code-pages+)
    (setf (aref *hw-page-gen* i) (wrap 32 (+ (aref *hw-page-gen* i) 1))))
  (setq *hw-mmio-written* 0 *hw-code-dirty* 0 *hw-dirty-pgn* 0 *hw-dirty-pg-ovf* 0 *hw-code-writes* 0)
  nil)

(defun hw-code-mark-dirty (ln)
  (declare (type u32 ln))
  (when (and (< ln +hw-code-lines+) (/= (aref *hw-code-lines* ln) 0))
    (with-hw-lock
      (when (/= (aref *hw-code-lines* ln) 0)
        (let* ((pg (ash ln -4))
               (base (ash pg 4)))
          (declare (type u32 pg base))
          ;; clear all 16 256-byte line marks on PG so further stores to this overwritten page stay fast
          (dotimes (i 16) (setf (aref *hw-code-lines* (+ base i)) 0))
          (setf (aref *hw-page-gen* pg) (wrap 32 (+ (aref *hw-page-gen* pg) 1)))
          (setq *hw-code-writes* (+ *hw-code-writes* 1)
                *hw-code-dirty* 1)
          (when (= *hw-dirty-pg-ovf* 0)
            (if (< *hw-dirty-pgn* 256)
                (progn (setf (aref *hw-dirty-pgs* *hw-dirty-pgn*) pg)
                       (setq *hw-dirty-pgn* (+ *hw-dirty-pgn* 1)))
                (setq *hw-dirty-pg-ovf* 1)))))))
  nil)

(defun hw-code-stored (pa size)
  "SIZE bytes were stored at PA: nothing to do where only the interpreter runs"
  (declare (type u64 pa) (type u32 size) (ignorable pa size))
  (build-case
    (:interp nil)
    (t (when (< pa +xdr-size+)
         (let ((ln0 (wrap 32 (ash pa -8)))
               (ln1 (wrap 32 (ash (+ pa (- size 1)) -8))))
           (declare (type u32 ln0 ln1))
           (hw-code-mark-dirty ln0)
           (unless (= ln1 ln0) (hw-code-mark-dirty ln1))))))
  nil)

(defun hw-code-read (ea)
  "instruction word at EA within the active 4 KiB physical page *hw-rec-page-pa*, marking its 256-byte line"
  (declare (type u64 ea))
  (let ((pa (logior *hw-rec-page-pa* (logand ea #xFFF))))
    (declare (type u64 pa))
    (when (and (< pa +xdr-size+) (= (aref *hw-code-lines* (wrap 32 (ash pa -8))) 0))
      ;; the mark is seen before the word is read, or a store in between would find no mark (PPC-ICBI)
      (setf (aref *hw-code-lines* (wrap 32 (ash pa -8))) 1)
      (hw-fence))
    (bswap 32 (host-wmem-read32 pa))))

(defun mem-reset ()
  "the wide space reserved (XDR: 2^28 bytes, 2^29 with --otheros VRAM, or 2^39 with --hdd) and the counts cleared"
  (when (= *reserved* 0)
    (host-wmem-reserve (max (patac-wide-bits) (if (= *lv1-active* 1) 29 28)))
    (setq *reserved* 1))
  (when (= *hw-runs-at* 0) (setq *hw-runs-at* (stage-alloc 128)))
  (setq *unassigned* 0 *unassigned-n* 0)
  (build-case (:interp nil) (t (hw-code-clear-lines)))
  (be-reset)
  (iic-reset)
  (spe-reset)
  (isolate-reset)
  (sciso-reset)
  (sb-reset)
  (sbpic-reset)
  (sbregs-reset)
  (rsx-reset)
  (ioc-reset)
  (gelic-reset)
  (patac-reset)
  (encdec-reset)
  (sc-reset)
  (flash-reset)
  (lv1-reset)
  (lv1-ohci-reset)
  nil)

(defun unassigned (pa size write v)
  "an access to real address PA that no unit answers: counted, and named the first time"
  (declare (type u64 pa v) (type u32 size write))
  (setq *unassigned* (+ *unassigned* 1) *unassigned-last* pa *unassigned-last-pc* *pc-now*)
  (let ((seen nil))
    (dotimes (k *unassigned-n*)
      (when (= (aref *unassigned-at* k) pa) (setq seen t)))
    (unless (or seen (>= *unassigned-n* +unassigned-max+))
      (setf (aref *unassigned-at* *unassigned-n*) pa)
      (setq *unassigned-n* (+ *unassigned-n* 1))
      (if (= write 1)
          (say 1 "ps3: no unit at " (hex pa 11) ": write" (udec (* size 8)) " " (hex v (* size 2)) " pc " (hex *pc-now* 8))
          (say 1 "ps3: no unit at " (hex pa 11) ": read" (udec (* size 8)) " pc " (hex *pc-now* 8)))))
  nil)

(defun say-unassigned ()
  (say 1 "ps3: " (udec *unassigned*) " accesses to " (udec *unassigned-n*) " addresses no unit answers; the last at "
       (hex *unassigned-last* 11) " pc " (hex *unassigned-last-pc* 8)))

;;; ---- the real addresses ----------------------------------------------------------------------------
;;;
;;; Two maps: the memory, and behind it, under the hardware's lock, the units. A unit answers accesses of its registers'
;;; size at their own place: the mask of a :decode has the two bits (or three) inside a register, so an access that is not
;;; aligned is no unit's, and is named. The flash, syscon, the SPEs, the windows and the serial port take any place.

(defun be-unit-read (pa size)
  "the Cell's units by their table (be.lisp); a place there that is no register's, at another size, is no unit's"
  (declare (type u64 pa) (type u32 size))
  (if (= (be-p pa size) 1) (be-read pa size) (progn (unassigned pa size 0 0) 0)))

(defun be-unit-write (pa size v)
  (declare (type u64 pa v) (type u32 size))
  (when (or (= (be-p pa size) 0) (= (be-write pa size v) 0)) (unassigned pa size 1 v))
  nil)

(defbusmap hw-unit (:bits 60 :order :be :sizes (8 16 32 64) :aligned t
                    :default (:read (progn (unassigned a bytes 0 0) 0) :write (unassigned a bytes 1 v)))
  (ohci      #x12000000 #x1000 :sizes (32) :when (= *lv1-active* 1) :read (lv1-ohci-read a) :write (lv1-ohci-write a v))
  ;; the Cell: the IIC's two threads and its two registers, the SPEs, the other units
  (iic       (:decode #xFFFFFFFFFFFFFC7 #x20000508400) :sizes (64) :read (iic-read a) :write (iic-write a v))
  (iic-ir    (:decode #xFFFFFFFFFFFFFF7 #x20000508440) :sizes (64) :read (iic-read a) :write (iic-write a v))
  (spe       #x20000000000 #x410000 :read (spe-read a bytes) :write (spe-write a bytes v))
  (be        #x20000410000 #x3F0000 :read (be-unit-read a bytes) :write (be-unit-write a bytes v))
  ;; the Southbridge
  (sbpic     (:decode #xFFFFFFFFFFFF003 #x24000008000) :sizes (32) :read (sbpic-read a) :write (sbpic-write a v))
  (flash     #x2401F000000 #x1000000 :read (flash-read a bytes) :write (flash-write a bytes v))
  (sc        #x2400008C000 #x2000 :read (sc-read a bytes) :write (sc-write a bytes v))
  (sc-words  (:decode #xFFFFFFFFFFFFEFB #x2400008E000) :read (sc-read a bytes) :write (sc-write a bytes v))
  (win       #x24000FFF020 128 :sizes (32) :read (win-read a) :write (win-write a v))
  (sio       #x24000FFF300 32 :sizes (32) :read (sio-read a) :write (sio-write a v))
  (patac-bm  (:decode #xFFFFFFFFFFFE003 #x24003800000) :sizes (32) :read (patac-read a) :write (patac-write a v))
  (encdec    (:decode #xFFFFFFFFFFFF003 #x24003005000) :sizes (32) :read (encdec-read a) :write (encdec-write a v))
  (encdec-2  (:decode #xFFFFFFFFFFFF003 #x24003006000) :sizes (32) :read (encdec-read a) :write (encdec-write a v))
  ;; the clock control of each block of 4 KiB lies over Gelic's and the ATA control blocks' last words
  (clocks    (:decode #xFFFFFFFFF000FFF #x24003000FF0) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (gelic     (:decode #xFFFFFFFFFFFF003 #x24003004000) :sizes (32) :read (gelic-read a) :write (gelic-write a v))
  (patac-ctl (:decode #xFFFFFFFFFFFE003 #x24003000000) :sizes (32) :read (patac-read a) :write (patac-write a v))
  (sb-ports  (:decode #xFFFFFFFFFFFFFC3 #x24000080200) :sizes (32) :read (sb-port-read a) :write (sb-port-write a v))
  ;; the areas of sbregs.lisp: +1800..+2FFF, +D000..+DFFF, +80000..+8BFFF, +FFF500..+FFF5FF
  (sbregs-1  (:decode #xFFFFFFFFFFFF803 #x24000001800) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (sbregs-2  (:decode #xFFFFFFFFFFFF003 #x24000002000) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (sbregs-d  (:decode #xFFFFFFFFFFFF003 #x2400000D000) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (sbregs-80 (:decode #xFFFFFFFFFFF8003 #x24000080000) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (sbregs-88 (:decode #xFFFFFFFFFFFC003 #x24000088000) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (sbregs-f5 (:decode #xFFFFFFFFFFFFF03 #x24000FFF500) :sizes (32) :read (sbregs-read a) :write (sbregs-write a v))
  (rsx       (:decode #xFFFFFFFFF000003 #x28000000000) :sizes (32) :read (rsx-read a) :write (rsx-write a v)))

(defun hw-device-read (pa size)
  (declare (type u64 pa) (type u32 size))
  (with-hw-lock-u64
    ;; a read may raise an interrupt too (the last word of an ATA sector): the block is left after it as well
    (build-case (:interp nil) (t (setq *hw-mmio-written* 1)))
    (case size
      (1 (hw-unit-read8 pa)) (2 (hw-unit-read16 pa)) (4 (hw-unit-read32 pa)) (t (hw-unit-read64 pa)))))

(defun hw-device-write (pa size v)
  (declare (type u64 pa v) (type u32 size))
  (build-case (:interp nil) (t (setq *hw-mmio-written* 1)))
  (with-hw-lock
    (case size
      (1 (hw-unit-write8 pa v)) (2 (hw-unit-write16 pa v)) (4 (hw-unit-write32 pa v)) (t (hw-unit-write64 pa v))))
  nil)

(defun ram-end ()
  "the bytes of memory from real address 0: the XDR, and with --otheros the RSX's memory after it"
  (if (= *lv1-active* 1) (+ +lv1-vram-pa+ +lv1-vram-size+) +xdr-size+))

(defbusmap hw-real (:bits 60 :order :be :sizes (8 16 32 64)
                    :default (:read (hw-device-read a bytes) :write (hw-device-write a bytes v)))
  ;; after the store: a block the other thread makes from now on is of the new word
  (ram 0 #x1000000000000000 :ram 0 :wide t :limit (ram-end) :after-write (hw-code-stored a bytes)))

(defun phys-read (pa size)
  "SIZE bytes (1, 2, 4, 8) at real address PA, big-endian"
  (declare (type u64 pa) (type u32 size))
  (case size
    (1 (hw-real-read8 pa)) (2 (hw-real-read16 pa)) (4 (hw-real-read32 pa)) (t (hw-real-read64 pa))))

(defun phys-write (pa size v)
  "SIZE bytes (1, 2, 4, 8) of V at real address PA, big-endian"
  (declare (type u64 pa v) (type u32 size))
  (case size
    (1 (hw-real-write8 pa (wrap 8 v))) (2 (hw-real-write16 pa (wrap 16 v))) (4 (hw-real-write32 pa (wrap 32 v)))
    (t (hw-real-write64 pa v)))
  nil)
