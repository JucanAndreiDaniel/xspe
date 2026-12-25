;;;; imsic.lisp - RISC-V AIA Incoming MSI Controller (IMSIC) interrupt file.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [RVAIA] (RISC-V Advanced Interrupt Architecture Specification 1.0,
;;;; Chapter 3):
;;;;   MMIO 4 KiB interrupt file page:
;;;;     000h  seteipnum_le  (WO) set pending bit for little-endian minor identity
;;;;     004h  seteipnum_be  (WO) set pending bit for big-endian minor identity
;;;;
;;;;   Indirect CSRs (via *iselect / *ireg, mapped here at 4 * isel):
;;;;     70h       eidelivery   0 disabled, 1 enabled, 40000000h direct from APLIC
;;;;     72h       eithreshold  0 all enabled, 1..255 only EIID < eithreshold
;;;;     80h..87h  eip0..eip7   pending bits (bit 0 of eip0 hardwired 0)
;;;;     C0h..C7h  eie0..eie7   enable bits (bit 0 of eie0 hardwired 0)
;;;;
;;;; Lower minor interrupt identity (EIID 1..255) has higher priority.
;;;; IMSIC-TOPEI returns (eiid << 16) | eiid for the highest-priority enabled
;;;; pending identity below eithreshold (0 when none or eidelivery != 1).
;;;; IMSIC-CLAIM reads topei and atomically clears its pending bit.

(in-package :dev.irq.aia)

(defconstant +imsic-eids+ 256)
(defconstant +imsic-words+ 8)            ; 256 / 32

(defstruct (imsic (:include dev) (:conc-name imsic-))
  (eidelivery 0 :type u32)
  (eithreshold 0 :type u32)
  (eip (make-array +imsic-words+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (8)))
  (eie (make-array +imsic-words+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (8))))

(defun imsic-best-eiid (im)
  "Lowest EIID (1..255) with eip=1, eie=1, and below eithreshold (or threshold=0); 0 if none."
  (declare (type imsic im))
  (if (/= (imsic-eidelivery im) 1)
      0
      (let ((thresh (imsic-eithreshold im))
            (found 0))
        (declare (type u32 thresh found))
        (dotimes (w +imsic-words+)
          (when (= found 0)
            (let ((cand (logand (aref (imsic-eip im) w) (aref (imsic-eie im) w))))
              (declare (type u32 cand))
              (when (= w 0) (setq cand (logand cand #xFFFFFFFE)))
              (when (/= cand 0)
                (let ((id (logior (ash w 5) (ctz 32 cand))))
                  (declare (type u32 id))
                  (when (or (= thresh 0) (< id thresh))
                    (setq found id)))))))
        found)))

(defun imsic-update (im)
  (declare (type imsic im))
  (setf (dev-irq im) (if (/= (imsic-best-eiid im) 0) 1 0))
  nil)

(defun imsic-deliver (im eiid)
  "Deliver an MSI with minor identity EIID (1..255) to interrupt file IM."
  (declare (type imsic im) (type u32 eiid))
  (when (and (> eiid 0) (< eiid +imsic-eids+))
    (let ((w (ash eiid -5)) (b (logand eiid 31)))
      (declare (type u32 w b))
      (setf (aref (imsic-eip im) w) (logior (aref (imsic-eip im) w) (wrap 32 (ash 1 b))))
      (imsic-update im)))
  nil)

(defun imsic-topei (im)
  "Value of the *topei CSR: (eiid << 16) | eiid, or 0 if no interrupt is deliverable."
  (declare (type imsic im))
  (let ((id (imsic-best-eiid im)))
    (declare (type u32 id))
    (if (= id 0) 0 (logior (ash id 16) id))))

(defun imsic-claim (im)
  "Atomic read-and-clear of *topei (CSRRW to *topei): clears pending bit and returns topei."
  (declare (type imsic im))
  (let ((id (imsic-best-eiid im)))
    (declare (type u32 id))
    (when (/= id 0)
      (let ((w (ash id -5)) (b (logand id 31)))
        (declare (type u32 w b))
        (setf (aref (imsic-eip im) w) (logand (aref (imsic-eip im) w) (wrap 32 (lognot (wrap 32 (ash 1 b))))))
        (imsic-update im)))
    (if (= id 0) 0 (logior (ash id 16) id))))

(defun imsic-irq-p (im)
  (declare (type imsic im))
  (/= (dev-irq im) 0))

;;; ---- MMIO interrupt file (4 KiB) ---------------------------------------------------------------

(defdevice imsic-mmio :size #x1000 :width 32 :order :le :lanes t :state (imsic im :declared t))

(defdevreg imsic-mmio seteipnum-le #x000 :access :wo :keep 0
  :write ((when (= mask #xFFFFFFFF) (imsic-deliver im written))))
(defdevreg imsic-mmio seteipnum-be #x004 :access :wo :keep 0
  :write ((when (= mask #xFFFFFFFF) (imsic-deliver im (dev-bswap32 written)))))

(define-device-access imsic-mmio :read imsic-mmio-read :write imsic-mmio-write)

;;; ---- Indirect CSR file (mapped at 4 * isel) ----------------------------------------------------

(defun imsic-write-eidelivery (im v)
  (declare (type imsic im) (type u32 v))
  (when (or (= v 0) (= v 1) (= v #x40000000))
    (setf (imsic-eidelivery im) v)
    (imsic-update im))
  nil)

(defun imsic-write-eithreshold (im v)
  (declare (type imsic im) (type u32 v))
  (setf (imsic-eithreshold im) (logand v #xFF))
  (imsic-update im)
  nil)

(defun imsic-write-eip (im idx v)
  (declare (type imsic im) (type u32 idx v))
  (setf (aref (imsic-eip im) idx) (if (= idx 0) (logand v #xFFFFFFFE) v))
  (imsic-update im)
  nil)

(defun imsic-write-eie (im idx v)
  (declare (type imsic im) (type u32 idx v))
  (setf (aref (imsic-eie im) idx) (if (= idx 0) (logand v #xFFFFFFFE) v))
  (imsic-update im)
  nil)

(defdevice imsic-csr :size #x400 :width 32 :order :le :state (imsic im :declared t))

(defdevreg imsic-csr eidelivery  #x1C0 :keep 0 :read (imsic-eidelivery im)
  :write ((imsic-write-eidelivery im v)))
(defdevreg imsic-csr eithreshold #x1C8 :keep 0 :read (imsic-eithreshold im)
  :write ((imsic-write-eithreshold im v)))
(defdevreg imsic-csr eip (#x200 :count 8) :keep 0 :read (aref (imsic-eip im) i)
  :write ((imsic-write-eip im i v)))
(defdevreg imsic-csr eie (#x300 :count 8) :keep 0 :read (aref (imsic-eie im) i)
  :write ((imsic-write-eie im i v)))

(define-device-access imsic-csr :read imsic-csr-reg-read :write imsic-csr-reg-write)

(defun imsic-csr-read (im isel)
  "Read indirect CSR at *iselect value ISEL (70h, 72h, 80h..87h, C0h..C7h)."
  (declare (type imsic im) (type u32 isel))
  (if (< isel #x100) (imsic-csr-reg-read im (ash isel 2)) 0))

(defun imsic-csr-write (im isel v)
  "Write V to indirect CSR at *iselect value ISEL."
  (declare (type imsic im) (type u32 isel v))
  (when (< isel #x100) (imsic-csr-reg-write im (ash isel 2) v))
  nil)

(defun imsic-reset (im)
  (declare (type imsic im))
  (dev-reset im)
  (setf (imsic-eidelivery im) 0
        (imsic-eithreshold im) 0)
  (dotimes (i +imsic-words+)
    (setf (aref (imsic-eip im) i) 0
          (aref (imsic-eie im) i) 0))
  nil)
