;;;; host1x.lisp - Tegra's host1x: its sync points, the counters that the display and the engines increment.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Only the sync points of host1x are described ([HEKATE] bdk/soc/t210.h:
;;;; host1x at 5000_0000h, channel 0's sync block at 2100h, its sync point
;;;; registers from F80h in it; the T210 TRM "Host1x", not read here:
;;;; *unverified* beyond that use):
;;;;
;;;;   3080h + 4n SYNCPT_n (n < 192): the sync point's value, 32 bits;
;;;;   a write sets it
;;;;
;;;; A client increments a sync point (TH1X-INCR): the DC at each frame's
;;;; end while DC_CMD_CONT_SYNCPT_VSYNC enables it, and on a write of
;;;; DC_CMD_GENERAL_INCR_SYNCPT (the machine says which). The 192 sync
;;;; points are T210's count *(unverified)*. The other registers of the
;;;; window (16 KiB here: the channels, the sync block's thresholds and
;;;; interrupts) hold what is written; the command DMA (CDMA, the
;;;; channels' GATHERs) is not described: nothing that a write there asks
;;;; is done.

(in-package :dev.soc.tegra)

(defconstant +host1x-syncpts+ 192)
(defconstant +host1x-bases+ 64)
(defconstant +host1x-mlocks+ 16)
(defconstant +host1x-intstatus+ #x2100)     ; HOST1X_SYNC_INTSTATUS (bit 30 = CPU0 syncpt IRQ, UNVERIFIED)
(defconstant +host1x-mlock0+ #x23C0)        ; HOST1X_SYNC_MLOCK_0..15 (0x2100 + 0x2C0, UNVERIFIED)
(defconstant +host1x-mlock-owner0+ #x2440)  ; HOST1X_SYNC_MLOCK_OWNER_0..15 (0x2100 + 0x340, UNVERIFIED)
(defconstant +host1x-base0+ #x2700)         ; HOST1X_SYNC_SYNCPT_BASE_0..63 (0x2100 + 0x600, UNVERIFIED)
(defconstant +host1x-cpu0-stat0+ #x2F80)    ; T210 SYNCPT_THRESH_CPU0_INT_STATUS_0..5 (0x2100 + 0xE80, UNVERIFIED)
(defconstant +host1x-int-dis0+ #x3000)      ; T210 SYNCPT_THRESH_INT_DISABLE_0..5 (0x2100 + 0xF00, UNVERIFIED)
(defconstant +host1x-int-en0+ #x3020)       ; T210 SYNCPT_THRESH_INT_ENABLE_CPU0_0..5 (0x2100 + 0xF20, UNVERIFIED)
(defconstant +host1x-int-stat0+ #x3040)     ; legacy SYNCPT_THRESH_CPU0_INT_STATUS_0..5 alias (kept for tests)
(defconstant +host1x-int-mask0+ #x3058)     ; legacy SYNCPT_THRESH_INT_MASK_0..5 alias (kept for tests)
(defconstant +host1x-cpu-incr0+ #x3060)     ; T210 SYNCPT_CPU_INCR_0..5 (0x2100 + 0xF60, UNVERIFIED)
(defconstant +host1x-syncpt0+ #x3080)
(defconstant +host1x-thresh0+ #x3380)       ; SYNCPT_THRESH_0..191 (legacy alias kept; T210 offset 0x3480 overlaps)
(defconstant +host1x-syncpt-intmask+ #x38DC) ; T210 SYNCPT_INTMASK (0x2100 + 0x17DC, bit 0 = CPU0 enable, UNVERIFIED)
(defconstant +host1x-uclass-incr-syncpt+ #x00) ; HOST1X_UCLASS_INCR_SYNCPT (UNVERIFIED live)
(defconstant +host1x-int-words+ 6)

(defstruct (tegra-host1x (:include dev) (:conc-name th1x-))
  (syncpt (make-array 192 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (192)))
  (thresh (make-array 192 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (192)))
  (thresh-en (make-array 192 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (192)))
  (thresh-hit (make-array 192 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (192)))
  (bases (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (mlock (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (syncpt-intmask 1 :type (unsigned-byte 32))
  ;; the command DMA's: the command whose values are coming, how many are still to come, the next one's number
  (cdma-word 0 :type (unsigned-byte 32))
  (cdma-left 0 :type (unsigned-byte 32))
  (cdma-at 0 :type (unsigned-byte 32)))

(defun th1x-reached-p (val thr)
  "modular Host1x syncpoint comparison: VAL has reached or passed THR (signed wraparound)"
  (declare (type u32 val thr))
  (< (wrap 32 (- val thr)) #x80000000))

(defun th1x-update-irq (h)
  "assert DEV-IRQ when any enabled syncpoint threshold has hit and SYNCPT_INTMASK bit 0 allows CPU0 IRQ"
  (declare (type tegra-host1x h))
  (let ((up 0))
    (declare (type u32 up))
    (when (logbitp 0 (th1x-syncpt-intmask h))
      (dotimes (i +host1x-syncpts+)
        (when (and (= (aref (th1x-thresh-en h) i) 1) (= (aref (th1x-thresh-hit h) i) 1))
          (setq up 1)
          (return))))
    (setf (dev-irq h) up))
  nil)

(defun th1x-check-thresh (h n)
  "latch TH1X-THRESH-HIT for syncpoint N when enabled and reached; update IRQ"
  (declare (type tegra-host1x h) (type u32 n))
  (when (< n +host1x-syncpts+)
    (when (and (= (aref (th1x-thresh-en h) n) 1)
               (th1x-reached-p (aref (th1x-syncpt h) n) (aref (th1x-thresh h) n)))
      (setf (aref (th1x-thresh-hit h) n) 1))
    (th1x-update-irq h))
  nil)

(defun th1x-thresh-enable (h n en)
  "enable or disable threshold monitoring for syncpoint N"
  (declare (type tegra-host1x h) (type u32 n en))
  (when (< n +host1x-syncpts+)
    (setf (aref (th1x-thresh-en h) n) (if (/= en 0) 1 0))
    (if (= en 0)
        (progn (setf (aref (th1x-thresh-hit h) n) 0) (th1x-update-irq h))
        (th1x-check-thresh h n)))
  nil)

(defun th1x-thresh-ack (h n)
  "clear latched threshold hit for syncpoint N and update IRQ"
  (declare (type tegra-host1x h) (type u32 n))
  (when (< n +host1x-syncpts+)
    (setf (aref (th1x-thresh-hit h) n) 0)
    (th1x-update-irq h))
  nil)

(defun th1x-reset (h)
  (declare (type tegra-host1x h))
  (dev-reset h)
  (dotimes (i +host1x-syncpts+)
    (setf (aref (th1x-syncpt h) i) 0
          (aref (th1x-thresh h) i) 0
          (aref (th1x-thresh-en h) i) 0
          (aref (th1x-thresh-hit h) i) 0))
  (dotimes (i +host1x-bases+) (setf (aref (th1x-bases h) i) 0))
  (dotimes (i +host1x-mlocks+) (setf (aref (th1x-mlock h) i) 0))
  (setf (th1x-syncpt-intmask h) 1 (th1x-cdma-left h) 0 (dev-irq h) 0)
  nil)

(defun th1x-incr (h n)
  "sync point N incremented by a client (an N of 192 or more: refused once)"
  (declare (type tegra-host1x h) (type u32 n))
  (if (< n +host1x-syncpts+)
      (progn
        (setf (aref (th1x-syncpt h) n) (wrap 32 (+ (aref (th1x-syncpt h) n) 1)))
        (th1x-check-thresh h n))
      (dev-refuse h 0 "tegra host1x: an increment of sync point " (udec n) ", past the 192"))
  nil)

(defun th1x-pack-bits (arr w)
  "pack 32 flags from byte array ARR starting at word W into a 32-bit mask"
  (declare (type (simple-array (unsigned-byte 8) (192)) arr) (type u32 w))
  (let ((v 0) (base (* w 32)))
    (declare (type u32 v base))
    (dotimes (b 32 v)
      (when (= (aref arr (+ base b)) 1)
        (setq v (logior v (ash 1 b)))))))

;;; ---- the registers -----------------------------------------------------------------------

(defun th1x-mlock-acquire (h i)
  "a CPU read acquires MLOCK I: 0 taken, 1 busy (owned by a channel; UNVERIFIED)"
  (declare (type tegra-host1x h) (type u32 i))
  (let ((cur (aref (th1x-mlock h) i)))
    (if (logbitp 0 cur)
        1
        (progn (setf (aref (th1x-mlock h) i) (logior cur 2)) 0))))

(defmacro th1x-do-bits ((n w base) &body body)
  "BODY for every sync point N whose bit is set in W, word 0 being sync points BASE and on"
  (let ((b (gensym "B")))
    `(dotimes (,b 32)
       (when (logbitp ,b ,w) (let ((,n (+ ,base ,b))) ,@body)))))

(defun th1x-mask-written (h w v)
  "the legacy INT_MASK word W: every one of its thresholds enabled or disabled"
  (declare (type tegra-host1x h) (type u32 w v))
  (dotimes (b 32)
    (th1x-thresh-enable h (+ (* w 32) b) (if (logbitp b v) 1 0)))
  nil)

(defdevice th1x :size #x4000 :width 32 :lanes t :state (tegra-host1x h :declared t)
  :rest (dev-read h off)
  :rest-write ((dev-store h off v mask)))

(defdevreg th1x intstatus      #x2100 :keep 0 :read (if (= (dev-irq h) 1) (ash 1 30) 0)
  :write ((dev-store h #x2100 written mask)))
(defdevreg th1x mlock          (#x23C0 :count 16) :place (aref (th1x-mlock h) i) :keep 0
  :read (th1x-mlock-acquire h i) :read-acts t)                          ; a write releases it (UNVERIFIED)
(defdevreg th1x mlock-owner    (#x2440 :count 16) :keep 0 :read (aref (th1x-mlock h) i)
  :write ((dev-store h off written mask)))
(defdevreg th1x syncpt-base    (#x2700 :count 64) :place (aref (th1x-bases h) i) :keep #xFFFF)
(defdevreg th1x cpu0-int-stat  (#x2F80 :count 6) :keep 0 :read (th1x-pack-bits (th1x-thresh-hit h) i)
  :write ((th1x-do-bits (n written (* i 32)) (th1x-thresh-ack h n))))
(defdevreg th1x int-disable    (#x3000 :count 6) :keep 0 :read (dev-read h off)
  :write ((th1x-do-bits (n written (* i 32)) (th1x-thresh-enable h n 0))))
(defdevreg th1x int-enable     (#x3020 :count 6) :keep 0 :read (dev-read h off)
  :write ((th1x-do-bits (n written (* i 32)) (th1x-thresh-enable h n 1))))
(defdevreg th1x int-stat       (#x3040 :count 6) :keep 0 :read (th1x-pack-bits (th1x-thresh-hit h) i)
  :write ((th1x-do-bits (n written (* i 32)) (th1x-thresh-ack h n))))
;; the legacy INT_MASK's words 2 to 5 lie under CPU_INCR: a read there gives the mask's, a write increments
(defdevreg th1x int-mask       (#x3058 :count 2) :keep 0 :read (th1x-pack-bits (th1x-thresh-en h) i)
  :write ((th1x-mask-written h i (dev-merge (th1x-pack-bits (th1x-thresh-en h) i) written mask))))
(defdevreg th1x cpu-incr       (#x3060 :count 6) :keep 0
  :read (if (< i 4) (th1x-pack-bits (th1x-thresh-en h) (+ i 2)) 0)
  :write ((th1x-do-bits (n written (* i 32)) (th1x-incr h n))))
(defdevreg th1x syncpt         (#x3080 :count 192) :place (aref (th1x-syncpt h) i)
  :write ((th1x-check-thresh h i)))
(defdevreg th1x syncpt-thresh  (#x3380 :count 192) :place (aref (th1x-thresh h) i)
  :write ((unless (th1x-reached-p (aref (th1x-syncpt h) i) (aref (th1x-thresh h) i))
            (setf (aref (th1x-thresh-hit h) i) 0))
          (th1x-check-thresh h i)))
(defdevreg th1x syncpt-intmask #x38DC :place (th1x-syncpt-intmask h) :write ((th1x-update-irq h)))

(define-device-access th1x :read th1x-read :write th1x-write)

;;; The channels' command DMA stream (UNVERIFIED live): a class's methods are written, and of those only one does something
(defun th1x-method (h offset value)
  (declare (type tegra-host1x h) (type u32 offset value))
  (when (= offset +host1x-uclass-incr-syncpt+) (th1x-incr h (logand value #xFF)))
  nil)
(defcommands host1x-cdma :width 32 :state (tegra-host1x h)
  :word (th1x-cdma-word h) :left (th1x-cdma-left h) :at (th1x-cdma-at h))
(definsn host1x-cdma set-class "0000 ---------------------- mask:6" (:doc "and a value for each method of MASK, not written here")
  (:then (:times (logcount mask) nil)))
(definsn host1x-cdma incr "0001 offset:12 count:16" (:doc "COUNT values, each to the next method; here all to OFFSET")
  (:then (:times count (th1x-method h offset v))))
(definsn host1x-cdma nonincr "0010 offset:12 count:16" (:doc "COUNT values to one method")
  (:then (:times count (th1x-method h offset v))))
(definsn host1x-cdma imm "0100 offset:12 ---- data:12" (:doc "a value to a method")
  (th1x-method h offset data))
(define-commands host1x-cdma :take th1x-cdma-take)

(defun th1x-exec-pushbuf (h words count)
  "execute COUNT 32-bit Tegra Host1x CDMA pushbuffer words from WORDS; a command cut at their end is dropped"
  (declare (type tegra-host1x h) (type (simple-array (unsigned-byte 32) (*)) words) (type u32 count))
  (setf (th1x-cdma-left h) 0)
  (dotimes (i count) (th1x-cdma-take h (aref words i)))
  nil)
