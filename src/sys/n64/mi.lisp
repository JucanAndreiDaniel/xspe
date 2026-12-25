;;;; mi.lisp - the MIPS interface: the RCP's interrupt lines, their mask, MI_MODE, the version.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [AETHER64] src/interfaces/mi.c ([N64BREW] "MIPS Interface"). At
;;;; 0430_0000h, mirrored through its 1 MiB window every 16 bytes:
;;;;
;;;;   00h MI_MODE       init length (6:0), init mode (7), ebus test (8),
;;;;                     RDRAM register mode (9); written as clear/set bits,
;;;;                     and bit 11 acknowledges the DP interrupt
;;;;   04h MI_VERSION    02020102h (RSP, RDP, RAC, IO revisions)
;;;;   08h MI_INTERRUPT  the pending lines (read only)
;;;;   0Ch MI_MASK       the enabled lines; written as pairs, bit 2n clears
;;;;                     and bit 2n+1 sets line n
;;;;
;;;; Each RCP block raises its own line (SP, SI, AI, VI, PI, DP) and clears
;;;; it through its own registers, except the DP's, cleared through MI_MODE.
;;;; The MI's lines that are both pending and enabled drive the CPU's
;;;; interrupt line 2 (Cause.IP2) through vr4300-set-ip (src/isa/mips, the
;;;; contract in src/sys/n64/README.md).
;;;;
;;;; LLE only: simultaneous set+clear bit pairs on MI_MODE and MI_MASK
;;;; preserve the previous state ([N64BREW] "MIPS Interface",
;;;; [N64SYSTEMTEST]); the ebus test mode's reads and writes are the bus's
;;;; (bus.lisp).

(in-package :sys.n64)

(defconstant +mi-sp+ 0)
(defconstant +mi-si+ 1)
(defconstant +mi-ai+ 2)
(defconstant +mi-vi+ 3)
(defconstant +mi-pi+ 4)
(defconstant +mi-dp+ 5)

(defconstant +mi-version+ #x02020102)

;; at 0430_0000h
(defdevice mi :size 16)
;; LLE: simultaneous clear+set bits on MI_MODE and MI_MASK preserve the previous state
;; ([N64BREW] "MIPS Interface", [N64SYSTEMTEST]; no game writes both bits of a pair at once)
(build-case
  (:hle
   (defdevreg mi mode #x00                     ; written: bits that clear, bits that set
     :fields ((init-length 0 7) (init-mode 7 1 :clear-set 7) (ebus-test 8 1 :clear-set 9) (rdram-registers 9 1 :clear-set 12)
              (acknowledge-dp 11 1 :act ((mi-clear +mi-dp+))))))
  (t
   (defdevreg mi mode #x00
     :fields ((init-length 0 7) (init-mode 7 1 :clear-set 7 :keep) (ebus-test 8 1 :clear-set 9 :keep)
              (rdram-registers 9 1 :clear-set 12 :keep)
              (acknowledge-dp 11 1 :act ((mi-clear +mi-dp+)))))))
(defdevreg mi version #x04 :access :ro :read +mi-version+)
(defdevreg mi intr #x08 :access :ro)        ; the pending lines
;; LLE: simultaneous clear+set bits on MI_MASK preserve the previous state (see MI_MODE above)
(build-case
  (:hle
   (defdevreg mi mask #x0C :fields ((lines 0 6 :clear-set 0)) :write ((mi-update))))    ; the enabled ones
  (t
   (defdevreg mi mask #x0C :fields ((lines 0 6 :clear-set 0 :keep)) :write ((mi-update)))))
(define-device-access mi)

(defmacro mi-pending (line) `(ldb (byte 1 ,line) (devreg mi intr)))

(defun mi-update ()
  "the CPU's interrupt line 2 from the pending and enabled lines"
  (vr4300-set-ip *cpu* 2 (if (/= (logand *mi-intr* *mi-mask*) 0) 1 0))
  nil)

;; the CPU's thread alone writes the lines and the CPU's Cause: from the RSP's a change waits (MI-CHANGE, rspunit.lisp)
(defun mi-line (line op)
  "LINE raised (OP 1) or cleared (2)"
  (declare (type u8 line op))
  (setq *mi-intr* (if (= op 1) (logior *mi-intr* (ash 1 line)) (logand *mi-intr* (lognot (ash 1 line)) #x3F)))
  (mi-update))

(defun mi-raise (line) (declare (type u8 line)) (mi-change line 1))
(defun mi-clear (line) (declare (type u8 line)) (mi-change line 2))
