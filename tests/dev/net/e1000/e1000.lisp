;;;; e1000.lisp - tests of E1000 93C46 EECD bit-banging and DTYP=1 DCMD TSE (bit 2) vs VLE (bit 6).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.net.e1000)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun eecd-clock (e di)
  ;; CS=bit 1 (#x02), SK=bit 0 (#x01), DI=bit 2 (#x04), DO=bit 3 (#x08)
  (let ((base (logior #x02 (if (/= di 0) #x04 0))))
    (e1000-write e #x10 base #xFFFFFFFF)
    (e1000-write e #x10 (logior base #x01) #xFFFFFFFF)
    (ldb (byte 1 3) (e1000-read e #x10))))

(defun eecd-read-word (e addr)
  (e1000-write e #x10 0 #xFFFFFFFF) ; CS=0
  (eecd-clock e 1)                  ; start bit
  (eecd-clock e 1) (eecd-clock e 0) ; READ opcode 10b
  (dotimes (i 6)
    (eecd-clock e (ldb (byte 1 (- 5 i)) addr)))
  (let ((word 0))
    (dotimes (i 16)
      (setq word (logior (ash word 1) (eecd-clock e 0))))
    (e1000-write e #x10 0 #xFFFFFFFF)
    word))

(defun eerd-read-word (e addr)
  (e1000-write e #x14 (logior (ash addr 8) 1) #xFFFFFFFF)
  (ldb (byte 16 16) (e1000-read e #x14)))

(defun run-e1000-tests ()
  (host-wmem-reserve 36)
  (let ((e (make-e1000)))
    (e1000-set-mac e #x52 #x54 #x00 #xAA #xBB #xCC)
    (e1000-reset e)
    ;; ---- 1. EECD bit-banged 93C46 matches EERD exactly (not shifted left by 1) ----
    (dolist (addr '(0 1 2 #x0A #x0D #x0E #x3F))
      (check (format nil "E1000 EECD word ~2,'0Xh matches EERD" addr)
             (eecd-read-word e addr) (eerd-read-word e addr)))
    ;; ---- 2. TCP/IP Data Descriptor: VLE (bit 6) does NOT trigger TSO refusal; TSE (bit 2) DOES ----
    ;; Set up TX ring at 0x2000 (8 descriptors = 128 bytes; TDLEN is 128-byte aligned), payload at 0x3000 (64 bytes)
    (dotimes (i 64) (dev-dma-write8 (+ #x3000 i) (logand i #xFF)))
    (e1000-write e #x3800 #x2000 #xFFFFFFFF) ; TDBAL
    (e1000-write e #x3804 0 #xFFFFFFFF)      ; TDBAH
    (e1000-write e #x3808 128 #xFFFFFFFF)    ; TDLEN (8 descs)
    (e1000-write e #x3810 0 #xFFFFFFFF)      ; TDH
    (e1000-write e #x3818 0 #xFFFFFFFF)      ; TDT
    (e1000-write e #x0400 #x02 #xFFFFFFFF)   ; TCTL.EN
    ;; Desc 0: DEXT=1 (bit 29), DTYP=1 (bits 23:20 = 1), VLE=1 (DCMD bit 6 -> bit 30), RS=1 (bit 27), EOP=1 (bit 24)
    (dev-dma-write32 #x2000 #x3000)
    (dev-dma-write32 #x2004 0)
    (dev-dma-write32 #x2008 (logior 64 (ash 1 20) (ash #x69 24))) ; DCMD = EOP|RS|DEXT|VLE (no TSE)
    (dev-dma-write32 #x200C 0)
    (e1000-write e #x3818 1 #xFFFFFFFF)
    (check "E1000 DTYP=1 with VLE (bit 6) has no TSO refusal" (logbitp 0 (dev-refused e)) nil)
    (check "E1000 DTYP=1 with VLE sent 1 frame" (e1000-tx-frames e) 1)
    ;; Desc 1: DEXT=1, DTYP=1, TSE=1 (DCMD bit 2 -> bit 26), RS=1, EOP=1
    (dev-dma-write32 #x2010 #x3000)
    (dev-dma-write32 #x2014 0)
    (dev-dma-write32 #x2018 (logior 64 (ash 1 20) (ash #x2D 24))) ; DCMD = EOP|TSE|RS|DEXT
    (dev-dma-write32 #x201C 0)
    (e1000-write e #x3818 2 #xFFFFFFFF)
    (check "E1000 DTYP=1 with TSE (bit 2) sets TSO refusal" (logbitp 0 (dev-refused e)) t)))

(run-e1000-tests)
