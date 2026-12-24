;;;; board.lisp - the XPS H266's decode: the physical map, the I/O ports, PCI configuration, the timers, the reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host bus to the 82441FX ([440FX] 4.1, 4.3): a memory access goes to
;;;; the DRAM (mem.lisp's map) or to PCI; on PCI the card's BARs and ROM
;;;; answer, else the PIIX3 takes it subtractively to ISA, where the flash
;;;; answers its ranges. The local APIC (src/dev/irq/lapic, IA32_APIC_BASE's
;;;; window) is the CPU's own and answers before the bus. A memory access
;;;; nothing answers reads all ones.
;;;;
;;;; I/O: CONFADD (CF8h, 32 bits) and CONFDATA (CFCh-CFFh): configuration
;;;; mechanism #1 ([440FX] 3.1), bus 0 only: 00:00.0 the 82441FX, 00:07.0-2
;;;; the PIIX3, 00:0D.0 the VGA card. Then the card's ports, the IDE
;;;; channels, the PIIX3's own registers and the ISA devices (legacy.lisp).
;;;; A port nothing answers reads all ones: each such port is said once
;;;; (--log 2) and counted, so the BIOS's accesses to what is not described
;;;; (the Super I/O, the audio chip) show.
;;;;
;;;; PCI interrupts: the card has no INTx; the USB function's INTD# is not
;;;; raised. PIRQA-D (legacy.lisp's PIC-UPDATE) are kept for the cards a
;;;; later description adds.

(in-package :sys.xpsh266)

(declaim (type u32 *unassigned* *mem-unassigned*)
         (type (simple-array u8 (8192)) *port-seen*))
(defparameter *unassigned* 0)           ; port accesses nothing answered
(defparameter *mem-unassigned* 0)       ; memory accesses nothing answered
(defparameter *port-seen* (make-array 8192 :element-type 'u8 :initial-element 0))   ; a bit a port: said once

;; CONFADD (CF8h, 32 bits only): PORT-READ and PORT-WRITE send its accesses here, the offset 0
(defdevice confadd :size 4)
(defdevreg confadd confadd 0 :var *cf8* :keep #x80FFFFFC)
(define-device-access confadd :read confadd-read :write confadd-write)

(defun port-unassigned (port write v)
  "a port nothing answers: counted, said the first time (--log 2)"
  (declare (type u32 port write v))
  (setq *unassigned* (+ *unassigned* 1))
  (when (<= *unassigned* 4096)
    (if (= write 1)
        (say 3 "xpsh266: out " (hex port 4) " " (hex v 2) " at " (hex (aref (i386-sel *cpu*) 1) 4) ":" (hex (i386-eip *cpu*) 4))
        (say 3 "xpsh266: in " (hex port 4) " at " (hex (aref (i386-sel *cpu*) 1) 4) ":" (hex (i386-eip *cpu*) 4))))
  (let ((i (ash port -3)) (b (ash 1 (logand port 7))))
    (declare (type u32 i b))
    (when (= (logand (aref *port-seen* i) b) 0)
      (setf (aref *port-seen* i) (logior (aref *port-seen* i) b))
      (if (= write 1)
          (say 2 "xpsh266: port " (hex port 4) " written " (hex v 2) ": no device")
          (say 2 "xpsh266: port " (hex port 4) " read: no device"))))
  nil)

(defun mem-unassigned (pa write)
  (declare (type u64 pa) (type u32 write))
  (setq *mem-unassigned* (+ *mem-unassigned* 1))
  (when (<= *mem-unassigned* 32)
    (if (= write 1)
        (say 2 "xpsh266: memory write at " (hex pa 8) ": no device")
        (say 2 "xpsh266: memory read at " (hex pa 8) ": no device")))
  nil)

(defun all-ones (size) (declare (type u32 size)) (ldb (byte (* 8 size) 0) #xFFFFFFFF))

;;; ---- the local APIC ------------------------------------------------------------------------------

(declaim (type lapic *lapic*))
(defparameter *lapic* (make-lapic))

(defun lapicw-read (pa size)
  (declare (type u64 pa) (type u32 size))
  (lapic-advance *lapic* *ticks*)
  (ldb (byte (* 8 size) (* 8 (logand pa 3))) (lapic-read *lapic* (wrap 32 (logand pa #xFFC)))))

(defun lapicw-write (pa size v)
  (declare (type u64 pa) (type u32 size v) (ignorable size))
  (lapic-advance *lapic* *ticks*)
  (when (= (logand pa 3) 0) (lapic-write *lapic* (wrap 32 (logand pa #xFFC)) v))
  (lapic-take-eoi *lapic*)
  nil)

;;; ---- memory --------------------------------------------------------------------------------------

(defun nobody-read (a size)
  "a memory read of SIZE bytes that nothing on ISA answers: the bus floats"
  (declare (type u32 a size))
  (mem-unassigned a 0)
  (all-ones size))

;; what the CPU's local APIC does not take, the 82441FX sends to the DRAM (below DRB7's top, not in the hole FDHC enables,
;; [440FX] 3.2.20: 512-640 KiB or 15-16 MiB; in A0000h-FFFFFh by SMRAM and PAM) or to PCI: the VGA card's windows, else the
;; PIIX3 passes it to ISA (the flash). An access goes whole to where its first byte lies, across an edge too. DRAM-PLACE is
;; the cell that a read at A ends in, for the decode cache
(defbusmap phys (:bits 32 :sizes (8 16 32) :order :le :aligned t :flat (dram-place +no-cell+)
                 :default (:read (nobody-read a bytes) :write (mem-unassigned a 1)))
  (lapic     0 #x100000000 :window ((logand (i386-apicbase *cpu*) #xFFFFF000) #x1000) :when (logbitp 11 (i386-apicbase *cpu*))
             :read (lapicw-read a bytes) :write (lapicw-write a bytes v))
  (pam-c     #xC0000 #x4000 :count 12 :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :when (logbitp 0 (aref *pam* i)))
  (pam-f     #xF0000 #x10000 :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :when (logbitp 0 (aref *pam* 12)))
  (pam-c-w   #xC0000 #x4000 :count 12 :write (dram-write a bytes v) :when (logbitp 1 (aref *pam* i)))
  (pam-f-w   #xF0000 #x10000 :write (dram-write a bytes v) :when (logbitp 1 (aref *pam* 12)))
  (dram      0 #x80000 :window (0 *dram-top*)
             :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :write (dram-write a bytes v))
  (dram-512k #x80000 #x20000 :window (0 *dram-top*) :when (/= (ldb (byte 2 6) *fdhc*) 1)
             :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :write (dram-write a bytes v))
  (smram     #xA0000 #x20000 :window (0 *dram-top*) :when (smram-dram-p 0)
             :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :write (dram-write a bytes v))
  (dram-1m   #x100000 #xE00000 :window (0 *dram-top*)
             :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :write (dram-write a bytes v))
  (dram-15m  #xF00000 #x100000 :window (0 *dram-top*) :when (/= (ldb (byte 2 6) *fdhc*) 2)
             :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :write (dram-write a bytes v))
  (dram-16m  #x1000000 #x7F000000 :window (0 *dram-top*)
             :flat (dram-cell a (dram-row a)) :read (dram-read a bytes) :write (dram-write a bytes v))
  ;; the VGA card
  (vga       #xA0000 #x20000 :read vgacard-window-read :write vgacard-window-write)
  (vga-lfb   0 #x100000000 :window ((dev.video.vga:vga-bar0 *vga*) (dev.video.vga::vga-vsize *vga*))
             :when (/= (dev.video.vga:vga-bar0 *vga*) 0)
             :read (dev.video.vga:vga-lfb-read *vga* off bytes) :write (dev.video.vga:vga-lfb-write *vga* off bytes v))
  (vga-regs  0 #x100000000 :window ((dev.video.vga:vga-bar2 *vga*) #x1000) :when (/= (dev.video.vga:vga-bar2 *vga*) 0)
             :read (dev.video.vga:vga-mmio-read *vga* off bytes) :write (dev.video.vga:vga-mmio-write *vga* off bytes v))
  (vga-rom   0 #x100000000 :window ((logand (dev.video.vga:vga-cfg-read *vga* #x30) #xFFFFF800) dev.video.vga:+vga-rom-bytes+)
             :when (and (logbitp 0 (dev.video.vga:vga-cfg-read *vga* #x30)) (logbitp 1 (dev.video.vga:vga-cfg-read *vga* 4)))
             :read vgacard-rom-read :write :ignored)
  ;; the flash, by the PIIX3's XBCS ([PIIX3] 3.1.3)
  (flash-f    #xF0000 #x10000 :read (flash-read a bytes) :write (flash-write a bytes v))
  (flash-e    #xE0000 #x10000 :read (flash-read a bytes) :write (flash-write a bytes v) :when (logbitp 6 *xbcs*))
  (flash-ffff #xFFFF0000 #x10000 :read (flash-read a bytes) :write (flash-write a bytes v))
  (flash-fffe #xFFFE0000 #x10000 :read (flash-read a bytes) :write (flash-write a bytes v) :when (logbitp 6 *xbcs*))
  (flash-fff8 #xFFF80000 #x60000 :read (flash-read a bytes) :write (flash-write a bytes v) :when (logbitp 7 *xbcs*)))

(defun phys-read (pa size)
  "SIZE bytes (1, 2, 4) at physical PA, little-endian, through the whole map and the A20 gate"
  (declare (type u64 pa) (type u32 size))
  (let ((a (wrap 32 (logand pa *a20-mask*))))
    (declare (type u32 a))
    (case size (1 (phys-read8 a)) (2 (phys-read16 a)) (otherwise (phys-read32 a)))))

(defun phys-write (pa size v)
  (declare (type u64 pa) (type u32 size v))
  (let ((a (wrap 32 (logand pa *a20-mask*))))
    (declare (type u32 a))
    (case size (1 (phys-write8 a (wrap 8 v))) (2 (phys-write16 a (wrap 16 v))) (otherwise (phys-write32 a v))))
  nil)

(defun code-page (pa)
  "the version of the page at physical PA for the decode cache: a DRAM page's own count with the map's, else the
   page's number with the map's"
  (declare (type u64 pa))
  (let* ((a (wrap 32 (logand pa *a20-mask*))) (w (dram-place a)))
    (declare (type u32 a) (type u64 w))
    (if (= w +no-cell+)
        (logior (ash (ash a -12) 39) (ash (logand *code-gen* #x7FFFF) 20))
        (logior (ash 1 63) (ash (ash w -12) 39) (ash (logand *code-gen* #x7FFFF) 20)
                (logand (code-version w) #xFFFFF)))))

;;; ---- PCI configuration ----------------------------------------------------------------------------

(defun cfg-read (devfn reg)
  "the configuration dword REG of bus 0's function DEVFN; all ones with no function"
  (declare (type u32 devfn reg))
  (case devfn
    (0 (pmc-cfg-read reg))
    (56 (isab-cfg-read reg))
    (57 (ide-cfg-read reg))
    (58 (usb-cfg-read reg))
    (104 (dev.video.vga:vga-cfg-read *vga* reg))
    (otherwise #xFFFFFFFF)))

(declaim (type u32 *cfg-writes*))
(defparameter *cfg-writes* 0)

(defun cfg-write (devfn reg v mask)
  (declare (type u32 devfn reg v mask))
  (setq *cfg-writes* (+ *cfg-writes* 1))
  (when (<= *cfg-writes* 1024)
    (say 3 "xpsh266: cfg " (hex devfn 2) ":" (hex reg 2) " " (hex v 8) " mask " (hex mask 8)))
  (case devfn
    (0 (pmc-cfg-write reg v mask))
    (56 (isab-cfg-write reg v mask) (pic-update))
    (57 (ide-cfg-write reg v mask))
    (58 (usb-cfg-write reg v mask))
    (104 (dev.video.vga:vga-cfg-write *vga* reg v mask) (map-changed))
    (otherwise nil))
  nil)

(defun cf8-target ()
  "CONFADD's device and function (bits 15:8) and register (7:2), or #xFFFFFFFF when not enabled or not bus 0"
  (if (and (logbitp 31 *cf8*) (= (ldb (byte 8 16) *cf8*) 0)) (logand *cf8* #xFFFC) #xFFFFFFFF))

;;; ---- I/O ----------------------------------------------------------------------------------------

(defun port-read (port size)
  "SIZE bytes (1, 2, 4) at I/O port PORT"
  (declare (type u32 port size))
  (cond ((and (= port #xCF8) (= size 4)) (confadd-read 0))
        ((and (>= port #xCFC) (<= port #xCFF))
         (let ((tg (cf8-target)))
           (declare (type u32 tg))
           (if (= tg #xFFFFFFFF)
               (all-ones size)
               (ldb (byte (* 8 size) (* 8 (logand port 3))) (cfg-read (ash tg -8) (logand tg #xFC))))))
        ((vgacard-port-p port) (dev.video.vga:vga-port-read *vga* port size))
        ((/= (ide-reg port) #xFF) (ide-port-read (ide-reg port) size))
        ((sio-p port)
         (let ((v 0))
           (declare (type u32 v))
           (dotimes (k size) (setq v (logior v (ash (sio-read8 (+ port k)) (* 8 k)))))
           v))
        ((legacy-p port)
         (let ((v 0))
           (declare (type u32 v))
           (dotimes (k size) (setq v (logior v (ash (legacy-read8 (+ port k)) (* 8 k)))))
           v))
        (t (port-unassigned port 0 0) (all-ones size))))

(defun port-write (port size v)
  (declare (type u32 port size v))
  (cond ((and (= port #xCF8) (= size 4)) (confadd-write 0 v))
        ((and (>= port #xCFC) (<= port #xCFF))
         (let ((tg (cf8-target)))
           (declare (type u32 tg))
           (unless (= tg #xFFFFFFFF)
             (cfg-write (ash tg -8) (logand tg #xFC) (wrap 32 (ash v (* 8 (logand port 3)))) (dev-lane-mask port size)))))
        ((vgacard-port-p port) (dev.video.vga:vga-port-write *vga* port size v))
        ((/= (ide-reg port) #xFF) (ide-port-write (ide-reg port) size v))
        ((sio-p port) (dotimes (k size) (sio-write8 (+ port k) (ldb (byte 8 (* 8 k)) v))))
        ((legacy-p port) (dotimes (k size) (legacy-write8 (+ port k) (ldb (byte 8 (* 8 k)) v))))
        (t (port-unassigned port 1 v)))
  nil)

;;; ---- the timers ----------------------------------------------------------------------------------

(defun timers-sync ()
  "every timer brought to *TICKS*: the interrupts they raised since"
  (when (> (i8254-edges *pit* 0 (pit-now)) 0) (pulse 0))
  (rtc-advance *rtc* (rtc-now))
  (isa-line 8 (rtc-line *rtc*))
  (lapic-advance *lapic* *ticks*)
  nil)

(defun ticks-of (n hz)
  "N ticks of a HZ clock in CPU ticks, at least 1"
  (declare (type u64 n hz))
  (max 1 (ceiling (* n +cpu-hz+) hz)))

(defun next-event ()
  "CPU ticks from *TICKS* to the next timer event (at most +SLICE+)"
  (let ((n +slice+))
    (declare (type u64 n))
    (let ((p (i8254-next-edge *pit* 0 (pit-now))))
      (declare (type u64 p))
      (when (< p #xFFFFFFFF) (setq n (min n (ticks-of p +i8254-hz+)))))
    (let ((r (rtc-next-event *rtc*)))
      (declare (type u64 r))
      (when (< r #xFFFFFFFF) (setq n (min n (ticks-of r +rtc-hz+)))))
    (min n (max 1 (lapic-next-event *lapic*)))))

;;; ---- the reset ------------------------------------------------------------------------------------

(defun board-reset ()
  "the machine at power-on, or after a hard reset: the map, the chipset, the devices, the CPU. The DRAM's and the
   CMOS's contents stay"
  (mem-reset)
  (pmc-reset)
  (piix3-reset)
  (legacy-reset)
  (sio-reset)
  (ide-reset)
  (vgacard-reset)
  (lapic-reset *lapic* 0)
  (confadd-registers-reset)
  (setq *reset-req* 0)
  (i386-reset *cpu*)
  (setf (i386-apicbase *cpu*) #xFEE00900)
  nil)

(defun cpu-init ()
  "INIT# (a soft reset: CF9h, TRC, port 92h, the i8042): the CPU only, its MSRs' MTRRs kept ([SDM3] 9.1, table 9-1)
   *(unverified: the run resets the CPU whole, the MTRRs too)*"
  (i386-reset *cpu*)
  (setf (i386-apicbase *cpu*) #xFEE00900)
  (lapic-reset *lapic* 0)
  nil)
