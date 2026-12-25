;;;; edu.lisp - QEMU edu educational PCI test device: liveness, factorial, IRQ, and 4 KiB DMA engine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [QEMU-EDU] (QEMU docs/specs/edu.txt, *unverified*):
;;;;   PCI function: VID 1234h, DID 11E8h, Rev 10h, Class 00FF00h, BAR0 1 MiB MEM32, INTA#.
;;;;   MMIO registers (BAR0):
;;;;     00h  IDENT       (RO) 010000EDh (major=1, minor=0, magic=EDh)
;;;;     04h  LIVENESS    (RW) returns bitwise NOT of last written 32-bit word
;;;;     08h  FACTORIAL   (RW) writing N computes N! (u32 wrapping); raises IRQ 01h if STATUS[7]=1
;;;;     20h  STATUS      (RW) bit 0 computing (RO, completes synchronously -> 0), bit 7 IRQ-on-fact (RW)
;;;;     24h  IRQ_STATUS  (RO) active interrupt bitmask
;;;;     60h  IRQ_RAISE   (WO) ORs written bits into IRQ_STATUS and asserts IRQ
;;;;     64h  IRQ_ACK     (WO) clears written bits from IRQ_STATUS and updates IRQ
;;;;     80h  DMA_SRC_LO  (RW) 64-bit DMA source address (low 32)
;;;;     84h  DMA_SRC_HI  (RW) 64-bit DMA source address (high 32)
;;;;     88h  DMA_DST_LO  (RW) 64-bit DMA destination address (low 32)
;;;;     8Ch  DMA_DST_HI  (RW) 64-bit DMA destination address (high 32)
;;;;     90h  DMA_CNT_LO  (RW) 64-bit DMA transfer byte count (low 32)
;;;;     94h  DMA_CNT_HI  (RW) 64-bit DMA transfer byte count (high 32)
;;;;     98h  DMA_CMD_LO  (RW) bit 0 start (self-clearing), bit 1 dir (0=RAM->EDU, 1=EDU->RAM),
;;;;                           bit 2 raise IRQ 100h on completion
;;;;     9Ch  DMA_CMD_HI  (RW) high 32 bits of DMA_CMD
;;;;   Device internal DMA buffer: 4 KiB mapped at device address 40000h..40FFFh.

(in-package :dev.misc.edu)

(defconstant +edu-vid+ #x1234)
(defconstant +edu-did+ #x11E8)
(defconstant +edu-ident+ #x010000ED)
(defconstant +edu-dma-base+ #x40000)
(defconstant +edu-dma-size+ 4096)
(defconstant +edu-dma-run+ #x01)
(defconstant +edu-dma-dir-from-dev+ #x02)
(defconstant +edu-dma-irq+ #x04)
(defconstant +edu-fact-irq-bit+ #x00000001)
(defconstant +edu-dma-irq-bit+ #x00000100)

(defconstant +rf-edu-dma+ 0)

(defstruct (edu (:include dev))
  (cfg (make-pci-cfg) :type pci-cfg)
  (pirq (make-pci-irq) :type pci-irq)
  ;; Declared register backing slots
  (liveness 0 :type u32)
  (fact 0 :type u32)
  (status 0 :type u32)
  (irq-status 0 :type u32)
  (dma-src-lo 0 :type u32)
  (dma-src-hi 0 :type u32)
  (dma-dst-lo 0 :type u32)
  (dma-dst-hi 0 :type u32)
  (dma-cnt-lo 0 :type u32)
  (dma-cnt-hi 0 :type u32)
  (dma-cmd-lo 0 :type u32)
  (dma-cmd-hi 0 :type u32)
  ;; 4 KiB internal DMA buffer (device address 0x40000..0x40FFF)
  (buf (make-array 4096 :element-type 'u8 :initial-element 0) :type (simple-array u8 (4096))))

(defun edu-update-irq (e)
  (declare (type edu e))
  (let ((lvl (if (/= (edu-irq-status e) 0) 1 0)))
    (declare (type u32 lvl))
    (setf (dev-irq e) lvl)
    (pci-irq-levels (edu-pirq e) lvl)
    (pci-cfg-int-status (edu-cfg e) lvl))
  nil)

(defun edu-raise-irq (e bits)
  (declare (type edu e) (type u32 bits))
  (setf (edu-irq-status e) (logior (edu-irq-status e) bits))
  (edu-update-irq e)
  nil)

(defun edu-compute-fact (e n)
  "Compute N! modulo 2^32 synchronously and raise IRQ 0x1 when STATUS[7]=1."
  (declare (type edu e) (type u32 n))
  (let ((acc 1) (lim (min n 34)))                           ; 34! = 0 mod 2^32
    (declare (type u32 acc lim))
    (dotimes (i lim)
      (setq acc (wrap 32 (* acc (+ i 1)))))
    (setf (edu-fact e) (if (>= n 34) 0 acc)))
  (when (logbitp 7 (edu-status e))
    (edu-raise-irq e +edu-fact-irq-bit+))
  nil)

(defun edu-dma-run (e)
  "Execute DMA transfer between guest physical RAM and the 4 KiB buffer at 40000h..40FFFh."
  (declare (type edu e))
  (let* ((cmd (edu-dma-cmd-lo e))
         (src (logior (edu-dma-src-lo e) (wrap 64 (ash (edu-dma-src-hi e) 32))))
         (dst (logior (edu-dma-dst-lo e) (wrap 64 (ash (edu-dma-dst-hi e) 32))))
         (cnt (logior (edu-dma-cnt-lo e) (wrap 64 (ash (edu-dma-cnt-hi e) 32))))
         (from-dev (logbitp 1 cmd)))
    (declare (type u32 cmd) (type u64 src dst cnt))
    (when (and (logbitp 0 cmd) (> cnt 0))
      (let ((dev-addr (if from-dev src dst))
            (ram-addr (if from-dev dst src)))
        (declare (type u64 dev-addr ram-addr))
        (if (or (< dev-addr +edu-dma-base+)
                (> cnt +edu-dma-size+)
                (> (+ (- dev-addr +edu-dma-base+) cnt) +edu-dma-size+))
            (dev-refuse e +rf-edu-dma+ "edu: DMA out of 4 KiB buffer bounds at " (hex dev-addr 8)
                        " len " (udec cnt))
            (let ((off (wrap 32 (- dev-addr +edu-dma-base+)))
                  (n (wrap 32 cnt)))
              (declare (type u32 off n))
              (if from-dev
                  (dotimes (i n)
                    (dev-dma-write8 (wrap 64 (+ ram-addr i)) (aref (edu-buf e) (+ off i))))
                  (dotimes (i n)
                    (setf (aref (edu-buf e) (+ off i)) (dev-dma-read8 (wrap 64 (+ ram-addr i)))))))))
      ;; Clear RUN bit on completion and optionally signal DMA IRQ (0x100)
      (setf (edu-dma-cmd-lo e) (logand cmd (wrap 32 (lognot +edu-dma-run+))))
      (when (logbitp 2 cmd)
        (edu-raise-irq e +edu-dma-irq-bit+))))
  nil)

(defdevice edu :size #x1000 :width 32 :order :le :lanes t :state (edu e :declared t) :rest 0)

(defdevreg edu ident      #x00 :access :ro :read +edu-ident+)
(defdevreg edu liveness   #x04 :read (wrap 32 (lognot (edu-liveness e))))
(defdevreg edu fact       #x08 :write ((edu-compute-fact e v)))
(defdevreg edu status     #x20 :keep #x80)
(defdevreg edu irq-status #x24 :access :ro)
(defdevreg edu irq-raise  #x60 :access :wo :keep 0 :write ((edu-raise-irq e written)))
(defdevreg edu irq-ack    #x64 :access :wo :keep 0
  :write ((setf (edu-irq-status e) (logand (edu-irq-status e) (wrap 32 (lognot written))))
          (edu-update-irq e)))
(defdevreg edu dma-src-lo #x80)
(defdevreg edu dma-src-hi #x84)
(defdevreg edu dma-dst-lo #x88)
(defdevreg edu dma-dst-hi #x8C)
(defdevreg edu dma-cnt-lo #x90)
(defdevreg edu dma-cnt-hi #x94)
(defdevreg edu dma-cmd-lo #x98 :write ((edu-dma-run e)))
(defdevreg edu dma-cmd-hi #x9C)

(define-device-access edu)

(defun edu-pci-read (e off)
  (declare (type edu e) (type u32 off))
  (pci-cfg-read (edu-cfg e) off))

(defun edu-pci-write (e off v mask)
  (declare (type edu e) (type u32 off v mask))
  (pci-cfg-write (edu-cfg e) off v mask)
  (pci-irq-command (edu-pirq e) (pci-cfg-cmd (edu-cfg e)))
  nil)

(defun edu-reset (e)
  (declare (type edu e))
  (dev-reset e)
  (edu-registers-reset e)
  (dotimes (i +edu-dma-size+) (setf (aref (edu-buf e) i) 0))
  (pci-cfg-init (edu-cfg e) +edu-vid+ +edu-did+ #x10 #x00FF00 #x0407)
  (pci-cfg-pin (edu-cfg e) 1)
  (pci-cfg-bar (edu-cfg e) 0 +pci-bar-mem32+ #x100000)
  (pci-irq-reset (edu-pirq e))
  (edu-update-irq e)
  nil)
