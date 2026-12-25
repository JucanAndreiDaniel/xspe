;;;; plic.lisp - RISC-V Platform-Level Interrupt Controller (PLIC 1.0.0).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [RVPLIC] (RISC-V Platform-Level Interrupt Controller Specification,
;;;; Version 1.0.0):
;;;;   000000h..000FFCh  source priorities (source 0 hardwired 0; higher value = higher priority)
;;;;   001000h..00107Ch  interrupt pending bits (IP), 32 words (1024 sources), read-only
;;;;   002000h..0027FCh  per-context enable bits (IE), 16 contexts x 32 words (80h bytes each)
;;;;   200000h + C*1000h context C priority threshold (0..15)
;;;;   200004h + C*1000h context C claim (read) / complete (write)
;;;;
;;;; Interrupt gateway semantics ([RVPLIC] Section 3 & 8): an asserted input
;;;; sets the source's pending bit when not currently claimed. Reading a
;;;; context's claim register returns the lowest-ID source among the highest-
;;;; priority pending, enabled, unclaimed sources whose priority strictly
;;;; exceeds the context's threshold (0 if none), clearing its pending bit and
;;;; marking it claimed. Writing an ID to complete clears claimed if enabled
;;;; for that context and re-pends the source if its input line remains high.
;;;;
;;;; Full 32-bit priority values are retained; QEMU's virt board clamps
;;;; priorities and thresholds to 7 levels *(unverified)*.

(in-package :dev.irq.plic)

(defconstant +plic-sources+ 1024)
(defconstant +plic-contexts+ 16)
(defconstant +plic-words+ 32)
(defconstant +plic-en-words+ 512)        ; 16 contexts * 32 words

(defstruct (plic (:include dev) (:conc-name plic-))
  (prio (make-array +plic-sources+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (1024)))
  (pending (make-array +plic-words+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (32)))
  (claimed (make-array +plic-words+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (32)))
  (line (make-array +plic-words+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (32)))
  (enable (make-array +plic-en-words+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (512)))
  (threshold (make-array +plic-contexts+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (16)))
  (ctx-out 0 :type u32))                 ; bit C = 1 while context C has an interrupt

(defun plic-bit-p (arr id)
  (declare (type (simple-array u32 (32)) arr) (type u32 id))
  (logbitp (logand id 31) (aref arr (ash id -5))))

(defun plic-set-bit (arr id)
  (declare (type (simple-array u32 (32)) arr) (type u32 id))
  (let ((w (ash id -5)) (b (logand id 31)))
    (declare (type u32 w b))
    (setf (aref arr w) (logior (aref arr w) (wrap 32 (ash 1 b)))))
  nil)

(defun plic-clear-bit (arr id)
  (declare (type (simple-array u32 (32)) arr) (type u32 id))
  (let ((w (ash id -5)) (b (logand id 31)))
    (declare (type u32 w b))
    (setf (aref arr w) (logand (aref arr w) (wrap 32 (lognot (wrap 32 (ash 1 b)))))))
  nil)

(defun plic-ctx-best (p ctx)
  "The highest-priority pending, enabled, unclaimed source ID for CTX above its threshold; 0 if none."
  (declare (type plic p) (type u32 ctx))
  (let ((best-id 0)
        (best-prio (aref (plic-threshold p) ctx))
        (base (ash ctx 5)))
    (declare (type u32 best-id best-prio base))
    (dotimes (w +plic-words+)
      (let ((cand (logand (aref (plic-pending p) w)
                          (aref (plic-enable p) (+ base w))
                          (wrap 32 (lognot (aref (plic-claimed p) w))))))
        (declare (type u32 cand))
        (loop while (/= cand 0) do
          (let* ((bit (ctz 32 cand))
                 (id (logior (ash w 5) bit))
                 (pr (aref (plic-prio p) id)))
            (declare (type u32 bit id pr))
            (when (and (> id 0) (> pr best-prio))
              (setq best-id id best-prio pr))
            (setq cand (logand cand (wrap 32 (- cand 1))))))))
    best-id))

(defun plic-update (p)
  "Recompute every context's interrupt notification line and mirror in DEV-IRQ."
  (declare (type plic p))
  (let ((out 0))
    (declare (type u32 out))
    (dotimes (c +plic-contexts+)
      (when (/= (plic-ctx-best p c) 0)
        (setq out (logior out (wrap 32 (ash 1 c))))))
    (setf (plic-ctx-out p) out
          (dev-irq p) out))
  nil)

(defun plic-claim (p ctx)
  "Atomic claim read for context CTX: returns claimed source ID (0 if none)."
  (declare (type plic p) (type u32 ctx))
  (let ((id (plic-ctx-best p ctx)))
    (declare (type u32 id))
    (when (/= id 0)
      (plic-clear-bit (plic-pending p) id)
      (plic-set-bit (plic-claimed p) id)
      (plic-update p))
    id))

(defun plic-complete (p ctx id mask)
  "Complete write for context CTX: ignores ID if not enabled for CTX ([RVPLIC] Section 8)."
  (declare (type plic p) (type u32 ctx id mask))
  (when (and (/= mask 0) (> id 0) (< id +plic-sources+))
    (let ((en-word (aref (plic-enable p) (+ (ash ctx 5) (ash id -5)))))
      (declare (type u32 en-word))
      (when (logbitp (logand id 31) en-word)
        (plic-clear-bit (plic-claimed p) id)
        (when (plic-bit-p (plic-line p) id)
          (plic-set-bit (plic-pending p) id))
        (plic-update p))))
  nil)

(defun plic-write-prio (p id written mask)
  (declare (type plic p) (type u32 id written mask))
  (when (> id 0)
    (setf (aref (plic-prio p) id) (dev-merge (aref (plic-prio p) id) written mask))
    (plic-update p))
  nil)

(defun plic-write-enable (p idx written mask)
  (declare (type plic p) (type u32 idx written mask))
  (let ((val (dev-merge (aref (plic-enable p) idx) written mask)))
    (declare (type u32 val))
    (when (= (logand idx 31) 0)
      (setq val (logand val #xFFFFFFFE)))
    (setf (aref (plic-enable p) idx) val)
    (plic-update p))
  nil)

(defun plic-write-threshold (p ctx written mask)
  (declare (type plic p) (type u32 ctx written mask))
  (setf (aref (plic-threshold p) ctx) (dev-merge (aref (plic-threshold p) ctx) written mask))
  (plic-update p)
  nil)

(defdevice plic :size #x400000 :width 32 :order :le :lanes t :state (plic p :declared t))

(defdevreg plic priority (#x000000 :count 1024) :keep 0
  :read (if (= i 0) 0 (aref (plic-prio p) i))
  :write ((plic-write-prio p i written mask)))
(defdevreg plic pending (#x001000 :count 32) :access :ro
  :read (aref (plic-pending p) i))
(defdevreg plic enable (#x002000 :count 512) :keep 0
  :read (aref (plic-enable p) i)
  :write ((plic-write-enable p i written mask)))
(defdevreg plic threshold (#x200000 :count 16 :stride #x1000) :keep 0
  :read (aref (plic-threshold p) i)
  :write ((plic-write-threshold p i written mask)))
(defdevreg plic claim (#x200004 :count 16 :stride #x1000) :keep 0
  :read (plic-claim p i) :read-acts t
  :write ((plic-complete p i written mask)))

(define-device-access plic)

(defun plic-reset (p)
  (declare (type plic p))
  (dev-reset p)
  (dotimes (i +plic-sources+) (setf (aref (plic-prio p) i) 0))
  (dotimes (i +plic-words+)
    (setf (aref (plic-pending p) i) 0
          (aref (plic-claimed p) i) 0
          (aref (plic-line p) i) 0))
  (dotimes (i +plic-en-words+) (setf (aref (plic-enable p) i) 0))
  (dotimes (i +plic-contexts+) (setf (aref (plic-threshold p) i) 0))
  (setf (plic-ctx-out p) 0)
  nil)

(defun plic-set-irq (p id level)
  "Drive external interrupt line ID (1..1023) to LEVEL (0 or 1)."
  (declare (type plic p) (type u32 id level))
  (when (and (> id 0) (< id +plic-sources+))
    (if (/= level 0)
        (progn
          (plic-set-bit (plic-line p) id)
          (unless (plic-bit-p (plic-claimed p) id)
            (plic-set-bit (plic-pending p) id)))
        (plic-clear-bit (plic-line p) id))
    (plic-update p))
  nil)

(defun plic-ctx-irq (p ctx)
  "1 if context CTX has an interrupt pending above threshold, else 0."
  (declare (type plic p) (type u32 ctx))
  (if (< ctx +plic-contexts+) (ldb (byte 1 ctx) (plic-ctx-out p)) 0))

(defun plic-ctx-irq-mask (p)
  (declare (type plic p))
  (plic-ctx-out p))

(defun plic-pending-p (p id)
  (declare (type plic p) (type u32 id))
  (and (> id 0) (< id +plic-sources+) (plic-bit-p (plic-pending p) id)))
