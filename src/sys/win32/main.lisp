;;;; main.lisp - Windows x64 as a program: load an executable and its DLLs, run it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The machine's part of the emulator binary of XSPE_MACHINE=win32; the command line's shared
;;;; options, the run loop and save states are the run interface's (src/run/machine.lisp). IMAGE
;;;; is the program's executable (a PE32+ image); --args gives the rest of its command line,
;;;; --dll-dir and --dll-override the DLLs that take the place of the virtual ones
;;;; (nt/dlls.lisp). The run ends when the program exits or faults.

(defpackage :sys.win32.main
  (:use :cl :core :lib :sys.x64 :os.win32 :run))

(in-package :sys.win32.main)

(define-machine-options "IMAGE: a Windows x64 program (a PE32+ executable)"
  (:path "--args" os.win32::*opt-args* "TEXT" "the program's command line after its name, as one argument")
  (:path "--dll-dir" os.win32::*opt-dll-dir* "DIRS"
         "directories of real PE32+ DLLs (split by \":\") that take the place of the virtual DLLs of their names")
  (:path "--dll-override" os.win32::*opt-dll-override* "NAMES"
         "the DLLs --dll-dir overrides: \"all\" (the default) or file names split by \",\" (kernel32.dll,ucrtbase.dll); a name \"-NAME\" keeps that DLL virtual (all,-d3d12.dll,-dxgi.dll)")
  (:path "--nls-dir" os.win32::*opt-nls-dir* "DIR"
         "the directory of Wine's .nls files (share/wine/nls), read by NtInitializeNlsFiles and NtGetNlsSectionPtr"))

;; the machine's state, for save states
(define-state :packages (:sys.x64 :os.win32))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)))

;;; ---- the run interface's hooks (src/run/machine.lisp) ----------------------------------------

(defun machine-open () (present:present-video-mode 640 480 4 3) 0)
(define-machine-counters :insns *cpu-insns* :loaded ((apply-options)))

(defun machine-boot ()
  (apply-options)
  (setq os.win32::*sys-trace* (if (>= *opt-log* 3) 1 0))
  (let ((r (os.win32::w32-load-program *opt-image*)))
    (when (= r fmt-ok)
      (say 0 "win32: entry " (hex (aref *mod-entry* 0) 8) " of " (udec *mod-count*) " modules; imports: "
           (udec *link-module*) " from modules, " (udec *link-hle*) " virtual, " (udec *link-unknown*) " unknown")
      (if (os.win32::wine-ntdll-p) (os.win32::wine-start) (os.win32::w32-start)))
    r))

(defun machine-exit-status ()
  "the program's exit code (its entry's result, or ExitProcess's), a signed 32-bit status as the host takes it
   (an NTSTATUS such as C0000142h is negative)"
  (sext 32 (wrap 32 *exit-code*)))

(defun machine-peek (address) (declare (type u64 address)) (mem-read 32 address :le))

(defun machine-run (until)
  (declare (type u64 until) (ignorable until))
  (let ((r (cpu-run 100000)))
    (os.win32::thread-tick)
    (if (and (= r +cpu-go+) (= *cpu-stopped* 0)) +run-go+ +run-exit+)))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (when (>= *fmt-verbose* 2)
    (say 0 "cpu: at " (hex (isa.x86:x86-rip *cpu*) 8))
    (say-trail))
  (say 0 "run: instructions " (udec *cpu-insns*) ", stub calls " (udec *hle-todo-calls*)
       ", unknown calls " (udec *hle-unknown-calls*) ", exit " (udec *exit-code*)
       ", real " (udec (floor real-us 1000)) " ms"))

(define-machine-entry)
