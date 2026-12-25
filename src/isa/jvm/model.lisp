;;;; model.lisp - the JVM's models: the editions of the specification whose instructions differ, each its own ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As src/isa/m6502 does for its CPUs, one description serves every
;;;; edition: each model file (model/<name>.lisp, XSPE_JVM_MODELS) is a core
;;;; model (docs/norm.md topic 9) and an ISA of its own name on the one state
;;;; JVM,
;;;;
;;;;   (defjvmmodel se21 :features (:indy :super-always :bool-narrow :strict-only) ...)
;;;;
;;;; and DEFJVM (defjvm.lisp) defines an instruction once for each loaded
;;;; model. A model is the virtual machine of one edition of the
;;;; specification, not a class file version: a JVM of an edition runs the
;;;; class files of every older version too ([JVMS21] 4.1, the major
;;;; versions it supports). What a class file's version allows (jsr and ret
;;;; only below 51.0 [JVMS21] 4.9.1; ACC_STRICT only from 46 to 60 [JVMS21]
;;;; 4.6) is checked when the class is loaded, not by the instruction.
;;;;
;;;; The features (a model lists the ones it has):
;;;;   :indy          invokedynamic exists (Java SE 7 [JVMS7] 6.5); before it,
;;;;                  opcode #xBA is not an instruction
;;;;   :super-always  invokespecial selects as if ACC_SUPER were set in every
;;;;                  class file (Java SE 8 and above [JVMS21] 4.1, the note
;;;;                  under table 4.1-B); before, the flag decides: the
;;;;                  resolution of the runtime's (src/sys/jvm)
;;;;   :bool-narrow   bastore into a boolean array and the return of a
;;;;                  boolean method keep bit 0 only ([JVMS9] 6.5.bastore,
;;;;                  6.5.ireturn; not in [JVMS8])
;;;;   :strict-only   every floating-point operation is FP-strict (Java SE 17
;;;;                  [JVMS21] 2.8). From 1.2 to 16 a method without
;;;;                  ACC_STRICT may use the float-extended-exponent and
;;;;                  double-extended-exponent value sets ([JVMS8] 2.8.2):
;;;;                  a permission, not a requirement. The kit computes
;;;;                  FP-strict in every model (a value the older editions
;;;;                  allow too), so the feature changes no body
;;;; and the properties:
;;;;   :max-major :max-minor  the newest class file version of the edition
;;;;                          ([JVMS21] 4.1 table 4.1-A)

(in-package :isa.jvm)

;; the build's models of the family (src/core/model.lisp, cmake/models.cmake); each names its own ISA
(define-isa-model-accessors jvm :role :cpu :sym-prefix :none :prop t :has t)

;; a model's ISA: its DEFMODEL and its DEFISA in one form (model/<name>.lisp).
;; The instruction word is 48 bits: the opcode and five bytes (optab.lisp).
(defmacro defjvmmodel (name &rest props)
  `(progn
     (defmodel ,name :family jvm ,@props)
     (defisa ,name :width 48 :endian :big :state jvm
       :doc ,(format nil "the Java Virtual Machine, the model ~(~A~)" name))))
