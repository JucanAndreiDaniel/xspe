;;;; mem.lisp - the Q35 machine's physical memory: RAM, the BIOS at the top of 4 GiB and below 1 MiB, PAM, the A20 gate, code pages.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; RAM is the wide space at its physical address (params.lisp): from 0 to
;;;; *RAM-TOP* below 4 GiB and from 4 GiB to *RAM-HIGH*. QEMU 11.1.2's q35
;;;; splits it so ([QEMU-Q35], run with -m 2560M, 2816M, 3G, 6G: info mtree
;;;; -f): with less than B0000000h (2816 MiB) all of it is below 4 GiB, else
;;;; 2 GiB is and the rest is from 4 GiB. Below 4 GiB there are two holes ([Q35] "System Address Map" *unverified*,
;;;; and QEMU's map, [QEMU-Q35] runs):
;;;;
;;;;   A0000h-BFFFFh  the legacy video window: a VGA function's (board.lisp),
;;;;                  else no device (reads all ones); RAM while SMRAM is
;;;;                  open, or to the CPU in SMM (MCH 9Dh, SMRAMC)
;;;;   C0000h-FFFFFh  13 PAM segments (MCH 90h-96h, [Q35] 5.1.15-21
;;;;                  *unverified*): 16 KiB each from C0000h, 64 KiB at
;;;;                  F0000h; each segment's 2 bits say whether reads and
;;;;                  writes go to RAM (bit 0 read, bit 1 write) or to the
;;;;                  ROM: the BIOS's last 128 KiB at E0000h-FFFFFh, nothing
;;;;                  (zeros, writes dropped) at C0000h-DFFFFh
;;;;
;;;; The BIOS image is the top of 4 GiB too (its size below 100000000h),
;;;; read only. With OVMF it is OVMF's code, and its variable store is a
;;;; CFI flash just below (src/dev/storage/pflash, QEMU's pflash1 [QEMU-PFLASH]). Above RAM's top the board decodes MMIO (board.lisp:
;;;; Q35-MMIO-READ, -WRITE). The A20 gate (port 92h, the i8042's output
;;;; port) masks address bit 20 while closed.
;;;;
;;;; The CPU's decode cache keeps an instruction while its page's version is
;;;; unchanged (I386-CODE-VERSION, cpu.lisp): a write to a page code was
;;;; read from changes the page's count, and the PAM or A20 changing the
;;;; map changes the global one. Each RAM page's version is a word in the
;;;; wide space at +VER-BASE+ (sparse: only the pages code ran from take
;;;; host memory): bit 31 says code was read from it, bits 23:0 count.

(in-package :sys.q35)

(declaim (type u32 *ram-top* *a20-mask* *bios-ea* *bios-size* *code-gen*)
         (type u64 *ram-size* *ram-high*)
         (type (simple-array u8 (13)) *pam*))
(defparameter *ram-size* #x8000000)
(defparameter *ram-top* #x8000000)          ; the end of RAM below 4 GiB
(defparameter *ram-high* #x100000000)       ; the end of RAM from 4 GiB (4 GiB: none there)
(defparameter *a20-mask* #xFFFFFFFF)
(defparameter *bios-ea* 0)                  ; the image's flat address (the staging area)
(defparameter *bios-size* 0)
(defparameter *pam* (make-array 13 :element-type 'u8 :initial-element 0))
;; OVMF's variable store (--ovmf): a CFI flash below the code, which is the BIOS image's place
(declaim (type dev.storage.pflash:pflash *vars*) (type u32 *vars-base*))
(defparameter *vars* (dev.storage.pflash:make-pflash))
(defparameter *vars-base* 0)
(defparameter *code-gen* 1)

(defun q35-ram-top () *ram-top*)

(defun ram-split (mib)
  "*RAM-SIZE*, *RAM-TOP* and *RAM-HIGH* for MIB MiB of RAM, split as QEMU's q35 does"
  (declare (type u64 mib))
  (let ((size (* mib #x100000)))
    (declare (type u64 size))
    (setq *ram-size* size)
    (if (>= size #xB0000000)
        (setq *ram-top* #x80000000 *ram-high* (+ #x100000000 (- size #x80000000)))
        (setq *ram-top* (wrap 32 size) *ram-high* #x100000000)))
  nil)

(defun ram-end ()
  "the end of RAM's physical addresses (the DMA of devices reaches below it)"
  (max *ram-top* *ram-high*))

(defun code-version (p)
  "the version of RAM page P (below +RAM-MAX-TOP+), the page marked as holding code"
  (declare (type u64 p))
  (let* ((a (+ +ver-base+ (* 4 p))) (v (wmem-read 32 a :le)))
    (declare (type u64 a) (type u32 v))
    (unless (logbitp 31 v) (wmem-write 32 a (logior v #x80000000) :le))
    (logand v #xFFFFFF)))

(defun map-changed ()
  "the map changed under the CPU's decode cache: every page's version changes"
  (setq *code-gen* (wrap 32 (+ *code-gen* 1)))
  nil)

(defun bios-byte-at (off)
  "byte OFF of the BIOS image (0 past it)"
  (declare (type u32 off))
  (if (< off *bios-size*) (mem-read 8 (+ *bios-ea* off)) #xFF))

(defun bios-read (off bytes)
  (declare (type u32 off bytes))
  (let ((v 0))
    (declare (type u32 v))
    (dotimes (k bytes) (setq v (logior v (ash (bios-byte-at (+ off k)) (* 8 k)))))
    v))

(defun code-touched (pa)
  "a write to PA: the page's version changes when code was read from it"
  (declare (type u64 pa))
  (let ((a (+ +ver-base+ (* 4 (ash pa -12)))))
    (declare (type u64 a))
    (when (< pa +ram-max-top+)
      (let ((v (wmem-read 32 a :le)))
        (declare (type u32 v))
        (when (logbitp 31 v) (wmem-write 32 a (logand (+ v 1) #xFFFFFF) :le)))))
  nil)

(defun smram-p ()
  "A0000h-BFFFFh is RAM (SMRAM): SMRAMC's G_SMRAME with D_OPEN, or the CPU in SMM ([Q35] SMRAMC *unverified*)"
  (let ((c (smramc)))
    (declare (type u32 c))
    (and (logbitp 3 c) (or (logbitp 6 c) (= (i386-smm *cpu*) 1)))))

(defun ram-touched (pa bytes)
  "a write of BYTES at PA: its page, and the next one's when it goes on there"
  (declare (type u64 pa) (type u32 bytes))
  (code-touched pa)
  (when (/= (ash pa -12) (ash (+ pa bytes -1) -12)) (code-touched (+ pa bytes -1)))
  nil)

;; x86's physical addresses, 52 bits at most. An access has no alignment: below 1 MiB one that touches a hole goes byte by
;; byte, each to its own region; elsewhere it goes whole to where its first byte lies, and one that passes RAM's end to MMIO
(defbusmap phys (:bits 52 :sizes (8 16 32) :order :le :aligned t
                 :default (:read (mmio-read a bytes) :write (mmio-write a bytes v)))
  (ram-640k  0 #xA0000 :ram 0 :wide t :limit #xA0000 :before-write (ram-touched a bytes))
  (ram-edge  0 #xA0000 :ram 0 :wide t :width 8 :before-write (code-touched a))
  (smram     #xA0000 #x20000 :ram #xA0000 :wide t :width 8 :when (smram-p) :before-write (code-touched a))
  (vga       #xA0000 #x20000 :width 8 :read (vga-read a 1) :write (vga-write a 1 v))
  (pam-c     #xC0000 #x4000 :count 12 :ram (+ #xC0000 (* #x4000 i)) :wide t :access :ro :width 8 :when (logbitp 0 (aref *pam* i)))
  (pam-f     #xF0000 #x10000 :ram #xF0000 :wide t :access :ro :width 8 :when (logbitp 0 (aref *pam* 12)))
  (pam-c-w   #xC0000 #x4000 :count 12 :ram (+ #xC0000 (* #x4000 i)) :wide t :access :wo :width 8 :when (logbitp 1 (aref *pam* i))
             :before-write (code-touched a))
  (pam-f-w   #xF0000 #x10000 :ram #xF0000 :wide t :access :wo :width 8 :when (logbitp 1 (aref *pam* 12))
             :before-write (code-touched a))
  (bios-128k #xE0000 #x20000 :rom (+ *bios-ea* (- *bios-size* #x20000)) :width 8 :when (>= *bios-size* #x20000))
  (no-rom    #xC0000 #x40000 :read 0 :write :ignored :width 8)
  (ram-1m    #x100000 #xFFF00000 :ram #x100000 :wide t :limit (- *ram-top* #x100000) :before-write (ram-touched a bytes))
  (vars      0 #x100000000 :window (*vars-base* (dev.storage.pflash:pflash-size *vars*))
             :read (dev.storage.pflash:pflash-read *vars* off bytes) :write (dev.storage.pflash:pflash-write *vars* off bytes v))
  (bios      0 #x100000000 :window ((- #x100000000 *bios-size*) *bios-size*) :read (bios-read off bytes) :write :ignored)
  (ram-4g    #x100000000 #xFFFFF00000000 :ram #x100000000 :wide t :limit (- *ram-high* #x100000000)
             :before-write (ram-touched a bytes)))

(defun a20 (pa)
  "PA behind the A20 gate, which the addresses from 4 GiB do not pass"
  (declare (type u64 pa))
  (if (> pa #xFFFFFFFF) pa (logand pa *a20-mask*)))

(defun q35-phys-read (pa size)
  "SIZE bytes (1, 2, 4) at physical address PA, little-endian, through the whole map"
  (declare (type u64 pa) (type u32 size))
  (case size (1 (phys-read8 (a20 pa))) (2 (phys-read16 (a20 pa))) (otherwise (phys-read32 (a20 pa)))))

(defun q35-phys-write (pa size v)
  "SIZE bytes (1, 2, 4) at physical address PA written V"
  (declare (type u64 pa) (type u32 size v))
  (case size (1 (phys-write8 (a20 pa) (wrap 8 v))) (2 (phys-write16 (a20 pa) (wrap 16 v))) (otherwise (phys-write32 (a20 pa) v)))
  nil)

(defun pam-set (i v)
  "PAM register I (0-6) written V: segment pairs ([Q35]: PAM0's high nibble is F0000h, its low nibble reserved)"
  (declare (type u32 i v))
  (if (= i 0)
      (setf (aref *pam* 12) (ldb (byte 2 4) v))
      (setf (aref *pam* (* 2 (- i 1))) (ldb (byte 2 0) v)
            (aref *pam* (+ (* 2 (- i 1)) 1)) (ldb (byte 2 4) v)))
  (map-changed)
  nil)

(defun mem-reset ()
  "RAM's contents stay (the wide space); the map at power-on: PAM all ROM, A20 open"
  (dotimes (k 13) (setf (aref *pam* k) 0))
  (setq *a20-mask* #xFFFFFFFF)
  (dev.storage.pflash:pflash-reset *vars*)
  (map-changed)
  nil)
