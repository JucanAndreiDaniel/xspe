;;;; ioplf.lisp - tests of LOADFILE's loads on the IOP: a module of the disc loaded, started, and the call answered then.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A disc made here (irx.lisp) holds three IRX files in IOP: GOOD.IRX, whose
;;;; start keeps argc and argv[1] and returns 2 (it stays, removable);
;;;; BAD.IRX, which imports a library no one has; MCMAN.IRX, named "mcman",
;;;; which the HLE stands for. The EE's calls of LOADFILE's load (function 0)
;;;; go through iop.lisp's SIF-CALL-HLE, the IOP running beside the EE's
;;;; clock (IOP-CATCH-UP):
;;;;  - GOOD.IRX: no answer while its start has not returned; then the answer
;;;;    (its id and 2) in the EE's receive buffer and an RPC_END; modules now
;;;;    run on the IOP;
;;;;  - BAD.IRX: answered at once, -200;
;;;;  - MCMAN.IRX: answered at once by the HLE.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun irx-bytes (items name)
  (multiple-value-bind (words relocs) (irx-assemble items)
    (make-irx words #() (* 4 (length words)) relocs name #x0101)))

(defparameter *good*
  '(start (:store 4 argc) (lw 8 4 5) (sll 0 0 0) (:store 8 argv1) (jr 31) (addiu 2 0 2)
    argc 0 argv1 0))

(defparameter *bad*
  '(start (jr 31) (addiu 2 0 0)
    (:import "nolib" #x0101 (4 nothing))))

(defun lf-call (path tag)
  "the EE's call of LOADFILE's function 0 for PATH, its arguments \"x\", its answer to flat #x160000"
  (dotimes (i 128) (ram-write32 (+ #x50000 (* 4 i)) 0))
  (ram-write32 #x50000 2)                                   ; the arguments' size
  (dotimes (i (length path)) (ram-write8 (+ #x50008 i) (char-code (char path i))))
  (ram-write8 (+ #x50000 260) 120)
  (setq *sif-data* #x50000 *sif-data-size* 512)
  (dotimes (i 16) (ram-write32 (+ #x40000 (* 4 i)) 0))
  (ram-write32 #x160000 #xEEEEEEEE) (ram-write32 #x160004 #xEEEEEEEE)
  (loop for w in (list 56 0 #x8000000A 0 tag #x40000 #x42 #x43 0 512 #x160000 8 0 (logxor #x80000006 #xACACACAC))
        for i from 0 do (ram-write32 (+ #x40000 (* 4 i)) w))
  (sif-command #x40000))

(defun lf-last () (let ((slot (* 16 (logand (wrap 32 (- *sifq-tail* 1)) 63)))) (aref *sifq* (+ slot 4))))

(defun ioplf-main ()
  (stage-reset)
  (setq *kern-log* 0 *sifq-head* 0 *sifq-tail* 0)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (make-iop-disc "/test/lf.iso" (list (cons "GOOD.IRX" (irx-bytes *good* "good"))
                                       (cons "BAD.IRX" (irx-bytes *bad* "bad"))
                                       (cons "MCMAN.IRX" (irx-bytes *bad* "mcman"))))
  (setq *ldr-buf* (stage-alloc 4096))
  (dotimes (i 12) (ram-write8 (+ #x7F000 i) (char-code (char "/test/lf.iso" i))))
  (check "the disc opens" (disc-open (host-file-open #x7F000 12)) 0)
  (setq *ee-cycles* 0 *iop-ee-mark* 0)
  (let ((tail *sifq-tail*))
    (lf-call "cdrom0:\\IOP\\GOOD.IRX;1" #x71)
    (check "GOOD.IRX: no answer yet, modules on the IOP" (list (- *sifq-tail* tail) *iop-lle-on*) '(0 1))
    ;; the EE's clock goes on; the IOP catches up at an eighth of it
    (setq *ee-cycles* 800000)
    (iop-catch-up)
    (check "the IOP ran a hundred thousand cycles" (list *iop-ee-mark* (>= *iop-cycles* 100000)) '(800000 t))
    (check "then its answer: the id, the start's 2; an RPC_END"
           (list (ram-read32 #x160000) (ram-read32 #x160004) (- *sifq-tail* tail) (lf-last)) (list 1 2 1 #x71))
    (let ((base (aref *iop-mod-base* 0)))
      (check "its start saw argc 2 and argv[1] \"x\"" (list (ram-read32 (+ +iop-flat+ base 40))
                                                             (ram-read8 (+ +iop-flat+ (logand (ram-read32 (+ +iop-flat+ base 44)) #x1FFFFF))))
             '(2 120))))
  (let ((tail *sifq-tail*))
    (lf-call "cdrom0:\\IOP\\BAD.IRX;1" #x72)
    (check "BAD.IRX: answered at once, -200" (list (- *sifq-tail* tail) (ram-read32 #x160000)) (list 1 (wrap 32 -200))))
  (let ((tail *sifq-tail*) (mods *iop-mods*))
    (lf-call "cdrom0:\\IOP\\MCMAN.IRX;1" #x73)
    (check "MCMAN.IRX: the HLE's answer at once (its count of modules), no module on the IOP"
           (list (- *sifq-tail* tail) (ram-read32 #x160000) (- *iop-mods* mods)) (list 1 (+ 1 *iop-modules*) 0)))
  nil)

(ioplf-main)
