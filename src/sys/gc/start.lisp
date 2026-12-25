;;;; start.lisp - the GameCube's and Wii's start state: what the IPL leaves the CPU with, past reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One source for DOL boot (dol.lisp) and instruction selection, which plans mode fields of these
;;;; registers at these values, each plan guarded by them (src/isel/seeds.lisp). Loaded first by
;;;; src/sys/gc/files.cmake and passed to ahead-of-time plan search via XSPE_MACHINE_START.

(in-package :core)

(defparameter *start-state* '((:ppu :msr #x2032) (:ppu :hid2 #xE0000000))
  "((isa register value) ...), ISA a DEFISA name and REGISTER a single register of its DEFREGS:
   the IPL starts a DOL with MSR[FP,IR,DR,RI] (#x2032) and HID2[LSQE,WPE,PSE] (#xE0000000) set")

(defun start-state-value (isa register)
  "the value REGISTER of ISA (symbols of any package, compared by name) starts at, from
   *START-STATE*; nil where it names none (the ISA's reset value then)"
  (third (find-if (lambda (e) (and (string= (symbol-name (first e)) (symbol-name isa))
                                   (string= (symbol-name (second e)) (symbol-name register))))
                  *start-state*)))
