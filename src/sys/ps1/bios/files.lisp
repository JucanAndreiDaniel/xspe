;;;; files.lisp - the HLE BIOS's files and executables: cdrom: paths, file descriptors, PS-X EXE, the boot.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "BIOS File Functions", "BIOS CDROM Functions" ("cdrom:\\PATH\\
;;;; NAME.EXT;1"), "CDROM File Formats" (SYSTEM.CNF: BOOT, TCB, EVENT,
;;;; STACK) and "CDROM File Formats - PS-X EXE" (the header: 800h bytes,
;;;; "PS-X EXE", then at 10h pc0, gp0, t_addr, t_size, d_addr, d_size,
;;;; b_addr, b_size, s_addr, s_size; the text follows). Files are read
;;;; straight from the disc's ISO 9660 file system (src/lib/iso.lisp, through
;;;; disc.lisp), not through the CD-ROM controller: the real BIOS uses the
;;;; controller, which only changes the timing. Memory cards are reported
;;;; absent here (their events time out); other devices do not exist.

(in-package :sys.ps1.bios)

;;; ---- paths ------------------------------------------------------------------------------------

(declaim (type u32 *path-buf* *file-buf*))
(defparameter *path-buf* 0)            ; staging: a path for iso-lookup
(defparameter *file-buf* 0)            ; staging: sectors read

(defun cdrom-path-p (s)
  "T when the guest string S names the cdrom: device"
  (declare (type u32 s))
  (and (= (logior (rd8 s) 32) 99) (= (logior (rd8 (+ s 1)) 32) 100) (= (logior (rd8 (+ s 2)) 32) 114)
       (= (logior (rd8 (+ s 3)) 32) 111) (= (logior (rd8 (+ s 4)) 32) 109)))

(defun iso-path (s)
  "the guest path S (\"cdrom:\\\\DIR\\\\NAME.EXT;1\") as iso-lookup's (\"DIR/NAME.EXT\")
   in *PATH-BUF* -> its length"
  (declare (type u32 s))
  (let ((i 0) (n 0))
    (declare (type u32 i n))
    ;; past the device name
    (loop while (and (< i 32) (/= (rd8 (+ s i)) 0) (/= (rd8 (+ s i)) 58)) do (setq i (+ i 1)))
    (if (= (rd8 (+ s i)) 58) (setq i (+ i 1)) (setq i 0))
    (loop while (or (= (rd8 (+ s i)) 92) (= (rd8 (+ s i)) 47)) do (setq i (+ i 1)))
    (loop
      (let ((c (rd8 (+ s i))))
        (when (or (= c 0) (= c 59) (>= n 250)) (return))
        (mem-write 8 (+ *path-buf* n) (if (= c 92) 47 c))
        (setq n (+ n 1) i (+ i 1))))
    n))

(defun find-file (s)
  "find the guest path S on the disc -> 0 with *iso-file-lba* and *iso-file-size*, or an error"
  (declare (type u32 s))
  (if (cdrom-path-p s) (iso-lookup *path-buf* (iso-path s)) fmt-e-notfound))

(defun to-ram (dst src n)
  "N bytes from staging SRC to guest RAM at DST"
  (declare (type u32 dst src n))
  (dotimes (i n) (wr8 (+ dst i) (mem-read 8 (+ src i))))
  nil)

;;; ---- file descriptors ---------------------------------------------------------------------------

(defconstant max-fds 8)
(declaim (type (simple-array (unsigned-byte 32) (8)) *fd-used* *fd-lba* *fd-size* *fd-pos*))
(defparameter *fd-used* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *fd-lba* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *fd-size* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *fd-pos* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))

(defun f-open (name mode)
  (declare (type u32 name mode) (ignore mode))
  (unless (cdrom-path-p name) (return-from f-open #xFFFFFFFF))
  (loop for i from 2 below max-fds do
    (when (= (aref *fd-used* i) 0)
      (unless (= (find-file name) 0) (return-from f-open #xFFFFFFFF))
      (setf (aref *fd-used* i) 1 (aref *fd-lba* i) *iso-file-lba* (aref *fd-size* i) *iso-file-size*
            (aref *fd-pos* i) 0)
      (return-from f-open i)))
  #xFFFFFFFF)

(defun f-read (fd dst len)
  (declare (type u32 fd dst len))
  (when (or (>= fd max-fds) (= (aref *fd-used* fd) 0)) (return-from f-read #xFFFFFFFF))
  (let ((pos (aref *fd-pos* fd)) (size (aref *fd-size* fd)) (done 0))
    (declare (type u32 pos size done))
    (when (>= pos size) (return-from f-read 0))
    (setq len (min len (- size pos)))
    (loop while (< done len) do
      (let* ((off (mod pos 2048)) (n (min (- 2048 off) (- len done))))
        (iso-read (+ (aref *fd-lba* fd) (floor pos 2048)) 2048 *file-buf*)
        (to-ram (+ dst done) (+ *file-buf* off) n)
        (setq done (+ done n) pos (+ pos n))))
    (setf (aref *fd-pos* fd) pos)
    done))

(defun f-write (fd src len)
  (declare (type u32 fd src len))
  (if (< fd 2)
      (progn (dotimes (i len) (tty-char (rd8 (+ src i)))) len)
      #xFFFFFFFF))

(defun f-lseek (fd off whence)
  (declare (type u32 fd off whence))
  (when (or (>= fd max-fds) (= (aref *fd-used* fd) 0)) (return-from f-lseek #xFFFFFFFF))
  (setf (aref *fd-pos* fd)
        (case whence
          (0 off)
          (1 (wrap 32 (+ (aref *fd-pos* fd) off)))
          (t (wrap 32 (+ (aref *fd-size* fd) off)))))
  (aref *fd-pos* fd))

(defun f-close (fd)
  (declare (type u32 fd))
  (if (or (>= fd max-fds) (= (aref *fd-used* fd) 0))
      #xFFFFFFFF
      (progn (setf (aref *fd-used* fd) 0) fd)))

(defun f-firstfile (pattern dirent)
  "firstfile: the file PATTERN names exactly (wildcards are not matched) -> DIRENT or 0"
  (declare (type u32 pattern dirent))
  (if (and (cdrom-path-p pattern) (= (find-file pattern) 0))
      (let ((n (iso-path pattern)) (k 0))
        (declare (type u32 k))
        ;; the name: after the last /
        (dotimes (i n) (when (= (mem-read 8 (+ *path-buf* i)) 47) (setq k (+ i 1))))
        (dotimes (i 20) (wr8 (+ dirent i) (if (< (+ k i) n) (mem-read 8 (+ *path-buf* k i)) 0)))
        (wr32 (+ dirent #x14) 0) (wr32 (+ dirent #x18) *iso-file-size*) (wr32 (+ dirent #x1C) 0)
        (wr32 (+ dirent #x20) *iso-file-lba*) (wr32 (+ dirent #x24) 0)
        dirent)
      0))

;;; ---- executables ------------------------------------------------------------------------------

;; the exec header (as Exec takes it): the PS-X EXE header from 10h, 3Ch bytes
(defconstant xh-pc0 #x00)
(defconstant xh-gp0 #x04)
(defconstant xh-taddr #x08)
(defconstant xh-tsize #x0C)
(defconstant xh-baddr #x18)
(defconstant xh-bsize #x1C)
(defconstant xh-saddr #x20)
(defconstant xh-ssize #x24)
(defconstant xh-sp #x28)
(defconstant xh-fp #x2C)
(defconstant xh-gp #x30)
(defconstant xh-ret #x34)
(defconstant xh-base #x38)

(defun load-exe (name hdr)
  "load the PS-X EXE the guest path NAME names: its header to HDR, its text to t_addr -> 1, or 0"
  (declare (type u32 name hdr))
  (unless (= (find-file name) 0)
    (say 1 "bios: Load: not found: " (text *path-buf* (iso-path name)))
    (return-from load-exe 0))
  (let ((lba *iso-file-lba*))
    (iso-read lba 2048 *file-buf*)
    (unless (bytes= *file-buf* "PS-X EXE")
      (say 1 "bios: Load: not a PS-X EXE")
      (return-from load-exe 0))
    (to-ram hdr (+ *file-buf* #x10) #x3C)
    (let ((taddr (rd32 (+ hdr xh-taddr))) (tsize (rd32 (+ hdr xh-tsize))) (off 0))
      (declare (type u32 off))
      (loop while (< off tsize) do
        (iso-read (+ lba 1 (floor off 2048)) 2048 *file-buf*)
        (to-ram (+ taddr off) *file-buf* (min 2048 (- tsize off)))
        (setq off (+ off 2048)))
      (say 1 "bios: loaded " (text *path-buf* (iso-path name)) " at " (hex taddr 8) ", "
           (udec tsize) " bytes, entry " (hex (rd32 (+ hdr xh-pc0)) 8))))
  1)

(defun hle-exec (hdr p1 p2)
  "Exec (A(43h)): clear the bss, keep the caller's registers in the header, start the program"
  (declare (type u32 hdr p1 p2))
  (let ((baddr (rd32 (+ hdr xh-baddr))) (bsize (rd32 (+ hdr xh-bsize)))
        (saddr (rd32 (+ hdr xh-saddr))) (ssize (rd32 (+ hdr xh-ssize))))
    (loop for i from 0 below bsize by 4 do (wr32 (+ baddr i) 0))
    (wr32 (+ hdr xh-ret) (reg r-ra)) (wr32 (+ hdr xh-sp) (reg r-sp)) (wr32 (+ hdr xh-fp) (reg r-fp))
    (wr32 (+ hdr xh-gp) (reg r-gp)) (wr32 (+ hdr xh-base) (reg r-s0))
    (unless (= saddr 0)
      (set-reg r-sp (+ saddr ssize))
      (set-reg r-fp (reg r-sp)))
    (setq *exec-hdr* hdr)
    (set-reg r-gp (rd32 (+ hdr xh-gp0)))
    (set-reg r-a0 p1) (set-reg r-a1 p2)
    (set-reg r-ra trap-execret)
    (say 1 "bios: Exec pc " (hex (rd32 (+ hdr xh-pc0)) 8) " gp " (hex (reg r-gp) 8) " sp " (hex (reg r-sp) 8))
    (set-pc (rd32 (+ hdr xh-pc0))))
  nil)

;;; ---- the kernel at boot -------------------------------------------------------------------------

(defun write-jump-stub (addr target reg)
  "lui REG, hi; ori REG, REG, lo; jr REG; nop"
  (declare (type u32 addr target reg))
  (wr32 addr (logior #x3C000000 (ash reg 16) (ash target -16)))
  (wr32 (+ addr 4) (logior #x34000000 (ash reg 21) (ash reg 16) (logand target #xFFFF)))
  (wr32 (+ addr 8) (logior 8 (ash reg 21)))
  (wr32 (+ addr 12) 0)
  nil)

(defun kernel-setup (tcbs evcbs)
  (declare (type u32 tcbs evcbs))
  (loop for a from 0 below k-end by 4 do (wr32 a 0))
  (setq *tcb-count* tcbs *evcb-count* evcbs *evcb-base* (+ k-tcb (* tcbs sizeof-tcb)))
  (when (> (+ *evcb-base* (* evcbs sizeof-evcb)) k-end)
    (setq *evcb-count* (floor (- k-end *evcb-base*) sizeof-evcb)))
  (write-jump-stub #x80 trap-exc r-k0)
  (write-jump-stub #xA0 trap-a0 8)
  (write-jump-stub #xB0 trap-b0 8)
  (write-jump-stub #xC0 trap-c0 8)
  (dotimes (i #xC0) (wr32 (+ k-table-a0 (* 4 i)) (+ trap-a-base (* 4 i))))
  (dotimes (i #x60) (wr32 (+ k-table-b0 (* 4 i)) (+ trap-b-base (* 4 i))))
  (dotimes (i #x20) (wr32 (+ k-table-c0 (* 4 i)) (+ trap-c-base (* 4 i))))
  ;; C(06h) ExceptionHandler is in RAM: games find it through GetC0Table and patch it
  (write-jump-stub k-pseudo-exc (+ trap-c-base (* 6 4)) r-k0)
  (wr32 (+ k-pseudo-exc 116) (logior k-pseudo-exc #x80000000))
  (wr32 (+ k-table-c0 (* 6 4)) (logior k-pseudo-exc #x80000000))
  ;; the table of tables
  (wr32 k-handlers (logior k-excb #x80000000)) (wr32 (+ k-handlers 4) 32)
  (wr32 k-process (logior k-pcb #x80000000)) (wr32 (+ k-process 4) 4)
  (wr32 k-threads (logior k-tcb #x80000000)) (wr32 (+ k-threads 4) (* *tcb-count* sizeof-tcb))
  (wr32 k-events (logior *evcb-base* #x80000000)) (wr32 (+ k-events 4) (* *evcb-count* sizeof-evcb))
  (wr32 k-pcb (logior k-tcb #x80000000))
  (wr32 k-tcb tcb-used)
  (loop for i from 1 below *tcb-count* do (wr32 (+ k-tcb (* i sizeof-tcb)) tcb-free))
  ;; "garbage" at address 0 that games read through null pointers (psx-spx, psxhlebios)
  (wr32 0 3) (wr32 4 #x800C5A27) (wr32 8 #x08000403)
  (setq *kheap-ptr* k-kheap *custom-exit* 0 *clear-pad* 1 *pad-started* 0
        *pad-buf1* 0 *pad-buf2* 0 *pad-buf-old* 0 *async-n* 0 *rand-seed* #x24040001)
  (dotimes (i 4) (setf (aref *autoack* i) 1))
  (dotimes (i max-fds) (setf (aref *fd-used* i) 0))
  nil)

(defun start-program (hdr sp)
  "start the program whose exec header is HDR with stack SP, as the BIOS leaves the machine"
  (declare (type u32 hdr sp))
  (let ((pc (rd32 (+ hdr xh-pc0))) (baddr (rd32 (+ hdr xh-baddr))) (bsize (rd32 (+ hdr xh-bsize))))
    (loop for i from 0 below bsize by 4 do (wr32 (+ baddr i) 0))
    (unless (= (rd32 (+ hdr xh-saddr)) 0)
      (setq sp (wrap 32 (+ (rd32 (+ hdr xh-saddr)) (rd32 (+ hdr xh-ssize))))))
    (dotimes (i 32) (set-reg i 0))
    (set-reg r-gp (rd32 (+ hdr xh-gp0)))
    (set-reg r-sp sp) (set-reg r-fp sp)
    (set-reg r-ra trap-exit)
    ;; as the real BIOS leaves it (SCPH1001, [XPS1EMU]): kernel mode,
    ;; interrupts off, COP2 on; CD-ROM and DMA IRQs unmasked
    (setf (cop0r 12) #x40000000)
    (io-write32 #x1F801074 #x0C)
    (io-write32 #x1F801070 0)
    (say 1 "bios: starting program pc " (hex pc 8) " gp " (hex (reg r-gp) 8) " sp " (hex sp 8))
    (set-pc pc))
  nil)

(defmacro ci= (p s)
  "T when the guest bytes at P are the literal S, ASCII case ignored"
  (let ((e (gensym "P")))
    `(let ((,e ,p))
       (and ,@(loop for c across s for k from 0
                    collect `(= (upcase8 (mem-read 8 (+ ,e ,k))) ,(char-code (char-upcase c))))))))

(defun cnf-value (p end)
  "the value after KEY = at P: its start (skipping spaces and the =)"
  (declare (type u32 p end))
  (loop while (and (< p end) (/= (mem-read 8 p) 61)) do (setq p (+ p 1)))
  (setq p (+ p 1))
  (loop while (and (< p end) (or (= (mem-read 8 p) 32) (= (mem-read 8 p) 9))) do (setq p (+ p 1)))
  p)

(defun cnf-hex (p end)
  (declare (type u32 p end))
  (let ((v 0))
    (declare (type u32 v))
    (loop while (< p end) do
      (let* ((c (mem-read 8 p))
             (d (cond ((and (>= c 48) (<= c 57)) (- c 48))
                      ((and (>= (logior c 32) 97) (<= (logior c 32) 102)) (+ 10 (- (logior c 32) 97)))
                      (t 99))))
        (when (= d 99) (return))
        (setq v (wrap 32 (+ (* v 16) d)) p (+ p 1))))
    v))

(defun bios-hardware ()
  "the hardware as the BIOS leaves it before the boot program runs"
  (io-write32 #x1F801060 #x00000B88)
  (io-write32 #x1F801814 0)
  (io-write32 #x1F801814 #x03000000)
  ;; the CD-ROM's interrupts enabled and acknowledged, as CdInit leaves them
  (io-write8 #x1F801800 1) (io-write8 #x1F801802 #x1F) (io-write8 #x1F801803 #x1F) (io-write8 #x1F801800 0)
  (setq *path-buf* (stage-alloc 512) *file-buf* (stage-alloc 4096))
  nil)

(defun bios-boot ()
  "boot the disc: SYSTEM.CNF's BOOT (else PSX.EXE), TCB, EVENT and STACK -> 0 or an error"
  (bios-hardware)
  (unless (= (disc-root) 0)
    (say 0 "bios: no ISO 9660 volume on the disc")
    (return-from bios-boot fmt-e-format))
  (let ((boot (stage-alloc 256)) (tcbs 4) (evcbs 16) (sp #x801FFFF0)
        (cnf (stage-alloc 4096)) (blen 0))
    (declare (type u32 tcbs evcbs sp blen))
    (setq blen (put-literal boot "cdrom:\\PSX.EXE;1"))
    (mem-write 8 (+ boot blen) 0)
    (if (= (iso-lookup-literal "SYSTEM.CNF") 0)
        (let ((size (min 2048 *iso-file-size*)))
          (iso-read *iso-file-lba* 2048 cnf)
          (let ((p cnf) (end (+ cnf size)))
            (declare (type u32 p end))
            (loop while (< p end) do
              (let ((e p))
                (declare (type u32 e))
                (loop while (and (< e end) (/= (mem-read 8 e) 10) (/= (mem-read 8 e) 13)) do (setq e (+ e 1)))
                (loop while (and (< p e) (or (= (mem-read 8 p) 32) (= (mem-read 8 p) 9))) do (setq p (+ p 1)))
                (cond ((ci= p "BOOT")
                       (let ((v (cnf-value p e)) (n 0))
                         (declare (type u32 n))
                         (loop while (and (< (+ v n) e) (> (mem-read 8 (+ v n)) 32) (< n 250)) do
                           (mem-write 8 (+ boot n) (mem-read 8 (+ v n)))
                           (setq n (+ n 1)))
                         (mem-write 8 (+ boot n) 0)))
                      ((ci= p "TCB") (setq tcbs (cnf-hex (cnf-value p e) e)))
                      ((ci= p "EVENT") (setq evcbs (cnf-hex (cnf-value p e) e)))
                      ((ci= p "STACK") (setq sp (cnf-hex (cnf-value p e) e))))
                (setq p (+ e 1))))))
        (say 1 "bios: no SYSTEM.CNF: PSX.EXE"))
    (setq tcbs (max 1 (min 16 tcbs)) evcbs (max 4 evcbs))
    (say 1 "bios: BOOT=" (text boot (cstr-len boot 250)) " TCB=" (udec tcbs) " EVENT=" (udec evcbs)
         " STACK=" (hex sp 8))
    (kernel-setup tcbs evcbs)
    (setq *conf-tcb* tcbs *conf-ev* evcbs *conf-sp* sp)
    ;; the boot path into RAM: the loader reads guest strings
    (let ((g #x7E80))
      (dotimes (i 128) (wr8 (+ g i) (mem-read 8 (+ boot i))))
      (when (= (load-exe g (logior k-exehdr #x80000000)) 0)
        (return-from bios-boot fmt-e-notfound)))
    (start-program (logior k-exehdr #x80000000) sp))
  0)

(defun bios-boot-exe (i)
  "side-load the PS-X EXE host file of command-line argument I -> 0 or an error"
  (declare (type u32 i))
  (bios-hardware)
  (let* ((name (stage-alloc 4096)) (len (host-arg i name 4000)) (h (if (< len 0) -1 (host-file-open name len))))
    (when (< h 0) (return-from bios-boot-exe fmt-e-io))
    (let ((buf (stage-alloc #x200000)) (size (min #x200000 (max 0 (host-file-size h)))))
      (host-file-read h 0 buf size)
      (host-file-close h)
      (unless (bytes= buf "PS-X EXE") (return-from bios-boot-exe fmt-e-format))
      (kernel-setup 4 16)
      (let ((hdr (logior k-exehdr #x80000000)))
        (to-ram hdr (+ buf #x10) #x3C)
        (to-ram (rd32 (+ hdr xh-taddr)) (+ buf #x800) (min (rd32 (+ hdr xh-tsize)) (- size #x800)))
        (start-program hdr #x801FFFF0))))
  0)
