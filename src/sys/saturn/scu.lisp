;;;; scu.lisp - Saturn SCU (DMA, interrupts, timers) and SMPC (SSHON/SSHOFF, INTBACK controller/RTC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.saturn)

;; SCU interrupt bits (IST / IMS: note IMS=0 enables an interrupt, 1 masks it!)
(defconstant +scu-irq-vbl-in+  #x0001)  ; bit 0  -> vec 40h, level 15
(defconstant +scu-irq-vbl-out+ #x0002)  ; bit 1  -> vec 41h, level 14
(defconstant +scu-irq-hbl-in+  #x0004)  ; bit 2  -> vec 42h, level 13
(defconstant +scu-irq-timer0+  #x0008)  ; bit 3  -> vec 43h, level 12
(defconstant +scu-irq-timer1+  #x0010)  ; bit 4  -> vec 44h, level 11
(defconstant +scu-irq-smpc+    #x0100)  ; bit 8  -> vec 47h, level 8
(defconstant +scu-irq-dma0+    #x0800)  ; bit 11 -> vec 4Bh, level 5
(defconstant +scu-irq-vdp1+    #x2000)  ; bit 13 -> vec 4Dh, level 2

;; what no register keeps: DMA transfers done, and the pad (active-low 16-bit Saturn pad: all 1s = no buttons pressed)
(declaim (type u32 *scu-dma-count* *smpc-pad1*)
         (type (simple-array (unsigned-byte 32) (3)) *dma-cnt*)
         (type (simple-array (unsigned-byte 8) (7)) *smpc-ireg*)
         (type (simple-array (unsigned-byte 8) (32)) *smpc-oreg*))
(defparameter *scu-dma-count* 0)
(defparameter *smpc-pad1* #xFFFF)
(defparameter *dma-cnt* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *smpc-ireg* (make-array 7 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *smpc-oreg* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))

;;; ---- SCU registers (05FE0000h): three DMA channels of 20h bytes, the timers and interrupts -----

(defdevice scu :size #x100)
(defdevreg scu dma-src (#x00 :count 3 :stride #x20) :var *dma-src* :keep #x07FFFFFF)
(defdevreg scu dma-dst (#x04 :count 3 :stride #x20) :var *dma-dst* :keep #x07FFFFFF)
(defdevreg scu dma-count0 #x08 :place (aref *dma-cnt* 0) :reset 0 :keep #xFFFFF)   ; channel 0 counts 20 bits
(defdevreg scu dma-count (#x28 :count 2 :stride #x20) :place (aref *dma-cnt* (+ i 1)) :reset 0 :keep #xFFF)
(defdevreg scu dma-add (#x0C :count 3 :stride #x20) :var *dma-add* :reset #x101)
(defdevreg scu dma-enable (#x10 :count 3 :stride #x20) :var *dma-en*
  :write ((when (and (/= (logand v #x100) 0) (/= (logand v 1) 0)) (scu-run-dma (wrap 8 i)))))
(defdevreg scu dma-mode (#x14 :count 3 :stride #x20) :var *dma-md*)
;; DSTA (7Ch) reads 0: all DMA channels are idle
(defdevreg scu timer0-compare #x90 :var *scu-t0c* :keep #x3FF)
(defdevreg scu timer1-set #x94 :var *scu-t1s* :keep #x1FF)
(defdevreg scu timer1-mode #x98 :var *scu-t1md*)
(defdevreg scu int-mask #xA0 :var *scu-ims* :keep #x0000BFFF :reset #x0000BFFF   ; 1 masks; all masked at reset
  :write ((scu-update-irq)))
(defdevreg scu int-status #xA4 :var *scu-ist* :fields ((pending 0 32 :w0c))       ; writing 0 clears
  :write ((scu-update-irq)))
(defdevreg scu version #xC8 :access :ro :read 4)                                  ; SCU hardware revision 4
(define-device-access scu :read scu-word-read :write scu-word-write)

;;; ---- SMPC (00100000h..0010007Fh, odd byte addresses) ----------------------------------------

(defdevice smpc :size #x80 :width 8)
(defdevreg smpc input (#x01 :count 7 :stride 2) :place (aref *smpc-ireg* i) :reset 0 :access :wo)
(defdevreg smpc command #x1F :var *smpc-comreg* :access :wo :write ((smpc-exec v)))
(defdevreg smpc output (#x21 :count 32 :stride 2) :place (aref *smpc-oreg* i) :reset 0 :access :ro)
(defdevreg smpc status #x61 :var *smpc-sr* :reset #x80 :access :ro)
(defdevreg smpc status-flag #x63 :var *smpc-sf* :keep 1)
(define-device-access smpc :read smpc-read8 :write smpc-write8)

;; Forward-declared bus accessors (defined in bus.lisp)
(declaim (notinline sat-read8 sat-write8 sat-read32 sat-write32))

(defun scu-reset ()
  (scu-registers-reset)
  (smpc-registers-reset)
  (setq *scu-dma-count* 0 *smpc-pad1* #xFFFF)
  nil)

(defun scu-update-irq ()
  "Reflect highest-priority unmasked SCU interrupt onto Master SH-2 sh-irq / sh-ivec."
  (let ((pend (logandc2 *scu-ist* *scu-ims*))
        (lvl 0)
        (vec 0))
    (declare (type u32 pend) (type u8 lvl vec))
    (cond ((/= (logand pend +scu-irq-vbl-in+) 0)  (setq lvl 15 vec #x40))
          ((/= (logand pend +scu-irq-vbl-out+) 0) (setq lvl 14 vec #x41))
          ((/= (logand pend +scu-irq-hbl-in+) 0)  (setq lvl 13 vec #x42))
          ((/= (logand pend +scu-irq-timer0+) 0)  (setq lvl 12 vec #x43))
          ((/= (logand pend +scu-irq-timer1+) 0)  (setq lvl 11 vec #x44))
          ((/= (logand pend +scu-irq-smpc+) 0)    (setq lvl 8  vec #x47))
          ((/= (logand pend +scu-irq-dma0+) 0)    (setq lvl 5  vec #x4B))
          ((/= (logand pend +scu-irq-vdp1+) 0)    (setq lvl 2  vec #x4D)))
    (setf (sh-irq *msh2*) lvl
          (sh-ivec *msh2*) vec))
  nil)

(defun scu-raise-irq (mask)
  (declare (type u32 mask))
  (setq *scu-ist* (logior *scu-ist* mask))
  (scu-update-irq)
  nil)

(defun scu-run-dma (ch)
  "Execute synchronous direct-mode SCU DMA transfer on channel CH (0..2)."
  (declare (type u8 ch))
  (let* ((src (aref *dma-src* ch))
         (dst (aref *dma-dst* ch))
         (cnt (aref *dma-cnt* ch))
         (add (aref *dma-add* ch))
         (sstep (if (/= (logand (ash add -8) 1) 0) 4 0))
         (dcode (logand add 7))
         (dstep (case dcode (0 0) (1 2) (2 4) (3 8) (4 16) (5 32) (6 64) (t 128)))
         (n (if (= cnt 0) (if (= ch 0) #x100000 #x1000) cnt)))
    (declare (type u32 src dst cnt add sstep dcode dstep n))
    (let ((left n))
      (declare (type u32 left))
      (loop while (>= left 4) do
        (sat-write32 dst (sat-read32 src))
        (setq src (wrap 32 (+ src sstep))
              dst (wrap 32 (+ dst (if (= dstep 2) 4 dstep)))
              left (- left 4)))
      (loop while (> left 0) do
        (sat-write8 dst (sat-read8 src))
        (setq src (wrap 32 (+ src 1))
              dst (wrap 32 (+ dst 1))
              left (- left 1))))
    (setf (aref *dma-src* ch) src
          (aref *dma-dst* ch) dst
          (aref *dma-cnt* ch) 0)
    (setq *scu-dma-count* (+ *scu-dma-count* 1))
    (scu-raise-irq (ash +scu-irq-dma0+ (- 0 ch))))
  nil)

;; the SCU's registers are words: an access that is not at a multiple of 4 reads 0 and writes nothing
(defun scu-read32 (off)
  (declare (type u32 off))
  (if (= (logand off 3) 0) (scu-word-read off) 0))

(defun scu-write32 (off v)
  (declare (type u32 off v))
  (when (= (logand off 3) 0) (scu-word-write off v))
  nil)

;;; ---- the SMPC's commands -----------------------------------------------------------------

(defcommands smpc :width 8 :doc "the SMPC's commands, the byte written to COMREG")

(definsn smpc master-on "00000000" (:doc "00h MSHON: it already runs")
  nil)
(definsn smpc slave-on "00000010" (:doc "02h SSHON: the Slave SH-2 starts from the vectors 0 and 1")
  (let ((pc (sat-read32 0))
        (sp (sat-read32 4)))
    (declare (type u32 pc sp))
    (isa.sh::sh2-start *ssh2* (if (/= pc 0) pc #x06004000) (if (/= sp 0) sp #x060FC000))
    (setq *ssh2-on* 1)))
(definsn smpc slave-off "00000011" (:doc "03h SSHOFF: the Slave SH-2 halts")
  (setq *ssh2-on* 0))
(definsn smpc intback "00010000" (:doc "10h INTBACK: the system's status and the peripheral data")
  ;; OREG0: status, OREG1..7: RTC, OREG9: region (4=NA), OREG10..11: pad1
  (setf (aref *smpc-oreg* 0) #x80
        (aref *smpc-oreg* 1) #x20 (aref *smpc-oreg* 2) #x26
        (aref *smpc-oreg* 3) #x01 (aref *smpc-oreg* 4) #x01
        (aref *smpc-oreg* 9) #x04
        (aref *smpc-oreg* 10) (ldb (byte 8 8) *smpc-pad1*)
        (aref *smpc-oreg* 11) (ldb (byte 8 0) *smpc-pad1*))
  (setq *smpc-sr* #x80)
  (scu-raise-irq +scu-irq-smpc+))
(define-commands smpc :run smpc-command)

(defun smpc-exec (cmd)
  (declare (type u8 cmd))
  (smpc-command cmd)
  (setf (aref *smpc-oreg* 31) cmd)
  (setq *smpc-sf* 0)
  nil)
