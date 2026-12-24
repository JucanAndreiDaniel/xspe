;;;; hookdecl.lisp - the PS1 BIOS's syscall-like hooks in core's table (src/os/ps1/bios/decl.lisp), for ps1_hookdecl.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; After tests/os/orbis/hookdecl.lisp's lines: each entry's count of numbers, and the static binding a
;;;; recompiler makes (HOOK-SYSCALL-BIND) for a few selector values, the mask applied; a wrong one says DIFFER.
;;;; The entry 80h is the SYSCALL instruction's: SYS(0) to SYS(3) of kernel.lisp, declared in src/os/ps1/svc.lisp too.

(in-package :sys.ps1.bios)

(defmacro ps1-hookdecl-check ()
  (let ((lines nil))
    (dolist (e (append *bios-entries* '((:sys #x80))))
      (push (format nil "entry ~2,'0X: ~D numbers" (second e) (length (hook-syscalls :mips-o32 (second e)))) lines))
    (dolist (c '((#xA0 #x2A "memcpy") (#xA0 #x12A "memcpy") (#xB0 #x0B "WaitEvent/TestEvent") (#xC0 #x1C "AdjustA0Table")
                 (#xA0 #x07 nil) (#x80 1 "EnterCriticalSection") (#x80 3 "ChangeThreadSubFunction") (#x80 4 nil)))
      (let ((b (hook-syscall-bind :mips-o32 (first c) (second c))))
        (push (format nil "~:[DIFFER ~;~]bind ~2,'0X/~X: ~A" (equal (first b) (third c)) (first c) (second c)
                      (or (first b) "dispatch"))
              lines)))
    `(progn ,@(mapcar (lambda (l) `(format t "~A~%" ,l)) (reverse lines)))))

(ps1-hookdecl-check)
