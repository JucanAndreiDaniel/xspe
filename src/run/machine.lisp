;;;; machine.lisp - one machine interface: the shared command line, run loop, control mode, save states and summary.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An emulator binary is this file's entry around one machine. The
;;;; machine's main.lisp (its XSPE_MACHINE_MAIN) declares its own options
;;;; with DEFINE-MACHINE-OPTIONS (the shared ones below come first) and
;;;; defines again the hooks this file calls; nothing here knows which
;;;; machine it runs:
;;;;
;;;;   (machine-boot)            boot *OPT-IMAGE* -> 0, or an error (said)
;;;;   (machine-open)            after the presenter opened (its GPU's share) -> 0
;;;;   (machine-frames)          frames shown so far (flips, vblanks)
;;;;   (machine-clock)           the virtual clock, microseconds
;;;;   (machine-insns)           guest instructions run
;;;;   (machine-run until)       run on, at most to the next frame, the
;;;;                             instruction limit and virtual time UNTIL ->
;;;;                             +RUN-GO+, +RUN-EXIT+ (the program ended) or
;;;;                             +RUN-FAULT+ (said why)
;;;;   (machine-status)          the control mode's "ok frame ..." line
;;;;   (machine-trace frames)    the control mode's trace N -> 0, or -1 when the machine has none
;;;;   (machine-before-load)     a state is about to load
;;;;   (machine-state-check r)   host-state-load gave R -> R, or -4 when the machine refuses the globals the
;;;;                             file put in place (they replaced the running machine's), after saying why
;;;;   (machine-loaded)          a state was loaded: settings again, host caches reset
;;;;   (machine-summary real-us) the "run:" lines
;;;;   (machine-peek address)    a guest word, for --peek
;;;;   (machine-stall-dump)      the watchdog fired: every guest thread's
;;;;                             state, for a run that goes on with no new
;;;;                             frame -> T when said now, NIL when the
;;;;                             machine says it in its run's next turn
;;;;                             (where its threads are at work), with the
;;;;                             watchdog's last line
;;;;   (machine-options-check)   the options parsed: 0, or -1 after saying
;;;;                             (OPTION-ERROR) which the machine refuses
;;;;                             together or without another
;;;;   (machine-deterministic-p) T when this run's guest threads are on the
;;;;                             deterministic scheduler (or the machine has
;;;;                             none on host threads): states are saved and
;;;;                             loaded only then (state-refused-p)
;;;;
;;;; Time: paced (the default) the virtual clock never runs ahead of real
;;;; time (pace.lisp); --deterministic runs on the virtual clock alone, the
;;;; same run every time. Pads: a pad script applies its lines due at each
;;;; frame (host-pad-script-step); the control mode reads commands between
;;;; runs (host-control-read). Save states: the machine's DEFINE-STATE
;;;; globals with guest memory (host-state-save, -load; docs/run.md).
;;;; Frames: the presenter shows them (src/present), --dump-frames writes
;;;; them, the machine hashes its own (its options).

(in-package :run)

(defconstant +run-go+ 0)
(defconstant +run-exit+ 1)
(defconstant +run-fault+ 2)
(defconstant +run-stopped+ 3)   ; a signal asked the binary to stop (host-stop-requested)

;;; ---- the shared options ----------------------------------------------------------------------

(declaim (type u32 *opt-image*)
         (type u64 *opt-headless* *opt-no-gpu* *opt-frames* *opt-insns* *opt-deterministic* *opt-log*
               *opt-control* *opt-peek* *opt-width* *opt-height* *opt-help* *opt-shot* *opt-watchdog*))
(defparameter *opt-image* arg-none)
(defparameter *opt-headless* 0)
(defparameter *opt-no-gpu* 0)
(defparameter *opt-frames* 0)          ; 0: no limit
(defparameter *opt-insns* 0)           ; 0: no limit
(defparameter *opt-deterministic* 0)
(defparameter *opt-log* 1)
(defparameter *opt-control* 0)
(defparameter *opt-peek* 0)            ; 0: none
(defparameter *opt-width* 0)           ; 0: the machine's (machine-size)
(defparameter *opt-height* 0)
(defparameter *opt-help* 0)
(defparameter *opt-watchdog* 60)       ; seconds of running with no new frame; 0: no watchdog
(defparameter *opt-shot* 0)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *shared-options*
    '((:flag "--headless" *opt-headless* "render offscreen, no window (default: a window when a display is there)")
      (:flag "--no-gpu" *opt-no-gpu* "no presenter: the GPU draws in the machine, nothing is shown")
      (:number "--frames" *opt-frames* "N" "stop after N frames (default 0: no limit)")
      (:number "--insns" *opt-insns* "N" "stop after N guest instructions (default 0: no limit)")
      (:setting "--dump-frames" "PRESENT_DUMP" "DIR" "headless: write each frame shown as DIR/frame-NNNNN.ppm (default: none written)")
      (:flag "--deterministic" *opt-deterministic* "time deterministic: the virtual clock alone, as fast as the host goes, the same run every time (default: time paced)")
      (:number "--log" *opt-log* "N" "0 quiet, 1 boot and summary (default), more: the machine's")
      (:setting "--pad-script" "PAD_SCRIPT" "FILE" "pad 0 from FILE (docs/run.md, \"Scripted input\"; default: the keyboard and the first gamepad)")
      (:flag "--control" *opt-control* "commands on stdin: run N, press/release B, stick L|R X Y, shot, status, save F, load F, trace N, quit")
      (:setting "--control-log" "CONTROL_LOG" "FILE" "with --control: log the pad commands with their frames, a pad script (default: no log)")
      (:setting "--load-state" "LOAD_STATE" "FILE" "start from a save state (written by the control mode's save)")
      (:setting "--fs-root" "FS_ROOT" "DIR" "the platform's file system root (default ./kit-fs)")
      (:number "--width" *opt-width* "N" "the presenter's width (default 0: the machine's)")
      (:number "--height" *opt-height* "N" "the presenter's height (default 0: the machine's)")
      (:number "--peek" *opt-peek* "ADDR" "at the end: 64 guest words from ADDR (for a disassembler)")
      (:number "--watchdog" *opt-watchdog* "S" "after S seconds of running with no new frame, every guest thread's state, once (default 60; 0: never)")
      (:flag "--shot" *opt-shot* "headless: at the end, the shown frame to kit-shot.ppm")
      (:flag "--help" *opt-help* "this text"))
    "the options every machine's binary takes")
  ;; the platform's settings that no option sets (the resolutes read them)
  (defparameter *shared-settings*
    '((:env "VK_DEVICE" "N" "the Vulkan physical device by index (default: the build's XSPE_VK_GPU in a device build, else the first discrete GPU)")
      (:env "VK_OFF" "KEYS" "Vulkan extensions and commands turned off, a comma list, as the driver table turns them off (default: none)")
      (:env "VK_UPLOAD_CHUNK" "MB" "the upload buffer in allocations of at most MB megabytes (default: the driver's limit)")
      (:env "SHADE_DEBUG" "N" "the presenter's shader debug view, the machine's (default 0: none)")
      (:env "AUDIO_OUT" "FILE" "write the audio as raw 48 kHz stereo s16le to FILE instead of playing it")
      (:env "AUDIO" "none" "none: no audio (default: played through SDL)")
      (:env "INPUT" "none" "none: no SDL input, pad 0 connected with nothing pressed (default: the keyboard and the first gamepad)"))
    "the settings every machine's binary reads"))

;; (define-machine-options "what IMAGE is" option...): the command line, the
;; image, the shared options then the machine's (cli.lisp's forms; its :env
;; forms are its settings with no option): PARSE-ARGS and USAGE
(defmacro define-machine-options (image &rest options)
  (let ((own (remove :env options :key #'first))
        (settings (remove :env options :key #'first :test-not #'eq)))
    `(define-options parse-args usage
       (:arg *opt-image* "IMAGE" ,image)
       (:group "options of every machine:")
       ,@*shared-options*
       ,@(when own `((:group "options of this machine:") ,@own))
       (:group "settings with no option (environment variables; an option's is named in [ ]):")
       ,@*shared-settings* ,@settings)))

;;; ---- what the binary is, and how a run goes -----------------------------------------------------
;;; Three things, said in the same words by --help, by a run's first line and by docs/run.md:
;;;   mode    hle, mle or lle: the build's (XSPE_MODE; docs/design.md, "HLE, MLE and LLE")
;;;   time    paced (the default: the virtual clock never ahead of real time) or deterministic
;;;           (--deterministic: the virtual clock alone)
;;;   guest threads   on host threads, or on the deterministic scheduler (machine-deterministic-p)

(defmacro build-words ()
  "\"machine M, mode MODE\" of this build, at build time (a binary with no build model: a test's)"
  (format nil "machine ~(~A~), mode ~(~A~)" (build-value :machine :none) (build-value :mode :none)))

(defmacro build-title-words ()
  "\"MACHINE-CPU-MODE\" of this build for a window's title, as \"ps3-cell-hle\": the machine, its main CPU's model
   where its machine.cmake names one (XSPE_MACHINE_CPU), and the mode, at build time"
  (format nil "~(~A~)~@[-~(~A~)~]-~(~A~)" (build-value :machine :none) (build-value :cpu nil) (build-value :mode :none)))

(defmacro build-host-words ()
  "the host this build is for, at build time: its system and its C compiler with their versions, \"FreeBSD 15.0 clang
   22.1.8\""
  (format nil "~A" (build-value :host "an unknown host")))

(defmacro build-cost-words ()
  "the cost models the build selected (XSPE_COST_GPU, XSPE_COST_CPU), at build time, as \", gpu ga104, cpu znver4\":
   one the build loads none of is left out, and both leave \"\""
  (format nil "~@[, gpu ~(~A~)~]~@[, cpu ~(~A~)~]" *cost-gpu* *cost-cpu*))

(defmacro build-modes-words ()
  "the modes the build's machine has, at build time: \"hle, mle, lle\""
  (format nil "~{~(~A~)~^, ~}" (or (build-value :modes nil) (list (build-value :mode :none)))))

(defun say-build ()
  "--help's lines after the usage line: the build's machine and mode, and what a run's first line says"
  (host-write-string "this build: ")
  (host-write-string (build-words))
  (host-write-string " (the build's, -DXSPE_MODE; the machine's modes: ")
  (host-write-string (build-modes-words))
  (host-write-string ")")
  (host-newline)
  (host-write-string "a run's first line says them, its time and its scheduler: run: ")
  (host-write-string (build-words))
  (host-write-string "; time paced; guest threads on ")
  (host-write-string (if (build-has :threads-host) "host threads" "the deterministic scheduler"))
  (host-newline)
  (host-write-string "  mode: hle hooks a game's known functions, mle answers the system's kernel and services, lle runs the system's own firmware on modelled hardware")
  (host-newline)
  (host-write-string "  time: paced (the default) keeps the virtual clock from running ahead of real time; deterministic (--deterministic) runs on the virtual clock alone")
  (host-newline)
  (host-write-string (if (build-has :threads-host)
                         "  guest threads: on host threads (the default), or on the deterministic scheduler (--deterministic)"
                         "  guest threads: on the deterministic scheduler (this build carries no host threads)"))
  (host-newline)
  nil)

(defun say-run-mode ()
  "a run's first line: the build's machine and mode, this run's time and scheduler"
  (host-write-string "run: ")
  (host-write-string (build-words))
  (host-write-string (if (= *opt-deterministic* 1) "; time deterministic" "; time paced"))
  (host-write-string (if (machine-deterministic-p)
                         "; guest threads on the deterministic scheduler"
                         "; guest threads on host threads"))
  (host-newline)
  nil)

;;; ---- the window's title ------------------------------------------------------------------------
;;; "ps3-cell-hle (50 FPS) - paced, host threads, 954cab1, FreeBSD 15.0 clang 22.1.8, <the Vulkan device>, gpu
;;; ga104, cpu znver4": the build's words (BUILD-TITLE-WORDS) and the frames shown in the last second of real time;
;;; then, after the hyphen, what a reader of a picture of the window wants to know of the run and the build, in
;;; this order: the run's time (paced or deterministic) and its guest threads' scheduler, as a run's first line
;;; has them (SAY-RUN-MODE); the checkout's commit; the host's system and C compiler with their versions; the
;;; Vulkan device's name; the GPU and CPU cost models the build selected. A title bar often shows 32 characters
;;; or so: the words and the frames come first and fit in 32 (cmake/switch.cmake refuses a build whose words do
;;; not), what is after the hyphen is as long as it needs. The window takes it a character at a time (present's
;;; host-vkp-title); the commit and the device's name are the platform's to add (host-vkp-title-fact).

(defmacro title-literal (&rest parts)
  "PARTS, strings known at build time (a macro's too), to the title being written"
  `(progn ,@(loop for part in parts
                  append (map 'list (lambda (c) `(present:host-vkp-title ,(char-code c)))
                              (if (stringp part) part (macroexpand part))))))

(defun title-number (v)
  "V in decimal to the title being written"
  (declare (type u32 v))
  (let ((d 1))
    (declare (type u32 d))
    (loop while (>= (floor v d) 10) do (setq d (* d 10)))
    (loop while (>= d 1) do
      (present:host-vkp-title (+ 48 (mod (floor v d) 10)))
      (setq d (floor d 10))))
  nil)

(defun run-title (fps)
  "the window's title with FPS frames a second"
  (declare (type u32 fps))
  (title-literal (build-title-words) " (")
  (title-number fps)
  (title-literal " FPS) - ")
  (if (= *opt-deterministic* 1) (title-literal "deterministic, ") (title-literal "paced, "))
  (if (machine-deterministic-p) (title-literal "deterministic scheduler, ") (title-literal "host threads, "))
  (present:host-vkp-title-fact 2)
  (title-literal ", " (build-host-words) ", ")
  (present:host-vkp-title-fact 1)
  (title-literal (build-cost-words))
  (present:host-vkp-title 0)
  nil)

(defun title-fps (frames us)
  "FRAMES shown in US microseconds of real time as frames a second, to the nearest"
  (declare (type u64 frames us))
  (if (= us 0) 0 (wrap 32 (floor (+ (* frames 1000000) (floor us 2)) us))))

(declaim (type u64 *title-at* *title-frames*))
(defparameter *title-at* 0)             ; when the title was last written, real microseconds
(defparameter *title-frames* 0)         ; the frames shown by then

(defun title-reset ()
  "the window is open: its title, no frame shown yet"
  (setq *title-at* (host-real-usec) *title-frames* (present:pr-frames present:*present*))
  (run-title 0)
  nil)

(defun title-step ()
  "once a second of real time: the frames shown in it into the window's title"
  (let* ((p present:*present*) (now (host-real-usec)) (us (wrap 64 (- now *title-at*))))
    (declare (type u64 now us))
    (when (and (= (present:pr-open p) 1) (>= us 1000000))
      (run-title (title-fps (wrap 64 (- (present:pr-frames p) *title-frames*)) us))
      (setq *title-at* now *title-frames* (present:pr-frames p))))
  nil)

;;; ---- the hooks ---------------------------------------------------------------------------------
;;; Defined again by the machine's main.lisp: no direct calls.

(declaim (notinline machine-boot machine-open machine-frames machine-clock machine-insns machine-run
                    machine-status machine-trace machine-loaded machine-summary machine-peek machine-size machine-stall-dump
                    machine-before-load machine-state-check machine-deterministic-p machine-options-check))

(defun machine-boot () -1)
(defun machine-open () 0)
(defun machine-frames () 0)
(defun machine-clock () 0)
(defun machine-insns () 0)
(defun machine-run (until) (declare (type u64 until) (ignorable until)) +run-exit+)
(defun machine-status () (host-write-string "ok") (host-newline) nil)
(defun machine-trace (frames) (declare (type u64 frames) (ignorable frames)) -1)
(defun machine-loaded () nil)
(defun machine-stall-dump ()
  (host-write-string "run: watchdog: this machine shows no thread state")
  (host-newline)
  t)
(defun machine-deterministic-p () t)
(defun machine-options-check () 0)
(defun machine-before-load () nil)
(defun machine-state-check (r) (declare (type (signed-byte 32) r)) r)
(defun machine-summary (real-us) (declare (type u64 real-us) (ignorable real-us)) nil)
(defun machine-peek (address) (declare (type u32 address) (ignorable address)) 0)
(defun machine-size () "the presenter's default width + 65536 * height" (+ 640 (* 65536 480)))

;;; ---- the run --------------------------------------------------------------------------------

(defun limit-reached-p ()
  (or (and (/= *opt-frames* 0) (>= (machine-frames) *opt-frames*))
      (and (/= *opt-insns* 0) (>= (machine-insns) *opt-insns*))
      (= (present:present-poll) 1)))

;;; ---- the watchdog --------------------------------------------------------------------------------
;;; A run that goes on with no new frame (its guest threads run, livelocked, and show nothing) says once, after
;;; --watchdog seconds of it, what every guest thread is doing (machine-stall-dump), and goes on; the summary
;;; says it fired. The seconds are those the guest ran (machine-run): the control mode's pauses and the
;;; pacer's sleeps do not count, and a guest that runs no instruction (stopped, or deadlocked) does not fire it.

(declaim (type u64 *wd-frames* *wd-insns* *wd-run-us* *wd-fired-frame* *wd-fired-insns*) (type u8 *wd-fired*))
(defparameter *wd-frames* 0 "the frames at the last new one")
(defparameter *wd-insns* 0 "the instructions run at the last new frame")
(defparameter *wd-run-us* 0 "microseconds of running since the last new frame")
(defparameter *wd-fired* 0 "1: the watchdog fired (once a run)")
(defparameter *wd-fired-frame* 0 "the frame it fired at")
(defparameter *wd-fired-insns* 0 "the instructions run with no new frame when it fired")

(defun watchdog-step (frames insns us)
  "a machine-run of US real microseconds ended at FRAMES and INSNS -> T when the watchdog fires now"
  (declare (type u64 frames insns us))
  (if (/= frames *wd-frames*)
      (progn (setq *wd-frames* frames *wd-insns* insns *wd-run-us* 0) nil)
      (progn
        (setq *wd-run-us* (wrap 64 (+ *wd-run-us* us)))
        (when (and (/= *opt-watchdog* 0) (= *wd-fired* 0) (> insns *wd-insns*)
                   (>= *wd-run-us* (wrap 64 (* *opt-watchdog* 1000000))))
          (setq *wd-fired* 1 *wd-fired-frame* frames *wd-fired-insns* (- insns *wd-insns*))
          t))))

(defun run-loop ()
  "run until a limit or the end -> the last stop code"
  (pace-reset (machine-clock))
  (loop
    (when (/= (host-stop-requested) 0) (return +run-stopped+))
    (when (limit-reached-p) (return +run-go+))
    (host-pad-script-step (machine-frames))
    (let ((until (if (= *opt-deterministic* 1)
                     #xFFFFFFFFFFFFFFFF
                     (progn (pace-wait (machine-clock)) (pace-limit)))))
      (let* ((t0 (host-real-usec)) (stop (machine-run until)))
        (declare (type u64 t0))
        (when (watchdog-step (machine-frames) (machine-insns) (wrap 64 (- (host-real-usec) t0)))
          (say 0 "run: watchdog: " (udec *opt-watchdog*) " s of running with no new frame, at frame "
               (udec *wd-fired-frame*) ", " (udec *wd-fired-insns*) " instructions run meanwhile; the guest's threads:")
          (when (machine-stall-dump)
            (say 0 "run: watchdog: the run goes on")))
        (title-step)
        (unless (= stop +run-go+)
          (return stop))))))

(defconstant +state-refused+ -4)   ; machine-state-check refused the globals loaded: the machine cannot go on

(defun load-state ()
  "load the state file (host-state-load) -> 0 loaded, 1 none, negative an error (+STATE-REFUSED+: the machine's
   own check, after the file replaced its globals)"
  (machine-before-load)
  (let ((r (machine-state-check (host-state-load))))
    (when (= r 0)
      (machine-loaded))
    r))

(defun state-refused-p (what)
  "T, after saying why, when WHAT (the control mode's save or load of a state; --load-state is refused with
   the options, run-main) cannot be done in this run: its guest threads are host threads, whose places in their code a state does not
   hold; on the deterministic scheduler a state holds the whole machine"
  (declare (type string what))
  (if (machine-deterministic-p)
      nil
      (progn
        (host-write-string what)
        (host-write-string " needs the deterministic scheduler, and this run's guest threads are host threads: ")
        (host-write-string "run it with --deterministic")
        (host-newline)
        t)))

(defun control-loop ()
  "commands from the platform until quit or the end of the run -> the last stop code"
  (loop
    (when (/= (host-stop-requested) 0) (return +run-stopped+))
    (let ((code (host-control-read (machine-frames))))
      (case code
        (0 (return +run-go+))
        (1 (setq *opt-frames* (+ (machine-frames) (host-control-arg)))
           (let ((stop (run-loop)))
             (unless (= stop +run-go+)
               (when (= stop +run-exit+) (say 0 "ok the program ended"))
               (return stop)))
           (say 0 "ok frame " (udec (machine-frames))))
        (2 (say 0 "ok"))
        (3 (when (shot-or-say "error: ")
             (say 0 "ok shot kit-shot.ppm frame " (udec (machine-frames)))))
        (4 (machine-status))
        (6 (unless (state-refused-p "error: save")
             (let ((r (host-state-save)))
               (if (= r 0)
                   (say 0 "ok saved frame " (udec (machine-frames)))
                   (say 0 "error: the state was not saved (" (dec r) ")")))))
        (7 (unless (state-refused-p "error: load")
             (let ((r (load-state)))
               (cond ((= r 0) (say 0 "ok loaded frame " (udec (machine-frames))))
                     ((= r +state-refused+)
                      (say 0 "error: the state was not loaded (" (dec r) "): it replaced the machine's globals, so the run stops")
                      (return +run-fault+))
                     (t (say 0 "error: the state was not loaded (" (dec r) ")"))))))
        (8 (if (= (machine-trace (+ (machine-frames) (host-control-arg))) 0)
               (say 0 "ok trace to frame " (udec (+ (machine-frames) (host-control-arg))))
               (say 0 "error: no trace on this machine")))
        (otherwise (say 0 "error: not a command"))))))

(defun shared-options-check ()
  "the shared options that are given for nothing -> 0, or -1 after saying which"
  (cond ((and (= *opt-no-gpu* 1) (= (host-setting-given "PRESENT_DUMP") 1))
         (option-error
           (host-write-string "--dump-frames (KIT_PRESENT_DUMP) writes the frames the presenter shows, and --no-gpu opens none: no frame would be written"))
         -1)
        ((and (= *opt-control* 0) (= (host-setting-given "CONTROL_LOG") 1))
         (option-error
           (host-write-string "--control-log (KIT_CONTROL_LOG) logs the control mode's pad commands, and --control is not given: nothing would be logged"))
         -1)
        (t 0)))

(defun run-main ()
  "the binary: the command line, boot, the presenter, a state, the run, the summary -> the exit status"
  (unless (= (parse-args) 0)
    (return-from run-main 2))
  (when (= *opt-help* 1)
    (host-write-string "usage: kit [options] IMAGE")
    (host-newline)
    (say-build)
    (usage)
    (return-from run-main 0))
  (when (= *opt-image* arg-none)
    (option-error (host-write-string "no IMAGE given (kit [options] IMAGE)"))
    (return-from run-main 2))
  (unless (= (shared-options-check) 0)
    (return-from run-main 2))
  (unless (= (machine-options-check) 0)
    (return-from run-main 2))
  (when (and (= (host-state-given) 1) (not (machine-deterministic-p)))
    (option-error
      (host-write-string "--load-state needs the deterministic scheduler, and this run's guest threads are host threads: ")
      (host-write-string "run it with --deterministic"))
    (return-from run-main 2))
  (when (>= *opt-log* 1)
    (say-run-mode))
  (let ((r (machine-boot)))
    (unless (= r 0)
      (say 0 "run: the image did not boot (" (dec r) ")")
      (return-from run-main 1)))
  (unless (= *opt-no-gpu* 1)
    (let* ((size (machine-size))
           (r (present:present-open (if (= *opt-width* 0) (ldb (byte 16 0) size) *opt-width*)
                                    (if (= *opt-height* 0) (ldb (byte 16 16) size) *opt-height*)
                                    (if (= *opt-headless* 1) 2 0))))
      (cond ((= r 0) (title-reset) (machine-open))
            ((= r -5)
             (say 0 "run: refused: a display is there and this binary has no window, built without SDL3 "
                  "(XSPE_WITH_SDL3=OFF, or SDL3 not found); give --headless or --no-gpu, or build it with SDL3")
             (return-from run-main 2))
            (t (say 0 "run: no presenter (" (dec r) "): frames are not shown")))))
  (let ((r (load-state)))
    (cond ((= r 0) (say 1 "run: state loaded at frame " (udec (machine-frames))))
          ((< r 0)
           (say 0 "run: the state was not loaded (" (dec r) ")")
           (present:present-close)
           (return-from run-main 1))))
  (let* ((v0 (machine-clock))
         (t0 (host-real-usec))
         (stop (if (= *opt-control* 1) (control-loop) (run-loop)))
         (real (wrap 64 (- (host-real-usec) t0))))
    (when (= stop +run-exit+) (say 1 "run: the program ended"))
    (when (= stop +run-stopped+) (say 0 "run: stopped by signal " (dec (host-stop-requested))))
    (machine-summary real)
    (unless (= *wd-fired* 0)
      (say 0 "run: the watchdog fired at frame " (udec *wd-fired-frame*) ": " (udec *opt-watchdog*)
           " s of running with no new frame (--watchdog), " (udec *wd-fired-insns*) " instructions run meanwhile"))
    ;; the control mode waits for its commands in real time, which no machine time stands for
    (when (and (= *opt-deterministic* 0) (= *opt-control* 0))
      (say-pace (wrap 64 (- (machine-clock) v0)) real))
    (unless (= *opt-peek* 0)
      (dotimes (i 64)
        (let ((a (wrap 32 (+ *opt-peek* (* 4 i)))))
          (say 0 "peek " (hex a 8) " " (hex (machine-peek a) 8)))))
    (when (and (= *opt-shot* 1) (shot-or-say "run: "))
      (say 0 "run: shot kit-shot.ppm"))
    (present:present-close)
    (cond ((= stop +run-fault+) 3)
          ((= stop +run-stopped+) (+ 128 (host-stop-requested)))   ; as the signal's default would
          (t 0))))

(defun shot-or-say (prefix)
  "the shown frame to kit-shot.ppm -> T, or NIL after saying (PREFIX first) why no file was written"
  (declare (type string prefix))
  (let ((r (present:present-shot "kit-shot.ppm")))
    (cond ((= r 0) t)
          ((= *opt-no-gpu* 1)
           (host-write-string prefix)
           (host-write-string "shot kit-shot.ppm not written: --no-gpu, so no presenter holds a frame")
           (host-newline)
           nil)
          (t
           (host-write-string prefix)
           (host-write-string "shot kit-shot.ppm not written: ")
           (host-write-string (if (= r -1) "no presenter is open" "the presenter's read-back failed"))
           (host-write-string " (")
           (host-write-dec r)
           (host-write-string ")")
           (host-newline)
           nil))))

(defun say-pace (virtual real)
  "a paced run's line: whether the machine kept up with real time (its VIRTUAL microseconds at least 98% of the
   REAL ones it took), both times, and when it fell behind, the fraction of real speed it ran at"
  (declare (type u64 virtual real))
  (let ((kept (>= (* virtual 100) (* real 98))))
    (host-write-string (if kept "run: paced, kept up with real time: virtual " "run: paced, fell behind real time: virtual "))
    (say-hundredths (ratio100 virtual 1000000))
    (host-write-string " s in real ")
    (say-hundredths (ratio100 real 1000000))
    (host-write-string " s")
    (unless kept
      (host-write-string ", ")
      (say-hundredths (ratio100 virtual real))
      (host-write-string " of real speed"))
    (host-newline))
  nil)

;; the binary's entry: in the machine's main.lisp, after its hooks
(defmacro define-machine-entry ()
  `(define-entry main "main" ()
     (host-exit-status (run-main))
     nil))

;;; ---- for the machines' summaries ---------------------------------------------------------------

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
