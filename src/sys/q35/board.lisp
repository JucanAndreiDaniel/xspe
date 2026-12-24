;;;; board.lisp - the Q35 board: the decode made from the declared devices, the PCI host, the interrupt routing, the timers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every glue file (files.cmake): the macros at the end expand
;;;; the declarations of attach.lisp into the board's functions:
;;;;
;;;;   PORT-READ, PORT-WRITE   the declared port ranges, the PM block at
;;;;                           PMBASE, then the PCI functions' I/O BARs; no
;;;;                           device: all ones read, the write dropped
;;;;   MMIO-READ, MMIO-WRITE   ECAM, the local APIC, the fixed windows, the
;;;;                           RCRB, the functions' memory BARs and ROMs
;;;;   VGA-READ, VGA-WRITE     A0000h-BFFFFh: the :vga function's
;;;;   CFG-READ, CFG-WRITE     configuration space of bus 0 by device and
;;;;                           function (CF8h/CFCh and ECAM; another bus has
;;;;                           no device)
;;;;   INTX-SYNC               every function's INTx into the PIRQs
;;;;   DEVICES-RESET, DEVICES-TICK
;;;;
;;;; Interrupts ([ICH9] 5.9, "Advanced Programmable Interrupt Controller",
;;;; and 13.1.17 PIRQx_ROUT *unverified*; QEMU's q35 runs): an ISA line N
;;;; goes to the 8259 pair's input N and the I/O APIC's input N (IRQ0 to
;;;; input 2); PIRQ A-H go to the I/O APIC's inputs 16-23 and, routed by
;;;; LPC 60h-6Bh, to an 8259 input and the I/O APIC's input of the same
;;;; number (QEMU's gsi_handler; Visopsys 0.92 takes its AHCI interrupt there). Device D's pin P (1-4) is PIRQ
;;;; (D + P - 1) mod 4 for D 0-24 and (P - 1) mod 4 for D 25-31 (SeaBIOS's
;;;; and QEMU's q35 swizzle, [QEMU-Q35] *unverified*). The 8259s reach the
;;;; CPU through the local APIC's LINT0 (lapic-extint-p); the I/O APIC's
;;;; and MSI's messages go to the local APIC.

(in-package :sys.q35)

(declaim (type u32 *isa-lines* *pirq-lines* *cf8* *rst-cnt* *unassigned*))
(defparameter *isa-lines* 0)      ; ISA IRQ 0-15 levels from the ISA devices, a bit each
(defparameter *pirq-lines* 0)     ; PIRQ A-H levels, a bit each
(declaim (type u32 *pirq-isa*))
(defparameter *pirq-isa* 0)       ; the ISA IRQs the asserted PIRQs are routed to, a bit each
(defparameter *cf8* 0)
(defparameter *rst-cnt* 0)        ; CF9h, Reset Control
(defparameter *unassigned* 0)     ; accesses no device answered

(defun unassigned (kind at)
  "an access no device answered (KIND 0 a memory read, 1 a memory write, 2 a port read, 3 a port write):
   counted, the first 64 said with --log 3"
  (declare (type u32 kind) (type u64 at))
  (setq *unassigned* (+ *unassigned* 1))
  (when (<= *unassigned* 64)
    (case kind
      (0 (say 3 "q35: unassigned memory read at " (hex at 8)))
      (1 (say 3 "q35: unassigned memory write at " (hex at 8)))
      (2 (say 3 "q35: unassigned port read at " (hex at 4)))
      (t (say 3 "q35: unassigned port write at " (hex at 4)))))
  nil)

;;; ---- interrupt lines --------------------------------------------------------------------------------

(defun pic-update ()
  "the 8259 pair's inputs from the ISA lines and the routed PIRQs, the slave's INT on the master's IR2; the
   I/O APIC's inputs 0-15 the routed PIRQs too"
  (let ((lines *isa-lines*) (routed 0))
    (declare (type u32 lines routed))
    (dotimes (i 8)
      (when (logbitp i *pirq-lines*)
        (let ((irq (pirq-route i)))
          (declare (type u32 irq))
          (when (< irq 16) (setq routed (logior routed (ash 1 irq)))))))
    (setq lines (logior lines routed))
    ;; QEMU's gsi_handler sends ISA IRQ N (a routed PIRQ's too) to the I/O APIC's input N as well
    (unless (= routed *pirq-isa*)
      (dotimes (n 16)
        (unless (or (= n 0) (= (ldb (byte 1 n) routed) (ldb (byte 1 n) *pirq-isa*)))
          (ioapic-set-line *ioapic* n (ldb (byte 1 n) lines))))
      (setq *pirq-isa* routed))
    (dotimes (n 8)
      (i8259-set-line *pic-s* n (ldb (byte 1 (+ n 8)) lines)))
    (dotimes (n 8)
      (unless (= n 2) (i8259-set-line *pic-m* n (ldb (byte 1 n) lines))))
    (i8259-set-line *pic-m* 2 (if (>= (i8259-pending *pic-s*) 0) 1 0)))
  nil)

(defun isa-line (n level)
  "ISA IRQ N (0-15) at LEVEL: the 8259 pair and the I/O APIC (IRQ0 at input 2)"
  (declare (type u32 n level))
  (setq *isa-lines* (if (= level 1) (logior *isa-lines* (ash 1 n)) (logand *isa-lines* (wrap 32 (lognot (ash 1 n))))))
  (pic-update)
  (ioapic-set-line *ioapic* (if (= n 0) 2 n) (if (= n 0) level (ldb (byte 1 n) (logior *isa-lines* *pirq-isa*))))
  (apic-deliver)
  nil)

(defun q35-isa-irq (n level) (declare (type u32 n level)) (isa-line n level))

(defun q35-gsi (n level)
  "I/O APIC input N (0-23) at LEVEL"
  (declare (type u32 n level))
  (ioapic-set-line *ioapic* n level)
  (apic-deliver)
  nil)

(defun pirq-set (levels)
  "PIRQ A-H at LEVELS, a bit each"
  (declare (type u32 levels))
  (unless (= levels *pirq-lines*)
    (let ((old *pirq-lines*))
      (declare (type u32 old))
      (setq *pirq-lines* levels)
      (dotimes (i 8)
        (unless (= (ldb (byte 1 i) old) (ldb (byte 1 i) levels))
          ;; a PIRQ line is active low ([ICH9] 5.9 *unverified*; the MADT and _PRT say so): its wire is 0 while asserted
          (ioapic-set-line *ioapic* (+ 16 i) (- 1 (ldb (byte 1 i) levels)))))
      (pic-update)
      (apic-deliver)))
  nil)

(defun pirq-update () "the PIRQ routing changed (LPC 60h-6Bh)" (pic-update) (apic-deliver) nil)

(defun pin-pirq (dev pin)
  "the PIRQ (0-3) of device DEV's interrupt pin PIN (1-4): INTA-INTD to PIRQA-D for 00:19.0-00:1F.0 (the ICH9's D25IR-D31IR at their defaults *unverified*), else rotated by the device number as the swizzle of [QEMU-Q35]"
  (declare (type u32 dev pin))
  (if (>= dev 25) (logand (+ pin 3) 3) (logand (+ dev pin 3) 3)))

(defun apic-deliver ()
  "the I/O APIC's and MSI's messages to the local APIC"
  (loop
    (let ((m (ioapic-take *ioapic*)))
      (declare (type u64 m))
      (when (= m 0) (return))
      (let ((mode (ldb (byte 3 8) m)))
        (declare (type u32 mode))
        (when (<= mode 1) (lapic-accept *lapic* (ldb (byte 8 0) m) (ldb (byte 1 15) m))))))
  (let ((n (pci-msg-count)))
    (declare (type u32 n))
    (when (> n 0)
      (dotimes (i n)
        (let ((a (pci-msg-address i)) (d (pci-msg-data i)))
          (declare (type u64 a) (type u32 d))
          (when (= (ldb (byte 12 20) a) #xFEE)
            (when (<= (ldb (byte 3 8) d) 1) (lapic-accept *lapic* (ldb (byte 8 0) d) (ldb (byte 1 15) d))))))
      (pci-msg-consume n)))
  nil)

;;; ---- the timers ------------------------------------------------------------------------------------

(declaim (type u32 *hpet-fires*))
(defparameter *hpet-fires* 0)

(defun pulse (n)
  "an edge on ISA IRQ N"
  (declare (type u32 n))
  (isa-line n 1)
  (isa-line n 0)
  nil)

(defun timers-sync ()
  "every timer brought to *TICKS*: the interrupts they raised since"
  (let ((legacy (hpet-legacy-p *hpet*)))
    (when (and (> (i8254-edges *pit* 0 (pit-now)) 0) (not legacy)) (pulse 0))
    (rtc-advance *rtc* (rtc-now))
    (unless legacy (isa-line 8 (rtc-line *rtc*)))
    (hpet-advance *hpet* (bus-now))
    (let ((fired (hpet-take-fired *hpet*)) (levels (hpet-levels *hpet*)))
      (declare (type u32 fired levels))
      (unless (= fired 0) (setq *hpet-fires* (+ *hpet-fires* 1)))
      (dotimes (n 3)
        (cond ((and legacy (= n 0)) (when (logbitp 0 fired) (pulse 0)))
              ((and legacy (= n 1)) (when (logbitp 1 fired) (pulse 8)))
              ((logbitp n fired) (q35-gsi (hpet-route *hpet* n) 1) (q35-gsi (hpet-route *hpet* n) 0))
              ((logbitp n levels) (q35-gsi (hpet-route *hpet* n) 1))
              (t nil))))
    (lapic-advance *lapic* (bus-now))
    (acpipm-advance *pm* (pm-now))
    (let ((sci (acpipm-sci *pm*)) (irq (sci-irq)))
      (declare (type u32 sci irq))
      (if (< irq 16) (unless (= (ldb (byte 1 irq) *isa-lines*) sci) (isa-line irq sci)) (q35-gsi irq sci))))
  (devices-sync)
  (apic-deliver)
  nil)

(defun ticks-of (n hz)
  "N ticks of a HZ clock in CPU ticks, at least 1"
  (declare (type u64 n hz))
  (max 1 (ceiling (* n +cpu-hz+) hz)))

(defun next-event ()
  "CPU ticks from *TICKS* to the next timer event any device is enabled for (at most +SLICE+)"
  (let ((n +slice+))
    (declare (type u64 n))
    (let ((p (i8254-next-edge *pit* 0 (pit-now))))
      (declare (type u64 p))
      (when (< p #xFFFFFFFF) (setq n (min n (ticks-of p +i8254-hz+)))))
    (let ((r (rtc-next-event *rtc*)))
      (declare (type u64 r))
      (when (< r #xFFFFFFFF) (setq n (min n (ticks-of r +rtc-hz+)))))
    (setq n (min n (max 1 (lapic-next-event *lapic*)) (max 1 (hpet-next-event *hpet*)) (max 1 (devices-next))))
    n))

;;; ---- the PCI host: CF8h-CFFh and CF9h's reset ---------------------------------------------------------

(define-q35-ports pcihost (#xCF8 #xCFF))
(define-q35-reset pcihost)

(defun pcihost-reset () (setq *cf8* 0 *rst-cnt* 0) nil)

(defun cf8-target ()
  "CONFIG_ADDRESS's device and function (bits 15:8) and register (7:2), or #xFFFFFFFF when it is not enabled or not bus 0"
  (if (and (logbitp 31 *cf8*) (= (ldb (byte 8 16) *cf8*) 0))
      (logand *cf8* #xFFFC)
      #xFFFFFFFF))

;; a port is taken modulo 8: CF8h is offset 0, four bytes alone; CF9h one byte alone; CFCh..CFFh the addressed register
(defdevice pcihost-ports :size 8 :width 32 :ports t :rest #xFFFFFFFF)
(defdevreg pcihost-ports config-address 0 :sizes (4) :place *cf8* :keep #x80FFFFFC)
;; Reset Control: RST_CPU (bit 2) written 1 resets ([ICH9] 13.7.5 *unverified*)
(defdevreg pcihost-ports reset-control 1 :sizes (1) :place *rst-cnt* :keep #x0A
  :write ((when (logbitp 2 v) (setq *reset-req* 1))))
(defdevreg pcihost-ports config-data (4 :count 4 :stride 1) :keep 0
  :read (let ((tg (cf8-target)))
          (declare (type u32 tg))
          (if (= tg #xFFFFFFFF)
              #xFFFFFFFF
              (ash (cfg-read (ash tg -8) (logand tg #xFC)) (- (* 8 i)))))
  :write ((let ((tg (cf8-target)))
            (declare (type u32 tg))
            (unless (= tg #xFFFFFFFF)
              (cfg-write (ash tg -8) (logand tg #xFC) (wrap 32 (ash v (* 8 i))) (dev-lane-mask i size))))))
(define-device-access pcihost-ports :read pcihost-port-read :write pcihost-port-write)

(defun ecam-read (off size)
  "SIZE bytes at offset OFF of the ECAM window: bus 27:20, device and function 19:12, register 11:0"
  (declare (type u32 off size))
  (if (/= (ldb (byte 8 20) off) 0)
      (ldb (byte (* 8 size) 0) #xFFFFFFFF)
      (ldb (byte (* 8 size) (* 8 (logand off 3))) (cfg-read (ldb (byte 8 12) off) (logand off #xFFC)))))

(defun ecam-write (off size v)
  (declare (type u32 off size v))
  (when (= (ldb (byte 8 20) off) 0)
    (cfg-write (ldb (byte 8 12) off) (logand off #xFFC) (wrap 32 (ash v (* 8 (logand off 3)))) (dev-lane-mask off size)))
  nil)

(defun all-ones (size) (declare (type u32 size)) (ldb (byte (* 8 size) 0) #xFFFFFFFF))

;;; ---- the decode, from the declarations ------------------------------------------------------------------

(defmacro define-q35-board ()
  (let ((pci *q35-pci*) (ports *q35-ports*) (mmio *q35-mmio*) (resets *q35-resets*) (timers *q35-timers*))
    (flet ((f (name suffix) (q35-fn name suffix))
           (devfn (e) (+ (* 8 (second e)) (third e))))
      (let ((vga (find-if #'eighth pci)))
        `(progn
           (defun cfg-read (devfn reg)
             "the configuration dword REG of bus 0's function DEVFN; all ones with no function"
             (declare (type u32 devfn reg) (ignorable reg))
             (cond ,@(mapcar (lambda (e) `((= devfn ,(devfn e)) (,(f (first e) "CFG-READ") reg))) pci)
                   (t #xFFFFFFFF)))

           (defun cfg-write (devfn reg v mask)
             (declare (type u32 devfn reg v mask) (ignorable reg v mask))
             (cond ,@(mapcar (lambda (e) `((= devfn ,(devfn e)) (,(f (first e) "CFG-WRITE") reg v mask))) pci)
                   (t nil))
             (intx-sync)
             nil)

           (defun intx-sync ()
             "every function's INTx into the PIRQs; MSI's messages to the local APIC"
             (let ((levels 0))
               (declare (type u32 levels))
               ,@(mapcar (lambda (e)
                           `(when (= (,(f (first e) "LINE")) 1)
                              (let ((pin (ldb (byte 8 8) (,(f (first e) "CFG-READ") #x3C))))
                                (declare (type u32 pin))
                                (when (and (>= pin 1) (<= pin 4))
                                  (setq levels (logior levels (ash 1 (pin-pirq ,(second e) pin))))))))
                         pci)
               (pirq-set levels))
             (apic-deliver)
             nil)

           (defun rom-hit (pa)
             "the function whose expansion ROM holds PA -> its index among the :rom functions + 1, or 0"
             (declare (type u64 pa) (ignorable pa))
             (cond ,@(let ((k 0))
                       (loop for e in pci when (seventh e)
                             collect (let ((name (first e)))
                                       (incf k)
                                       `((let ((w (,(f name "CFG-READ") #x30)) (cmd (,(f name "CFG-READ") 4)))
                                           (declare (type u32 w cmd))
                                           (and (logbitp 0 w) (logbitp 1 cmd)
                                                (>= pa (logand w #xFFFFF800))
                                                (< pa (+ (logand w #xFFFFF800) (,(f name "ROM-SIZE"))))))
                                         ,k))))
                   (t 0)))

           (defun rom-read (k pa size)
             (declare (type u32 k size) (type u64 pa) (ignorable pa size))
             (case k
               ,@(let ((k 0))
                   (loop for e in pci when (seventh e)
                         collect (let ((name (first e)))
                                   (incf k)
                                   `(,k (let ((base (logand (,(f name "CFG-READ") #x30) #xFFFFF800)) (v 0))
                                          (declare (type u32 base v))
                                          (dotimes (i size) (setq v (logior v (ash (,(f name "ROM-READ") (+ (- pa base) i)) (* 8 i)))))
                                          v)))))
               (otherwise 0)))

           (defun mmio-read (pa size)
             "SIZE bytes at physical PA outside RAM and the BIOS"
             (declare (type u64 pa) (type u32 size))
             (let ((ecam (ecam-base)))
               (declare (type u32 ecam))
               (cond ((and (/= ecam 0) (>= pa ecam) (< pa (+ ecam +ecam-size+))) (ecam-read (wrap 32 (- pa ecam)) size))
                     ((lapic-at-p pa) (lapicw-read pa size))
                     ,@(mapcar (lambda (e)
                                 `((and (>= pa ,(second e)) (< pa ,(+ (second e) (third e))))
                                   (,(f (first e) "MMIO-READ") (wrap 32 (- pa ,(second e))) size)))
                               mmio)
                     ((rcrb-at-p pa) (rcrb-read (wrap 32 (- pa (rcba))) size))
                     ,@(mapcar (lambda (e)
                                 `((,(f (first e) "MMIO-P") pa)
                                   (prog1 (,(f (first e) "MMIO-READ") pa size) (intx-sync))))
                               (remove-if-not #'fifth pci))
                     (t (let ((k (rom-hit pa)))
                          (declare (type u32 k))
                          (if (/= k 0)
                              (rom-read k pa size)
                              (progn (unassigned 0 pa) (all-ones size))))))))

           (defun mmio-write (pa size v)
             (declare (type u64 pa) (type u32 size v))
             (let ((ecam (ecam-base)))
               (declare (type u32 ecam))
               (cond ((and (/= ecam 0) (>= pa ecam) (< pa (+ ecam +ecam-size+))) (ecam-write (wrap 32 (- pa ecam)) size v))
                     ((lapic-at-p pa) (lapicw-write pa size v))
                     ,@(mapcar (lambda (e)
                                 `((and (>= pa ,(second e)) (< pa ,(+ (second e) (third e))))
                                   (,(f (first e) "MMIO-WRITE") (wrap 32 (- pa ,(second e))) size v)))
                               mmio)
                     ((rcrb-at-p pa) (rcrb-write (wrap 32 (- pa (rcba))) size v))
                     ,@(mapcar (lambda (e)
                                 `((,(f (first e) "MMIO-P") pa)
                                   (,(f (first e) "MMIO-WRITE") pa size v)
                                   ;; a device's register may start a DMA into memory the CPU runs
                                   (map-changed)
                                   (intx-sync)))
                               (remove-if-not #'fifth pci))
                     (t (unassigned 1 pa))))
             nil)

           (defun vga-read (pa size)
             "SIZE bytes at PA in A0000h-BFFFFh"
             (declare (type u32 pa size) (ignorable pa))
             ,(if vga
                  `(,(f (first vga) "VGA-READ") (- pa #xA0000) size)
                  `(all-ones size)))

           (defun vga-write (pa size v)
             (declare (type u32 pa size v) (ignorable pa size v))
             ,(if vga `(,(f (first vga) "VGA-WRITE") (- pa #xA0000) size v) nil)
             nil)

           (defun port-read (port size)
             "SIZE bytes (1, 2, 4) at I/O port PORT"
             (declare (type u32 port size))
             (cond ,@(mapcar (lambda (e)
                               `((or ,@(mapcar (lambda (r) `(and (>= port ,(first r)) (<= port ,(second r)))) (rest e)))
                                 (,(f (first e) "PORT-READ") port size)))
                             ports)
                   ((pm-at-p port) (pmw-read port size))
                   ,@(mapcar (lambda (e)
                               `((,(f (first e) "IO-P") port)
                                 (prog1 (,(f (first e) "IO-READ") port size) (intx-sync))))
                             (remove-if-not #'fourth pci))
                   (t (unassigned 2 port) (all-ones size))))

           (defun port-write (port size v)
             (declare (type u32 port size v))
             (cond ,@(mapcar (lambda (e)
                               `((or ,@(mapcar (lambda (r) `(and (>= port ,(first r)) (<= port ,(second r)))) (rest e)))
                                 (,(f (first e) "PORT-WRITE") port size v)))
                             ports)
                   ((pm-at-p port) (pmw-write port size v))
                   ,@(mapcar (lambda (e)
                               `((,(f (first e) "IO-P") port)
                                 (,(f (first e) "IO-WRITE") port size v)
                                 (map-changed)
                                 (intx-sync)))
                             (remove-if-not #'fourth pci))
                   (t (unassigned 3 port)))
             nil)

           (defun devices-reset ()
             ,@(mapcar (lambda (e) `(,(f (first e) "RESET"))) pci)
             ,@(mapcar (lambda (e) `(,(f (first e) "RESET"))) resets)
             nil)

           (defun devices-tick (cycles)
             (declare (type u64 cycles) (ignorable cycles))
             ,@(mapcar (lambda (e) `(,(f (first e) "TICK") cycles)) (remove-if-not #'sixth pci))
             ,@(when (some #'sixth pci) '((intx-sync)))
             nil)

           (defun devices-sync ()
             "every device with time of its own brought to *TICKS* (define-q35-timer)"
             ,@(mapcar (lambda (e) `(,(f (first e) "SYNC"))) timers)
             nil)

           (defun devices-next ()
             "the CPU ticks to the next event of a device with time of its own"
             (let ((n #xFFFFFFFFFFFFFFFF))
               (declare (type u64 n))
               ,@(mapcar (lambda (e) `(setq n (min n (,(f (first e) "NEXT"))))) timers)
               n))

           (defun say-devices ()
             "the board's devices, for the log"
             ,@(mapcar (lambda (e) `(say 2 ,(format nil "q35: 00:~2,'0X.~D ~(~A~)" (second e) (third e) (first e)))) pci)
             ,@(mapcar (lambda (e) `(say 2 ,(format nil "q35: ports~{ ~{~X-~X~}~} ~(~A~)" (rest e) (first e)))) ports)
             nil))))))

(define-q35-board)

(defun q35-reset ()
  "the machine at power-on, or after a reset: the map, the devices, the CPU"
  (mem-reset)
  (setq *isa-lines* 0 *pirq-lines* 0 *pirq-isa* 0 *unassigned* 0)
  (legacy-reset)
  (apic-reset)
  (devices-reset)
  (pci-msg-reset)
  (i386-reset *cpu*)
  (setf (i386-apicbase *cpu*) #xFEE00900)
  nil)
