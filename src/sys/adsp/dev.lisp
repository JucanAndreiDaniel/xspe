;;;; dev.lisp - the QCS6490 DSPs' devices: the L2VIC and the QTimer, on the memory map (core's defbusmap).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As QEMU 11.2.0-rc1 models them for its qcs6490-cdsp board ([QEMUHEX],
;;;; commit 08c9bbb825148dec9669f5184ecf18823bb6d631): hw/intc/hex-l2vic.c
;;;; (the L2VIC and the fast L2VIC), hw/timer/qct-qtimer.c (the QTimer, its
;;;; access-control frame and its timer frames), hw/hexagon/hex-subsys.c
;;;; (three timer frames, frame n on the L2VIC's input 2 + n; the L2VIC's
;;;; VID group n on CPU interrupt n + 2), machine_cfg_qcs6490_cdsp.h.inc and
;;;; qcs6490_cdsp.c (the addresses), hexagon_globalreg.c (VID, VID1,
;;;; TIMERLO, TIMERHI read through the devices), op_helper.c (ciad ends the
;;;; L2VIC's active interrupt). Read as facts and written again here.
;;;;
;;;;   0x099e0000  64 KiB  the fast L2VIC (cfgtable fastl2vic_base << 16): a write at 0
;;;;   0x09c00000   2 MiB  the VTCM, RAM (cfgtable vtcm_base 0x9c0 << 16, vtcm_size_kb 0x800;
;;;;                       hex-subsys.c maps it as RAM): HVX's gathers and scatters
;;;;                       (src/isa/hexagon/vtcm.lisp); RAM in the map (:ram), the flat
;;;;                       memory with no device call
;;;;   0x0a380000  64 KiB  ss-csr, QEMU's unimplemented device: reads 0, writes dropped
;;;;   0x0a390000   4 KiB  the L2VIC
;;;;   0x0a3a0000   4 KiB  the QTimer's access-control frame (csr_base)
;;;;   0x0a3a1000  12 KiB  the QTimer's three timer frames (qtmr_region), 4 KiB each, one view
;;;;
;;;; The aDSP's are at the same addresses: *unverified* (README.md; the
;;;; device tree gives the ARM's view only).
;;;;
;;;; Time: a packet is a nanosecond of the machine's clock (main.lisp, 1000
;;;; packets a microsecond), and the threads run in parallel: a round of
;;;; turns advances the clock by the most packets one thread ran, and a
;;;; thread's turn sees the clock of the round's start plus its own packets
;;;; (DEV-NOW). The QTimer counts at CNTFRQ (19.2 MHz) from that clock, as
;;;; QEMU's from QEMU_CLOCK_VIRTUAL. A round ends at the next armed
;;;; deadline (DEV-BUDGET), where the timer fires (DEV-TICK); with every
;;;; thread waiting, the clock goes to the deadline. A deadline set during
;;;; a round fires at the round's end.
;;;;
;;;; Access sizes: the L2VIC and the access-control frame take 32-bit
;;;; accesses, a timer frame 32 and 64 (two 32-bit accesses, the low word
;;;; first). Another size reads 0 and writes nothing: *unverified* (QEMU's
;;;; memory core refuses it; what the core then does is not read here). A
;;;; timer register its CNTACR does not allow, or an offset QEMU does not
;;;; decode, is QEMU's MEMTX_ACCESS_ERROR: here a read of 0 and no write.
;;;; The interrupts the L2VIC raises are CPU interrupts by
;;;; isa.hexagon's *hex-irq-lines* (sys.lisp): the next thread to step takes
;;;; them, where QEMU picks a thread by priority.

(in-package :sys.qdsp.main)

;;; ---- the clock ---------------------------------------------------------------------------------

;; *dsp-time* and *turn-p0* are main.lisp's
(defun dev-now ()
  "the clock in ns: the round's start and the packets of the thread whose turn it is"
  (wrap 64 (+ *dsp-time* (- (hex-packets (dsp-thread *dsp-owner*)) *turn-p0*))))

;;; ---- the L2VIC (hex-l2vic.c) --------------------------------------------------------------------

;; the bitmaps, 32 words of 32 interrupts each: 0 enable, 1 type (1 edge), 2 status (active),
;; 3 pending, 4-7 the four INT_GRPn arrays
(defconstant +l2-enable+ 0)
(defconstant +l2-type+ 1)
(defconstant +l2-status+ 2)
(defconstant +l2-pending+ 3)
(defconstant +l2-grp+ 4)
(declaim (type (simple-array u32 (256)) *l2*) (type (simple-array u32 (4)) *l2-vidg*) (type u32 *l2-vid*))
(defparameter *l2* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *l2-vidg* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *l2-vid* 0)                 ; the last interrupt delivered

(defmacro l2-word (k w) `(aref *l2* (+ (* ,k 32) ,w)))
(defun l2-bit (k irq) (declare (type u32 k irq)) (ldb (byte 1 (logand irq 31)) (l2-word k (ash irq -5))))
(defun l2-set (k irq v)
  (declare (type u32 k irq v))
  (setf (l2-word k (ash irq -5)) (dpb v (byte 1 (logand irq 31)) (l2-word k (ash irq -5))))
  0)

(defun l2-get-vid (irq)
  "IRQ's VID group: its 4-bit field of INT_GRPn_((irq >> 3) & 3), bit 3 the enable, bits 2-0 the group"
  (declare (type u32 irq))
  (let ((val (ldb (byte 4 (* 4 (logand irq 7))) (l2-word (+ +l2-grp+ (ldb (byte 2 3) irq)) (ash irq -5)))))
    (if (or (not (logbitp 3 val)) (>= (logand val 7) 4)) 0 (logand val 7))))

(defun l2-active ()
  "the active interrupt (the first status bit), or 1024"
  (let ((r 1024))
    (declare (type u32 r))
    (dotimes (w 32)
      (when (and (= r 1024) (/= (l2-word +l2-status+ w) 0))
        (setq r (+ (* w 32) (ctz 32 (l2-word +l2-status+ w))))))
    r))

(defun l2-update (irq)
  "deliver IRQ when no interrupt is active and it is pending and enabled (l2vic_update)"
  (declare (type u32 irq))
  (when (and (= (l2-active) 1024) (= (l2-bit +l2-pending+ irq) 1) (= (l2-bit +l2-enable+ irq) 1))
    (let ((vid (l2-get-vid irq)))
      (l2-set +l2-status+ irq 1)
      (l2-set +l2-pending+ irq 0)
      ;; an edge-triggered interrupt is disabled as it is delivered; a level one stays enabled
      (when (= (l2-bit +l2-type+ irq) 1) (l2-set +l2-enable+ irq 0))
      (setf *l2-vid* irq (aref *l2-vidg* vid) irq)
      ;; VID group n is CPU interrupt n + 2
      (setq *hex-irq-lines* (logior *hex-irq-lines* (ash 1 (+ vid 2))))))
  0)

(defun l2-update-all ()
  "deliver the lowest-numbered interrupt pending and enabled, when none is active (l2vic_update_all)"
  (when (= (l2-active) 1024)
    (let ((done 0))
      (declare (type u32 done))
      (dotimes (w 32)
        (let ((ready (logand (l2-word +l2-pending+ w) (l2-word +l2-enable+ w))))
          (when (and (= done 0) (/= ready 0))
            (setq done 1)
            (l2-update (+ (* w 32) (ctz 32 ready))))))))
  0)

(defun l2-set-irq (irq level)
  "the L2VIC's input IRQ at LEVEL (l2vic_set_irq): a level input follows it, an edge one keeps it"
  (declare (type u32 irq level))
  (cond ((= level 1) (l2-set +l2-pending+ irq 1))
        ((= (l2-bit +l2-type+ irq) 0) (l2-set +l2-pending+ irq 0)))
  (l2-update irq))

;; a range of 32 words (0x80 bytes) for each bitmap and each way of writing it; ENABLE_CLEAR, ENABLE_SET,
;; INT_CLEAR and SOFT_INT are write-only. A write anywhere in 0x100-0x7FF looks for an interrupt to deliver
(defdevice l2vic-regs :size #x1000
  :rest-write ((when (and (>= off #x100) (< off #x800)) (l2-update-all))))
(defdevreg l2vic-regs vid-group (#x000 :count 4) :access :ro :place (aref *l2-vidg* i))
(defdevreg l2vic-regs enable       (#x100 :count 32) :place (aref *l2* (+ (* +l2-enable+ 32) i)) :write ((l2-update-all)))
(defdevreg l2vic-regs enable-clear (#x180 :count 32) :place (aref *l2* (+ (* +l2-enable+ 32) i)) :access :wo :fields ((bits 0 32 :w1c)) :write ((l2-update-all)))
(defdevreg l2vic-regs enable-set   (#x200 :count 32) :place (aref *l2* (+ (* +l2-enable+ 32) i)) :access :wo :fields ((bits 0 32 :w1s)) :write ((l2-update-all)))
(defdevreg l2vic-regs type         (#x280 :count 32) :place (aref *l2* (+ (* +l2-type+ 32) i)) :write ((l2-update-all)))
(defdevreg l2vic-regs status       (#x380 :count 32) :place (aref *l2* (+ (* +l2-status+ 32) i)) :access :ro)
(defdevreg l2vic-regs status-write (#x380 :count 32) :access :wo :keep 0 :write ((l2-update-all)))
(defdevreg l2vic-regs int-clear    (#x400 :count 32) :place (aref *l2* (+ (* +l2-status+ 32) i)) :access :wo :fields ((bits 0 32 :w1c)) :write ((l2-update-all)))
(defdevreg l2vic-regs soft-int (#x480 :count 32) :access :wo :keep 0
  :write ((setf (l2-word +l2-pending+ i) (logior (l2-word +l2-pending+ i) (logand v (l2-word +l2-type+ i))))
          (l2-update-all)))
(defdevreg l2vic-regs pending      (#x500 :count 32) :place (aref *l2* (+ (* +l2-pending+ 32) i)) :write ((l2-update-all)))
(defdevreg l2vic-regs group0       (#x600 :count 32) :place (aref *l2* (+ (* (+ +l2-grp+ 0) 32) i)) :write ((l2-update-all)))
(defdevreg l2vic-regs group1       (#x680 :count 32) :place (aref *l2* (+ (* (+ +l2-grp+ 1) 32) i)) :write ((l2-update-all)))
(defdevreg l2vic-regs group2       (#x700 :count 32) :place (aref *l2* (+ (* (+ +l2-grp+ 2) 32) i)) :write ((l2-update-all)))
(defdevreg l2vic-regs group3       (#x780 :count 32) :place (aref *l2* (+ (* (+ +l2-grp+ 3) 32) i)) :write ((l2-update-all)))
(define-device-access l2vic-regs :read l2vic-reg-read :write l2vic-reg-write)

(defun l2vic-read (off bytes)
  "a read of the L2VIC at OFF: 32 bits"
  (declare (type u32 off bytes))
  ;; (0xD-0xF are in VID_GRP_3's word and are not it)
  (if (or (/= bytes 4) (>= off #x1000) (and (> off #xC) (< off #x10)))
      0
      (l2vic-reg-read off)))

(defun l2vic-write (off bytes v)
  "a write of the L2VIC at OFF: 32 bits"
  (declare (type u32 off bytes) (type u64 v))
  (when (and (< off #x1000) (= bytes 4))
    (l2vic-reg-write off (ldb (byte 32 0) v)))
  nil)

;; the fast L2VIC: a write at 0, bits 17-16 the command (0 enable, 1 disable, 2 a soft interrupt),
;; bits 9-0 the interrupt
(defun fastl2vic-read (off bytes) (declare (type u32 off bytes) (ignore off bytes)) 0)
(defun fastl2vic-write (off bytes v)
  (declare (type u32 off bytes) (type u64 v))
  (when (and (= off 0) (= bytes 4))
    (let* ((cmd (ldb (byte 2 16) v)) (irq (ldb (byte 10 0) v)) (slice (* 4 (ash irq -5))) (bit (ash 1 (logand irq 31))))
      (cond ((= cmd 0) (l2vic-write (+ #x200 slice) 4 bit))
            ((= cmd 1) (l2vic-write (+ #x180 slice) 4 bit))
            ((= cmd 2) (l2vic-write (+ #x480 slice) 4 bit)))))
  nil)

;; S registers through the devices (sys.lisp): VID and VID1 the groups' last interrupts, 16 bits each;
;; TIMERLO and TIMERHI timer frame 0's count
(defun isa.hexagon:hex-dev-sreg-read (n v)
  (declare (type (unsigned-byte 8) n) (type u32 v))
  (cond ((= n 21) (logior (ldb (byte 16 0) (aref *l2-vidg* 0)) (ash (ldb (byte 16 0) (aref *l2-vidg* 1)) 16)))
        ((= n 22) (logior (ldb (byte 16 0) (aref *l2-vidg* 2)) (ash (ldb (byte 16 0) (aref *l2-vidg* 3)) 16)))
        ((= n 56) (ldb (byte 32 0) (qt-count)))
        ((= n 57) (ldb (byte 32 32) (qt-count)))
        (t v)))

(defun isa.hexagon:hex-dev-sreg-write (n v)
  (declare (type (unsigned-byte 8) n) (type u32 v))
  (let ((g (if (= n 21) 0 2)))
    (setf (aref *l2-vidg* g) (ldb (byte 16 0) v) (aref *l2-vidg* (+ g 1)) (ldb (byte 16 16) v)))
  (l2-update-all)
  nil)

(defun isa.hexagon:hex-dev-ciad (mask)
  "ciad's cleared IAD bits: the active interrupt ends when its group's CPU interrupt is among them"
  (declare (type u32 mask))
  (let ((a (l2-active)))
    (when (and (/= a 1024) (logbitp (+ (l2-get-vid a) 2) mask))
      (l2-set +l2-status+ a 0)))
  (l2-update-all)
  nil)

;;; ---- the QTimer (qct-qtimer.c) ------------------------------------------------------------------

(defconstant +qt-frames+ 3)
(defconstant +qt-mask+ #x00FFFFFFFFFFFFFF)  ; the count's 56 bits
(defconstant +qt-version+ #x20020000)
(declaim (type u32 *qt-freq* *qt-secure*)
         (type (simple-array u32 (3)) *qt-ctl* *qt-acr* *qt-pl0acr* *qt-level* *qt-armed*)
         (type (simple-array u64 (3)) *qt-cval*))
(defparameter *qt-freq* 19200000)
(defparameter *qt-secure* 7)              ; a bit a frame, set at realize
(defparameter *qt-ctl* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *qt-acr* (make-array 3 :element-type '(unsigned-byte 32) :initial-element #x3F))
(defparameter *qt-pl0acr* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *qt-level* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *qt-armed* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *qt-cval* (make-array 3 :element-type '(unsigned-byte 64) :initial-element 0))

(defun qt-ticks (ns)
  "the count at NS: NS * CNTFRQ / 10^9, in two parts so that no product passes 64 bits"
  (declare (type u64 ns))
  (let ((q (floor ns 1000000000)) (r (mod ns 1000000000)))
    (declare (type u64 q r))
    (logand (+ (* q *qt-freq*) (floor (* r *qt-freq*) 1000000000)) +qt-mask+)))

(defun qt-count () (qt-ticks (dev-now)))

(defun qt-deadline (k)
  "the ns at which frame K's count reaches its CVAL, rounded up (hex_timer_rearm)"
  (declare (type u32 k))
  (let ((q (floor (aref *qt-cval* k) *qt-freq*)) (r (mod (aref *qt-cval* k) *qt-freq*)))
    (declare (type u64 q r))
    (wrap 64 (+ (* q 1000000000) (floor (+ (* r 1000000000) (- *qt-freq* 1)) *qt-freq*)))))

(defun qt-update (k)
  "frame K's interrupt to the L2VIC's input 2 + K: its level, with CTL.EN and not CTL.IMASK"
  (declare (type u32 k))
  (l2-set-irq (+ 2 k) (if (and (= (aref *qt-level* k) 1) (logbitp 0 (aref *qt-ctl* k)) (not (logbitp 1 (aref *qt-ctl* k))))
                          1 0)))

(defun qt-rearm (k) (declare (type u32 k)) (setf (aref *qt-armed* k) (logand (aref *qt-ctl* k) 1)) 0)

;; the access-control frame
(defdevice qtimer-ac-regs :size #x1000)
(defdevreg qtimer-ac-regs cntfrq  #x000 :keep 0 :read *qt-freq* :write ((unless (= v 0) (setq *qt-freq* v))))
(defdevreg qtimer-ac-regs cntsr   #x004 :keep 0 :read *qt-secure* :write ((when (<= v #xFF) (setq *qt-secure* v))))
(defdevreg qtimer-ac-regs cnttid  #x008 :access :ro :read #x111)     ; frames 0-2, one view each
(defdevreg qtimer-ac-regs cntacr (#x040 :count 3) :place (aref *qt-acr* i))
(defdevreg qtimer-ac-regs version #xFD0 :access :ro :read +qt-version+)
(define-device-access qtimer-ac-regs :read qtimer-ac-reg-read :write qtimer-ac-reg-write)

(defun qtimer-ac-decodes (off)
  "a register answers at its own offset alone; CNTACR's also at the bytes after it"
  (declare (type u32 off))
  (or (= (logand off 3) 0) (and (> off #x40) (< off #x5C))))

(defun qtimer-ac-read (off bytes)
  "the access-control frame: CNTFRQ, CNTSR, CNTTID, the frames' CNTACR, the version"
  (declare (type u32 off bytes))
  (if (and (< off #x1000) (= bytes 4) (qtimer-ac-decodes off)) (qtimer-ac-reg-read off) 0))

(defun qtimer-ac-write (off bytes v)
  (declare (type u32 off bytes) (type u64 v))
  (when (and (< off #x1000) (= bytes 4) (qtimer-ac-decodes off))
    (qtimer-ac-reg-write off (ldb (byte 32 0) v)))
  nil)

;; the three timer frames, 4 KiB each, I the frame. CNTACR's gate of the frame (view 0) says which registers it has:
;; bit 0 the count, bit 2 CNTFRQ, bit 5 the timer
(defdevice qt-frame :size #x4000)
(defdevreg qt-frame cntpct-low  (#x000 :count 3 :stride #x1000) :access :ro :when (logbitp 0 (aref *qt-acr* i))
  :read (ldb (byte 32 0) (qt-count)))
(defdevreg qt-frame cntpct-high (#x004 :count 3 :stride #x1000) :access :ro :when (logbitp 0 (aref *qt-acr* i))
  :read (ldb (byte 24 32) (qt-count)))
(defdevreg qt-frame cntfrq      (#x010 :count 3 :stride #x1000) :access :ro :when (logbitp 2 (aref *qt-acr* i))
  :read *qt-freq*)
(defdevreg qt-frame pl0acr      (#x014 :count 3 :stride #x1000) :place (aref *qt-pl0acr* i) :write ((qt-update i)))
(defdevreg qt-frame cval-low    (#x020 :count 3 :stride #x1000) :place (ldb (byte 32 0) (aref *qt-cval* i))
  :when (logbitp 5 (aref *qt-acr* i))
  :write ((setf (aref *qt-level* i) 0) (qt-rearm i) (qt-update i)))
(defdevreg qt-frame cval-high   (#x024 :count 3 :stride #x1000) :place (ldb (byte 24 32) (aref *qt-cval* i))
  :when (logbitp 5 (aref *qt-acr* i))
  :write ((setf (aref *qt-level* i) 0 (aref *qt-cval* i) (logand (aref *qt-cval* i) +qt-mask+))
          (qt-rearm i) (qt-update i)))
;; TVAL: CVAL = the count + TVAL, signed
(defdevreg qt-frame tval        (#x028 :count 3 :stride #x1000) :keep 0 :when (logbitp 5 (aref *qt-acr* i))
  :read (ldb (byte 32 0) (- (aref *qt-cval* i) (qt-count)))
  :write ((setf (aref *qt-level* i) 0 (aref *qt-cval* i) (logand (+ (qt-count) (sext 32 v)) +qt-mask+))
          (qt-rearm i) (qt-update i)))
;; ISTAT (bit 2) is read-only
(defdevreg qt-frame ctl         (#x02C :count 3 :stride #x1000) :place (aref *qt-ctl* i) :keep #xFFFFFFFB
  :when (logbitp 5 (aref *qt-acr* i))
  :read (logior (aref *qt-ctl* i) (ash (logand (aref *qt-level* i) 1) 2))
  :write ((qt-rearm i) (qt-update i)))
(defdevreg qt-frame version     (#xFD0 :count 3 :stride #x1000) :access :ro :read +qt-version+)
(define-device-access qt-frame :read qt-reg-read :write qt-reg-write)

(defun qt-read32 (off)
  (declare (type u32 off))
  (if (and (< off #x3000) (= (logand off 3) 0)) (qt-reg-read off) 0))   ; three frames

(defun qt-write32 (off x)
  (declare (type u32 off x))
  (when (and (< off #x3000) (= (logand off 3) 0)) (qt-reg-write off x))
  0)

(defun qtimer-read (off bytes)
  "a timer frame: 32 bits, or 64 as two 32-bit reads"
  (declare (type u32 off bytes))
  (cond ((= bytes 4) (qt-read32 off))
        ((= bytes 8) (logior (qt-read32 off) (ash (qt-read32 (+ off 4)) 32)))
        (t 0)))

(defun qtimer-write (off bytes v)
  (declare (type u32 off bytes) (type u64 v))
  (cond ((= bytes 4) (qt-write32 off (ldb (byte 32 0) v)))
        ((= bytes 8) (qt-write32 off (ldb (byte 32 0) v)) (qt-write32 (+ off 4) (ldb (byte 32 32) v))))
  nil)

(defun dev-tick ()
  "each armed frame whose count has reached its CVAL fires (hex_timer_tick): its level, once"
  (dotimes (k +qt-frames+)
    (when (= (aref *qt-armed* k) 1)
      ;; the 56-bit difference, signed
      (let ((d (logand (- (qt-ticks *dsp-time*) (aref *qt-cval* k)) +qt-mask+)))
        (unless (logbitp 55 d)
          (setf (aref *qt-armed* k) 0 (aref *qt-level* k) 1)
          (qt-update k)))))
  0)

(defun dev-deadline ()
  "the next armed deadline in ns, or 0 when no frame is armed"
  (let ((d 0))
    (declare (type u64 d))
    (dotimes (k +qt-frames+)
      (when (= (aref *qt-armed* k) 1)
        (let ((x (max (qt-deadline k) (+ *dsp-time* 1))))
          (when (or (= d 0) (< x d)) (setq d x)))))
    d))

(defun dev-budget (slice)
  "the packets of a turn: SLICE, or fewer to end the round at the next deadline"
  (declare (type u32 slice))
  (let ((d (dev-deadline)))
    (if (and (/= d 0) (< (- d *dsp-time*) slice)) (wrap 32 (- d *dsp-time*)) slice)))

;;; ---- the map ------------------------------------------------------------------------------------

;; ss-csr: QEMU's unimplemented device (create_unimplemented_device): reads 0, writes dropped
(defun dev-none-read (off bytes) (declare (type u32 off bytes) (ignore off bytes)) 0)
(defun dev-none-write (off bytes v) (declare (type u32 off bytes) (type u64 v) (ignore off bytes v)) nil)

;; the physical map, declared once; the build chooses the mechanism (src/core/bus.lisp). :share is
;; the devices' accesses a million memory accesses, an estimate: a timer tick's handler's few
;; register accesses among a slice's loads and stores
(defbusmap isa.hexagon::hex-bus (:state hexagon :order :le :sizes (8 16 32 64))
  (fastl2vic #x099e0000 #x10000 :read fastl2vic-read :write fastl2vic-write)
  (vtcm #x09c00000 #x200000 :ram t)
  (ss-csr #x0a380000 #x10000 :read dev-none-read :write dev-none-write)
  (l2vic #x0a390000 #x1000 :read l2vic-read :write l2vic-write :share 10)
  (qtimer-ac #x0a3a0000 #x1000 :read qtimer-ac-read :write qtimer-ac-write)
  (qtimer #x0a3a1000 #x3000 :read qtimer-read :write qtimer-write :share 10))
