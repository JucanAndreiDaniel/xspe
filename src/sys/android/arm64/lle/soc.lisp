;;;; soc.lisp - Android arm64 scoped SoC LLE mode: EL1-EL3, 4 KiB MMU, GICv2, Generic Timer PPIs, PL011 UART and boot chain.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded in XSPE_MODE=lle (XSPE_DEVICES=ON) with the AArch64 a57 model (:el2 :el3 :mmu) and
;;;; shared GICv2 controller (src/dev/irq/gic). Connects ISA.A64 physical bus accesses
;;;; (A64-BUS-READ/WRITE) and ARM Generic Timer outputs (A64-TIMER-LINES -> GIC PPIs 26/27/29/30)
;;;; to a standard ARMv8-A virtual SoC physical memory map:
;;;;
;;;;   0x0800_0000 .. 0x0800_FFFF  GICv2 Distributor (GICD, src/dev/irq/gic)
;;;;   0x0801_0000 .. 0x0801_FFFF  GICv2 CPU Interface (GICC, src/dev/irq/gic)
;;;;   0x0900_0000 .. 0x0900_0FFF  PL011 UART0 (DR +0x00, FR +0x18, IBRD/FBRD/LCR_H/CR/IMSC/ICR)
;;;;   0x0901_0000 .. 0x0901_0FFF  SoC Control (MAGIC +0x00, SHUTDOWN +0x04, FB regs +0x08..+0x18)
;;;;   0x4000_0000 .. 0x7FFF_FFFF  1 GiB Guest DRAM (backed by 39-bit sparse wmem)
;;;;
;;;; Boot chain:
;;;;   - Linux ARM64 Image header ("ARM\x64" at +0x38): loaded at DRAM + text_offset, minimal FDT v17
;;;;     written at 0x4800_0000, CPU enters Non-Secure EL1h with X0 = DTB PA and MMU off.
;;;;   - Raw bare-metal firmware blob: loaded at 0x4000_0000, cold reset at EL3h (RVBAR_EL3 = entry).

(defpackage :sys.android.lle
  (:use :cl :core :lib :isa.a64 :dev.irq.gic :os.android :sys.android)
  (:export
    #:+lle-gicd-base+ #:+lle-gicc-base+ #:+lle-uart-base+ #:+lle-soc-base+
    #:+lle-ram-base+ #:+lle-ram-size+ #:+lle-dtb-base+ #:+lle-soc-magic+
    #:+lle-ppi-cntps+ #:+lle-ppi-cntp+ #:+lle-ppi-cntv+ #:+lle-ppi-cnthp+
    #:*lle-gic* #:*lle-uart-buf* #:*lle-uart-len* #:*lle-irq-count*
    #:*lle-entry* #:*lle-start-el* #:*lle-image-linux*
    #:lle-bus-read #:lle-bus-write #:lle-write-fdt
    #:android-lle-reset #:android-lle-boot #:android-lle-load-bytes #:android-lle-load-file
    #:android-lle-step #:android-lle-run))

(in-package :sys.android.lle)

(defconstant +lle-gicd-base+  #x08000000)
(defconstant +lle-gicc-base+  #x08010000)
(defconstant +lle-uart-base+  #x09000000)
(defconstant +lle-soc-base+   #x09010000)
(defconstant +lle-ram-base+   #x40000000)
(defconstant +lle-ram-size+   #x40000000) ; 1 GiB
(defconstant +lle-dtb-base+   #x48000000)
(defconstant +lle-soc-magic+  #x4136344C) ; "A64L"
(defconstant +lle-arm64-magic+ #x644D5241) ; "ARM\x64"
(defconstant +lle-uart-cap+   4096)

;; ARMv8-A standard Generic Timer PPI IDs (matching src/isa/a64/el.lisp A64-TIMER-LINES)
(defconstant +lle-ppi-cntps+ 29)
(defconstant +lle-ppi-cntp+  30)
(defconstant +lle-ppi-cntv+  27)
(defconstant +lle-ppi-cnthp+ 26)

(declaim (type gic *lle-gic*)
         (type (simple-array u8 (4096)) *lle-uart-buf*)
         (type (simple-array u32 (8)) *lle-uart-regs*)
         (type u32 *lle-uart-len*)
         (type u8 *lle-timer-lines* *lle-start-el* *lle-image-linux* *lle-prev-irq*)
         (type u64 *lle-entry* *lle-irq-count*))

(defvar *lle-gic* (make-gic))
(defvar *lle-uart-buf* (make-array +lle-uart-cap+ :element-type 'u8 :initial-element 0))
(defvar *lle-uart-regs* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *lle-uart-len* 0)
(defparameter *lle-timer-lines* 0)
(defparameter *lle-start-el* 3)
(defparameter *lle-image-linux* 0)
(defparameter *lle-prev-irq* 0)
(defparameter *lle-entry* +lle-ram-base+)
(defparameter *lle-irq-count* 0)

;;; ---- PL011 UART0 & SoC Control MMIO ---------------------------------------------------------------

;;; PL011; DR's RX is empty, FR says TXFE and RXFE. PeriphID3 reads 0.
(defdevice lle-uart :size #x1000 :width 32)
(defdevreg lle-uart dr #x000 :keep 0
  :write ((let ((b (logand v #xFF)))
            (declare (type u8 b))
            (when (< *lle-uart-len* +lle-uart-cap+)
              (setf (aref *lle-uart-buf* *lle-uart-len*) b)
              (setq *lle-uart-len* (+ *lle-uart-len* 1))))))
(defdevreg lle-uart fr    #x018 :access :ro :read #x90)
(defdevreg lle-uart ibrd  #x024 :place (aref *lle-uart-regs* 0))
(defdevreg lle-uart fbrd  #x028 :place (aref *lle-uart-regs* 1))
(defdevreg lle-uart lcr-h #x02C :place (aref *lle-uart-regs* 2))
(defdevreg lle-uart cr    #x030 :place (aref *lle-uart-regs* 3))
(defdevreg lle-uart imsc  #x038 :place (aref *lle-uart-regs* 4))
(defdevreg lle-uart periph-id0 #xFE0 :access :ro :read #x11)
(defdevreg lle-uart periph-id1 #xFE4 :access :ro :read #x10)
(defdevreg lle-uart periph-id2 #xFE8 :access :ro :read #x14)
(define-device-access lle-uart :read lle-uart-read :write lle-uart-write)

;;; SoC control. A write of 5555h in the high half of SHUTDOWN stops the machine with the low byte.
(defdevice lle-soc :size #x1000 :width 32)
(defdevreg lle-soc magic #x000 :access :ro :read +lle-soc-magic+)
(defdevreg lle-soc shutdown #x004 :keep 0 :read *exit-code*
  :write ((when (= (ash v -16) #x5555)
            (setq *exit-code* (logand v #xFF)
                  *android-stop* 2))))
(defdevreg lle-soc fb-lo #x008 :var *lle-fb-lo* :write ((setq *fb-addr* (logior (ash *lle-fb-hi* 32) v))))
(defdevreg lle-soc fb-hi #x00C :var *lle-fb-hi* :write ((setq *fb-addr* (logior (ash v 32) *lle-fb-lo*))))
(defdevreg lle-soc fb-w  #x010 :place *fb-w* :write ((setq *fb-stride* (* v 4))))
(defdevreg lle-soc fb-h  #x014 :place *fb-h*)
(defdevreg lle-soc fb-ctrl #x018 :place *fb-enabled*
  :fields ((enable 0)
           (present 1 1 :act ((setq *present-count* (+ *present-count* 1))
                              (android-frame)))))
(define-device-access lle-soc :read lle-soc-read :write lle-soc-write)

;;; ---- Physical SoC bus (redefines ISA.A64:A64-BUS-READ*/WRITE* for a57 MMU) ------------------------

(defun lle-mmio-read32 (pa ns)
  (declare (type u64 pa) (type u1 ns))
  (let ((off (ldb (byte 16 0) pa)))
    (declare (type u32 off))
    (cond ((and (>= pa +lle-gicd-base+) (< pa (+ +lle-gicd-base+ #x10000)))
           (gic-dist-read *lle-gic* 0 ns off))
          ((and (>= pa +lle-gicc-base+) (< pa (+ +lle-gicc-base+ #x10000)))
           (gic-cpu-read *lle-gic* 0 ns off))
          ((and (>= pa +lle-uart-base+) (< pa (+ +lle-uart-base+ #x1000)))
           (lle-uart-read off))
          ((and (>= pa +lle-soc-base+) (< pa (+ +lle-soc-base+ #x1000)))
           (lle-soc-read off))
          (t 0))))

(defun lle-mmio-write32 (pa ns val mask)
  (declare (type u64 pa) (type u1 ns) (type u32 val mask))
  (let ((off (ldb (byte 16 0) pa)))
    (declare (type u32 off))
    (cond ((and (>= pa +lle-gicd-base+) (< pa (+ +lle-gicd-base+ #x10000)))
           (gic-dist-write *lle-gic* 0 ns off val mask))
          ((and (>= pa +lle-gicc-base+) (< pa (+ +lle-gicc-base+ #x10000)))
           (gic-cpu-write *lle-gic* 0 ns off val mask))
          ((and (>= pa +lle-uart-base+) (< pa (+ +lle-uart-base+ #x1000)))
           (lle-uart-write off (logand val mask)))
          ((and (>= pa +lle-soc-base+) (< pa (+ +lle-soc-base+ #x1000)))
           (lle-soc-write off (logand val mask)))
          (t nil)))
  nil)

(defun lle-ram-p (pa size)
  (declare (type u64 pa) (type u32 size))
  (and (>= pa +lle-ram-base+) (<= (+ pa size) (+ +lle-ram-base+ +lle-ram-size+))))

(defun lle-bus-read (pa ns size)
  "Read SIZE (1, 2, 4 or 8) little-endian bytes from physical SoC address PA with security NS."
  (declare (type u64 pa) (type u1 ns) (type u32 size))
  (cond ((lle-ram-p pa size)
         (case size
           (1 (wmem-read 8 pa))
           (2 (wmem-read 16 pa))
           (4 (wmem-read 32 pa))
           (t (wmem-read 64 pa))))
        ((= size 8)
         (logior (lle-mmio-read32 pa ns) (ash (lle-mmio-read32 (+ pa 4) ns) 32)))
        (t
         (let ((sh (* 8 (logand pa 3)))
               (w (lle-mmio-read32 (logand pa (lognot 3)) ns)))
           (declare (type u32 sh w))
           (ldb (byte (* 8 size) sh) w)))))

(defun lle-bus-write (pa ns size val)
  "Write SIZE (1, 2, 4 or 8) little-endian bytes of VAL to physical SoC address PA with security NS."
  (declare (type u64 pa val) (type u1 ns) (type u32 size))
  (cond ((lle-ram-p pa size)
         (case size
           (1 (wmem-write 8 pa val))
           (2 (wmem-write 16 pa val))
           (4 (wmem-write 32 pa val))
           (t (wmem-write 64 pa val))))
        ((= size 8)
         (lle-mmio-write32 pa ns (ldb (byte 32 0) val) #xFFFFFFFF)
         (lle-mmio-write32 (+ pa 4) ns (ldb (byte 32 32) val) #xFFFFFFFF))
        (t
         (let* ((sh (* 8 (logand pa 3)))
                (m (case size (1 #xFF) (2 #xFFFF) (t #xFFFFFFFF))))
           (declare (type u32 sh m))
           (lle-mmio-write32 (logand pa (lognot 3)) ns
                             (wrap 32 (ash (logand val m) sh))
                             (wrap 32 (ash m sh))))))
  nil)

(defun isa.a64::a64-bus-read8 (pa ns) (declare (type u64 pa) (type u1 ns)) (lle-bus-read pa ns 1))
(defun isa.a64::a64-bus-read16 (pa ns) (declare (type u64 pa) (type u1 ns)) (lle-bus-read pa ns 2))
(defun isa.a64::a64-bus-read32 (pa ns) (declare (type u64 pa) (type u1 ns)) (lle-bus-read pa ns 4))
(defun isa.a64::a64-bus-read64 (pa ns) (declare (type u64 pa) (type u1 ns)) (lle-bus-read pa ns 8))
(defun isa.a64::a64-bus-write8 (pa ns v) (declare (type u64 pa) (type u1 ns) (type u8 v)) (lle-bus-write pa ns 1 v))
(defun isa.a64::a64-bus-write16 (pa ns v) (declare (type u64 pa) (type u1 ns) (type u16 v)) (lle-bus-write pa ns 2 v))
(defun isa.a64::a64-bus-write32 (pa ns v) (declare (type u64 pa) (type u1 ns) (type u32 v)) (lle-bus-write pa ns 4 v))
(defun isa.a64::a64-bus-write64 (pa ns v) (declare (type u64 pa) (type u1 ns) (type u64 v)) (lle-bus-write pa ns 8 v))

;;; ---- Minimal Flattened Device Tree (FDT v17) & Boot Loader ----------------------------------------

(defun lle-put-be32 (pa v)
  (declare (type u64 pa) (type u32 v))
  (wmem-write 32 pa (bswap 32 v)) nil)

(defun lle-write-fdt (pa)
  "Write a minimal valid Flattened Device Tree (FDT v17, magic 0xD00DFEED) at PA in guest DRAM."
  (declare (type u64 pa))
  ;; 40-byte header + 16-byte empty mem_rsvmap + 16-byte struct block (BEGIN_NODE "", END_NODE, END)
  (lle-put-be32 (+ pa #x00) #xD00DFEED) ; magic
  (lle-put-be32 (+ pa #x04) #x00000048) ; totalsize = 72 bytes
  (lle-put-be32 (+ pa #x08) #x00000038) ; off_dt_struct
  (lle-put-be32 (+ pa #x0C) #x00000048) ; off_dt_strings
  (lle-put-be32 (+ pa #x10) #x00000028) ; off_mem_rsvmap
  (lle-put-be32 (+ pa #x14) 17)         ; version
  (lle-put-be32 (+ pa #x18) 16)         ; last_comp_version
  (lle-put-be32 (+ pa #x1C) 0)          ; boot_cpuid_phys
  (lle-put-be32 (+ pa #x20) 0)          ; size_dt_strings
  (lle-put-be32 (+ pa #x24) 16)         ; size_dt_struct
  (wmem-write 64 (+ pa #x28) 0) (wmem-write 64 (+ pa #x30) 0)
  (lle-put-be32 (+ pa #x38) 1)          ; FDT_BEGIN_NODE
  (lle-put-be32 (+ pa #x3C) 0)          ; "" root name
  (lle-put-be32 (+ pa #x40) 2)          ; FDT_END_NODE
  (lle-put-be32 (+ pa #x44) 9)          ; FDT_END
  nil)

(defun android-lle-load-bytes (src-va size)
  "Load a Linux ARM64 Image (magic ARM\\x64 at +0x38 -> EL1h + DTB) or raw EL3 firmware blob into DRAM -> 0."
  (declare (type u64 src-va) (type u32 size))
  (let* ((is-linux (and (>= size #x40) (= (wmem-read 32 (+ src-va #x38)) +lle-arm64-magic+)))
         (text-off (if is-linux (logand (wmem-read 64 (+ src-va #x08)) #x0FFFFFFF) 0))
         (dst (+ +lle-ram-base+ text-off)))
    (declare (type u64 text-off dst))
    (when (> (+ text-off size) +lle-ram-size+) (return-from android-lle-load-bytes -2))
    (dotimes (i size)
      (wmem-write 8 (+ dst i) (wmem-read 8 (+ src-va i))))
    (setq *lle-entry* dst
          *lle-image-linux* (if is-linux 1 0)
          *lle-start-el* (if is-linux 1 3))
    (when is-linux (lle-write-fdt +lle-dtb-base+))
    0))

(defun android-lle-load-file (path-arg)
  (declare (type u32 path-arg))
  (arg-file-load (size path-arg +stage-base+ 4 #x04000000) "android-lle" "the ARM64 boot image"
    (android-lle-load-bytes +stage-base+ size)))

;;; ---- Timer PPIs, GIC delivery, Reset, Boot, and Run Loop ------------------------------------------

(defun lle-sync-timer-ppis (cpu)
  (declare (type a64 cpu))
  (let* ((lines (a64-timer-lines cpu))
         (diff (logxor lines *lle-timer-lines*)))
    (declare (type u8 lines diff))
    (when (/= diff 0)
      (setq *lle-timer-lines* lines)
      (when (logbitp 0 diff) (gic-ppi *lle-gic* 0 +lle-ppi-cntps+ (ldb (byte 1 0) lines)))
      (when (logbitp 1 diff) (gic-ppi *lle-gic* 0 +lle-ppi-cntp+  (ldb (byte 1 1) lines)))
      (when (logbitp 2 diff) (gic-ppi *lle-gic* 0 +lle-ppi-cntv+  (ldb (byte 1 2) lines)))
      (when (logbitp 3 diff) (gic-ppi *lle-gic* 0 +lle-ppi-cnthp+ (ldb (byte 1 3) lines)))))
  nil)

(defun android-lle-boot ()
  "Cold-reset AArch64 a57 core at *LLE-ENTRY* (EL3h for firmware, or Non-Secure EL1h with X0=DTB for ARM64 Image)."
  (let ((cpu *cpu*))
    (declare (type a64 cpu))
    (setf (a64-mpidr cpu) #x80000000
          (a64-rvbar cpu) *lle-entry*)
    (a64-reset cpu)
    (when (= *lle-start-el* 1)
      ;; Linux ARM64 boot protocol: Non-Secure EL1h, DAIF masked, MMU off, X0 = DTB PA, X1..X3 = 0
      (setf (aref (a64-sr cpu) isa.a64::+sr-scr-el3+) #x501
            (aref (a64-sr cpu) isa.a64::+sr-hcr-el2+) (ash 1 31))
      (isa.a64::a64-set-pstate cpu #x3C5)
      (setf (a64-pc cpu) *lle-entry*
            (a64-npc cpu) *lle-entry*
            (aref (a64-x cpu) 0) +lle-dtb-base+
            (aref (a64-x cpu) 1) 0
            (aref (a64-x cpu) 2) 0
            (aref (a64-x cpu) 3) 0)))
  nil)

(defun android-lle-reset ()
  "Reset Android arm64 SoC LLE state: GICv2, PL011 UART, SoC control, DRAM, scheduler and A57 CPU."
  (setq *now* 0 *insns* 0 *frames* 0 *android-stop* 0 sys.android::*frame-done* 0
        *exit-code* 0 *last-exc* 0 *last-exc-pc* 0
        *lle-uart-len* 0 *lle-fb-lo* 0 *lle-fb-hi* 0
        *lle-timer-lines* 0 *lle-start-el* 3 *lle-image-linux* 0 *lle-prev-irq* 0
        *lle-entry* +lle-ram-base+ *lle-irq-count* 0)
  (dotimes (i 8) (setf (aref *lle-uart-regs* i) 0))
  (sys.android::sched-reset)
  (os.android::mem-reset)
  (os.android::display-reset)
  (gic-reset *lle-gic*)
  (android-lle-boot)
  (sys.android::sched-in sys.android::ev-vsync +frame-cycles+)
  nil)

(defun android-lle-step ()
  "Execute one AArch64 a57 LLE cycle: sync timer PPIs -> GICv2 IRQ/FIQ -> A64-STEP -> advance clock."
  (let ((cpu *cpu*))
    (declare (type a64 cpu))
    (lle-sync-timer-ppis cpu)
    (let ((irq (gic-irq *lle-gic* 0))
          (fiq (gic-fiq *lle-gic* 0)))
      (declare (type u8 irq fiq))
      (when (and (= irq 1) (= *lle-prev-irq* 0))
        (setq *lle-irq-count* (+ *lle-irq-count* 1)))
      (setq *lle-prev-irq* irq)
      (setf (a64-irq cpu) irq (a64-fiq cpu) fiq))
    (a64-step cpu)
    (when (/= (a64-exc cpu) +exc-none+)
      (setq *last-exc* (a64-exc cpu)
            *last-exc-pc* (a64-pc cpu)
            *android-stop* 3)
      (setf (a64-exc cpu) +exc-none+))
    (setq *insns* (+ *insns* 1)
          *now* (+ *now* *cpi*))
    (when (and (= *android-stop* 0) (>= *now* sys.android::*next-event*))
      (sys.android::run-events)))
  nil)

(defun android-lle-run ()
  "Run Android arm64 SoC LLE until frame end, *frame-limit*, *insn-limit*, shutdown (*android-stop*=2) or refusal (=3)."
  (run-until-frame-end (*android-stop* sys.android::*frame-done* *insns* *insn-limit* *frames* *frame-limit*)
    (android-lle-step))
  nil)

;; Wire SYS.ANDROID board entry points onto LLE when this device area is loaded (XSPE_MODE=lle)
(defun sys.android:android-reset () (android-lle-reset))
(defun sys.android:android-boot () (android-lle-boot))
(defun sys.android:android-run () (android-lle-run))
(defun sys.android:android-board-load-file (path-arg)
  (declare (type u32 path-arg))
  (android-lle-load-file path-arg))
