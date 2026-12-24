;;;; beam.lisp - Erlang BEAM as an isel host: X/F register tiles derived from DEFBEAM semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/beam (docs/isa.md, "As a host"), made by the builder that every
;;;; DEFINSN host shares (host.lisp: INSN-HOST). X registers are the GPRs, F registers the :fpr
;;;; file, both 64 bits. A tile costs 1, 2 when it can trap (INSN-TILE-COST).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(beam-insn-result beam-host beam-tiles beam-gpr-width))

  (defun beam-gpr-width (isa) (host-gpr-width isa))
  (defun beam-insn-result (insn) (host-insn-result insn))
  (defun beam-tiles (isa) (insn-tiles isa))
  (defun beam-host (isa) (insn-host isa)))
