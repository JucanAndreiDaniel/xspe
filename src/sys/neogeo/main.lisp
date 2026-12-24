;;;; main.lisp - the Neo Geo (MVS / AES) as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.neogeo.main
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.ay8910 :dev.audio.ym2610 :sys.neogeo :run))

(in-package :sys.neogeo.main)

(declaim (type u64 *opt-hash* *opt-aes*)
         (type u32 *opt-bios* *opt-srom* *opt-crom* *opt-mrom*))
(defparameter *opt-hash* 0)
(defparameter *opt-aes* 0)
(defparameter *opt-bios* arg-none)
(defparameter *opt-srom* arg-none)
(defparameter *opt-crom* arg-none)
(defparameter *opt-mrom* arg-none)

(define-machine-options "IMAGE: a Neo Geo P-ROM binary (.bin, .p1) or single-file .neo container"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)")
  (:flag "--aes" *opt-aes* "emulate home AES mode instead of arcade MVS (default: MVS)")
  (:path "--bios" *opt-bios* "FILE" "optional 128 KiB System BIOS ROM")
  (:path "--srom" *opt-srom* "FILE" "optional Fix layer S-ROM")
  (:path "--crom" *opt-crom* "FILE" "optional Sprite C-ROM")
  (:path "--mrom" *opt-mrom* "FILE" "optional Z80 M1 sound ROM"))

(define-state :packages (:dev.audio.ay8910 :dev.audio.ym2610 :sys.neogeo) :variables (*state-version*))
(define-state-version 3)          ; 0: without the sound chip, 1: without its envelopes' count, 2: without its ADPCM-B's buffer

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*
        *aes-mode* (wrap 8 *opt-aes*))
  nil)

(defun virtual-usec () (neogeo-clock-usec))
(defun machine-size () (neogeo-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  "big-endian 32-bit peek at ADDRESS in 68000 space (P-ROM, Work RAM, Palette RAM, BIOS, Backup RAM)"
  (declare (type u32 address))
  (logior (ash (ng-peek16 (logand address #xFFFFFE)) 16)
          (ng-peek16 (logand (+ address 2) #xFFFFFE))))

(defun machine-boot ()
  (apply-options)
  (let ((r (cart-load *opt-image*)))
    (when (and (= r 0) (/= *opt-bios* arg-none)) (setq r (bios-load *opt-bios*)))
    (when (and (= r 0) (/= *opt-srom* arg-none)) (setq r (srom-load *opt-srom*)))
    (when (and (= r 0) (/= *opt-crom* arg-none)) (setq r (crom-load *opt-crom*)))
    (when (and (= r 0) (/= *opt-mrom* arg-none)) (setq r (mrom-load *opt-mrom*)))
    (when (= r 0) (neogeo-power-on))
    r))

(defun machine-open ()
  (present:present-video-mode 320 224 4 3)
  0)

(define-machine-frame neogeo-run *ng-stop* *frame-limit* *insn-limit*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*) " z80 " (udec *z80-insns*)
       " line " (udec *vline*) " pc " (hex (m68k-pc *cpu*) 6))
  nil)

(defmacro neogeo-rec-summary ()
  (when (and (find-package :rec) (find-symbol "REC-SUMMARY" :rec))
    `(when (= *opt-interp* 0) (,(find-symbol "REC-SUMMARY" :rec)))))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", Z80 instructions " (udec *z80-insns*)
         ", frames " (udec *frames*) ", pc " (hex (m68k-pc *cpu*) 6)
         ", unmapped accesses " (udec *unmapped*) ", watchdog kicks " (udec *watchdog-kicks*))
    (say-run-times virtual real-us *frames* *insns*)
    (neogeo-rec-summary))
  nil)

(define-machine-entry)
