;;;; flash.lisp - the PS3's NOR flash: the chip's commands LV0 uses, and the image it holds.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The NOR flash is 16 MiB at the Southbridge's offset 0x1F00_0000, real
;;;; address 0x240_1F00_0000 ([PSDEVFL] "Common Flash Interface": the query
;;;; is written at 0x1f0000aa of ps3sbmmio; [CELLBOOT]: the NOR reset vector
;;;; 0x240_1FFC_0000 is bootldr, at the flash's 0xFC0000 in [PSDEVFL]'s
;;;; table). Its bus is 16 bits wide and big-endian: a command is the low
;;;; byte of a 16-bit write, and its address is the word address (the byte
;;;; offset / 2).
;;;;
;;;; The commands are those LV0's probe sends (0x08011E70), on the AMD
;;;; command set that the chip's CFI table names (primary vendor 0x0002):
;;;;   0xF0 anywhere            back to reading the array
;;;;   0x98 at word 0x55        the CFI query: word N reads CFI byte N
;;;;   0xAA at 0x555, 0x55 at 0x2AA, then 0x90 at 0x555
;;;;                            autoselect: words 0x0, 0x1, 0xE, 0xF the IDs
;;;; A program or an erase command is not described yet: it is named once
;;;; and the chip goes back to reading the array.
;;;;
;;;; The CFI bytes are [PSDEVFL]'s dump of a JTP-001 console (128 bytes: a
;;;; 16 MiB chip, 128 uniform 128 KiB sectors, primary table 1.3). The
;;;; device IDs are 0x227E, 0x2221, 0x2201, which LV0 takes as its flash
;;;; type 273 (0x08011FF8) *(the IDs of a 128 Mbit Spansion S29GL128; no
;;;; datasheet is local: unverified)*; the maker's ID (word 0) is 0x0001,
;;;; which LV0 does not read *(unverified)*.
;;;;
;;;; The image (boot.lisp): --flash FILE, a 16 MiB dump of the user's own
;;;; console; or --ros FILE, the CORE_OS package's decrypted payload, from
;;;; which the first region is built as [PSDEVFL] lays it out (the headers,
;;;; the flash format, the region table, ros0 and ros1) and the second
;;;; region's header. Each console's own regions (cISD, cCSD, cvtrm,
;;;; bootldr), the revoke lists and the second region's areas read as erased
;;;; (0xFF) in a built image. asecure_loader and eEID hold their file tables
;;;; with stand-ins of zeros for metldr.2 and EID0 to EID5: LV0 looks them up
;;;; by name, and only the isolation boundary reads them (isolate.lisp) (the
;;;; user's choice of a synthetic image, 2026-12-19). Writes the chip takes
;;;; are not described, so the image is never changed.

(in-package :sys.ps3.hw)

(defconstant +flash-pa+ #x2401F000000)
(defconstant +flash-size+ #x1000000)

(declaim (type u32 *flash* *fl-mode* *fl-step* *fl-named*))
(defparameter *flash* 0)                   ; the image's staging address
(defparameter *fl-mode* 0)                 ; 0 the array, 1 CFI, 2 autoselect
(defparameter *fl-step* 0)                 ; the unlock cycles seen (0, 1, 2)
(defparameter *fl-named* 0)

(defmacro cfi-bytes ()
  ;; [PSDEVFL] "Common Flash Interface", the JTP-001 dump: CFI bytes 0x00 to 0x7F
  (let ((b '(#x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00
             #x51 #x52 #x59 #x02 #x00 #x40 #x00 #x00 #x00 #x00 #x00 #x27 #x36 #x00 #x00 #x06
             #x06 #x09 #x10 #x03 #x05 #x03 #x02 #x18 #x02 #x00 #x06 #x00 #x01 #x7f #x00 #x00
             #x02 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #xff #xff #xff
             #x50 #x52 #x49 #x31 #x33 #x14 #x02 #x01 #x00 #x08 #x00 #x00 #x02 #xb5 #xc5 #x04
             #x01)))
    `(make-array 128 :element-type 'u8
                     :initial-contents ',(append b (make-list (- 128 (length b)) :initial-element #xff)))))

(declaim (type (simple-array u8 (128)) *cfi*))
(defparameter *cfi* (cfi-bytes))

(defun flash-p (pa)
  (declare (type u64 pa))
  (if (and (>= pa +flash-pa+) (< pa (+ +flash-pa+ +flash-size+))) 1 0))

(defun flash-word (w)
  "the 16-bit word W as the chip's mode reads it"
  (declare (type u32 w))
  (case *fl-mode*
    (1 (if (< w 128) (aref *cfi* w) 0))
    (2 (case w (0 #x0001) (1 #x227E) (#xE #x2221) (#xF #x2201) (t 0)))
    (t (logior (ash (mem-read 8 (+ *flash* (* 2 w))) 8) (mem-read 8 (+ *flash* (* 2 w) 1))))))

(defun flash-read (pa size)
  (declare (type u64 pa) (type u32 size))
  (let ((off (wrap 32 (- pa +flash-pa+))) (v 0))
    (declare (type u32 off) (type u64 v))
    (dotimes (i size v)
      (let* ((o (logand (+ off i) (- +flash-size+ 1))) (w (flash-word (ash o -1))))
        (declare (type u32 o w))
        (setq v (logior (ash (ldb (byte 56 0) v) 8) (if (= (logand o 1) 0) (ash w -8) (logand w #xFF))))))))

(defun flash-name (what w d)
  (declare (type u32 what w d))
  (when (< *fl-named* 16)
    (setq *fl-named* (+ *fl-named* 1))
    (if (= what 0)
        (say 1 "ps3: flash: command " (hex d 2) " at word " (hex w 6) " is not described (pc " (hex *pc-now* 8) ")")
        (say 1 "ps3: flash: a " (udec (* what 8)) "-bit write is not described (pc " (hex *pc-now* 8) ")")))
  nil)

;; a command's byte D, at the word address W: the unlock cycles are commands too, each only at its step
(defcommands nor-flash
  :width 8 :with ((w u32))
  :unknown ((flash-name 0 w insn) (setq *fl-mode* 0 *fl-step* 0))
  :doc "the AMD command set as LV0's probe sends it")
(definsn nor-flash reset "11110000" (:doc "back to reading the array")
  (setq *fl-mode* 0 *fl-step* 0))
(definsn nor-flash cfi-query "10011000" (:when (and (= *fl-step* 0) (= w #x55)))
  (setq *fl-mode* 1))
(definsn nor-flash unlock-1 "10101010" (:when (and (= *fl-step* 0) (= w #x555)))
  (setq *fl-step* 1))
(definsn nor-flash unlock-2 "01010101" (:when (and (= *fl-step* 1) (= w #x2AA)))
  (setq *fl-step* 2))
(definsn nor-flash autoselect "10010000" (:when (and (= *fl-step* 2) (= w #x555)))
  (setq *fl-mode* 2 *fl-step* 0))
(define-commands nor-flash :run nor-command)

(defun flash-write (pa size v)
  (declare (type u64 pa v) (type u32 size))
  (if (/= size 2)
      (flash-name size 0 0)
      (let ((w (logand (ash (wrap 32 (- pa +flash-pa+)) -1) #x7FF)) (d (ldb (byte 8 0) v)))
        (declare (type u32 w d))
        (nor-command w d)))
  nil)

(defun flash-reset ()
  (setq *fl-mode* 0 *fl-step* 0 *fl-named* 0)
  nil)

;;; ---- the image built from the CoreOS payload ([PSDEVFL]: the NOR table and its subpages) ----------

(defun img-put (off size v)
  "SIZE bytes of V, big-endian, at the image's OFF"
  (declare (type u32 off size) (type u64 v))
  (dotimes (i size) (mem-write 8 (+ *flash* off i) (ldb (byte 8 (* 8 (- size 1 i))) v)))
  nil)

(defmacro img-name (off name)
  "NAME's bytes (a literal, at most 32) at the image's OFF, zero-filled to 32"
  `(progn ,@(loop for i from 0 below 32
                  collect `(mem-write 8 (+ *flash* ,off ,i) ,(if (< i (length name)) (char-code (char name i)) 0)))))

(defmacro img-region (n off len name)
  "the region table's entry N: OFF and LEN (absolute offset, length) and NAME"
  (let ((e (+ #x410 (* 48 n))))
    `(progn (img-put ,e 8 ,(- off #x400)) (img-put ,(+ e 8) 8 ,len) (img-name ,(+ e 16) ,name))))

(defconstant +ros-body+ #x6FFFE0)          ; ros0's and ros1's length after their 16-byte headers
(defconstant +metldr-size+ #x1000)         ; the length of metldr.2's stand-in
(defconstant +eeid-size+ #x1DD0)           ; the eEID package's length: the end of EID5

(defmacro eeid-entry (n off len)
  "entry N of the eEID's file table: EID N at OFF from the region, LEN bytes"
  (let ((e (+ #x2F010 (* 16 n))))
    `(progn (img-put ,e 4 ,off) (img-put ,(+ e 4) 4 ,len) (img-put ,(+ e 8) 8 ,n))))

(defun flash-build (ros)
  "the 16 MiB image from the ROS payload staged at ROS (+ROS-BODY+ bytes)"
  (declare (type u32 ros))
  (dotimes (i +flash-size+) (mem-write 8 (+ *flash* i) #xFF))
  ;; 0FACE0FF DEADBEEF: 0x200 bytes, zero but the magic and the area's length in blocks
  (dotimes (i #x200) (mem-write 8 (+ *flash* i) 0))
  (img-put #x14 4 #x0FACE0FF) (img-put #x1C 4 #xDEADBEEF) (img-put #x2C 4 #x7800)
  ;; Flash Format: "IFI", type 1, version 2; the rest of its block erased
  (img-put #x200 4 #x49464900) (img-put #x204 4 1) (img-put #x208 4 2) (img-put #x20C 4 0)
  ;; Flashregion Table: version 1, 11 entries, the region's length; the entries
  (dotimes (i #x400) (mem-write 8 (+ *flash* #x400 i) 0))
  (img-put #x400 4 1) (img-put #x404 4 11) (img-put #x408 8 #xEFFC00)
  (img-region 0 #x000800 #x2E800 "asecure_loader")
  (img-region 1 #x02F000 #x10000 "eEID")
  (img-region 2 #x03F000 #x800 "cISD")
  (img-region 3 #x03F800 #x800 "cCSD")
  (img-region 4 #x040000 #x20000 "trvk_prg0")
  (img-region 5 #x060000 #x20000 "trvk_prg1")
  (img-region 6 #x080000 #x20000 "trvk_pkg0")
  (img-region 7 #x0A0000 #x20000 "trvk_pkg1")
  (img-region 8 #x0C0000 #x700000 "ros0")
  (img-region 9 #x7C0000 #x700000 "ros1")
  (img-region 10 #xEC0000 #x40000 "cvtrm")
  ;; asecure_loader: its file table ([PSDEVFL] "asecure loader": version 1, one entry, the region's length;
  ;; the entry's offset from 0x800, its length and its name), holding a stand-in for metldr.2, the
  ;; console's own encrypted loader that LV0 asks for by that name (its component 0xE). The stand-in is
  ;; zeros: LV0 hands it to an isolated SPU, and the isolation boundary does not run it (spu.lisp) (the
  ;; user's choice of a synthetic image, 2026-12-19)
  (dotimes (i #x40) (mem-write 8 (+ *flash* #x800 i) 0))
  (img-put #x800 4 1) (img-put #x804 4 1) (img-put #x808 8 #x2E800)
  (img-put #x810 8 #x40) (img-put #x818 8 +metldr-size+) (img-name #x820 "metldr.2")
  (dotimes (i +metldr-size+) (mem-write 8 (+ *flash* #x840 i) 0))
  ;; eEID: its header (six entries, the package's length) and its file table ([PSDEVFL] "Encrypted
  ;; Individual Data - eEID": each entry's offset from the region, its length and its EID number, here the
  ;; wiki's typical offsets and lengths), holding stand-ins for EID0 to EID5. Each EID is encrypted for its
  ;; console and only isolated SPU modules read it, so the stand-ins are zeros, as for metldr.2. The rest of
  ;; the region stays 0xFF, as the wiki gives it.
  (img-put #x2F000 4 6) (img-put #x2F004 4 +eeid-size+) (img-put #x2F008 8 0)
  (eeid-entry 0 #x70 #x860) (eeid-entry 1 #x8D0 #x2A0) (eeid-entry 2 #xB70 #x730)
  (eeid-entry 3 #x12A0 #x100) (eeid-entry 4 #x13A0 #x30) (eeid-entry 5 #x13D0 #xA00)
  (dotimes (i (- +eeid-size+ #x70)) (mem-write 8 (+ *flash* #x2F070 i) 0))
  ;; ros0 and ros1: a 16-byte header (0, the body's length), then the payload
  (dotimes (r 2)
    (let ((at (if (= r 0) #xC0000 #x7C0000)))
      (declare (type u32 at))
      (img-put at 8 0) (img-put (+ at 8) 8 +ros-body+)
      (dotimes (i +ros-body+) (mem-write 8 (+ *flash* at 16 i) (mem-read 8 (+ ros i))))))
  ;; 0FACE0FF DEADFACE: the magic, two values, and the two areas it lists, in 512-byte sectors, with the
  ;; program authority IDs [PSDEVFL] gives for them
  (dotimes (i #x800) (mem-write 8 (+ *flash* #xF00000 i) 0))
  (img-put #xF00014 4 #x0FACE0FF) (img-put #xF0001C 4 #xDEADFACE)
  (img-put #xF00020 8 3) (img-put #xF00028 8 2)
  (img-put #xF000C0 8 #x7900) (img-put #xF000C8 8 #x100)
  (img-put #xF000D0 8 #x1070000001000001) (img-put #xF000D8 8 3)
  (img-put #xF000E0 8 #x1070000002000001) (img-put #xF000E8 8 3)
  (img-put #xF00150 8 #x7A00) (img-put #xF00158 8 #x400)
  (img-put #xF00160 8 #x1070000001000001) (img-put #xF00168 8 3)
  (img-put #xF00170 8 #x1070000002000001) (img-put #xF00178 8 3)
  nil)
