;;;; a64x86.lisp - A64 -> x86-64: wide-space / lazy-NZCV client of the generic front (front.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(a64-x86-search a64-x86-tilings verify-a64-x86 prove-a64-variant
            prove-a64-x86 print-a64-x86 print-a64-x86-proofs dump-a64-x86-tilings))

  (defvar *a64-x86-tilings* nil
    "precomputed A64 -> x86-64 plans when generated at build time")

  (defun a64-x86-search (&optional names (strategy :cover) &key drop-flags)
    "A64 -> x86-64 variants via the generic DEFINSN front (GUEST-SEARCH)"
    (guest-search 'isa.a64::a64 (isel-host :x86)
                  :names names :strategy strategy :drop-flags drop-flags))

  (defun a64-x86-tilings ()
    (or *a64-x86-tilings* (a64-x86-search)))

  (defun verify-a64-x86 (name variant samples)
    (verify-guest-variant 'isa.a64::a64 (isel-host :x86) name variant samples))

  (defun prove-a64-variant (name variant)
    (prove-guest-variant 'isa.a64::a64 (isel-host :x86) name variant))

  (defun prove-a64-x86 (&optional (tilings (a64-x86-tilings)))
    (prove-guest-tilings 'isa.a64::a64 (isel-host :x86) tilings))

  (defun print-a64-x86 (&optional (samples 0) names)
    (print-guest-tilings 'isa.a64::a64 (isel-host :x86)
                         (if names (a64-x86-search names) (a64-x86-tilings))
                         :samples samples))

  (defun print-a64-x86-proofs (&optional names)
    (print-guest-proofs "a64 -> x86-64" 'isa.a64::a64 (isel-host :x86)
                        (if names (a64-x86-search names) (a64-x86-tilings))))

  (defun dump-a64-x86-tilings ()
    (dump-guest-tilings 'isel::*a64-x86-tilings* (a64-x86-search)
                        "a64x86pl.lisp - the A64 -> x86-64 plans of this build. GENERATED.")))
