;;;; main.lisp - the PS3 as a program: boot an image, run it, show its frames.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PS3's part of the emulator binary (docs/run.md); the command line's
;;;; shared options, the run loop, the control mode and save states are the
;;;; run interface's (src/run/machine.lisp). Here: its options, boot (a disc
;;;; image, SELF or ELF with the loader), runs of the process's threads with
;;;; the scheduler, the recompiler on unless --interp, which stop at the
;;;; process's exit, a fault or a deadlock, its status, trace and summary.
;;;; The platform's own events (the RSX, vblanks, audio, handlers:
;;;; lv2/plat.lisp) run between slices on the virtual clock.
;;;;
;;;; Time. Paced (the default), the virtual clock never runs ahead of real
;;;; time (src/run/pace.lisp): each sched-run stops at the pace limit, and
;;;; the run loop sleeps until real time catches up, so vblanks come at 60 Hz
;;;; real and an idle game sleeps. --deterministic runs on the virtual
;;;; clock alone, as fast as the host goes: the same instructions, the
;;;; same frames, every time (the tests' mode). The PPU's time base
;;;; (mftb) is the host's either way.
;;;;
;;;; HLE functions without a body, unknown imports and syscalls are
;;;; logged when called and the run goes on with the HLE's default result;
;;;; the summary counts them. The summary's lines start with "run:" and
;;;; are what the tests check.

(defpackage :sys.ps3.main
  (:use :cl :core :lib :isa.ppc :sys.ps3.lv2 :sys.ps3.loader :run))

(in-package :sys.ps3.main)

;;; ---- options ---------------------------------------------------------------------------------

(declaim (type u64 *opt-interp* *opt-quantum* *opt-profile*))
(defparameter *opt-interp* 0)
(defparameter *opt-profile* 0)
(defparameter *opt-quantum* 0)         ; 0: the scheduler's default

(define-machine-options "IMAGE: a disc image (.iso), or a SELF or ELF executable"
  (:setting "--dump-programs" "RSX_DUMP" "DIR" "write each RSX vertex/fragment program to DIR")
  (:flag "--interp" *opt-interp* "interpret every instruction (no recompiler)")
  (:number "--quantum" *opt-quantum* "N" "instructions a thread runs before the next one")
  (:setting "--dkey" "DISC_KEY" "KEY" "the disc key: 32 hex digits, or a .dkey file")
  (:setting "--keys" "KEYS_DIR" "DIR" "where <image name>.dkey is looked for")
  (:setting "--app-home" "APP_HOME" "DIR" "the guest's /app_home (default FS-ROOT/app_home)")
  (:setting "--tty" "TTY_OUT" "FILE" "append the guest's TTY to FILE instead of stdout")
  (:flag "--profile" *opt-profile* "at the end: HLE calls and where threads spend their slices"))

;;; ---- the run --------------------------------------------------------------------------------
;;;
;;; Save states (docs/run.md): the machine is the HLE's globals (the
;;; scheduler, threads, kernel objects, the RSX), the boot thread's PPU and
;;; the run's counters, with guest memory and the platform's share (pad 0,
;;; open host files). The loader's globals are not in it (the same image
;;; boots to the same ones, and they hold keys), nor the presenter's and
;;; the recompiler's (host objects; the recompiler starts empty).

(defconstant run-chunk 2000000)        ; instructions per sched-run call at most

(declaim (type ppu *cpu*))
(defvar *cpu* (make-ppu))

(declaim (type u64 *run-total* *run-todo* *run-unknown*))
(defparameter *run-total* 0)           ; instructions run
(defparameter *run-todo* 0)            ; calls of HLE functions and syscalls without a body
(defparameter *run-unknown* 0)         ; calls of unknown imports and syscalls

(define-state :packages (:sys.ps3.lv2) :variables (*cpu* *run-total* *run-todo* *run-unknown*))

(defun apply-options ()
  "the options that set the HLE's globals (again after a state is loaded)"
  (setq *fmt-verbose* (min *opt-log* 2)
        *sched-log* (if (>= *opt-log* 3) 1 0)
        *sched-profile* (if (= *opt-profile* 1) 1 0)
        rec:*rec-enabled* (if (= *opt-interp* 1) 0 1))
  (unless (= *opt-quantum* 0)
    (setq *sched-quantum* *opt-quantum*)))

(defun flips ()
  "the flips the RSX has done"
  (isa.rsx:rsx-flips *gcm-rsx*))

(defun run-budget ()
  "the instructions the next sched-run may run"
  (if (= *opt-insns* 0)
      run-chunk
      (min run-chunk (- *opt-insns* *run-total*))))

(defun say-stop (what)
  "the run ended for a reason other than a limit or the exit"
  (declare (type u8 what))
  (cond ((= what sched-stop-exception)
         (let ((c (sched-current-cpu)))
           (say 0 "run: exception " (dec (ppu-exc c)) " at pc " (hex (ppu-pc c) 8)
                " insn " (hex *sched-insn* 8) " lr " (hex (ppu-lr c) 8))))
        ((= what sched-stop-deadlock) (say 0 "run: deadlock: every thread waits"))
        (t (say 0 "run: stopped (" (dec what) ")"))))

;;; ---- the run interface's hooks (src/run/machine.lisp) ----------------------------------------

(defun machine-size () (+ 1280 (* 65536 720)))
(defun machine-frames () (flips))
(defun machine-clock () (clock-now))
(defun machine-insns () *run-total*)
(defun machine-peek (address) (declare (type u32 address)) (mem-read 32 address))

(defun machine-boot ()
  (apply-options)
  (ldr-boot-arg *cpu* *opt-image*))

(defun machine-loaded ()
  "a state was loaded: the recompiler starts empty, the options again"
  (rec:rec-reset)
  (apply-options)
  nil)

(defun machine-run (until)
  "the threads up to virtual time UNTIL or a chunk of instructions"
  (declare (type u64 until))
  (setq *sched-until* until)
  (setq *run-total* (+ *run-total* (sched-run *cpu* (run-budget))))
  (let ((stop *sched-stop*))
    (cond ((= stop sched-stop-max-steps) +run-go+)
          ((or (= stop sched-stop-hle-todo) (= stop sched-stop-syscall-todo))
           (setq *run-todo* (+ *run-todo* 1))
           +run-go+)
          ((or (= stop sched-stop-hle-unknown) (= stop sched-stop-syscall-unknown))
           (setq *run-unknown* (+ *run-unknown* 1))
           +run-go+)
          ((= stop sched-stop-exit) +run-exit+)
          (t (say-stop stop) +run-fault+))))

(defun machine-trace (frames)
  "the control mode's trace N: a line per draw up to frame FRAMES (src/sys/ps3/present.lisp)"
  (declare (type u64 frames))
  (setq rsxvk::*trace-until* (wrap 32 frames))
  0)

(defun machine-status ()
  "the control mode's status line: the frame, instructions, threads, the current thread's pc"
  (let ((c (sched-current-cpu)))
    (say 0 "ok frame " (udec (flips)) " insns " (udec *run-total*) " threads " (udec *thr-created*)
         " pc " (hex (ppu-pc c) 8) " draws " (udec (present:pr-draws present:*present*))
         " skipped " (udec (present:pr-skipped present:*present*))
         " (programs " (udec (aref (present:pr-skip-why present:*present*) 0))
         " target " (udec (aref (present:pr-skip-why present:*present*) 1))
         " indices " (udec (aref (present:pr-skip-why present:*present*) 2))
         " vertices " (udec (aref (present:pr-skip-why present:*present*) 3))
         " pipeline " (udec (aref (present:pr-skip-why present:*present*) 4)) ")"
         " modules " (udec (rsxvk:psh-made rsxvk:*present-shaders*))
         " failed " (udec (rsxvk:psh-failed rsxvk:*present-shaders*))
         " untranslated " (udec (rsxvk:psh-untranslated rsxvk:*present-shaders*))
         " textures " (udec (rsxvk:tc-uploads rsxvk:*texcache*))
         " full " (udec (rsxvk:tc-full rsxvk:*texcache*)))))

(defun machine-summary (real-us)
  "the run's summary lines"
  (declare (type u64 real-us))
  (let ((virtual (clock-now)) (n (flips)))
    (say 0 "run: instructions " (udec *run-total*) ", threads " (udec *thr-created*)
         ", flips " (udec n) ", draws " (udec (present:pr-draws present:*present*))
         ", clears " (udec (present:pr-clears present:*present*)))
    (say 0 "run: todo calls " (udec *run-todo*) ", unknown calls " (udec *run-unknown*))
    (host-write-string "run: virtual ")
    (say-hundredths (ratio100 virtual 1000000))
    (host-write-string " s, real ")
    (say-hundredths (ratio100 real-us 1000000))
    (host-write-string " s; fps emulated ")
    (say-hundredths (ratio100 (* n 1000000) virtual))
    (host-write-string ", real ")
    (say-hundredths (ratio100 (* n 1000000) real-us))
    (host-write-string "; ")
    (host-write-udec (if (= real-us 0) 0 (floor *run-total* real-us)))
    (host-write-string " M instructions/s")
    (host-newline)
    (say 1 "run: blocks " (udec rec:*rec-blocks*) ", entered " (udec rec:*rec-entered*)
         ", native " (udec rec:*rec-native*) ", interpreted " (udec rec:*rec-fallback*)
         ", code cache full " (udec rec:*rec-resets*))
    (say 1 "run: instructions in blocks " (udec rec:*rec-ran*) ", native " (udec rec:*rec-ran-native*))
    (when (= *opt-profile* 1)
      (hle-write-calls (max 1 (floor *run-total* 1000000)))
      (sched-profile-report 50))))

(define-machine-entry)
