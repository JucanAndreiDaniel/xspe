;;;; main.lisp - the N64 as a program: load a cartridge, boot it, run it, show its frames.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The entry of the emulator binary of an N64 build (XSPE_MACHINE=n64,
;;;; docs/run.md, "The N64"). It reads the command line (src/run/cli.lisp),
;;;; loads the ROM image (.z64, .v64 or .n64, told apart by their bytes,
;;;; cart.lisp), boots it (HLE: the cartridge's IPL3 from DMEM, boot.lisp;
;;;; in an lle build with --pif, the user's PIF ROM from the reset vector),
;;;; opens the presenter (a window, or offscreen with --headless) and runs
;;;; the machine a field (a vertical blank) at a time until a limit
;;;; (--frames, --insns) or the window's close.
;;;;
;;;; Time is the machine's PClock count (sched.lisp): a run is the same for
;;;; the same cartridge and input. The shared options, the run loop, the
;;;; control mode and save states are the run interface's
;;;; (src/run/machine.lisp); this file is the N64's part: its options, boot,
;;;; a frame's run, its status and summary lines (which start with "run:").
;;;;
;;;; LLE only: --pif.

(defpackage :sys.n64.main
  (:use :cl :core :lib :isa.mips :sys.n64 :run))

(in-package :sys.n64.main)

(declaim (type u64 *opt-vi-shot* *opt-trace* *opt-trace-at* *opt-hash* *opt-cpi* *opt-every* *opt-rdram* *opt-cic* *opt-tv* *opt-saves* *opt-quiet-audio*))
(defparameter *opt-vi-shot* 0)
(defparameter *opt-trace* 0)
(defparameter *opt-trace-at* 0)
(defparameter *opt-hash* 0)
(defparameter *opt-cpi* 1)
(defparameter *opt-every* 1)
(defparameter *opt-rdram* 8)
(defparameter *opt-cic* 0)
(defparameter *opt-tv* 0)
(defparameter *opt-saves* 0)
(defparameter *opt-quiet-audio* 0)
(declaim (type u32 *opt-rdp-software*))
(defparameter *opt-rdp-software* 0)

;; the options of both modes, and those the mode adds
(defmacro n64-options (&rest more)
  `(define-machine-options "a cartridge's ROM image (.z64, .v64 or .n64, in any byte order)"
     (:number "--frame-hash" *opt-hash* "N" "print a hash of the VI's picture every N frames (default 0: never)")
     (:number "--present-every" *opt-every* "N" "show one frame in N (with --dump-frames: write one in N; default 1)" :range (1 nil))
     (:number "--cpi" *opt-cpi* "N" "PClocks an instruction takes, 1 to 64 (default 1)" :range (1 64))
     (:number "--rdram" *opt-rdram* "MIB" "RDRAM: 8 (the Expansion Pak, the default) or 4" :one-of (4 8))
     (:number "--cic" *opt-cic* "N" "the CIC: 1 6101, 2 6102, 3 6103, 4 6105, 5 6106, 6 7102, 7 8303 (default: from IPL3)" :range (1 7))
     (:number "--tv" *opt-tv* "N" "the TV standard: 1 PAL, 2 NTSC, 3 MPAL (default: from the country)" :range (1 3))
     (:flag "--saves" *opt-saves* "the saves in files: FS-ROOT/n64/<CRC1>.sra, .eep, .mpk (default: kept in memory for the run)")
     (:flag "--no-audio" *opt-quiet-audio* "no audio out (default: the AI's samples played)")
     (:flag "--vi-shot" *opt-vi-shot* "at the end: the VI's picture to FS-ROOT/n64/vi-shot.ppm (no presenter needed)")
     (:number "--trace" *opt-trace* "N" "print the CPU's next N instructions (pc, word, Status, Cause; default 0: none)")
     (:number "--trace-at" *opt-trace-at* "N" "start --trace at the Nth instruction (default 0: the first)")
     (:env "N64_RDP_RECORD" "FILE" "write the RDP's lists to FILE as Lisp forms, for a replay")
     (:env "N64_RDP_FRAMES" "A-B" "with KIT_N64_RDP_RECORD: the frames recorded (default 0-0)")
     ,@more))

;; LLE: the PIF ROM (--pif: a user's image, run from the reset vector)
(build-case
  (:voodoo (n64-options (:flag "--rdp-software" *opt-rdp-software*
                               "the RDP draws with its own rasteriser, not through the Voodoo2")))
  (:hle (n64-options))
  (t (declaim (type u32 *opt-pif*))
     (defparameter *opt-pif* arg-none)
     (n64-options (:path "--pif" *opt-pif* "FILE" "a PIF ROM image (1984 bytes), run instead of the HLE boot"))))

;; the machine's state, for save states: the processors, the devices,
;; RDRAM, the SP's memories, the cartridge and the saves in guest memory
(define-state :packages (:sys.n64))

(defun apply-options ()
  "the options that set the machine's globals (again after a state is loaded)"
  (setq *fmt-verbose* (min *opt-log* 3) *hash-every* *opt-hash* *cpi* *opt-cpi*
        *present-every* *opt-every* *audio-on* (if (= *opt-quiet-audio* 1) 0 1)
        *trace-left* *opt-trace* *trace-at* *opt-trace-at*))

(defun virtual-usec ()
  "the machine's time in microseconds (93.75 PClocks each)"
  (floor (* *now* 4) 375))

;;; ---- the run interface's hooks (src/run/machine.lisp) ----------------------------------------

(defun machine-size () (+ 640 (* 65536 480)))
(defun machine-frames () *frames*)
(defun machine-clock () (virtual-usec))
(defun machine-insns () *insns*)
(defun machine-peek (address) (declare (type u32 address)) (bus-read32 (logand address #x1FFFFFFC)))

;; the Voodoo2 pair (the voodoo switch, src/isel/rdpvd.lisp): its package is in the build only
;; with the switch, so its functions and counts are found by name
(defmacro n64-pair (name &rest args)
  (let ((f (and (find-package :isa.voodoo) (find-symbol name :isa.voodoo))))
    (and f `(,f ,@args))))

(defmacro n64-pair-summary ()
  "the pair's totals and its counts by reason (*RV-REASONS*: the largest value where the text
   has one)"
  (let ((reasons (and (find-package :isa.voodoo) (find-symbol "*RV-REASONS*" :isa.voodoo))))
    (when reasons
      (flet ((v (name) (find-symbol name :isa.voodoo)))
        `(when (= *opt-rdp-software* 0)
           (say 1 "rdpvd: Voodoo writes " (udec ,(v "*RV-WRITES*")) ", LFB pixels up " (udec ,(v "*RV-LFB-UP*"))
                " down " (udec ,(v "*RV-LFB-DOWN*")) ", texels " (udec ,(v "*RV-TEXELS*")))
           ,@(loop for (nil kind text) in (symbol-value reasons) for i from 0
                   collect (let ((at (search "~D" text)))
                             `(unless (= (aref ,(v "*RV-COUNT*") ,i) 0)
                                (say 1 "rdpvd: " ,(string-downcase (symbol-name kind)) " "
                                     ,@(if at
                                           `(,(subseq text 0 at) (udec (aref ,(v "*RV-COUNT-MAX*") ,i)) ,(subseq text (+ at 2)))
                                           (list text))
                                     ": " (udec (aref ,(v "*RV-COUNT*") ,i)))))))))))

(defun machine-boot ()
  (apply-options)
  (setq *rdram-size* (if (= *opt-rdram* 4) #x400000 #x800000))
  (n64-power-on)
  (let ((r (cart-load *opt-image*)))
    (when (= r 0)
      (cart-say)
      (cart-resolve *opt-cic* *opt-tv*)
      (n64-reset)
      ;; the RDP's drawing to the Voodoo2: the card, or the reference without one
      (when (= *opt-rdp-software* 0)
        (n64-pair "VD-DISPLAY-OPEN")
        (n64-pair "RV-INSTALL" *rdp*))
      (build-case
        (:hle (n64-hle-boot *opt-cic*))
        (t (if (= *opt-pif* arg-none)
               (n64-hle-boot *opt-cic*)
               (let ((p (n64-load-pif *opt-pif*)))
                 (if (= p 0)
                     (say 1 "boot: the PIF ROM from the reset vector")
                     (progn (say 0 "run: cannot read the PIF ROM image (" (dec p) ")") (setq r p)))))))
      (when (= *opt-saves* 1) (n64-saves-open)))
    r))

(defun machine-open () 0)

(defun machine-run (until)
  "a field (a vertical blank), or to the instruction limit"
  (declare (type u64 until) (ignore until))
  (setq *frame-limit* (+ *frames* 1) *insn-limit* *opt-insns* *n64-stop* 0)
  (n64-run)
  (if (= *n64-stop* 3)
      ;; the CPU's description refused a thing (src/isa/mips/vrdefs.lisp): its gap named
      (progn (host-write-string "run: the VR4300 refused at pc ")
             (host-write-hex (mips-pc *cpu*) 8)
             (host-write-string ": ")
             (vr4300-gap-name (mips-why *cpu*))
             (host-newline)
             +run-fault+)
      +run-go+))

(defun machine-loaded ()
  (apply-options)
  nil)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*) " pc " (hex (mips-pc *cpu*) 8)
       " rsp " (udec *rsp-insns*) " mi " (hex *mi-intr* 2) "/" (hex *mi-mask* 2)))

;; the recompiler's counts (src/rec/mipsi386.lisp, REC-SUMMARY), in a build that has it
(defmacro n64-rec-summary ()
  (let ((f (and (find-package :rec) (find-symbol "REC-SUMMARY" :rec))))
    (and f (fboundp f) `(,f))))

;; the graphics HLE's counts (src/sys/n64/gfx/task.lisp, GFX-SUMMARY), in a build that has it
(defmacro n64-gfx-summary ()
  (let ((f (and (find-package :sys.n64.gfx) (find-symbol "GFX-SUMMARY" :sys.n64.gfx))))
    (and f (fboundp f) `(,f))))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (when (= *opt-vi-shot* 1) (n64-vi-shot))
  (n64-show-close)
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", RSP instructions " (udec *rsp-insns*)
         ", frames " (udec *frames*) ", pc " (hex (mips-pc *cpu*) 8))
    (host-write-string "run: virtual ")
    (say-hundredths (ratio100 virtual 1000000))
    (host-write-string " s, real ")
    (say-hundredths (ratio100 real-us 1000000))
    (host-write-string " s; fps emulated ")
    (say-hundredths (ratio100 (* *frames* 1000000) virtual))
    (host-write-string ", real ")
    (say-hundredths (ratio100 (* *frames* 1000000) real-us))
    (host-write-string "; ")
    (host-write-udec (if (= real-us 0) 0 (floor *insns* real-us)))
    (host-write-string " M instructions/s")
    (host-newline)
    (n64-rec-summary)
    (n64-gfx-summary)
    (n64-pair-summary)
    (say 2 "run: mi " (hex *mi-intr* 2) "/" (hex *mi-mask* 2) " sr " (hex (aref (mips-cop0 *cpu*) 12) 8)
         " cause " (hex (aref (mips-cop0 *cpu*) 13) 8))))

(define-machine-entry)
