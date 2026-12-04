;;;; main.lisp - the Switch as a program: load a program, run its main thread until the first SVC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The Switch's part of the emulator binary of XSPE_MACHINE=nx; the command
;;;; line's shared options, the run loop and save states are the run
;;;; interface's (src/run/machine.lisp). IMAGE is an NRO (a name that ends
;;;; in .nro) or an ExeFS folder (main.npdm, rtld, main, subsdk*, sdk):
;;;; Horizon's loader (src/sys/horizon/loader) places and relocates it in the
;;;; wide space. The main thread starts at the first module's base, its
;;;; stack pointer at +CODE-BASE+ (the stack grows down below the code).
;;;;
;;;;   * In a build with the kernel (the hle switch, the default), the step
;;;;     that boots the kernel (horizon-boot, src/sys/horizon/kernel/boot.lisp)
;;;;     resets the kernel, IPC and the services, launches the file system
;;;;     (the temporary storage emptied, the RomFS of the game folder: the
;;;;     parent of the ExeFS folder, as the extraction leaves it; an NRO has
;;;;     none) and makes the main thread. The threads then run on the kernel
;;;;     until the process exits or a stop (said).
;;;;   * In a build without it (lle), the main thread runs in the A64
;;;;     interpreter until an SVC: there is no kernel, so the run ends there
;;;;     and says which (src/sys/nx/README.md, "Plan").
;;;;
;;;; A save state does not hold the kernel's, IPC's and fs's state yet: a
;;;; build with the kernel refuses to load one.

(defpackage :sys.nx.main
  (:use :cl :core :lib :isa.a64 :sys.horizon :sys.nx :run))

(in-package :sys.nx.main)

(define-machine-options "IMAGE: a Switch program, an NRO or an ExeFS folder (main.npdm, main, subsdk*)")

(sched:define-machine-state :packages (:sys.horizon :sys.nx))

;; the main thread's stack: below the code region
(defconstant +stack-top+ +code-base+)

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)))

(defun machine-size () (+ 1280 (* 65536 720)))
(defun machine-frames () *nx-frames*)
(defun machine-insns () *nx-insns*)
(defun machine-clock () (build-case (:hle (horizon-clock)) (t 0)))
(defun machine-loaded () (apply-options) nil)

(defun nro-name-p (p n)
  (declare (type u32 p n))
  (and (>= n 4) (= (mem-read 8 (+ p (- n 4))) 46)
       (= (upcase8 (mem-read 8 (+ p (- n 3)))) 78) (= (upcase8 (mem-read 8 (+ p (- n 2)))) 82)
       (= (upcase8 (mem-read 8 (+ p (- n 1)))) 79)))

(declaim (type u32 *game-dir-len*))
(defparameter *game-dir-len* 0)

(defun game-dir-len (p n)
  "the length of the game folder of the ExeFS folder named by the N bytes at
   flat P: its parent, \"/\" for a folder at the root. 0 when the name has no
   \"/\" (the caller gives \".\")"
  (declare (type u32 p n))
  (let ((k n))
    (declare (type u32 k))
    (loop while (and (> k 1) (= (mem-read 8 (+ p (- k 1))) 47)) do (setq k (- k 1)))
    (loop while (and (> k 0) (/= (mem-read 8 (+ p (- k 1))) 47)) do (setq k (- k 1)))
    (cond ((= k 0) 0)
          ((= k 1) 1)
          (t (- k 1)))))

(defun game-dir (p n nro)
  "the game folder of the program named by the N bytes at flat P (an NRO
   when NRO is 1): the parent of the ExeFS folder, as the extraction leaves
   it, \".\" for a name with no \"/\" -> its flat address; its length in
   *GAME-DIR-LEN*, 0 for an NRO (it has none)"
  (declare (type u32 p n nro))
  (setq *game-dir-len* (if (= nro 1) 0 (game-dir-len p n)))
  (if (and (= nro 0) (= *game-dir-len* 0))
      (let ((d (stage-alloc 1)))
        (setq *game-dir-len* (put-literal d "."))
        d)
      p))

(defun machine-boot ()
  (apply-options)
  (host-wmem-reserve +aspace-bits+)
  (stage-reset)
  (let* ((p (stage-alloc 4096)) (n (host-arg *opt-image* p 4096)))
    (if (<= n 0)
        fmt-e-io
        (let* ((nro (if (nro-name-p p n) 1 0))
               (r (if (= nro 1) (program-load-nro p n) (program-load-exefs p n))))
          (declare (type u32 nro) (type (signed-byte 32) r))
          (when (= r fmt-ok)
            (say 0 "nx: " (udec *mod-count*) " modules from " (hex *program-entry* 10)
                 "; relocations: " (udec (+ *rel-relative* *rel-relr*)) " relative, "
                 (udec (+ *rel-abs* *rel-glob* *rel-jump*)) " by symbol, " (udec *rel-unresolved*)
                 " unresolved, " (udec *rel-unknown*) " unknown")
            (build-case
              ;; the step that boots the kernel
              (:hle (let ((d (game-dir p n nro)))
                      (when (/= (horizon-boot *program-entry* d *game-dir-len* +stack-top+) 0)
                        (setq r fmt-e-unsupported))))
              (t (let ((cpu *nx-cpu*))
                   (setf (a64-pc cpu) *program-entry*
                         (aref (a64-x cpu) 31) +stack-top+)))))
          r))))

(defun machine-run (until)
  "with the kernel: its threads up to virtual time UNTIL or a million
   instructions; without: the main thread until an exception, where the run
   ends"
  (declare (type u64 until) (ignorable until))
  (build-case
    (:hle (let ((r (horizon-run until 1000000)))
            (setq *nx-insns* (+ *nx-insns* *horizon-ran*))
            (case r (0 +run-go+) (1 +run-exit+) (t +run-fault+))))
    (t (machine-run-interp))))

(defun machine-run-interp ()
  "the main thread in the A64 interpreter until an exception: no kernel, so the run ends there"
  (let* ((cpu *nx-cpu*) (n (a64-run cpu 0 1000000)))
    (setq *nx-insns* (+ *nx-insns* n))
    (cond ((= (a64-exc cpu) 0) +run-go+)
          ((= (a64-exc cpu) +exc-syscall+)
           (let ((n (ldb (byte 16 5) (wmem-read 32 (ldb (byte +aspace-bits+ 0) (a64-pc cpu))))))
             (host-write-string "nx: svc #")
             (host-write-hex n 2)
             (host-write-string " ")
             (svc-say-name n)
             (say 0 " at " (hex (a64-pc cpu) 10) ": no kernel in this build"))
           +run-exit+)
          (t (say 0 "nx: exception " (udec (a64-exc cpu)) " at " (hex (a64-pc cpu) 10))
             +run-fault+))))

(defun machine-state-check (r)
  "a build with the kernel refuses a state (-4, run.lisp's +STATE-REFUSED+):
   it does not hold the kernel's, IPC's and fs's state"
  (declare (type (signed-byte 32) r))
  (build-case
    (:hle (if (= r 0)
              (progn (say 0 "nx: a save state does not hold the kernel's state yet: refused") -4)
              r))
    (t r)))

(defun machine-status ()
  (say 0 "ok frame " (udec *nx-frames*) " insns " (udec *nx-insns*)))

(defun machine-summary (real-us)
  (declare (type u64 real-us) (ignorable real-us))
  (say 0 "run: instructions " (udec *nx-insns*) ", frames " (udec *nx-frames*)))

(define-machine-entry)
