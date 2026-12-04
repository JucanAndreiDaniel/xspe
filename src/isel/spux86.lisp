;;;; spux86.lisp - SPU -> x86-64: first 128-bit / secondary-space client of the generic front (front.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(spu-x86-search spu-x86-tilings verify-spu-x86 prove-spu-variant
            prove-spu-x86 print-spu-x86 print-spu-x86-proofs dump-spu-x86-tilings))

  (defvar *spu-x86-tilings* nil
    "precomputed SPU -> x86-64 plans when generated at build time")

  (defun spu-x86-search (&optional names (strategy :cover))
    "SPU -> x86-64 variants via the generic DEFINSN front (GUEST-SEARCH)"
    (guest-search 'isa.spu::spu (isel-host :x86) :names names :strategy strategy))

  (defun spu-x86-tilings ()
    "SPU-X86-SEARCH's result, from the build's file when there is one, its search limited (PAIR-SEARCH)"
    (or *spu-x86-tilings* (pair-search "SPU -> x86-64" #'spu-x86-search)))

  (defun verify-spu-x86 (name variant samples)
    (verify-guest-variant 'isa.spu::spu (isel-host :x86) name variant samples))

  (defun prove-spu-variant (name variant)
    (prove-guest-variant 'isa.spu::spu (isel-host :x86) name variant))

  (defun prove-spu-x86 (&optional (tilings (spu-x86-tilings)))
    (prove-guest-tilings 'isa.spu::spu (isel-host :x86) tilings))

  (defun print-spu-x86 (&optional (samples 0) names)
    (print-guest-tilings 'isa.spu::spu (isel-host :x86)
                         (if names (spu-x86-search names) (spu-x86-tilings))
                         :samples samples))

  (defun print-spu-x86-proofs (&optional names)
    (print-guest-proofs "spu -> x86-64" 'isa.spu::spu (isel-host :x86)
                        (if names (spu-x86-search names) (spu-x86-tilings))))

  (defun dump-spu-x86-tilings ()
    (dump-guest-tilings 'isel::*spu-x86-tilings* (spu-x86-search)
                        "spux86pl.lisp - the SPU -> x86-64 plans of this build. GENERATED.")))
