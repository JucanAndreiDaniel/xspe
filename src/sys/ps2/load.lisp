;;;; load.lisp - the PS2's loader: CD/DVD images (2048 or 2352-byte sectors), cdrom0: paths, SYSTEM.CNF's BOOT2, ELF32 executables.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A PS2 disc is ISO 9660 (src/lib/iso.lisp). An image is a plain one of
;;;; 2048-byte sectors (a DVD's .iso) or a raw CD image of 2352-byte
;;;; sectors (a .bin: CD-ROM XA mode 2 form 1 keeps the data at byte 24,
;;;; mode 1 at 16 [ECMA130]); the loader tells them apart by where the
;;;; primary volume descriptor's "CD001" is. SYSTEM.CNF's BOOT2 line names
;;;; the executable, as the PS2's boot ROM reads it ("BOOT2 =
;;;; cdrom0:\SCPS_110.32;1" [PS2TEK] "SYSTEM.CNF"); it is an ELF32
;;;; little-endian MIPS executable whose PT_LOAD segments are copied to
;;;; their addresses (the bss zeroed). Paths of the IOP's cdrom0: device
;;;; are the disc's, with '\' separators and a ";1" version.

(in-package :sys.ps2)

(declaim (type (unsigned-byte 32) *ldr-buf* *disc-type*))
(defparameter *ldr-buf* 0)             ; a 4 KiB staging buffer
(defparameter *disc-type* 0)           ; 0 none, #x12 PS2 CD, #x14 PS2 DVD (sceCdGetDiskType)

(defun disc-probe (h raw skip)
  "is there a primary volume descriptor at sector 16 with RAW-byte sectors, data at SKIP"
  (declare (type s32 h) (type (unsigned-byte 32) raw skip))
  (and (= (host-file-read h (+ (* 16 raw) skip) *ldr-buf* 8) 8)
       (= (mem-read 8 *ldr-buf*) 1) (bytes= (+ *ldr-buf* 1) "CD001")))

(defun disc-open (h)
  "take the host file H as the disc -> 0, or an error when it is not an image"
  (declare (type s32 h))
  (cond ((disc-probe h 2048 0) (setq *iso-raw-size* 2048 *iso-raw-skip* 0 *disc-type* #x14))
        ((disc-probe h 2352 24) (setq *iso-raw-size* 2352 *iso-raw-skip* 24 *disc-type* #x12))
        ((disc-probe h 2352 16) (setq *iso-raw-size* 2352 *iso-raw-skip* 16 *disc-type* #x12))
        (t (return-from disc-open fmt-e-format)))
  (iso-attach h)
  (iso-read-volume))

(defun cd-path (src len dst)
  "the disc path of the IOP path at flat SRC (LEN bytes; \"cdrom0:\\DIR\\NAME;1\") written to DST:
   no device, '/' separators, no leading separator, no version -> its length"
  (declare (type (unsigned-byte 32) src len dst))
  (let ((i 0) (n 0))
    (declare (type (unsigned-byte 32) i n))
    (dotimes (k len) (when (= (mem-read 8 (+ src k)) 58) (setq i (+ k 1))))   ; after the last ':'
    (loop while (and (< i len) (or (= (mem-read 8 (+ src i)) 92) (= (mem-read 8 (+ src i)) 47))) do
      (setq i (+ i 1)))
    (loop while (< i len) do
      (let ((c (mem-read 8 (+ src i))))
        (when (or (= c 59) (= c 0)) (return))
        (mem-write 8 (+ dst n) (if (= c 92) 47 c))
        (setq n (+ n 1) i (+ i 1))))
    n))

(defun cd-lookup (src len)
  "look the IOP path at flat SRC up on the disc -> 0 with *ISO-FILE-LBA* / *ISO-FILE-SIZE*, or < 0"
  (declare (type (unsigned-byte 32) src len))
  (if (< *iso-handle* 0)
      fmt-e-notfound
      (let* ((mark *stage-top*) (p (stage-alloc 512)) (n (cd-path src (min len 500) p))
             (r (iso-lookup p n)))
        (setq *stage-top* mark)
        r)))

(defun cd-read (lsn count dst)
  "COUNT sectors from LSN to flat DST -> 0 or an error"
  (declare (type (unsigned-byte 32) lsn count dst))
  (iso-read-raw lsn (* count iso-sector) dst))

(defun cd-read-bytes (lba off n dst)
  "N bytes at byte OFF of the file at sector LBA to flat DST"
  (declare (type (unsigned-byte 32) lba dst) (type (unsigned-byte 64) off n))
  (let ((done 0))
    (declare (type (unsigned-byte 64) done))
    (loop while (< done n) do
      (let* ((at (+ off done)) (sector (+ lba (floor at iso-sector))) (in (mod at iso-sector))
             (k (min (- n done) (- iso-sector in))))
        (when (< (iso-read-raw sector iso-sector *ldr-buf*) 0) (return-from cd-read-bytes -1))
        (guest-move (+ dst done) (+ *ldr-buf* in) k)
        (setq done (+ done k))))
    0))

;;; ---- ELF32 -------------------------------------------------------------------------------------

(declaim (type (unsigned-byte 32) *elf-entry* *elf-gp*))
(defparameter *elf-entry* 0)
(defparameter *elf-gp* 0)

(defun ps2-load-elf (elf size)
  "load the ELF32 little-endian MIPS executable at flat ELF (SIZE bytes) into EE RAM -> 0 or an error"
  (declare (type (unsigned-byte 32) elf size))
  (unless (and (>= size 52) (= (mem-read 32 elf) #x7F454C46) (= (mem-read 8 (+ elf 4)) 1) (= (mem-read 8 (+ elf 5)) 1))
    (return-from ps2-load-elf fmt-e-format))
  (let ((phoff (le32 (+ elf 28))) (phentsize (le16 (+ elf 42))) (phnum (le16 (+ elf 44))))
    (setq *elf-entry* (le32 (+ elf 24)))
    (dotimes (i phnum)
      (let* ((ph (+ elf phoff (* i phentsize)))
             (type (le32 ph)) (off (le32 (+ ph 4))) (vaddr (le32 (+ ph 8)))
             (filesz (le32 (+ ph 16))) (memsz (le32 (+ ph 20))))
        (when (= type 1)
          (let ((dst (ee-addr vaddr)))
            (say 1 "elf: segment " (hex vaddr 8) " file " (hex filesz 8) " memory " (hex memsz 8))
            (guest-move dst (+ elf off) (min filesz (max 0 (- size off))))
            (when (> memsz filesz) (guest-zero (+ dst filesz) (- memsz filesz)))))
        (when (= type #x70000000)       ; .reginfo: ri_gp_value at +20
          (setq *elf-gp* (le32 (+ elf off 20)))))))
  (say 1 "elf: entry " (hex *elf-entry* 8) " gp " (hex *elf-gp* 8))
  0)

;;; ---- booting --------------------------------------------------------------------------------

(defun cnf-boot2 (cnf n dst)
  "BOOT2's value in SYSTEM.CNF (N bytes at flat CNF) to DST -> its length, 0 when absent"
  (declare (type (unsigned-byte 32) cnf n dst))
  (dotimes (i n)
    (when (and (<= (+ i 5) n) (bytes= (+ cnf i) "BOOT2"))
      (let ((k (+ i 5)) (len 0))
        (declare (type (unsigned-byte 32) k len))
        (loop while (and (< k n) (or (= (mem-read 8 (+ cnf k)) 32) (= (mem-read 8 (+ cnf k)) 61))) do
          (setq k (+ k 1)))
        (loop while (and (< k n) (>= (mem-read 8 (+ cnf k)) 32)) do
          (mem-write 8 (+ dst len) (mem-read 8 (+ cnf k)))
          (setq len (+ len 1) k (+ k 1)))
        (return-from cnf-boot2 len))))
  0)

(declaim (type (unsigned-byte 32) *boot-irx* *boot-irx-size* *boot-irx-id*))
(defparameter *boot-irx* 0)               ; the IRX given as the program (staged), 0 none
(defparameter *boot-irx-size* 0)
(defparameter *boot-irx-id* 0)            ; its module's id on the IOP, 0 none

(defun ps2-start-irx ()
  "the IRX given as the program loaded and started on the IOP, as ps2link's execiop runs one: argv[0] its path, the
   EE with no program; the run ends when its start returns (IOP-MODULE-STARTED) -> 0, or the load's error"
  (let ((id (iop-load-module *boot-irx* *boot-irx-size*)))
    (declare (type (signed-byte 32) id))
    (if (< id 0)
        (progn (say 0 "load: the IRX does not load (" (dec id) ")") id)
        (progn (setq *iop-lle-on* 1 *boot-irx-id* id)
               (iop-start-module id *boot-path* *boot-path-len* 0 0)
               0))))

(defun ps2-boot-image (path len)
  "boot the image or executable whose host path is LEN bytes at flat PATH -> 0 or an error"
  (declare (type (unsigned-byte 32) path len))
  (setq *ldr-buf* (stage-alloc 4096) *boot-irx* 0 *boot-irx-id* 0)
  (let ((h (host-file-open path len)))
    (when (< h 0)
      (say 0 "load: cannot open the image")
      (return-from ps2-boot-image fmt-e-io))
    (let ((size (host-file-size h)))
      ;; an ELF executable as it is; an IRX (type #xFF80) is the IOP's (PS2-START-IRX)
      (when (and (= (host-file-read h 0 *ldr-buf* 4) 4) (= (mem-read 32 *ldr-buf*) #x7F454C46))
        (let ((elf (stage-alloc size)))
          (host-file-read h 0 elf size)
          (setq *boot-path* path *boot-path-len* len)
          (when (and (>= size 52) (= (logior (mem-read 8 (+ elf 16)) (ash (mem-read 8 (+ elf 17)) 8)) #xFF80))
            (setq *boot-irx* elf *boot-irx-size* size)
            (return-from ps2-boot-image 0))
          (return-from ps2-boot-image (ps2-load-elf elf size))))
      (let ((r (disc-open h)))
        (unless (= r 0)
          (say 0 "load: not a disc image")
          (return-from ps2-boot-image r)))
      (say 1 "load: disc, " (udec *iso-sectors*) " sectors of " (udec *iso-raw-size*) " bytes")
      (unless (= (iso-lookup-literal "SYSTEM.CNF") 0)
        (say 0 "load: no SYSTEM.CNF")
        (return-from ps2-boot-image fmt-e-notfound))
      (let* ((cnf (stage-alloc 4096)) (n (min 4000 *iso-file-size*)))
        (cd-read-bytes *iso-file-lba* 0 n cnf)
        (let* ((boot (stage-alloc 256)) (blen (cnf-boot2 cnf n boot)))
          (when (= blen 0)
            (say 0 "load: SYSTEM.CNF has no BOOT2")
            (return-from ps2-boot-image fmt-e-format))
          (say 1 "load: BOOT2 " (text boot blen))
          (setq *boot-path* boot *boot-path-len* blen)
          (unless (= (cd-lookup boot blen) 0)
            (say 0 "load: the executable is not on the disc")
            (return-from ps2-boot-image fmt-e-notfound))
          (let* ((esize *iso-file-size*) (elf (stage-alloc esize)))
            (cd-read-bytes *iso-file-lba* 0 esize elf)
            (ps2-load-elf elf esize)))))))
