;;;; main.lisp - the PS3 as a program: boot an image, run it, show its frames.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The entry of the emulator binary (docs/run.md). It reads the command
;;;; line (src/run/cli.lisp), boots a disc image, SELF or ELF with the
;;;; loader, opens the presenter (a window, or offscreen with --headless)
;;;; and runs the process's threads with the scheduler, the recompiler on
;;;; unless --interp, until a limit (--frames, --insns), the process's
;;;; exit, a fault, a deadlock or the window's close. The platform's own
;;;; events (the RSX, vblanks, audio, handlers: lv2/plat.lisp) run between
;;;; slices on the virtual clock.
;;;;
;;;; Time. Paced (the default), the virtual clock never runs ahead of real
;;;; time (src/run/pace.lisp): each sched-run stops at the pace limit, and
;;;; the loop sleeps until real time catches up, so vblanks come at 60 Hz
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

(declaim (type u32 *opt-image* *opt-width* *opt-height*)
         (type u64 *opt-frames* *opt-insns* *opt-log* *opt-headless* *opt-interp* *opt-deterministic*
               *opt-help* *opt-quantum* *opt-no-gpu* *opt-profile* *opt-peek* *opt-control*))
(defparameter *opt-image* arg-none)
(defparameter *opt-headless* 0)
(defparameter *opt-no-gpu* 0)
(defparameter *opt-frames* 0)          ; 0: no limit
(defparameter *opt-insns* 0)           ; 0: no limit
(defparameter *opt-interp* 0)
(defparameter *opt-deterministic* 0)
(defparameter *opt-log* 1)
(defparameter *opt-help* 0)
(defparameter *opt-profile* 0)
(defparameter *opt-peek* 0)           ; 0: none
(defparameter *opt-control* 0)
(defparameter *opt-quantum* 0)         ; 0: the scheduler's default
(defparameter *opt-width* 1280)
(defparameter *opt-height* 720)

(define-options parse-args usage
  (:arg *opt-image* "IMAGE" "a disc image (.iso), or a SELF or ELF executable")
  (:flag "--headless" *opt-headless* "render offscreen, no window")
  (:flag "--no-gpu" *opt-no-gpu* "no presenter: the RSX runs, nothing is drawn")
  (:number "--frames" *opt-frames* "N" "stop after N flips")
  (:number "--insns" *opt-insns* "N" "stop after N guest instructions")
  (:setting "--dump-frames" "PRESENT_DUMP" "DIR" "write each flip as DIR/frame-NNNNN.ppm (headless)")
  (:setting "--dump-programs" "RSX_DUMP" "DIR" "write each RSX vertex/fragment program to DIR")
  (:flag "--interp" *opt-interp* "interpret every instruction (no recompiler)")
  (:flag "--deterministic" *opt-deterministic* "virtual clock only: as fast as possible, reproducible")
  (:number "--log" *opt-log* "N" "0 quiet, 1 boot and summary, 2 imports, 3 threads")
  (:number "--quantum" *opt-quantum* "N" "instructions a thread runs before the next one")
  (:setting "--dkey" "DISC_KEY" "KEY" "the disc key: 32 hex digits, or a .dkey file")
  (:setting "--keys" "KEYS_DIR" "DIR" "where <image name>.dkey is looked for")
  (:setting "--fs-root" "FS_ROOT" "DIR" "the guest's /dev_hdd0, /dev_usb000 ... (default ./kit-fs)")
  (:setting "--app-home" "APP_HOME" "DIR" "the guest's /app_home (default FS-ROOT/app_home)")
  (:setting "--tty" "TTY_OUT" "FILE" "append the guest's TTY to FILE instead of stdout")
  (:flag "--profile" *opt-profile* "at the end: HLE calls and where threads spend their slices")
  (:setting "--pad-script" "PAD_SCRIPT" "FILE" "pad 0 from FILE: lines \"FRAME press|release BUTTON\", \"FRAME stick L|R X Y\"")
  (:flag "--control" *opt-control* "commands on stdin: run N, press/release B, stick L|R X Y, shot, status, save F, load F, trace N, quit")
  (:setting "--control-log" "CONTROL_LOG" "FILE" "log the pad commands with their frames: a pad script")
  (:setting "--load-state" "LOAD_STATE" "FILE" "start from a save state (written by the control mode's save)")
  (:number "--peek" *opt-peek* "ADDR" "at the end: 64 guest words from ADDR (for a disassembler)")
  (:flag "--help" *opt-help* "this text"))

;;; ---- the run --------------------------------------------------------------------------------
;;;
;;; --control: the binary waits for commands on its input between runs (the
;;; platform reads and parses them, host-control-read): run N frames, pad
;;; commands (logged with their frame: the log replays as a --pad-script),
;;; shot (the shown frame to kit-shot.ppm), status, save and load a state,
;;; quit. Each command's answer is one line starting with "ok" or "error".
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

(declaim (type u64 *run-total* *run-todo* *run-unknown*) (type s32 *run-status*))
(defparameter *run-total* 0)           ; instructions run
(defparameter *run-todo* 0)            ; calls of HLE functions and syscalls without a body
(defparameter *run-unknown* 0)         ; calls of unknown imports and syscalls
(defparameter *run-status* 0)          ; what the binary exits with

(define-state :packages (:sys.ps3.lv2) :variables (*cpu* *run-total* *run-todo* *run-unknown*))

(defun apply-options ()
  "the options that set the HLE's globals (again after a state is loaded)"
  (setq *fmt-verbose* (min *opt-log* 2)
        *sched-log* (if (>= *opt-log* 3) 1 0)
        *sched-profile* (if (= *opt-profile* 1) 1 0)
        rec:*rec-enabled* (if (= *opt-interp* 1) 0 1))
  (unless (= *opt-quantum* 0)
    (setq *sched-quantum* *opt-quantum*)))

(defun load-state ()
  "load the state file (host-state-load) -> 0 loaded, 1 none, negative an error"
  (let ((r (host-state-load)))
    (when (= r 0)
      (rec:rec-reset)
      (apply-options))
    r))

(defun flips ()
  "the flips the RSX has done"
  (isa.rsx:rsx-flips *gcm-rsx*))

(defun limit-reached-p ()
  (or (and (/= *opt-frames* 0) (>= (flips) *opt-frames*))
      (and (/= *opt-insns* 0) (>= *run-total* *opt-insns*))
      (= (present:present-poll) 1)))

(defun run-budget ()
  "the instructions the next sched-run may run"
  (if (= *opt-insns* 0)
      run-chunk
      (min run-chunk (- *opt-insns* *run-total*))))

(defun say-stop (what)
  "the run ended for a reason other than a limit"
  (declare (type u8 what))
  (cond ((= what sched-stop-exit) (say 1 "run: the process exited"))
        ((= what sched-stop-exception)
         (let ((c (sched-current-cpu)))
           (say 0 "run: exception " (dec (ppu-exc c)) " at pc " (hex (ppu-pc c) 8)
                " insn " (hex *sched-insn* 8) " lr " (hex (ppu-lr c) 8))))
        ((= what sched-stop-deadlock) (say 0 "run: deadlock: every thread waits"))
        (t (say 0 "run: stopped (" (dec what) ")"))))

(defun run-loop ()
  "run until a limit or the end -> the scheduler's last stop code"
  (pace-reset (clock-now))
  (loop
    (when (limit-reached-p) (return sched-stop-max-steps))
    (host-pad-script-step (flips))
    (if (= *opt-deterministic* 1)
        (setq *sched-until* #xFFFFFFFFFFFFFFFF)
        (progn
          (pace-wait (clock-now))
          (setq *sched-until* (pace-limit))))
    (setq *run-total* (+ *run-total* (sched-run *cpu* (run-budget))))
    (let ((stop *sched-stop*))
      (cond ((= stop sched-stop-max-steps))
            ((or (= stop sched-stop-hle-todo) (= stop sched-stop-syscall-todo))
             (setq *run-todo* (+ *run-todo* 1)))
            ((or (= stop sched-stop-hle-unknown) (= stop sched-stop-syscall-unknown))
             (setq *run-unknown* (+ *run-unknown* 1)))
            (t (return stop))))))

(defun control-status ()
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
         " modules " (udec (present:psh-made present:*present-shaders*))
         " failed " (udec (present:psh-failed present:*present-shaders*))
         " untranslated " (udec (present:psh-untranslated present:*present-shaders*))
         " textures " (udec (present:tc-uploads present:*texcache*))
         " full " (udec (present:tc-full present:*texcache*)))))

(defun control-loop ()
  "commands from the platform until quit or the end of the run -> the scheduler's last stop code"
  (loop
    (let ((code (host-control-read (flips))))
      (case code
        (0 (return sched-stop-max-steps))
        (1 (setq *opt-frames* (+ (flips) (host-control-arg)))
           (let ((stop (run-loop)))
             (unless (= stop sched-stop-max-steps)
               (say-stop stop)
               (return stop)))
           (say 0 "ok frame " (udec (flips))))
        (2 (say 0 "ok"))
        (3 (present:host-vkp-dump "kit-shot.ppm")
           (say 0 "ok shot kit-shot.ppm frame " (udec (flips))))
        (4 (control-status))
        (6 (let ((r (host-state-save)))
             (if (= r 0)
                 (say 0 "ok saved frame " (udec (flips)))
                 (say 0 "error: the state was not saved (" (dec r) ")"))))
        (8 (setq present::*trace-until* (+ (flips) (host-control-arg)))
           (say 0 "ok trace to frame " (udec present::*trace-until*)))
        (7 (let ((r (load-state)))
             (if (= r 0)
                 (say 0 "ok loaded frame " (udec (flips)))
                 (say 0 "error: the state was not loaded (" (dec r) ")"))))
        (otherwise (say 0 "error: not a command"))))))

(defun ratio100 (n d)
  "N / D with two decimals, as hundredths"
  (declare (type u64 n d))
  (if (= d 0) 0 (floor (* n 100) d)))

(defun say-hundredths (x)
  (declare (type u64 x))
  (host-write-udec (floor x 100))
  (host-write-string ".")
  (host-write-udec (floor (mod x 100) 10))
  (host-write-udec (mod x 10)))

(defun summary (real-us)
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
         ", native " (udec rec:*rec-native*) ", interpreted " (udec rec:*rec-fallback*))
    (say 1 "run: instructions in blocks " (udec rec:*rec-ran*) ", native " (udec rec:*rec-ran-native*))))

(define-entry main "main" ()
  (when (or (/= (parse-args) 0) (= *opt-help* 1) (= *opt-image* arg-none))
    (host-write-string "usage: kit [options] IMAGE")
    (host-newline)
    (usage)
    (host-exit-status (if (= *opt-help* 1) 0 2))
    (return-from main nil))
  (apply-options)
  (let ((r (ldr-boot-arg *cpu* *opt-image*)))
    (unless (= r 0)
      (say 0 "run: the image did not boot (" (dec r) ")")
      (host-exit-status 1)
      (return-from main nil)))
  (let ((r (if (= *opt-no-gpu* 1) 0 (present:present-open *opt-width* *opt-height* (if (= *opt-headless* 1) 2 0)))))
    (unless (= r 0)
      (say 0 "run: no presenter (" (dec r) "): frames are not shown")))
  (let ((r (load-state)))
    (cond ((= r 0) (say 1 "run: state loaded at frame " (udec (flips))))
          ((< r 0)
           (say 0 "run: the state was not loaded (" (dec r) ")")
           (present:present-close)
           (host-exit-status 1)
           (return-from main nil))))
  (let* ((t0 (host-real-usec))
         (stop (if (= *opt-control* 1) (control-loop) (run-loop)))
         (real (wrap 64 (- (host-real-usec) t0))))
    (unless (= stop sched-stop-max-steps)
      (say-stop stop))
    (setq *run-status* (if (or (= stop sched-stop-max-steps) (= stop sched-stop-exit)) 0 3))
    (summary real)
    (when (= *opt-profile* 1)
      (hle-write-calls (max 1 (floor *run-total* 1000000)))
      (sched-profile-report 50))
    (unless (= *opt-peek* 0)
      (dotimes (i 64)
        (let ((a (wrap 32 (+ *opt-peek* (* 4 i)))))
          (say 0 "peek " (hex a 8) " " (hex (mem-read 32 a) 8))))))
  (present:present-close)
  (host-exit-status *run-status*)
  nil)
