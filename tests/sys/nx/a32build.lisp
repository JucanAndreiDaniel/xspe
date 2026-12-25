;;;; a32build.lisp - the build of a Switch kit that runs 32-bit programs, for nx_a32proc: Horizon's services are what puts
;;;; AArch32 in the wide space (src/isa/arm/a32/wide.lisp), and an lle build has none. Loaded right after core, as
;;;; <build>/gen/build.lisp is, so the test is the same in every build tree.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :core)
(defmodel build :family build :role :build :machine :nx :mode :hle :features (:hle :services))
