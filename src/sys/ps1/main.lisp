;;;; main.lisp - the PS1 as a program: boot a disc with the HLE BIOS, run it, show its frames.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The entry of the emulator binary of a PS1 build (XSPE_MACHINE=ps1,
;;;; docs/run.md, "The PS1"). It reads the command line (src/run/cli.lisp),
;;;; opens the disc image (a .cue with its .bin tracks, a .bin, an .iso; or
;;;; a PS-X EXE with --exe), boots it with the HLE BIOS (src/sys/ps1/bios),
;;;; opens the presenter (a window, or offscreen with --headless) and runs
;;;; the machine a frame (a vblank) at a time until a limit (--frames,
;;;; --insns), the program's end or the window's close.
;;;;
;;;; Time is the machine's cycle count (src/sys/ps1/sched.lisp): a run is
;;;; the same for the same image and input. The command line's shared
;;;; options, the run loop, the control mode and save states are the run
;;;; interface's (src/run/machine.lisp); this file is the PS1's part: its
;;;; options, boot, a frame's run, its status and summary lines (which start
;;;; with "run:").

(defpackage :sys.ps1.main
  (:use :cl :core :lib :isa.mips :isa.psxgpu :sys.ps1 :sys.ps1.bios :run))

(in-package :sys.ps1.main)

(declaim (type u64 *opt-exe* *opt-hash* *opt-cpi* *opt-every* *opt-cards* *opt-vram* *opt-raster*
               *opt-raster-check*)
         (type u32 *opt-bios*))
(defparameter *opt-exe* 0)
(defparameter *opt-hash* 0)
(defparameter *opt-cpi* 2)
(defparameter *opt-every* 1)
(defparameter *opt-bios* arg-none)
(defparameter *opt-cards* 0)
(defparameter *opt-vram* 0)
(defparameter *opt-raster* 0)
(defparameter *opt-raster-check* 0)

(define-machine-options "IMAGE: a disc image (.cue with its .bin tracks, .bin, .iso), or a PS-X EXE with --exe"
  (:flag "--exe" *opt-exe* "IMAGE is a PS-X EXE, side-loaded")
  (:path "--bios" *opt-bios* "FILE" "a BIOS image (512 KiB) instead of the HLE BIOS")
  (:flag "--cards" *opt-cards* "memory cards in both slots: FS-ROOT/ps1/card1.mcd, card2.mcd (default: no cards)")
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the displayed picture every N frames (default 0: never)")
  (:number "--present-every" *opt-every* "N" "show one frame in N (with --dump-frames: write one in N; default 1)" :range (1 nil))
  (:flag "--show-vram" *opt-vram* "show all of VRAM instead of the display area")
  (:number "--raster" *opt-raster* "N" "1: the GPU's primitives drawn on Vulkan too (exact), VRAM shown from there (default 0: in software only)" :range (0 1))
  (:number "--raster-check" *opt-raster-check* "N" "with --raster 1: every N frames, Vulkan's VRAM against the reference's (default 0: never)")
  (:number "--cpi" *opt-cpi* "N" "CPU cycles an instruction takes, 1 to 64 (default 2)" :range (1 64))
  (:env "PS1_GPU_RECORD" "FILE" "write every GPU port word to FILE as a Lisp form (w PORT WORD), for a replay"))

;; the machine's state, for save states: the R3000A and the HLE BIOS, the
;; devices and the GPU (VRAM in it), RAM in guest memory
(define-state :packages (:sys.ps1 :sys.ps1.bios))

(defun apply-options ()
  "the options that set the machine's globals (again after a state is loaded)"
  (setq *fmt-verbose* (min *opt-log* 3) *bios-log* (min *opt-log* 3)
        *hash-every* *opt-hash* *cpi* *opt-cpi* *present-every* *opt-every*)
  (setq sys.ps1::*io-trace* (if (>= *opt-log* 4) 1 0) sys.ps1::*show-vram* (if (= *opt-vram* 1) 1 0)
        *gp0-trace* (if (>= *opt-log* 5) 1 0) sys.ps1::*raster-check* *opt-raster-check*))

(defun virtual-usec ()
  "the machine's time in microseconds"
  (floor (* *now* 10000) 338688))

;;; ---- the run interface's hooks (src/run/machine.lisp) ----------------------------------------

(defun machine-size () (+ 640 (* 65536 480)))
(defun machine-frames () *frames*)
(defun machine-clock () (virtual-usec))
(defun machine-insns () *insns*)
(defun machine-peek (address) (declare (type u32 address)) (ram-read32 (logand address #x1FFFFC)))

(defun machine-options-check ()
  "the options that would be given for nothing -> 0, or -1 after saying which"
  (cond ((and (= *opt-exe* 1) (/= *opt-bios* arg-none))
         (option-error
           (host-write-string "--exe side-loads IMAGE with the HLE BIOS, and --bios puts a BIOS image in the ROM: give one"))
         -1)
        ((and (= *opt-raster* 1) (= *opt-no-gpu* 1))
         (option-error
           (host-write-string "--raster 1 draws the GPU's primitives on the presenter, and --no-gpu opens none"))
         -1)
        ((and (/= *opt-raster-check* 0) (= *opt-raster* 0))
         (option-error
           (host-write-string "--raster-check compares the VRAM --raster 1 draws, and --raster is 0: nothing would be compared"))
         -1)
        (t 0)))

(defun machine-boot ()
  (apply-options)
  (ps1-reset)
  (let ((r (cond ((= *opt-exe* 1) (bios-boot-exe *opt-image*))
                 (t (let ((d (disc-open *opt-image*)))
                      (unless (= d 0) (say 0 "run: cannot open the disc image (" (dec d) ")"))
                      (cond ((/= d 0) d)
                            ((/= *opt-bios* arg-none)
                             ;; a real BIOS boots the disc itself, from the reset vector
                             (let ((b (ps1-load-rom *opt-bios*)))
                               (unless (= b 0) (say 0 "run: cannot read the BIOS image (" (dec b) ")"))
                               (ps1-reset)
                               b))
                            (t (ps1-reset) (bios-boot))))))))
    (when (and (= r 0) (= *opt-cards* 1))
      (card-open 0)
      (card-open 1))
    r))

(defun machine-open ()
  "the presenter is open: with --raster 1 the GPU's primitives are drawn on it too"
  (when (= *opt-raster* 1)
    (let ((v (sys.ps1::ps1-raster-open)))
      (unless (= v 0)
        (say 0 "run: no Vulkan rasterizer (" (dec v) "): VRAM is drawn in software only"))))
  0)

(defun machine-run (until)
  "a frame (a vblank), or to the instruction limit"
  (declare (type u64 until) (ignore until))
  (setq *frame-limit* (+ *frames* 1) *insn-limit* *opt-insns* *ps1-stop* 0)
  (ps1-run)
  (if (= *ps1-stop* 2) +run-exit+ +run-go+))

(defun machine-loaded ()
  "a state was loaded: the options again; the presenter's VRAM from the machine's"
  (apply-options)
  (when (= sys.ps1::*vk-raster* 1)
    (sys.ps1::raster-upload 0 0 1024 512))
  nil)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*) " pc " (hex (mips-pc *cpu*) 8)
       " draws " (udec (gpu-draws *gpu*)) " bios calls " (udec *bios-calls*)))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*) ", draws " (udec (gpu-draws *gpu*))
         ", pixels " (udec (gpu-pixels *gpu*)) ", flips " (udec (gpu-flips *gpu*)))
    (say 0 "run: bios calls " (udec *bios-calls*) ", unknown calls " (udec *bios-unknown*)
         ", pc " (hex (mips-pc *cpu*) 8))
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
    (say 2 "run: regs " (hex (wrap 32 (aref (mips-gpr *cpu*) 2)) 8) " " (hex (wrap 32 (aref (mips-gpr *cpu*) 4)) 8)
         " ra " (hex (wrap 32 (aref (mips-gpr *cpu*) 31)) 8) " sr " (hex (aref (mips-cop0 *cpu*) 12) 8)
         " istat " (hex *i-stat* 4) " imask " (hex *i-mask* 4))))

(define-machine-entry)
