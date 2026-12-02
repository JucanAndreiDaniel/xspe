;;;; main.lisp - the Switch as a program: load a program, run its main thread until the first SVC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The Switch's part of the emulator binary of XSPE_MACHINE=nx; the command
;;;; line's shared options, the run loop and save states are the run
;;;; interface's (src/run/machine.lisp). IMAGE is an NRO (a name that ends
;;;; in .nro) or an ExeFS folder (main.npdm, rtld, main, subsdk*, sdk):
;;;; Horizon's loader (src/sys/horizon/loader) places and relocates it in the
;;;; wide space. The main thread runs in the A64 interpreter from the first
;;;; module's base, its stack pointer at +CODE-BASE+ (the stack grows down
;;;; below the code), until an SVC: there is no kernel yet, so the run ends
;;;; there and says which (src/sys/nx/README.md, "Plan").

(defpackage :sys.nx.main
  (:use :cl :core :lib :isa.a64 :sys.horizon :sys.nx :run))

(in-package :sys.nx.main)

(define-machine-options "IMAGE: a Switch program, an NRO or an ExeFS folder (main.npdm, main, subsdk*)")

(define-state :packages (:sys.horizon :sys.nx))

;; the main thread's stack: below the code region
(defconstant +stack-top+ +code-base+)

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)))

(defun machine-size () (+ 1280 (* 65536 720)))
(defun machine-frames () *nx-frames*)
(defun machine-insns () *nx-insns*)
(defun machine-loaded () (apply-options) nil)

(defun nro-name-p (p n)
  (declare (type u32 p n))
  (and (>= n 4) (= (mem-read 8 (+ p (- n 4))) 46)
       (= (upcase8 (mem-read 8 (+ p (- n 3)))) 78) (= (upcase8 (mem-read 8 (+ p (- n 2)))) 82)
       (= (upcase8 (mem-read 8 (+ p (- n 1)))) 79)))

(defun machine-boot ()
  (apply-options)
  (host-wmem-reserve +aspace-bits+)
  (stage-reset)
  (let* ((p (stage-alloc 4096)) (n (host-arg *opt-image* p 4096)))
    (if (<= n 0)
        fmt-e-io
        (let ((r (if (nro-name-p p n) (program-load-nro p n) (program-load-exefs p n))))
          (when (= r fmt-ok)
            (let ((cpu *nx-cpu*))
              (setf (a64-pc cpu) *program-entry*
                    (aref (a64-x cpu) 31) +stack-top+))
            (say 0 "nx: " (udec *mod-count*) " modules from " (hex *program-entry* 10)
                 "; relocations: " (udec (+ *rel-relative* *rel-relr*)) " relative, "
                 (udec (+ *rel-abs* *rel-glob* *rel-jump*)) " by symbol, " (udec *rel-unresolved*)
                 " unresolved, " (udec *rel-unknown*) " unknown"))
          r))))

(defun machine-run (until)
  "run the main thread until an exception: no kernel yet, so the run ends there"
  (declare (type u64 until) (ignorable until))
  (let* ((cpu *nx-cpu*) (n (a64-run cpu 0 1000000)))
    (setq *nx-insns* (+ *nx-insns* n))
    (cond ((= (a64-exc cpu) 0) +run-go+)
          ((= (a64-exc cpu) +exc-syscall+)
           (let ((n (ldb (byte 16 5) (wmem-read 32 (ldb (byte +aspace-bits+ 0) (a64-pc cpu))))))
             (host-write-string "nx: svc #")
             (host-write-hex n 2)
             (host-write-string " ")
             (svc-say-name n)
             (say 0 " at " (hex (a64-pc cpu) 10) ": no kernel yet"))
           +run-exit+)
          (t (say 0 "nx: exception " (udec (a64-exc cpu)) " at " (hex (a64-pc cpu) 10))
             +run-fault+))))

(defun machine-status ()
  (say 0 "ok frame " (udec *nx-frames*) " insns " (udec *nx-insns*)))

(defun machine-summary (real-us)
  (declare (type u64 real-us) (ignorable real-us))
  (say 0 "run: instructions " (udec *nx-insns*) ", frames " (udec *nx-frames*)))

(define-machine-entry)
