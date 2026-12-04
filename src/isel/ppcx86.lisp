;;;; ppcx86.lisp - PowerPC -> x86-64: thin client over the generic DEFINSN front (front.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; for the recompiler (src/rec/ppcx86.lisp)
  (export '(ppu-x86-tilings ppu-writes ppu-guards print-ppu-x86 dump-ppu-x86-tilings))

  (defparameter *ppu-slots*
    (guest-slots 'isa.ppc::ppu :exclude '(fpscr vscr))
    "the PPU state slots plans read and write, derived from DEFREGS and DEFCONTROL")

  (defparameter *ppu-extra-readers*
    (mapcar (lambda (n) (find-symbol n :isa.ppc))
            '("PPU-RESERVE-ADDR" "PPU-RESERVE-VALID" "PPU-RESERVE-DATA"))
    "reservation struct slots outside DEFREGS that PPU bodies read")

  (defun ppu-readers ()
    (guest-readers 'isa.ppc::ppu :extra *ppu-extra-readers*))

  (defun ppu-uwidth-leaf (x)
    (funcall (guest-uwidth-leaf-for 'isa.ppc::ppu :slots *ppu-slots*) x))

  (defun ppu-writes (insn &optional (assume (guest-assumptions insn)))
    "what INSN writes (GUEST-WRITES) under ASSUME, the PPU's state readers pure"
    (let ((*pure-fns* (ppu-readers)))
      (guest-writes insn assume)))

  (defun ppu-effects (insn assume)
    "GUEST-EFFECTS of PPU instruction INSN under ASSUME, in the x86-64 host's terms"
    (guest-effects 'isa.ppc::ppu insn assume :host (isel-host :x86) :slots *ppu-slots* :files '(fpr)
                   :extra-readers *ppu-extra-readers* :fpr-compat t))

  (defun ppu-guards (insn &optional (base (guest-assumptions insn)))
    "GUEST-GUARDS of INSN's PPU-WRITES under BASE"
    (guest-guards insn #'ppu-writes base))

  (defun ppu-field-widths (insn)
    (guest-field-widths 'isa.ppc::ppu insn))

  (defvar *ppu-x86-tilings* nil
    "the plans, when a build computed them before (<build>/gen/ppcx86pl.lisp,
     cmake/isplans.cmake: the kit's emitters do not search again)")

  (defun ppu-x86-tilings ()
    "PPU-X86-SEARCH's result, from the build's file when there is one"
    (or *ppu-x86-tilings* (pair-search "PPU -> x86-64" #'ppu-x86-search)))

  (defun dump-ppu-x86-tilings ()
    "print the plans as a file that sets *ppu-x86-tilings* (every symbol
     with its package)"
    (x86-mca-reset-fallback)
    (when (and *p2-egraph-fuse-enabled* (isel-superopt-enabled-p))
      (ensure-inferred-rules))
    (let ((ts (ppu-x86-search)) (*print-pretty* nil))
      (let ((summary (x86-mca-report-fallback)))
        (format t ";;;; ppcx86pl.lisp - the PPU -> x86-64 plans of this build (cmake/isplans.cmake). GENERATED.~%")
        (format t ";;;; ~A; feg inferred rules: ~D~%" summary (length *feg-inferred-rules*)))
      (format t "(in-package :isel)~%")
      (let ((*package* (find-package :keyword)))
        (format t "(setq isel::*ppu-x86-tilings* '")
        (prin1 ts)
        (format t ")~%")
        ;; the tiles they use (x86-tile-of)
        (format t "(setq isel::*x86-plan-tiles* '")
        (prin1 (x86-plan-tiles (loop for x in ts append (loop for v in (cdr x) append (mapcar #'cdr (third v))))))
        (format t ")~%"))))

  (defmacro with-ppu-x86 (&body body)
    "BODY with the cover's hooks bound to the x86-64 host's table and the PPU"
    `(with-isel-host ((isel-host :x86))
       (let ((*static-p* #'static-p)
             (*uwidth-leaf* (guest-uwidth-leaf-for 'isa.ppc::ppu :slots *ppu-slots*))
             (*pure-fns* (ppu-readers))
             (*prove-isa* 'isa.ppc::ppu))
         ,@body)))

  (defun ppu-x86-search (&optional names (strategy :cover))
    "PPU -> x86-64 variants via the generic DEFINSN front (GUEST-SEARCH)"
    (guest-search 'isa.ppc::ppu (isel-host :x86)
                  :names names :strategy strategy
                  :slots *ppu-slots* :files '(fpr)
                  :extra-readers *ppu-extra-readers* :fpr-compat t))

  (defun verify-ppu (name variant samples)
    (verify-guest-variant 'isa.ppc::ppu (isel-host :x86) name variant samples
                          :slots *ppu-slots* :files '(fpr)
                          :extra-readers *ppu-extra-readers*))

  (defun print-ppu-x86 (&optional (samples 0))
    (print-guest-tilings 'isa.ppc::ppu (isel-host :x86) (ppu-x86-tilings)
                         :samples samples :slots *ppu-slots* :files '(fpr)
                         :extra-readers *ppu-extra-readers*)))
