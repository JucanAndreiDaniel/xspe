;;;; holly.lisp - Holly System Bus (005F6800h-005F7FFFh) and SH-4 P4 on-chip peripherals.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.dreamcast)

;;; ---------------------------------------------------------------------------
;;; Interrupt status bits
;;; ---------------------------------------------------------------------------

(defconstant +ist-render-done-vd+  #x00000001)
(defconstant +ist-render-done-isp+ #x00000002)
(defconstant +ist-render-done+     #x00000004)
(defconstant +ist-vblank-in+       #x00000008)
(defconstant +ist-vblank-out+      #x00000010)
(defconstant +ist-hblank-in+       #x00000020)
(defconstant +ist-yuv-done+        #x00000040)
(defconstant +ist-opaque+          #x00000080)
(defconstant +ist-opaquemod+       #x00000100)
(defconstant +ist-trans+           #x00000200)
(defconstant +ist-transmod+        #x00000400)
(defconstant +ist-pvr-dma+         #x00000800)
(defconstant +ist-maple-dma+       #x00001000)
(defconstant +ist-gdrom-dma+       #x00004000)
(defconstant +ist-spu-dma+         #x00008000)
(defconstant +ist-ch2-dma+         #x00080000)
(defconstant +ist-punchthru+       #x00200000)
(defconstant +ist-ext-gdrom+       #x00000001)
(defconstant +ist-ext-spu+         #x00000002)

;;; ---------------------------------------------------------------------------
;;; Forward notinline stubs for subsystem entry points
;;; ---------------------------------------------------------------------------

(declaim (notinline ta-fifo-write32 ta-yuv-write32 maple-dma-start gdrom-dma-start))

(defun ta-fifo-write32 (pa v)
  (declare (type u32 pa v) (ignore pa v))
  nil)

(defun ta-yuv-write32 (pa v)
  (declare (type u32 pa v) (ignore pa v))
  nil)

(defun maple-dma-start ()
  nil)

(defun gdrom-dma-start ()
  nil)

;;; ---------------------------------------------------------------------------
;;; Holly system-bus registers, 005F6800h-005F7FFFh (offsets from 005F6000h)
;;; ---------------------------------------------------------------------------

(declaim (type u32 *sb-c2dst* *sb-gdst*))   ; written by the DMAs, no register reads them
(defparameter *sb-c2dst* 0)
(defparameter *sb-gdst* 0)

(defdevice sb :size #x2000)
(defdevreg sb c2dstat #x0800)
(defdevreg sb c2dlen  #x0804)
(defdevreg sb c2d-start #x0808 :access :wo :keep 0 :write ((when (logbitp 0 v) (holly-ch2-dma))))
(defdevreg sb lmmode0 #x0884)
(defdevreg sb lmmode1 #x0888)
(defdevreg sb revision #x089C :access :ro :read #x0000000B)
(defdevreg sb istnrm  #x0900 :fields ((pending 0 32 :w1c)) :write ((holly-update-irqs)))
(defdevreg sb istext  #x0904 :access :ro)
(defdevreg sb isterr  #x0908 :fields ((pending 0 32 :w1c)) :write ((holly-update-irqs)))
(defdevreg sb iml2nrm #x0910 :write ((holly-update-irqs)))
(defdevreg sb iml2ext #x0914 :write ((holly-update-irqs)))
(defdevreg sb iml2err #x0918 :write ((holly-update-irqs)))
(defdevreg sb iml4nrm #x0920 :write ((holly-update-irqs)))
(defdevreg sb iml4ext #x0924 :write ((holly-update-irqs)))
(defdevreg sb iml4err #x0928 :write ((holly-update-irqs)))
(defdevreg sb iml6nrm #x0930 :write ((holly-update-irqs)))
(defdevreg sb iml6ext #x0934 :write ((holly-update-irqs)))
(defdevreg sb iml6err #x0938 :write ((holly-update-irqs)))
(defdevreg sb mdstar #x0C04)
(defdevreg sb mdtsel #x0C10)
(defdevreg sb mden   #x0C14)
(defdevreg sb mdst   #x0C18 :access :ro :write ((when (logbitp 0 v) (maple-dma-start))))
(defdevreg sb gdstar #x1404)
(defdevreg sb gdlen  #x1408)
(defdevreg sb gddir  #x140C :keep 1)
(defdevreg sb gden   #x1414 :keep 1)
(defdevreg sb gd-start #x1418 :access :wo :keep 0 :write ((when (logbitp 0 v) (gdrom-dma-start))))
(defdevreg sb adstag #x1800)
(defdevreg sb adstar #x1804)
(defdevreg sb adlen  #x1808)
(defdevreg sb addir  #x180C :keep 1)
(defdevreg sb adtsel #x1810)
(defdevreg sb aden   #x1814 :keep 1)
(defdevreg sb ad-start #x1818 :access :wo :keep 0 :write ((when (logbitp 0 v) (holly-aica-dma))))
(defdevreg sb g2-revision #x1880 :access :ro :read #x00000012)
(defdevreg sb pdstap #x1C00)
(defdevreg sb pdstar #x1C04)
(defdevreg sb pdlen  #x1C08)
(defdevreg sb pddir  #x1C0C :keep 1)
(defdevreg sb pdtsel #x1C10)
(defdevreg sb pden   #x1C14 :keep 1)
(defdevreg sb pd-start #x1C18 :access :wo :keep 0 :write ((when (logbitp 0 v) (holly-pvr-dma))))
(define-device-access sb :read sb-word-read :write sb-word-write)

;;; ---------------------------------------------------------------------------
;;; SH-4 P4 on-chip peripheral registers (the whole address is the offset)
;;; ---------------------------------------------------------------------------

(declaim (type (simple-array u64 (3)) *tmu-start*))   ; the cycle a running timer started at
(defparameter *tmu-start* (make-array 3 :element-type 'u64 :initial-element 0))

(defdevice p4 :size #x100000000)
(defdevreg p4 icr  #xFFD00000 :var *intc-icr*  :keep #xFFFF)
(defdevreg p4 ipra #xFFD00004 :var *intc-ipra* :keep #xFFFF)
(defdevreg p4 iprb #xFFD00008 :var *intc-iprb* :keep #xFFFF)
(defdevreg p4 iprc #xFFD0000C :var *intc-iprc* :keep #xFFFF)
(defdevreg p4 tocr #xFFD80000 :var *tmu-tocr* :keep #xFF)
(defdevreg p4 tstr #xFFD80004 :var *tmu-tstr* :access :ro     ; stored after the timers that stop or start are seen to
  :write ((dotimes (ch 3)
            (let ((was (if (logbitp ch old) 1 0))
                  (now (if (logbitp ch v) 1 0)))
              (declare (type u8 was now))
              (when (and (= was 1) (= now 0)) (setf (aref *tmu-cnt* ch) (tmu-read-cnt ch)))
              (when (and (= was 0) (= now 1)) (setf (aref *tmu-start* ch) *now*))))
          (setq *tmu-tstr* (logand v 7))))
(defdevreg p4 tcor (#xFFD80008 :count 3 :stride #xC) :var *tmu-cor* :reset #xFFFFFFFF)
(defdevreg p4 tcnt (#xFFD8000C :count 3 :stride #xC) :var *tmu-cnt* :reset #xFFFFFFFF
  :read (tmu-read-cnt (wrap 8 i)) :moves t :write ((setf (aref *tmu-start* i) *now*)))
(defdevreg p4 tcr  (#xFFD80010 :count 3 :stride #xC) :var *tmu-cr* :keep #xFFFF)
(defdevreg p4 scif-scr #xFFE80008 :var *scif-scr* :keep #xFFFF)
(defdevreg p4 scif-tx  #xFFE8000C :access :wo :keep 0 :write ((setq *scif-bytes* (+ *scif-bytes* 1))))
(defdevreg p4 scif-fsr #xFFE80010 :var *scif-fsr* :reset #x0060 :access :ro :write ((setq *scif-fsr* #x0060)))
(defdevreg p4 sar2    #xFFA00020 :var *dmac-sar2*)
(defdevreg p4 dar2    #xFFA00024 :var *dmac-dar2*)
(defdevreg p4 dmatcr2 #xFFA00028 :var *dmac-dmatcr2* :keep #x00FFFFFF)
(defdevreg p4 chcr2   #xFFA0002C :var *dmac-chcr2*)
(defdevreg p4 dmaor   #xFFA00040 :var *dmac-dmaor*)
(define-device-access p4 :read p4-word-read :write p4-word-write)

;;; ---------------------------------------------------------------------------
;;; IRQ aggregation - Holly raises SH-2 level from the masked interrupt lines
;;; ---------------------------------------------------------------------------

(defun holly-update-irqs ()
  (let ((nrm *sb-istnrm*)
        (ext *sb-istext*)
        (err *sb-isterr*))
    (declare (type u32 nrm ext err))
    (if (or (/= (logand nrm *sb-iml6nrm*) 0)
            (/= (logand ext *sb-iml6ext*) 0)
            (/= (logand err *sb-iml6err*) 0))
        (setf (sh-irq *cpu*) 6 (sh-ivec *cpu*) #x320)
        (if (or (/= (logand nrm *sb-iml4nrm*) 0)
                (/= (logand ext *sb-iml4ext*) 0)
                (/= (logand err *sb-iml4err*) 0))
            (setf (sh-irq *cpu*) 4 (sh-ivec *cpu*) #x360)
            (if (or (/= (logand nrm *sb-iml2nrm*) 0)
                    (/= (logand ext *sb-iml2ext*) 0)
                    (/= (logand err *sb-iml2err*) 0))
                (setf (sh-irq *cpu*) 2 (sh-ivec *cpu*) #x3A0)
                (setf (sh-irq *cpu*) 0 (sh-ivec *cpu*) 0))))
  nil))

;;; ---------------------------------------------------------------------------
;;; Interrupt raise / clear helpers
;;; ---------------------------------------------------------------------------

(defun holly-raise-nrm (bits)
  (declare (type u32 bits))
  (setq *sb-istnrm* (logior *sb-istnrm* bits))
  (holly-update-irqs)
  nil)

(defun holly-raise-ext (bits)
  (declare (type u32 bits))
  (setq *sb-istext* (logior *sb-istext* bits))
  (holly-update-irqs)
  nil)

(defun holly-clear-ext (bits)
  (declare (type u32 bits))
  (setq *sb-istext* (logandc2 *sb-istext* bits))
  (holly-update-irqs)
  nil)

;;; ---------------------------------------------------------------------------
;;; Cold reset of the Holly system bus and P4 peripherals
;;; ---------------------------------------------------------------------------

(defun holly-reset ()
  (sb-registers-reset)
  (p4-registers-reset)
  (setq *sb-c2dst* 0 *sb-gdst* 0)
  (dotimes (ch 3) (setf (aref *tmu-start* ch) 0))
  (holly-update-irqs)
  nil)

;;; ---------------------------------------------------------------------------
;;; CH2 (PVR -> VRAM) DMA burst, driven by DMAC channel 2
;;; ---------------------------------------------------------------------------

(defun holly-ch2-dma ()
  (let* ((src (logand *dmac-sar2* #x00FFFFE0))
         (dst (logand *sb-c2dstat* #x1FFFFFFF))
         (len (logand *sb-c2dlen* #x00FFFFE0)))
    (declare (type u32 src dst len))
    (if (> len 0)
        (let ((words (ash len -2)))
          (declare (type u32 words))
          (dotimes (w words)
            (let* ((sa  (logand (+ src (* 4 w)) #x00FFFFFF))
                   (da  (logand (+ dst (* 4 w)) #x1FFFFFFF))
                   (val (mem-read 32 (+ +ram+ sa) :le)))
              (declare (type u32 sa da val))
              (cond
                ((and (>= da #x10000000) (< da #x10800000))
                 (ta-fifo-write32 da val))
                ((and (>= da #x10800000) (< da #x11000000))
                 (ta-yuv-write32 da val))
                ((and (>= da #x11000000) (< da #x12000000))
                 (let* ((lm (if (< da #x11800000) (logand *sb-lmmode0* 1) (logand *sb-lmmode1* 1)))
                        (voff (if (= lm 1)
                                  (logior (ash (logand da #x3FFFFC) 1) (ash (logand da #x400000) -20))
                                  (logand da #x007FFFFF))))
                   (declare (type u32 lm voff))
                   (mem-write 32 (+ +vram+ voff) val :le)))
                (t
                 (mem-write 32 (+ +vram+ (logand da #x007FFFFF)) val :le))))))
        nil)
    (setq *sb-c2dstat* (wrap 32 (+ *sb-c2dstat* len)))
    (setq *dmac-sar2*  (wrap 32 (+ *dmac-sar2* len)))
    (setq *dmac-chcr2*   (logior *dmac-chcr2* 2))
    (setq *dmac-dmatcr2* 0)
    (setq *sb-c2dst*     0)
    (holly-raise-nrm +ist-ch2-dma+))
  nil)

;;; ---------------------------------------------------------------------------
;;; PVR DMA burst (RAM <-> VRAM), direction from *sb-pddir*
;;; ---------------------------------------------------------------------------

(defun holly-pvr-dma ()
  (let* ((src (logand *sb-pdstar* #x00FFFFE0))
         (dst (logand *sb-pdstap* #x1FFFFFE0))
         (len (logand *sb-pdlen* #x00FFFFE0))
         (dir *sb-pddir*))
    (declare (type u32 src dst len dir))
    (if (and (= *sb-pden* 1) (> len 0))
        (let ((words (ash len -2)))
          (declare (type u32 words))
          (dotimes (w words)
            (let* ((sa  (logand (+ src (* 4 w)) #x00FFFFFF))
                   (da  (logand (+ dst (* 4 w)) #x1FFFFFFF))
                   (voff (cond
                           ((and (>= da #x11000000) (< da #x12000000))
                            (vram-off-ta da))
                           ((or (and (>= da #x04000000) (< da #x04800000))
                                (and (>= da #x06000000) (< da #x06800000)))
                            (logand da #x007FFFFF))
                           (t (vram-off-32 (logand da #x007FFFFF))))))
              (declare (type u32 sa da voff))
              (cond
                ((and (= dir 0) (>= da #x10000000) (< da #x10800000))
                 (ta-fifo-write32 da (mem-read 32 (+ +ram+ sa) :le)))
                ((= dir 0)
                 (mem-write 32 (+ +vram+ voff) (mem-read 32 (+ +ram+ sa) :le) :le))
                (t
                 (mem-write 32 (+ +ram+ sa) (mem-read 32 (+ +vram+ voff) :le) :le)
                 (dc-note-ram-write sa)))))
          nil)
        nil)
    (setq *sb-pdstar* (wrap 32 (+ *sb-pdstar* len)))
    (setq *sb-pdstap* (wrap 32 (+ *sb-pdstap* len)))
    (holly-raise-nrm +ist-pvr-dma+))
  nil)

;;; ---------------------------------------------------------------------------
;;; AICA DMA burst (RAM <-> AICA RAM), direction from *sb-addir*
;;; ---------------------------------------------------------------------------

(defun holly-aica-dma ()
  (let* ((src (logand *sb-adstar* #x00FFFFE0))
         (dst (logand *sb-adstag* #x001FFFE0))
         (len (logand *sb-adlen* #x00FFFFE0))
         (dir *sb-addir*))
    (declare (type u32 src dst len dir))
    (if (and (= *sb-aden* 1) (> len 0))
        (let ((words (ash len -2)))
          (declare (type u32 words))
          (dotimes (w words)
            (let* ((sa  (logand (+ src (* 4 w)) #x00FFFFFF))
                   (da  (logand (+ dst (* 4 w)) #x001FFFFF))
                   (val (if (= dir 0)
                            (mem-read 32 (+ +ram+ sa) :le)
                            (mem-read 32 (+ +aica-ram+ da) :le))))
              (declare (type u32 sa da val))
              (if (= dir 0)
                  (mem-write 32 (+ +aica-ram+ da) val :le)
                  (progn
                    (mem-write 32 (+ +ram+ sa) val :le)
                    (dc-note-ram-write sa)))))
          nil)
        nil)
    (setq *sb-adstar* (wrap 32 (+ *sb-adstar* len)))
    (setq *sb-adstag* (wrap 32 (+ *sb-adstag* len)))
    (holly-raise-nrm +ist-spu-dma+))
  nil)

;;; ---------------------------------------------------------------------------
;;; The bus's way in: an access that is not at a multiple of 4 reads 0 and writes nothing
;;; ---------------------------------------------------------------------------

(defun sb-read32 (pa)
  (declare (type u32 pa))
  (if (= (logand pa 3) 0) (sb-word-read pa) 0))

(defun sb-write32 (pa v)
  (declare (type u32 pa v))
  (when (= (logand pa 3) 0) (sb-word-write pa v))
  nil)

;;; ---------------------------------------------------------------------------
;;; TMU helpers
;;; ---------------------------------------------------------------------------

(defun tmu-prescale (ch)
  (declare (type u8 ch))
  (case (logand (aref *tmu-cr* ch) 7)
    (0 16)
    (1 64)
    (2 256)
    (3 1024)
    (t 4096)))

(defun tmu-read-cnt (ch)
  (declare (type u8 ch))
  (if (logbitp ch *tmu-tstr*)
      (let* ((elapsed (floor (- *now* (aref *tmu-start* ch)) (tmu-prescale ch)))
             (cnt (aref *tmu-cnt* ch)))
        (declare (type u64 elapsed) (type u32 cnt))
        (wrap 32 (- cnt (wrap 32 elapsed))))
      (aref *tmu-cnt* ch)))

(defun p4-periph-read (a)
  (declare (type u32 a))
  (if (= (logand a 3) 0) (p4-word-read a) 0))

(defun p4-periph-write (a v)
  (declare (type u32 a v))
  (when (= (logand a 3) 0) (p4-word-write a v))
  nil)
