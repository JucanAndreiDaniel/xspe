;;;; sys.lisp - UNIVAC 1218/1219/490 system mode: Executive/Worker modes, memory protection, NDRO, ESI/ESA/Dual I/O.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PX3943] 1.1d (NDRO bootstrap 00500..00537), 1.6d.2..4 (Dual-Channel,
;;;; ESI, ESA modes), [PX5010] (1219B buffer modes & control memory shadow),
;;;; and UNIVAC 490/494/1219 Executive/Worker memory boundary protection *(unverified)*.

(in-package :isa.u1219)

;;; ---- Executive / Worker Fault Helper ---------------------------------------

(defun u1219-sys-fault (cpu cause addr)
  "Record protection/privilege fault CAUSE at ADDR and assert +int-prot+.
Executive mode transition happens in u1219-int-take so a faulting Worker instruction
never continues executing with Executive privilege."
  (declare (type u1219 cpu) (type (unsigned-byte 8) cause) (type (unsigned-byte 32) addr))
  (setf (u1219-fault-cause cpu) cause
        (u1219-fault-addr cpu) (wrap 16 addr)
        (u1219-worker-pc cpu) (u1219-pc cpu)
        (u1219-saved-mode cpu) (u1219-exec-mode cpu)
        (u1219-intp cpu) (logior (u1219-intp cpu) +int-prot+)
        ;; Clear interrupt lockout on synchronous Worker fault so Executive catches it immediately
        (u1219-des cpu) (logand (u1219-des cpu) (lognot +des-il+)))
  nil)

(defun u1219-priv-check (cpu)
  "Verify Executive privilege when sys-mode != 0. Returns 0 if allowed, 1 if trapped from Worker mode."
  (declare (type u1219 cpu))
  (if (and (/= (u1219-sys-mode cpu) 0) (/= (u1219-exec-mode cpu) 0))
      (progn
        (u1219-sys-fault cpu +fault-priv+ (u1219-pc cpu))
        1)
      0))

;;; ---- Memory Protection, Base Relocation & NDRO Bootstrap -------------------

(defun u1219-ndro-addr-p (a)
  "Non-zero when 16-bit address A is inside NDRO bootstrap ROM (00500..00537, [PX3943] 1.1d)."
  (declare (type (unsigned-byte 32) a))
  (if (and (>= a #o500) (<= a #o537)) 1 0))

(defun u1219-prot-xlate (cpu a write-p)
  "Check memory protection & NDRO for 16-bit logical address A (WRITE-P: 0=read/fetch, 1=write).
Returns physical 16-bit address, or #xFFFFFFFF on fault."
  (declare (type u1219 cpu) (type (unsigned-byte 32) a) (type (unsigned-byte 8) write-p))
  (let ((addr (wrap 16 a)))
    (declare (type (unsigned-byte 32) addr))
    ;; Worker mode memory protection (when prot-en=1 and exec-mode=1)
    (when (and (/= (u1219-exec-mode cpu) 0) (/= (u1219-prot-en cpu) 0))
      ;; Control memory (00011..00177 and 00200..00377) is reserved for Executive
      ;; Index registers B1..B7 & B0 (00001..00010) remain accessible to Worker.
      (when (and (/= write-p 0)
                 (or (and (>= addr #o11) (<= addr #o177))
                     (and (>= addr #o200) (<= addr #o377))))
        (u1219-sys-fault cpu +fault-prot+ addr)
        (return-from u1219-prot-xlate #xFFFFFFFF))
      ;; If not an index register (00001..00010), enforce [prot-lo .. prot-hi] and apply relocation
      (unless (and (>= addr #o1) (<= addr #o10))
        (when (or (< addr (u1219-prot-lo cpu)) (> addr (u1219-prot-hi cpu)))
          (u1219-sys-fault cpu +fault-prot+ addr)
          (return-from u1219-prot-xlate #xFFFFFFFF))
        (setq addr (wrap 16 (+ addr (u1219-reloc-base cpu))))))
    ;; NDRO bootstrap ROM write protection (00500..00537)
    (when (and (/= write-p 0) (/= (u1219-ndro-prot cpu) 0) (/= (u1219-ndro-addr-p addr) 0))
      (u1219-sys-fault cpu +fault-ndro+ addr)
      (return-from u1219-prot-xlate #xFFFFFFFF))
    addr))

(defun u1219-sys-read (cpu a)
  "System-mode protected read of 18-bit word at logical address A."
  (declare (type u1219 cpu) (type (unsigned-byte 32) a))
  (when (/= (logand (u1219-intp cpu) +int-prot+) 0)
    (return-from u1219-sys-read 0))
  (let ((pa (u1219-prot-xlate cpu a 0)))
    (declare (type (unsigned-byte 32) pa))
    (if (= pa #xFFFFFFFF)
        0
        (u1219-word cpu pa))))

(defun u1219-sys-write (cpu a v)
  "System-mode protected write of 18-bit word V to logical address A."
  (declare (type u1219 cpu) (type (unsigned-byte 32) a v))
  (when (/= (logand (u1219-intp cpu) +int-prot+) 0)
    (return-from u1219-sys-write nil))
  (let ((pa (u1219-prot-xlate cpu a 1)))
    (declare (type (unsigned-byte 32) pa))
    (when (/= pa #xFFFFFFFF)
      (u1219-set-word cpu pa v)))
  nil)

;;; ---- Executive Configuration & Worker Dispatch -----------------------------

(defun u1219-set-prot (cpu en lo hi reloc ndro)
  "Configure Worker memory protection: EN (0/1), bounds [LO..HI], relocation base RELOC, NDRO write-protect (0/1)."
  (declare (type u1219 cpu) (type (unsigned-byte 32) en lo hi reloc ndro))
  (setf (u1219-prot-en cpu) (wrap 1 en)
        (u1219-prot-lo cpu) (wrap 16 lo)
        (u1219-prot-hi cpu) (wrap 16 hi)
        (u1219-reloc-base cpu) (wrap 16 reloc)
        (u1219-ndro-prot cpu) (wrap 1 ndro))
  nil)

(defun u1219-enter-worker (cpu pc)
  "Transfer control from Executive into Worker mode at PC with interrupts enabled (IL=0)."
  (declare (type u1219 cpu) (type (unsigned-byte 32) pc))
  (setf (u1219-exec-mode cpu) 1
        (u1219-ret-worker cpu) 0
        (u1219-des cpu) (logand (u1219-des cpu) (lognot +des-il+))
        (u1219-pc cpu) (wrap 16 pc)
        (u1219-npc cpu) (wrap 16 pc))
  nil)

(defun u1219-arm-worker-return (cpu)
  "Arm next IJPEI instruction to transition from Executive back to Worker mode."
  (declare (type u1219 cpu))
  (setf (u1219-ret-worker cpu) 1)
  nil)

;;; ---- Extended 1218 / 1219B / 490 Channel Modes (Dual-36, ESI, ESA, 1218-EF) ----

(defun u1219-set-chan-mode (cpu k mode)
  "Set extended channel mode flags MODE (+chm-single+, +chm-dual36+, +chm-esi+, +chm-esa+, +chm-1218ef+) on channel K."
  (declare (type u1219 cpu) (type (unsigned-byte 32) k) (type (unsigned-byte 8) mode))
  (when (< k 16)
    (setf (aref (u1219-ch-mode cpu) k) mode))
  nil)

(defun u1219-chan-reset (cpu k)
  "Reset channel K: deactivate input/output/EF buffers and clear pending channel interrupts."
  (declare (type u1219 cpu) (type (unsigned-byte 32) k))
  (when (< k 16)
    (let ((b (ash (the (unsigned-byte 32) 1) k)))
      (declare (type (unsigned-byte 32) b))
      (setf (u1219-inam cpu) (logand (u1219-inam cpu) (lognot b))
            (u1219-outam cpu) (logand (u1219-outam cpu) (lognot b))
            (u1219-efam cpu) (logand (u1219-efam cpu) (lognot b))
            (u1219-eip cpu) (logand (u1219-eip cpu) (lognot b))
            (u1219-omp cpu) (logand (u1219-omp cpu) (lognot b))
            (u1219-imp cpu) (logand (u1219-imp cpu) (lognot b))
            (u1219-ofull cpu) (logand (u1219-ofull cpu) (lognot b))
            (u1219-oefm cpu) (logand (u1219-oefm cpu) (lognot b)))))
  nil)

(defun u1219-chan-status (cpu k)
  "Return bitmask of channel K status: bit0=IN active, bit1=OUT active, bit2=EF active, bit3=EI pend, bit4=OM pend, bit5=IM pend."
  (declare (type u1219 cpu) (type (unsigned-byte 32) k))
  (if (>= k 16)
      0
      (let ((b (ash (the (unsigned-byte 32) 1) k)))
        (declare (type (unsigned-byte 32) b))
        (logior (if (/= (logand (u1219-inam cpu) b) 0) 1 0)
                (if (/= (logand (u1219-outam cpu) b) 0) 2 0)
                (if (/= (logand (u1219-efam cpu) b) 0) 4 0)
                (if (/= (logand (u1219-eip cpu) b) 0) 8 0)
                (if (/= (logand (u1219-omp cpu) b) 0) 16 0)
                (if (/= (logand (u1219-imp cpu) b) 0) 32 0)))))

(defun u1219-esi-transfer (cpu k idx kind word)
  "Externally Specified Index (ESI, [PX3943] 1.6d.3): channel K device supplies buffer control table index IDX.
KIND 2 = input WORD into buffer at (IDX+1), else output word from buffer. Returns output word or 0."
  (declare (type u1219 cpu) (type (unsigned-byte 32) k idx word) (type (unsigned-byte 8) kind))
  (when (or (>= k 16) (= (logand (aref (u1219-ch-mode cpu) k) +chm-esi+) 0))
    (return-from u1219-esi-transfer #xFFFFFFFF))
  (let* ((cw (wrap 16 idx))
         (tac (u1219-word cpu cw))
         (cur (u1219-word cpu (wrap 16 (+ cw 1))))
         (a (wrap 16 cur))
         (last (= a (wrap 16 tac)))
         (next (wrap 16 (if (= (bit-at cur 17) 1) (- (+ a #x10000) 1) (+ a 1))))
         (r 0))
    (declare (type (unsigned-byte 32) cw tac cur a next r))
    (u1219-set-word cpu (wrap 16 (+ cw 1)) (logior (logand cur #o600000) next))
    (if (= kind 2)
        (u1219-set-word cpu a (wrap 18 word))
        (setq r (u1219-word cpu a)))
    (when (and last (= (bit-at cur 16) 1))
      (let ((b (ash (the (unsigned-byte 32) 1) k)))
        (declare (type (unsigned-byte 32) b))
        (if (= kind 2)
            (setf (u1219-imp cpu) (logior (u1219-imp cpu) b))
            (setf (u1219-omp cpu) (logior (u1219-omp cpu) b)))))
    r))

(defun u1219-esa-transfer (cpu k addr kind word)
  "Externally Specified Address (ESA, [PX3943] 1.6d.4): device supplies 16-bit memory ADDR directly.
KIND 2 = write WORD to ADDR, else read from ADDR."
  (declare (type u1219 cpu) (type (unsigned-byte 32) k addr word) (type (unsigned-byte 8) kind))
  (when (or (>= k 16) (= (logand (aref (u1219-ch-mode cpu) k) +chm-esa+) 0))
    (return-from u1219-esa-transfer #xFFFFFFFF))
  (if (= kind 2)
      (progn (u1219-set-word cpu (wrap 16 addr) (wrap 18 word)) 0)
      (u1219-word cpu (wrap 16 addr))))

(defun u1219-reset-sys (cpu pc &optional (autorec 1))
  "Reset UNIVAC 1218/1219/490 into Executive system mode at PC with NDRO protection enabled."
  (declare (type u1219 cpu) (type (unsigned-byte 32) pc) (type (unsigned-byte 8) autorec))
  (setf (u1219-sys-mode cpu) 1
        (u1219-exec-mode cpu) 0
        (u1219-saved-mode cpu) 0
        (u1219-ret-worker cpu) 0
        (u1219-ndro-prot cpu) 1
        (u1219-prot-en cpu) 0
        (u1219-prot-lo cpu) 0
        (u1219-prot-hi cpu) #o177777
        (u1219-reloc-base cpu) 0
        (u1219-fault-cause cpu) +fault-none+
        (u1219-fault-addr cpu) 0
        (u1219-worker-pc cpu) 0
        (u1219-autorec cpu) (wrap 1 autorec)
        (u1219-pc cpu) (wrap 16 pc)
        (u1219-npc cpu) (wrap 16 pc)
        (u1219-des cpu) +des-il+
        (u1219-stop cpu) +stop-run+
        (u1219-stopped cpu) 0
        (u1219-exc cpu) +exc-none+
        (u1219-wait cpu) 0
        (u1219-intp cpu) 0
        (u1219-eip cpu) 0
        (u1219-omp cpu) 0
        (u1219-imp cpu) 0)
  (dotimes (k 16)
    (setf (aref (u1219-ch-mode cpu) k) +chm-single+
          (aref (u1219-ch-ef-tac cpu) k) 0
          (aref (u1219-ch-ef-cur cpu) k) 0))
  nil)
