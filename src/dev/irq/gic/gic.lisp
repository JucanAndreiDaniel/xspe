;;;; gic.lisp - Arm's Generic Interrupt Controller version 2 with the Security Extensions, sized as a GIC-400.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GICV2] (the architecture) and [GIC400TRM] (the part: its sizes and its
;;;; identification), both *unverified* (from memory) beyond what [FREEBSDGIC]
;;;; (the register offsets, the ICFGR trigger bit, TYPER's SecurityExtn) and
;;;; [AMS] libexosphere gic_api.cpp (the distributor's and the CPU interface's
;;;; layouts, the values Exosphère writes) confirm. Sized for the Switch's
;;;; T210: 224 interrupt ids ([AMS] gic.hpp InterruptCount) and 4 CPU
;;;; interfaces, one per Cortex-A57.
;;;;
;;;; The interrupts: ids 0-15 the SGIs, which a CPU sends to others through
;;;; GICD_SGIR; 16-31 the PPIs, a line per CPU (its timers); 32-223 the SPIs,
;;;; the SoC's devices' lines, each delivered to the CPUs ITARGETSR names (the
;;;; first to acknowledge takes it). SGIs and PPIs are banked: each CPU has
;;;; its own enable, pending, active, group and priority of them.
;;;;
;;;; An interrupt is pending when it was latched (an edge on an
;;;; edge-triggered line, a write to ISPENDR or SPENDSGIR) or, if
;;;; level-sensitive, while its line is high. A CPU interface signals the
;;;; highest-priority pending interrupt that is enabled, not active,
;;;; targets its CPU and whose group the distributor forwards (GICD_CTLR),
;;;; when its priority is under the priority mask (PMR) and its group
;;;; priority (the bits above the binary point: BPR for group 0 and, with
;;;; CBPR, group 1; ABPR otherwise) under the running priority (that of the
;;;; last acknowledged interrupt not yet ended, none: anything preempts). Of
;;;; ties, the lowest id. Group 0 is signalled as FIQ when the interface's
;;;; FIQEn is set, else as IRQ; group 1 as IRQ; each only while the
;;;; interface's enable of its group is set. There are no legacy lines to
;;;; bypass to: the bypass bits are kept, nothing else.
;;;;
;;;; Security: each access carries its security state. Secure accesses see
;;;; everything. Non-secure ones see group 1 only: group 0 bits read 0 and
;;;; ignore writes; IGROUPR reads 0; GICD_CTLR and GICC_CTLR show their
;;;; non-secure views (the group 1 enable at bit 0); a group 1 priority reads
;;;; shifted left by one, and a written one is shifted right with bit 7 set;
;;;; PMR the same, written only while it is 80h or more. Priorities have 5
;;;; bits (F8h): BPR is at least 2, ABPR at least 3. IAR: a secure read takes
;;;; group 0 (and group 1 with AckCtl, else it reads 1022); a non-secure one
;;;; takes group 1 (group 0 highest: 1023); AIAR and AEOIR are the non-secure
;;;; IAR and EOIR for secure software. EOIR drops the running priority and,
;;;; unless EOImode (EOImodeS for a secure access, EOImodeNS a non-secure
;;;; one) is set, deactivates the interrupt; then GICC_DIR does.
;;;;
;;;; Choices where the part leaves them (*unverified*): the SGIs' enable bits
;;;; are writable; the PPIs are level-sensitive (ICFGR1 reads 0, ignores
;;;; writes); the SGIs edge-triggered (ICFGR0 AAAAAAAAh); NSACR reads 0;
;;;; the running priority (RPR) is the group priority of the interrupt
;;;; acknowledged last, as preemption compares it.
;;;;
;;;; The machine reaches the distributor (4 KiB) and a CPU interface (8 KiB)
;;;; through GIC-DIST-READ and -WRITE, GIC-CPU-READ and -WRITE with the
;;;; accessing CPU and the access's security; drives the lines with GIC-PPI
;;;; and GIC-SPI; reads each CPU's outputs with GIC-IRQ and GIC-FIQ. They are
;;;; up to date after every access and every line change.

(in-package :dev.irq.gic)

(defconstant +gic-ids+ 224)
(defconstant +gic-cpus+ 4)
(defconstant +gic-slots+ 320)            ; 32 banked ids for each CPU, then the 192 SPIs
(defconstant +gic-depth+ 32)              ; active interrupts nested per CPU (32 priority levels)
(defconstant +gic-idle+ #x100)            ; the running priority with nothing active

(defstruct (gic (:include dev) (:conc-name gic-))
  (en (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))
  (latch (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))          ; pending by an edge or a write
  (line (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))          ; the input's level
  (act (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))
  (grp (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))
  (edge (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))
  (prio (make-array +gic-slots+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (320)))
  (targ (make-array +gic-ids+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (224)))          ; an SPI's CPU targets
  (sgisrc (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))           ; CPU*16+SGI: the CPUs it is pending from
  (dctlr 0 :type (unsigned-byte 32))
  (cctlr (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))           ; the secure view's bits
  (pmr (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (bpr (make-array 4 :element-type '(unsigned-byte 32) :initial-element 2)
   :type (simple-array (unsigned-byte 32) (4)))
  (abpr (make-array 4 :element-type '(unsigned-byte 32) :initial-element 3)
   :type (simple-array (unsigned-byte 32) (4)))
  (sid (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (128)))         ; CPU*32+n: the active stack's ids (with an SGI's source)
  (sgp (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (128)))         ; and their group priorities
  (depth (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (irq-out 0 :type (unsigned-byte 32))                    ; a bit per CPU
  (fiq-out 0 :type (unsigned-byte 32)))

(defun gic-slot (c id)
  "where interrupt ID's state is for CPU C"
  (declare (type u32 c id))
  (if (< id 32) (+ (* c 32) id) (+ id 96)))

(defun gic-reset (g)
  "every interrupt disabled, group 0, priority 0, not pending, not active; the interfaces disabled"
  (declare (type gic g))
  (dev-reset g)
  (dotimes (s +gic-slots+)
    (setf (aref (gic-en g) s) 0 (aref (gic-latch g) s) 0 (aref (gic-line g) s) 0 (aref (gic-act g) s) 0
          (aref (gic-grp g) s) 0 (aref (gic-prio g) s) 0
          (aref (gic-edge g) s) (if (< (logand s 31) 16) (if (< s 128) 1 0) 0)))
  (dotimes (i +gic-ids+) (setf (aref (gic-targ g) i) 0))
  (dotimes (i 64) (setf (aref (gic-sgisrc g) i) 0))
  (dotimes (c +gic-cpus+)
    (setf (aref (gic-cctlr g) c) 0 (aref (gic-pmr g) c) 0 (aref (gic-bpr g) c) 2 (aref (gic-abpr g) c) 3
          (aref (gic-depth g) c) 0))
  (setf (gic-dctlr g) 0 (gic-irq-out g) 0 (gic-fiq-out g) 0)
  nil)

;;; ---- the state of an interrupt ---------------------------------------------------------------

(defun gic-pending-p (g s)
  (declare (type gic g) (type u32 s))
  (or (= (aref (gic-latch g) s) 1)
      (and (= (aref (gic-line g) s) 1) (= (aref (gic-edge g) s) 0))))

(defun gic-visible-p (g s ns)
  "whether an access of security NS (1 non-secure) sees interrupt slot S: secure ones see all, others group 1"
  (declare (type gic g) (type u32 s ns))
  (or (= ns 0) (= (aref (gic-grp g) s) 1)))

(defun gic-group-priority (g c p grp)
  "the group priority of priority P of group GRP at CPU C: the bits above the binary point"
  (declare (type gic g) (type u32 c p grp))
  (if (or (= grp 0) (logbitp 4 (aref (gic-cctlr g) c)))
      (logand p (wrap 32 (ash #xFF (+ (aref (gic-bpr g) c) 1))) #xFF)
      (logand p (wrap 32 (ash #xFF (aref (gic-abpr g) c))) #xFF)))

(defun gic-running (g c)
  (declare (type gic g) (type u32 c))
  (let ((d (aref (gic-depth g) c)))
    (if (= d 0) +gic-idle+ (aref (gic-sgp g) (+ (* c 32) (- d 1))))))

(defun gic-highest (g c)
  "the id of the highest-priority interrupt CPU C could take (enabled, pending, not active, targeting C, its
   group forwarded by the distributor); 1023 if none"
  (declare (type gic g) (type u32 c))
  (let ((best 1023) (bestp #x100))
    (dotimes (id +gic-ids+)
      (let ((s (gic-slot c id)))
        (when (and (or (< id 32) (logbitp c (aref (gic-targ g) id)))
                   (= (aref (gic-en g) s) 1) (= (aref (gic-act g) s) 0) (gic-pending-p g s)
                   (logbitp (aref (gic-grp g) s) (gic-dctlr g))
                   (< (aref (gic-prio g) s) bestp))
          (setq best id bestp (aref (gic-prio g) s)))))
    best))

(defun gic-signalled-p (g c id)
  "whether interrupt ID, the highest at CPU C, passes its priority mask and preempts what runs"
  (declare (type gic g) (type u32 c id))
  (and (< id 1020)
       (let* ((s (gic-slot c id)) (p (aref (gic-prio g) s)))
         (and (< p (aref (gic-pmr g) c))
              (< (gic-group-priority g c p (aref (gic-grp g) s)) (gic-running g c))))))

(defun gic-update (g)
  "each CPU's IRQ and FIQ outputs from the state"
  (declare (type gic g))
  (let ((irq 0) (fiq 0))
    (dotimes (c +gic-cpus+)
      (let ((id (gic-highest g c)))
        (when (gic-signalled-p g c id)
          (let ((ctl (aref (gic-cctlr g) c)))
            (if (= (aref (gic-grp g) (gic-slot c id)) 0)
                (when (logbitp 0 ctl)
                  (if (logbitp 3 ctl) (setq fiq (logior fiq (ash 1 c))) (setq irq (logior irq (ash 1 c)))))
                (when (logbitp 1 ctl) (setq irq (logior irq (ash 1 c)))))))))
    (setf (gic-irq-out g) irq (gic-fiq-out g) fiq))
  nil)

(defun gic-irq (g c)
  "CPU C's IRQ output: 1 asserted"
  (declare (type gic g) (type u32 c))
  (ldb (byte 1 c) (gic-irq-out g)))

(defun gic-fiq (g c)
  "CPU C's FIQ output: 1 asserted"
  (declare (type gic g) (type u32 c))
  (ldb (byte 1 c) (gic-fiq-out g)))

;;; ---- the lines ---------------------------------------------------------------------------------

(defun gic-input (g s level)
  (declare (type gic g) (type u32 s level))
  (when (and (= level 1) (= (aref (gic-line g) s) 0) (= (aref (gic-edge g) s) 1))
    (setf (aref (gic-latch g) s) 1))
  (setf (aref (gic-line g) s) level)
  (gic-update g))

(defun gic-ppi (g c id level)
  "CPU C's private line of interrupt ID (16-31) at LEVEL (1 high)"
  (declare (type gic g) (type u32 c id level))
  (gic-input g (gic-slot c id) level))

(defun gic-spi (g id level)
  "the shared line of interrupt ID (32-223) at LEVEL (1 high)"
  (declare (type gic g) (type u32 id level))
  (gic-input g (gic-slot 0 id) level))

;;; ---- the distributor -----------------------------------------------------------------------------

(defun gic-bits-read (g c ns base what)
  "the word of a register of a bit per interrupt, ids BASE..BASE+31: WHAT 0 enable, 1 pending, 2 active,
   3 group"
  (declare (type gic g) (type u32 c ns base what))
  (let ((v 0))
    (dotimes (k 32)
      (let* ((id (+ base k)) (s (gic-slot c id)))
        (when (and (< id +gic-ids+) (gic-visible-p g s ns)
                   (cond ((= what 0) (= (aref (gic-en g) s) 1))
                         ((= what 1) (gic-pending-p g s))
                         ((= what 2) (= (aref (gic-act g) s) 1))
                         (t (= (aref (gic-grp g) s) 1))))
          (setq v (logior v (ash 1 k))))))
    (wrap 32 v)))

(defun gic-bits-write (g c ns base what bits)
  "a write to a register of a bit per interrupt, ids BASE..BASE+31: WHAT 0 set enable, 1 clear enable, 2 set
   pending, 3 clear pending, 4 set active, 5 clear active, 6 the group (secure only: every bit written)"
  (declare (type gic g) (type u32 c ns base what bits))
  (dotimes (k 32)
    (let* ((id (+ base k)) (s (gic-slot c id)))
      (when (and (< id +gic-ids+) (or (logbitp k bits) (= what 6)) (gic-visible-p g s ns))
        (cond ((= what 0) (setf (aref (gic-en g) s) 1))
              ((= what 1) (setf (aref (gic-en g) s) 0))
              ((= what 2) (unless (< id 16) (setf (aref (gic-latch g) s) 1)))
              ((= what 3) (unless (< id 16) (setf (aref (gic-latch g) s) 0)))
              ((= what 4) (setf (aref (gic-act g) s) 1))
              ((= what 5) (setf (aref (gic-act g) s) 0))
              (t (when (= ns 0) (setf (aref (gic-grp g) s) (ldb (byte 1 k) bits))))))))
  nil)

(defun gic-prio-read (g c ns id)
  (declare (type gic g) (type u32 c ns id))
  (let ((s (gic-slot c id)))
    (cond ((not (gic-visible-p g s ns)) 0)
          ((= ns 1) (logand (ash (aref (gic-prio g) s) 1) #xFF))
          (t (aref (gic-prio g) s)))))

(defun gic-prio-write (g c ns id v)
  (declare (type gic g) (type u32 c ns id v))
  (let ((s (gic-slot c id)))
    (when (gic-visible-p g s ns)
      (setf (aref (gic-prio g) s)
            (if (= ns 1) (logand (logior (ash v -1) #x80) #xF8) (logand v #xF8)))))
  nil)

(defun gic-sgi-send (g c ns v)
  "a write of GICD_SGIR by CPU C: SGI 3:0 to the CPUs of the list 23:16 (filter 25:24 0), every other CPU (1)
   or C itself (2); a secure write sends to a CPU where the SGI is of the group NSATT (15) names, a non-secure
   one where it is group 1"
  (declare (type gic g) (type u32 c ns v))
  (let* ((id (ldb (byte 4 0) v)) (filter (ldb (byte 2 24) v))
         (want (if (= ns 1) 1 (ldb (byte 1 15) v)))
         (targets (cond ((= filter 0) (ldb (byte 4 16) v))
                        ((= filter 1) (logand #xF (lognot (ash 1 c))))
                        ((= filter 2) (ash 1 c))
                        (t 0))))
    (dotimes (t2 +gic-cpus+)
      (let ((s (gic-slot t2 id)))
        (when (and (logbitp t2 targets) (= (aref (gic-grp g) s) want))
          (setf (aref (gic-sgisrc g) (+ (* t2 16) id)) (logior (aref (gic-sgisrc g) (+ (* t2 16) id)) (ash 1 c))
                (aref (gic-latch g) s) 1)))))
  nil)

(defun gic-sgi-sources (g c ns id set bits)
  "SPENDSGIR (SET 1) or CPENDSGIR (SET 0): source BITS of SGI ID at CPU C set or cleared"
  (declare (type gic g) (type u32 c ns id set bits))
  (let ((s (gic-slot c id)) (k (+ (* c 16) id)))
    (when (gic-visible-p g s ns)
      (setf (aref (gic-sgisrc g) k)
            (logand #xF (if (= set 1) (logior (aref (gic-sgisrc g) k) bits) (logand (aref (gic-sgisrc g) k) (lognot bits)))))
      (setf (aref (gic-latch g) s) (if (= (aref (gic-sgisrc g) k) 0) 0 1))))
  nil)

;; C is the CPU that accesses, NS 1 a non-secure access; an offset with no register reads 0 and keeps nothing

(defun gic-dctlr-written (g ns x mask)
  "GICD_CTLR: a non-secure write has the secure view's EnableGrp1 as its bit 0"
  (declare (type gic g) (type u32 ns x mask))
  (if (= ns 1)
      (when (logbitp 0 mask) (setf (gic-dctlr g) (dpb (ldb (byte 1 0) x) (byte 1 1) (gic-dctlr g))))
      (setf (gic-dctlr g) (logand 3 (dev-merge (gic-dctlr g) x mask))))
  nil)

(defun gic-prios-read (g c ns id)
  "the four priorities from interrupt ID"
  (declare (type gic g) (type u32 c ns id))
  (logior (gic-prio-read g c ns id) (ash (gic-prio-read g c ns (+ id 1)) 8)
          (ash (gic-prio-read g c ns (+ id 2)) 16) (wrap 32 (ash (gic-prio-read g c ns (+ id 3)) 24))))

(defun gic-prios-write (g c ns id x mask)
  (declare (type gic g) (type u32 c ns id x mask))
  (dotimes (k 4)
    (when (logbitp (* 8 k) mask) (gic-prio-write g c ns (+ id k) (ldb (byte 8 (* 8 k)) x))))
  nil)

(defun gic-targets-read (g c ns id)
  "the CPU targets of the four SPIs from ID"
  (declare (type gic g) (type u32 c ns id))
  (let ((v 0))
    (dotimes (k 4)
      (when (gic-visible-p g (gic-slot c (+ id k)) ns)
        (setq v (logior v (ash (aref (gic-targ g) (+ id k)) (* 8 k))))))
    v))

(defun gic-targets-write (g c ns id x mask)
  (declare (type gic g) (type u32 c ns id x mask))
  (dotimes (k 4)
    (let ((n (+ id k)))
      (when (and (logbitp (* 8 k) mask) (gic-visible-p g (gic-slot c n) ns))
        (setf (aref (gic-targ g) n) (logand #xF (ldb (byte 8 (* 8 k)) x))))))
  nil)

(defun gic-config-read (g c ns base)
  "GICD_ICFGR's word for the sixteen interrupts from BASE: bit 2k+1 set for an edge-triggered one"
  (declare (type gic g) (type u32 c ns base))
  (let ((v 0))
    (dotimes (k 16)
      (let ((s (gic-slot c (+ base k))))
        (when (and (gic-visible-p g s ns) (= (aref (gic-edge g) s) 1))
          (setq v (logior v (ash 2 (* 2 k)))))))
    (wrap 32 v)))

(defun gic-config-write (g c ns base x mask)
  (declare (type gic g) (type u32 c ns base x mask))
  (dotimes (k 16)
    (let ((s (gic-slot c (+ base k))))
      (when (and (logbitp (* 2 k) mask) (gic-visible-p g s ns))
        (setf (aref (gic-edge g) s) (ldb (byte 1 (+ (* 2 k) 1)) x)))))
  nil)

(defun gic-sources-read (g c ns id)
  "the pending sources of the four SGIs from ID at CPU C"
  (declare (type gic g) (type u32 c ns id))
  (let ((v 0))
    (dotimes (k 4)
      (when (gic-visible-p g (gic-slot c (+ id k)) ns)
        (setq v (logior v (ash (aref (gic-sgisrc g) (+ (* c 16) id k)) (* 8 k))))))
    v))

(defun gic-sources-write (g c ns id set x mask)
  (declare (type gic g) (type u32 c ns id set x mask))
  (dotimes (k 4)
    (when (logbitp (* 8 k) mask)
      (gic-sgi-sources g c ns (+ id k) set (ldb (byte 8 (* 8 k)) x))))
  nil)

(defdevice gicd :size #x1000 :width 32 :lanes t :state (gic g :declared t)
  :with ((c u32) (ns u32)))

(defdevreg gicd ctlr       #x000 :keep 0 :read (if (= ns 1) (ldb (byte 1 1) (gic-dctlr g)) (gic-dctlr g))
  :write ((gic-dctlr-written g ns written mask)))
;; ITLinesNumber 6 (224 ids), CPUNumber 3 (4 interfaces), SecurityExtn, LSPI 31
(defdevreg gicd typer      #x004 :access :ro :read (logior 6 (ash 3 5) (ash 1 10) (ash 31 11)))
(defdevreg gicd iidr       #x008 :access :ro :read #x0200143B)
;; a bit per interrupt, 32 from 32 * I; the set and clear offsets of a state read the same
(defdevreg gicd igroupr    (#x080 :count 32) :keep 0 :read (if (= ns 1) 0 (gic-bits-read g c ns (* 32 i) 3))
  :write ((when (and (= ns 0) (= mask #xFFFFFFFF)) (gic-bits-write g c ns (* 32 i) 6 written))))
(defdevreg gicd isenabler  (#x100 :count 32) :keep 0 :read (gic-bits-read g c ns (* 32 i) 0)
  :write ((gic-bits-write g c ns (* 32 i) 0 written)))
(defdevreg gicd icenabler  (#x180 :count 32) :keep 0 :read (gic-bits-read g c ns (* 32 i) 0)
  :write ((gic-bits-write g c ns (* 32 i) 1 written)))
(defdevreg gicd ispendr    (#x200 :count 32) :keep 0 :read (gic-bits-read g c ns (* 32 i) 1)
  :write ((gic-bits-write g c ns (* 32 i) 2 written)))
(defdevreg gicd icpendr    (#x280 :count 32) :keep 0 :read (gic-bits-read g c ns (* 32 i) 1)
  :write ((gic-bits-write g c ns (* 32 i) 3 written)))
(defdevreg gicd isactiver  (#x300 :count 32) :keep 0 :read (gic-bits-read g c ns (* 32 i) 2)
  :write ((gic-bits-write g c ns (* 32 i) 4 written)))
(defdevreg gicd icactiver  (#x380 :count 32) :keep 0 :read (gic-bits-read g c ns (* 32 i) 2)
  :write ((gic-bits-write g c ns (* 32 i) 5 written)))
(defdevreg gicd ipriorityr (#x400 :count 56) :keep 0 :read (gic-prios-read g c ns (* 4 i))
  :write ((gic-prios-write g c ns (* 4 i) written mask)))
(defdevreg gicd itargetsr-banked (#x800 :count 8) :access :ro :read (wrap 32 (* #x01010101 (ash 1 c))))
(defdevreg gicd itargetsr  (#x820 :count 48) :keep 0 :read (gic-targets-read g c ns (+ 32 (* 4 i)))
  :write ((gic-targets-write g c ns (+ 32 (* 4 i)) written mask)))
(defdevreg gicd icfgr-sgi  #xC00 :access :ro :read #xAAAAAAAA)
(defdevreg gicd icfgr-ppi  #xC04 :access :ro :read 0)
(defdevreg gicd icfgr      (#xC08 :count 12) :keep 0 :read (gic-config-read g c ns (+ 32 (* 16 i)))
  :write ((gic-config-write g c ns (+ 32 (* 16 i)) written mask)))
(defdevreg gicd sgir       #xF00 :keep 0 :read 0 :write ((gic-sgi-send g c ns written)))
(defdevreg gicd cpendsgir  (#xF10 :count 4) :keep 0 :read (gic-sources-read g c ns (* 4 i))
  :write ((gic-sources-write g c ns (* 4 i) 0 written mask)))
(defdevreg gicd spendsgir  (#xF20 :count 4) :keep 0 :read (gic-sources-read g c ns (* 4 i))
  :write ((gic-sources-write g c ns (* 4 i) 1 written mask)))

(define-device-access gicd :read gic-dist-read :write gicd-reg-write)

(defun gic-dist-write (g c ns off v mask)
  "the byte lanes MASK selects of V to the distributor's word at byte offset OFF, by CPU C (NS 1 non-secure)"
  (declare (type gic g) (type u32 c ns off v mask))
  (gicd-reg-write g c ns off v mask)
  (gic-update g)
  nil)

;;; ---- the CPU interfaces ----------------------------------------------------------------------------

(defun gic-ack-id (g c ns)
  "what IAR (NS 0 secure, 1 non-secure, as AIAR too) would give CPU C: the id, 1022 or 1023"
  (declare (type gic g) (type u32 c ns))
  (let ((id (gic-highest g c)))
    (if (not (gic-signalled-p g c id))
        1023
        (let ((grp (aref (gic-grp g) (gic-slot c id))) (ctl (aref (gic-cctlr g) c)))
          (cond ((not (logbitp grp ctl)) 1023)
                ((= ns 1) (if (= grp 1) id 1023))
                ((= grp 0) id)
                ((logbitp 2 ctl) id)
                (t 1022))))))

(defun gic-acknowledge (g c ns)
  "a read of IAR: the interrupt taken active, its priority running; the id (an SGI's with its source CPU at
   12:10)"
  (declare (type gic g) (type u32 c ns))
  (let ((id (gic-ack-id g c ns)))
    (if (>= id 1020)
        id
        (let* ((s (gic-slot c id)) (src 0))
          (if (< id 16)
              (let ((k (+ (* c 16) id)))
                (loop while (not (logbitp src (aref (gic-sgisrc g) k))) do (setq src (+ src 1)))
                (setf (aref (gic-sgisrc g) k) (logand (aref (gic-sgisrc g) k) (lognot (ash 1 src)))
                      (aref (gic-latch g) s) (if (= (aref (gic-sgisrc g) k) 0) 0 1)))
              (setf (aref (gic-latch g) s) 0))
          (setf (aref (gic-act g) s) 1)
          (let ((d (aref (gic-depth g) c)) (v (logior id (ash src 10))))
            (when (< d +gic-depth+)
              (setf (aref (gic-sid g) (+ (* c 32) d)) v
                    (aref (gic-sgp g) (+ (* c 32) d))
                    (gic-group-priority g c (aref (gic-prio g) s) (aref (gic-grp g) s))
                    (aref (gic-depth g) c) (+ d 1)))
            (gic-update g)
            v)))))

(defun gic-end (g c ns v drop)
  "EOIR (DROP 1) or DIR (DROP 0) written V by CPU C: the running priority dropped, and the interrupt
   deactivated unless EOIR in EOImode"
  (declare (type gic g) (type u32 c ns v drop))
  (let* ((id (ldb (byte 10 0) v)) (s (gic-slot c id)) (ctl (aref (gic-cctlr g) c)))
    (when (and (< id +gic-ids+) (gic-visible-p g s ns))
      (when (= drop 1)
        (let ((d (aref (gic-depth g) c)))
          (when (> d 0) (setf (aref (gic-depth g) c) (- d 1)))))
      (when (or (= drop 0) (not (logbitp (if (= ns 1) 10 9) ctl)))
        (setf (aref (gic-act g) s) 0))
      (gic-update g)))
  nil)

(defun gic-ctlr-ns (ctl)
  "the non-secure view of GICC_CTLR's secure bits: EnableGrp1 0, FIQBypDisGrp1 5, IRQBypDisGrp1 6, EOImodeNS 9"
  (declare (type u32 ctl))
  (logior (ldb (byte 1 1) ctl) (ash (ldb (byte 2 7) ctl) 5) (ash (ldb (byte 1 10) ctl) 9)))

(defun gic-pmr-read (g c ns)
  (declare (type gic g) (type u32 c ns))
  (let ((p (aref (gic-pmr g) c)))
    (if (= ns 1) (if (< p #x80) 0 (logand (ash p 1) #xFF)) p)))

(defun gic-pmr-written (g c ns x)
  (declare (type gic g) (type u32 c ns x))
  (if (= ns 1)
      (when (>= (aref (gic-pmr g) c) #x80)
        (setf (aref (gic-pmr g) c) (logand (logior (ash (logand x #xFF) -1) #x80) #xF8)))
      (setf (aref (gic-pmr g) c) (logand x #xF8)))
  nil)

(defun gic-ctlr-written (g c ns x)
  (declare (type gic g) (type u32 c ns x))
  (setf (aref (gic-cctlr g) c)
        (if (= ns 1)
            (logior (logand (aref (gic-cctlr g) c) (lognot #x582))
                    (ash (ldb (byte 1 0) x) 1) (ash (ldb (byte 2 5) x) 7) (ash (ldb (byte 1 9) x) 10))
            (logand x #x7FF)))
  nil)

(defun gic-bpr-read (g c ns)
  (declare (type gic g) (type u32 c ns))
  (if (= ns 1)
      (if (logbitp 4 (aref (gic-cctlr g) c)) (min 7 (+ (aref (gic-bpr g) c) 1)) (aref (gic-abpr g) c))
      (aref (gic-bpr g) c)))

(defun gic-bpr-written (g c ns x)
  (declare (type gic g) (type u32 c ns x))
  (if (= ns 1)
      (unless (logbitp 4 (aref (gic-cctlr g) c)) (setf (aref (gic-abpr g) c) (max 3 (logand x 7))))
      (setf (aref (gic-bpr g) c) (max 2 (logand x 7))))
  nil)

(defun gic-rpr (g c ns)
  "the running priority as the access sees it"
  (declare (type gic g) (type u32 c ns))
  (let ((r (gic-running g c)))
    (cond ((= r +gic-idle+) #xFF)
          ((= ns 1) (if (< r #x80) 0 (logand (ash r 1) #xFF)))
          (t r))))

(defdevice gicc :size #x2000 :width 32 :lanes t :state (gic g :declared t)
  :with ((c u32) (ns u32)))

(defdevreg gicc ctlr   #x00 :keep 0 :read (if (= ns 1) (gic-ctlr-ns (aref (gic-cctlr g) c)) (aref (gic-cctlr g) c))
  :write ((gic-ctlr-written g c ns written)))
(defdevreg gicc pmr    #x04 :keep 0 :read (gic-pmr-read g c ns) :write ((gic-pmr-written g c ns written)))
(defdevreg gicc bpr    #x08 :keep 0 :read (gic-bpr-read g c ns) :write ((gic-bpr-written g c ns written)))
(defdevreg gicc iar    #x0C :access :ro :read (gic-acknowledge g c ns) :read-acts t)
(defdevreg gicc eoir   #x10 :keep 0 :read 0 :write ((gic-end g c ns written 1)))
(defdevreg gicc rpr    #x14 :access :ro :read (gic-rpr g c ns))
(defdevreg gicc hppir  #x18 :access :ro :read (gic-ack-id g c ns))
(defdevreg gicc abpr   #x1C :keep 0 :read (if (= ns 1) 0 (aref (gic-abpr g) c))
  :write ((when (= ns 0) (setf (aref (gic-abpr g) c) (max 3 (logand written 7))))))
(defdevreg gicc aiar   #x20 :access :ro :read (if (= ns 1) 1023 (gic-acknowledge g c 1)) :read-acts t)
(defdevreg gicc aeoir  #x24 :keep 0 :read 0 :write ((when (= ns 0) (gic-end g c 1 written 1))))
(defdevreg gicc ahppir #x28 :access :ro :read (if (= ns 1) 1023 (gic-ack-id g c 1)))
(defdevreg gicc iidr   #xFC :access :ro :read #x0202143B)
(defdevreg gicc dir    #x1000 :keep 0 :read 0 :write ((gic-end g c ns written 0)))

(define-device-access gicc :read gic-cpu-read :write gicc-reg-write)

(defun gic-cpu-write (g c ns off v mask)
  "the byte lanes MASK selects of V to CPU C's interface's word at byte offset OFF (NS 1 non-secure)"
  (declare (type gic g) (type u32 c ns off v mask))
  (gicc-reg-write g c ns off v mask)
  (gic-update g)
  nil)
