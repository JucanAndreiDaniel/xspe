;;;; irxrun.lisp - tests of an IRX given as the program: the IOP runs it alone, as ps2link's execiop does.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An IRX made here (irx.lisp), written to a host file, is booted as the
;;;; binary boots its IMAGE (load.lisp's PS2-BOOT-IMAGE, then PS2-START-IRX
;;;; with the EE's kernel idle): its start runs on the IOP with argc 1 and
;;;; argv[0] the file's path, prints two lines with printf, which go to the
;;;; console's TTY as they are (the lines between "ok" ones below), then a
;;;; line longer than the TTY's buffer, and returns 0; its return ends the
;;;; run (*KERN-EXIT*). An ELF of the EE's is not taken for one.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defparameter *long-line* (make-string 300 :initial-element #\x))

(defparameter *run-items*
  `(start
    (addiu 29 29 -24) (sw 31 20 29)
    (:store 4 argc) (lw 8 0 5) (sll 0 0 0) (:store 8 argv0)
    (:la 4 begin) (:call printf)
    (:la 4 fmt) (addiu 5 0 42) (:call printf)
    (:la 4 long) (:call printf)
    (:la 4 end) (:call printf)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (addiu 2 0 0)
    (:import "stdio" #x0102 (4 printf))
    begin (:asciz ,(format nil "-- TEST BEGIN~%"))
    fmt (:asciz ,(format nil "value: %d~%"))
    long (:asciz ,(format nil "~A~%" *long-line*))
    end (:asciz ,(format nil "-- TEST END~%"))
    argc 0 argv0 0))

(defun put-host (path bytes) (ref-host-file-put path bytes))

(defun host-path (path)
  "PATH in flat staging -> its address"
  (let ((a (stage-alloc 256)))
    (dotimes (i (length path)) (ram-write8 (+ a i) (char-code (char path i))))
    a))

(defun irxrun-main ()
  (stage-reset)
  (setq *kern-log* 0 *kern-exit* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *run-items*)
    (put-host "/test/prog.irx" (make-irx words #() (* 4 (length words)) relocs "runner" #x0101))
    (let* ((path "/test/prog.irx") (p (host-path path)))
      (check "the IRX boots as the program: 0, kept for the IOP" (list (ps2-boot-image p (length path)) (/= *boot-irx* 0))
             '(0 t))
      (kern-boot-idle)
      (check "the EE has no thread" *cur* 0)
      (check "it loads and starts on the IOP: 0, module 1" (list (ps2-start-irx) *boot-irx-id*) '(0 1))
      (let ((base (aref *iop-mod-base* 0)))
        (loop repeat 50 until (= *kern-exit* 1) do (iop-run 20000))
        (check "its start returned 0 and ended the run" (list *kern-exit* (aref *iop-mod-start* 0)) '(1 0))
        (check "argc 1, argv[0] the file's path"
               (list (iop-ram (+ base (irx-label labels 'argc)))
                     (let ((a (logand (iop-ram (+ base (irx-label labels 'argv0))) #x1FFFFF)))
                       (coerce (loop for i below (length path) collect (code-char (ram-read8 (+ +iop-flat+ a i)))) 'string)))
               (list 1 path)))))
  ;; an ELF for the EE is no IRX
  (setq *kern-exit* 0)
  (let ((elf (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)))
    (setf (aref elf 0) #x7F (aref elf 1) 69 (aref elf 2) 76 (aref elf 3) 70 (aref elf 4) 1 (aref elf 5) 1 (aref elf 16) 2)
    (put-host "/test/prog.elf" elf)
    (let ((p (host-path "/test/prog.elf")))
      (check "an EE executable (type 2) is not taken for an IRX" (list (ps2-boot-image p 14) *boot-irx*) '(0 0))))
  nil)

(irxrun-main)
