;;;; irq.lisp - ARM9 IRQ/timers and ARM11 MPCore SCU, Private Timer, and GIC routing.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ctr.lle)

(declaim (notinline ndma-trigger))

;;; ---- ARM9 IRQ Controller (#x10001000) ---------------------------------------------------

(declaim (type u32 *irq9-ie* *irq9-if*))
(defparameter *irq9-ie* 0)
(defparameter *irq9-if* 0)

(defun irq9-update ()
  (setf (arm-irq-line *arm9*) (if (/= (logand *irq9-ie* *irq9-if*) 0) 1 0))
  nil)

(defun lle-irq9 (bit-idx)
  (declare (type u8 bit-idx))
  (setq *irq9-if* (logior *irq9-if* (ash 1 (logand bit-idx 31))))
  (irq9-update)
  nil)

;;; ---- ARM9 Timers 0..3 (#x10003000..#x1000300F) ------------------------------------------

(declaim (type (simple-array u16 (4)) *tm9-val* *tm9-reload* *tm9-cnt*)
         (type (simple-array u32 (4)) *tm9-sub*))
(defparameter *tm9-val*    (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *tm9-reload* (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *tm9-cnt*    (make-array 4 :element-type 'u16 :initial-element 0))
(defparameter *tm9-sub*    (make-array 4 :element-type 'u32 :initial-element 0))

(defun tm9-prescaler (code)
  (declare (type u8 code))
  (case (logand code 3) (0 1) (1 64) (2 256) (t 1024)))

(defun lle-timer9-tick (cycles)
  (declare (type u32 cycles))
  (let ((ovf 0))
    (declare (type u8 ovf))
    (dotimes (i 4)
      (let ((cnt (aref *tm9-cnt* i)) (inc 0))
        (declare (type u16 cnt) (type u32 inc))
        (if (logbitp 7 cnt)
            (progn
              (if (and (> i 0) (logbitp 2 cnt))
                  (setq inc ovf)
                  (let* ((p (tm9-prescaler (logand cnt 3)))
                         (s (+ (aref *tm9-sub* i) cycles)))
                    (declare (type u32 p s))
                    (setq inc (floor s p))
                    (setf (aref *tm9-sub* i) (mod s p))))
              (let ((next (+ (aref *tm9-val* i) inc)))
                (declare (type u32 next))
                (if (> next #xFFFF)
                    (progn
                      (setf (aref *tm9-val* i) (aref *tm9-reload* i))
                      (setq ovf 1)
                      (when (logbitp 6 cnt)
                        (lle-irq9 (+ 8 i)))
                      (ndma-trigger (logand i 3)))
                    (progn
                      (setf (aref *tm9-val* i) (logand next #xFFFF))
                      (setq ovf 0)))))
            (setq ovf 0)))))
  nil)

;;; ---- ARM11 MPCore Private Region (#x17E00000..#x17E01FFF) via :dev.irq.gic --------------

(declaim (type u32 *scu-ctrl* *scu-pwr*)
         (type (simple-array u32 (2))
               *priv-load* *priv-cnt* *priv-ctl* *priv-isr* *priv-sub*
               *wdt-load* *wdt-cnt* *wdt-ctl* *wdt-isr* *wdt-rst* *wdt-sub*)
         (type (simple-array u8 (2)) *wdt-dis-step*))
(defparameter *scu-ctrl*     0)
(defparameter *scu-pwr*      0)
(defparameter *priv-load*    (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *priv-cnt*     (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *priv-ctl*     (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *priv-isr*     (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *priv-sub*     (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-load*     (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-cnt*      (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-ctl*      (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-isr*      (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-rst*      (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-sub*      (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *wdt-dis-step* (make-array 2 :element-type 'u8  :initial-element 0))

;;; ---- New3DS L2C-310 / PL310 L2 Cache Controller (#x17E10000..#x17E10FFF) ---------------

(declaim (type u32 *ctr-l2c-ctrl* *ctr-l2c-aux* *ctr-l2c-tag-lat* *ctr-l2c-data-lat*
               *ctr-l2c-int-mask* *ctr-l2c-int-raw* *ctr-l2c-debug*
               *ctr-l2c-prefetch* *ctr-l2c-pwr*))
(defparameter *ctr-l2c-ctrl*     0)
(defparameter *ctr-l2c-aux*      #x02020000)
(defparameter *ctr-l2c-tag-lat*  0)
(defparameter *ctr-l2c-data-lat* 0)
(defparameter *ctr-l2c-int-mask* 0)
(defparameter *ctr-l2c-int-raw*  0)
(defparameter *ctr-l2c-debug*    0)
(defparameter *ctr-l2c-prefetch* 0)
(defparameter *ctr-l2c-pwr*      0)

(defun gic-sync-arm11 ()
  (setf (arm-irq-line *arm11-0*) (gic-irq *gic* 0)
        (arm-fiq-line *arm11-0*) (gic-fiq *gic* 0)
        (arm-irq-line *arm11-1*) (gic-irq *gic* 1)
        (arm-fiq-line *arm11-1*) (gic-fiq *gic* 1))
  nil)

(defun lle-irq11 (id level)
  (declare (type u32 id) (type u8 level))
  (gic-spi *gic* id level)
  (gic-sync-arm11)
  nil)

(defun lle-wake-arm11-1 (pc)
  "Wake ARM11 Core 1 at PC in Supervisor mode with IRQ/FIQ masked."
  (declare (type u32 pc))
  (setf (arm-pc *arm11-1*) pc
        (arm-cpsr *arm11-1*) #xD3)
  (setq *arm11-1-awake* 1)
  nil)

(defun lle-priv-timer-tick (cycles)
  (declare (type u32 cycles))
  (let ((core (if (= *bus-master* 1) 1 0)))
    (declare (type u8 core))
    (when (logbitp 0 (aref *priv-ctl* core))
      (let* ((ctl (aref *priv-ctl* core))
             (pre (+ 1 (ldb (byte 8 8) ctl)))
             (s (+ (aref *priv-sub* core) cycles))
             (dec (floor s pre)))
        (declare (type u32 ctl pre s dec))
        (setf (aref *priv-sub* core) (mod s pre))
        (when (> dec 0)
          (if (> dec (aref *priv-cnt* core))
              (progn
                (setf (aref *priv-isr* core) 1)
                (setf (aref *priv-cnt* core) (if (logbitp 1 ctl) (aref *priv-load* core) 0))
                (when (logbitp 2 ctl)
                  (gic-ppi *gic* core 29 1)
                  (gic-sync-arm11)))
              (setf (aref *priv-cnt* core) (- (aref *priv-cnt* core) dec))))))
    (when (logbitp 0 (aref *wdt-ctl* core))
      (let* ((ctl (aref *wdt-ctl* core))
             (pre (+ 1 (ldb (byte 8 8) ctl)))
             (s (+ (aref *wdt-sub* core) cycles))
             (dec (floor s pre)))
        (declare (type u32 ctl pre s dec))
        (setf (aref *wdt-sub* core) (mod s pre))
        (when (> dec 0)
          (if (> dec (aref *wdt-cnt* core))
              (if (logbitp 3 ctl)
                  (setf (aref *wdt-rst* core) 1
                        (aref *wdt-cnt* core) 0
                        (aref *wdt-ctl* core) (logandc2 ctl 1))
                  (progn
                    (setf (aref *wdt-isr* core) 1)
                    (setf (aref *wdt-cnt* core) (if (logbitp 1 ctl) (aref *wdt-load* core) 0))
                    (when (logbitp 2 ctl)
                      (gic-ppi *gic* core 30 1)
                      (gic-sync-arm11))))
              (setf (aref *wdt-cnt* core) (- (aref *wdt-cnt* core) dec)))))))
  nil)

(defun irq-reset ()
  (setq *irq9-ie* 0 *irq9-if* 0
        *scu-ctrl* 0 *scu-pwr* 0
        *ctr-l2c-ctrl* 0 *ctr-l2c-aux* #x02020000
        *ctr-l2c-tag-lat* 0 *ctr-l2c-data-lat* 0
        *ctr-l2c-int-mask* 0 *ctr-l2c-int-raw* 0
        *ctr-l2c-debug* 0 *ctr-l2c-prefetch* 0 *ctr-l2c-pwr* 0)
  (dotimes (c 2)
    (setf (aref *priv-load* c) 0 (aref *priv-cnt* c) 0 (aref *priv-ctl* c) 0
          (aref *priv-isr* c) 0 (aref *priv-sub* c) 0
          (aref *wdt-load* c) 0 (aref *wdt-cnt* c) 0 (aref *wdt-ctl* c) 0
          (aref *wdt-isr* c) 0 (aref *wdt-rst* c) 0 (aref *wdt-sub* c) 0
          (aref *wdt-dis-step* c) 0))
  (dotimes (i 4)
    (setf (aref *tm9-val* i) 0 (aref *tm9-reload* i) 0 (aref *tm9-cnt* i) 0 (aref *tm9-sub* i) 0))
  (gic-reset *gic*)
  (setf (arm-irq-line *arm9*) 0)
  (gic-sync-arm11)
  nil)

;;; ---- Registers --------------------------------------------------------------------------

(defmacro mp-core () `(if (= *bus-master* 1) 1 0))

(defdevice irq9 :size #x100000000)     ; (an offset is the address)
(defdevreg irq9 ie #x10001000 :place *irq9-ie* :write ((irq9-update)))
(defdevreg irq9 if #x10001004 :place *irq9-if* :fields ((causes 0 32 :w1c)) :write ((irq9-update)))
(define-device-access irq9 :read irq9-register-read :write irq9-register-write)

;; the MPCore private region: the SCU, and each core's private timer and watchdog (the GIC's ranges are its own)
(defdevice mpcore :size #x2000)
(defdevreg mpcore scu-ctrl   #x000 :place *scu-ctrl* :access :ro :write ((setq *scu-ctrl* (logand v #x1F))))
(defdevreg mpcore scu-config #x004 :access :ro :read #x00000001)
(defdevreg mpcore scu-power  #x008 :place *scu-pwr*)
(defdevreg mpcore timer-load    #x600 :place (aref *priv-load* (mp-core)))
(defdevreg mpcore timer-counter #x604 :place (aref *priv-cnt* (mp-core)))
;; enable 0, auto reload 1, interrupt 2, prescaler 8-15; enabling loads the counter
(defdevreg mpcore timer-control #x608 :place (aref *priv-ctl* (mp-core)) :access :ro
  :write ((let ((core (mp-core)))
            (declare (type u8 core))
            (unless (logbitp 0 (aref *priv-ctl* core))
              (when (logbitp 0 v)
                (setf (aref *priv-cnt* core) (aref *priv-load* core)
                      (aref *priv-sub* core) 0)))
            (setf (aref *priv-ctl* core) v))))
(defdevreg mpcore timer-status #x60C :place (aref *priv-isr* (mp-core)) :access :ro
  :write ((when (/= (logand v 1) 0)
            (setf (aref *priv-isr* (mp-core)) 0)
            (gic-ppi *gic* (mp-core) 29 0))))
(defdevreg mpcore watchdog-load    #x620 :place (aref *wdt-load* (mp-core)))
(defdevreg mpcore watchdog-counter #x624 :place (aref *wdt-cnt* (mp-core)))
;; the timer's bits, and 3: watchdog mode, which only the disable sequence clears
(defdevreg mpcore watchdog-control #x628 :place (aref *wdt-ctl* (mp-core)) :access :ro
  :write ((let ((core (mp-core)))
            (declare (type u8 core))
            (when (and (not (logbitp 0 (aref *wdt-ctl* core))) (logbitp 0 v))
              (setf (aref *wdt-cnt* core) (aref *wdt-load* core)
                    (aref *wdt-sub* core) 0))
            (setf (aref *wdt-ctl* core)
                  (logior (logand v #xFF0F) (logand (aref *wdt-ctl* core) 8))))))
(defdevreg mpcore watchdog-status #x62C :place (aref *wdt-isr* (mp-core)) :access :ro
  :write ((when (/= (logand v 1) 0)
            (setf (aref *wdt-isr* (mp-core)) 0)
            (gic-ppi *gic* (mp-core) 30 0)
            (gic-sync-arm11))))
(defdevreg mpcore watchdog-reset-status #x630 :place (aref *wdt-rst* (mp-core)) :access :ro
  :write ((when (logbitp 0 v) (setf (aref *wdt-rst* (mp-core)) 0))))
(defdevreg mpcore watchdog-disable #x634 :access :wo :keep 0
  :write ((cond
            ((= v #x12345678) (setf (aref *wdt-dis-step* (mp-core)) 1))
            ((and (= (aref *wdt-dis-step* (mp-core)) 1) (= v #x87654321))
             (setf (aref *wdt-ctl* (mp-core)) (logandc2 (aref *wdt-ctl* (mp-core)) 8)
                   (aref *wdt-dis-step* (mp-core)) 0))
            (t (setf (aref *wdt-dis-step* (mp-core)) 0)))))
(define-device-access mpcore :read mpcore-register-read :write mpcore-register-write)

;; the L2C-310; 730h-7FCh are its cache maintenance operations, done at once: no cache is modelled
(defdevice l2c :size #x1000)
(defdevreg l2c cache-id     #x000 :access :ro :read #x410000C8)
(defdevreg l2c cache-type   #x004 :access :ro :read #x1C100100)
(defdevreg l2c control      #x100 :place *ctr-l2c-ctrl* :access :ro :write ((setq *ctr-l2c-ctrl* (logand v 1))))
(defdevreg l2c aux-control  #x104 :place *ctr-l2c-aux*)
(defdevreg l2c tag-latency  #x108 :place *ctr-l2c-tag-lat*)
(defdevreg l2c data-latency #x10C :place *ctr-l2c-data-lat*)
(defdevreg l2c int-mask     #x214 :place *ctr-l2c-int-mask* :access :ro
  :write ((setq *ctr-l2c-int-mask* (logand v #x1FF))))
(defdevreg l2c int-status   #x218 :access :ro :read (logand *ctr-l2c-int-mask* *ctr-l2c-int-raw*))
(defdevreg l2c int-raw      #x21C :place *ctr-l2c-int-raw* :access :ro)
(defdevreg l2c int-clear    #x220 :access :wo :keep 0
  :write ((setq *ctr-l2c-int-raw* (logandc2 *ctr-l2c-int-raw* v))))
(defdevreg l2c cache-sync      #x730 :access :ro :read 0)
(defdevreg l2c invalidate-pa   #x770 :access :wo :keep 0)
(defdevreg l2c invalidate-way  #x77C :access :ro :read 0)
(defdevreg l2c clean-pa        #x7B0 :access :wo :keep 0)
(defdevreg l2c clean-way       #x7BC :access :ro :read 0)
(defdevreg l2c clean-inv-pa    #x7F0 :access :wo :keep 0)
(defdevreg l2c clean-inv-way   #x7FC :access :ro :read 0)
(defdevreg l2c debug-control    #xF40 :place *ctr-l2c-debug* :access :ro :write ((setq *ctr-l2c-debug* (logand v 7))))
(defdevreg l2c prefetch-control #xF60 :place *ctr-l2c-prefetch*)
(defdevreg l2c power-control    #xF80 :place *ctr-l2c-pwr* :access :ro :write ((setq *ctr-l2c-pwr* (logand v 3))))
(define-device-access l2c :read l2c-register-read :write l2c-register-write)

;;; ---- MMIO Dispatch ----------------------------------------------------------------------
(defun tm9-write-cnt (i nc)
  "timer I's control takes NC; a start loads the count from the reload value"
  (declare (type u32 i) (type u16 nc))
  (when (and (logbitp 7 nc) (not (logbitp 7 (aref *tm9-cnt* i))))
    (setf (aref *tm9-val* i) (aref *tm9-reload* i) (aref *tm9-sub* i) 0))
  (setf (aref *tm9-cnt* i) nc)
  nil)

;; The ARM9's interrupt registers and its four timers. A timer is two halves, the count and above it the control, and a
;; word is both. An address with its low bits set is no register of the interrupts'.
(defbusmap irq9-window (:bits 32 :sizes (8 16 32) :order :le :aligned :own :open 0)
  (tm-count #x10003000 2 :count 4 :stride 4 :read (aref *tm9-val* i) :write (setf (aref *tm9-reload* i) (logand v #xFFFF)))
  (tm-cnt   #x10003002 2 :count 4 :stride 4 :read (aref *tm9-cnt* i) :write (tm9-write-cnt i (logand v #xFFFF)))
  (registers (:decode #x3 0) :read (irq9-register-read a) :write (irq9-register-write a v)))

(defun mpcore-read (addr width)
  (declare (type u32 addr) (type u8 width) (ignorable width))
  (let ((off (logand addr #x1FFF))
        (core (mp-core)))
    (declare (type u32 off) (type u8 core))
    (cond
      ((and (>= off #x100) (< off #x200)) (gic-cpu-read *gic* core 0 (- off #x100)))
      ((>= off #x1000) (gic-dist-read *gic* core 0 (- off #x1000)))
      ((= (logand off 3) 0) (mpcore-register-read off))
      (t 0))))

(defun mpcore-write (addr val width)
  (declare (type u32 addr val) (type u8 width) (ignorable width))
  (let ((off (logand addr #x1FFF))
        (core (mp-core)))
    (declare (type u32 off) (type u8 core))
    (cond
      ((and (>= off #x100) (< off #x200))
       (gic-cpu-write *gic* core 0 (- off #x100) val #xFFFFFFFF)
       (gic-sync-arm11))
      ((>= off #x1000)
       (let ((doff (- off #x1000)))
         (declare (type u32 doff))
         (gic-dist-write *gic* core 0 doff val #xFFFFFFFF)
         (when (= (logand doff #xFFC) #xF00)
           (let ((filter (ldb (byte 2 24) val))
                 (tlist  (ldb (byte 8 16) val)))
             (declare (type u32 filter tlist))
             (when (or (and (= filter 0) (/= (logand tlist 2) 0))
                       (and (= filter 1) (= core 0)))
               (setq *arm11-1-awake* 1))))
         (gic-sync-arm11)))
      (t
       (when (= (logand off 3) 0) (mpcore-register-write off val))
       ;; any access to the timer's sixteen bytes routes the lines again
       (when (and (>= off #x600) (< off #x610)) (gic-sync-arm11)))))
  nil)

(defun l2c-read (addr width)
  (declare (type u32 addr) (type u8 width) (ignorable width))
  (let ((off (logand addr #xFFF)))
    (declare (type u32 off))
    (if (= (logand off 3) 0) (l2c-register-read off) 0)))

(defun l2c-write (addr val width)
  (declare (type u32 addr val) (type u8 width) (ignorable width))
  (let ((off (logand addr #xFFF)))
    (declare (type u32 off))
    (when (= (logand off 3) 0) (l2c-register-write off val)))
  nil)
