;;;; hostcpu.lisp - the CPU a build is for: which x86-64 forms it can run.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A build is made for the machine that builds it (README, "Builds are
;;;; specific to the building system"). The building CPU's features are read
;;;; at configure time (cmake/hostcpu.cmake: CPUID, by cmake/hostcpu.c) and
;;;; loaded as one form, from <build>/gen/hostcpu.lisp:
;;;;
;;;;   (defmodel host :family x86 :isa x86 :role :host :vendor "GenuineIntel"
;;;;     :cpu-family 6 :cpu-model 158 :march "skylake"
;;;;     :features (:sse :sse2 ... :avx2 :fma :bmi1 :bmi2 :movbe))
;;;;
;;;; core's CPU model mechanism (docs/norm.md, topic 9): the model named HOST
;;;; of role :host is the build CPU.
;;;;
;;;; :features names features as the forms' (:cpuid ...) do, or is :all
;;;; (tests whose output must not depend on the machine: no filtering).
;;;; Instruction selection (src/isel/ppcx86.lisp) uses a form only when the
;;;; build CPU has every feature its :cpuid lists (X86-FORM-HOST-P), so the
;;;; recompiler never emits an instruction the CPU lacks. Like the cost
;;;; model, it is resolved at transpile time: the generated code tests
;;;; nothing at run time. The cost model (XSPE_COST_CPU, docs/cost.md) is a
;;;; separate choice: it prices the forms, it does not say which exist.

(in-package :isa.x86)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defmacro defhostcpu (&key vendor family model march source features)
    "deprecated: (defmodel host :family x86 :isa x86 :role :host ...)"
    `(defmodel host :family x86 :isa x86 :role :host :vendor ,vendor :cpu-family ,family
               :cpu-model ,model :march ,march :source ,source :features ,features))

  (defun x86-host-features ()
    "the build CPU's feature keywords, or :all"
    (unless (find-model 'host nil)
      (error "no build CPU: load <build>/gen/hostcpu.lisp (cmake/hostcpu.cmake)"))
    (model-features 'host))

  (defun x86-host-has-p (feature)
    "deprecated: (model-has-all 'host (list feature))"
    (model-has-all 'host (list feature)))

  (defun x86-form-host-p (form)
    "can the build CPU run FORM (a form or its name): every :cpuid feature it lists"
    (let ((f (if (x86-form-p form) form (find-x86-form form))))
      (x86-host-features)                ; an error without a build CPU
      (model-has-all 'host (x86f-cpuid f)))))
