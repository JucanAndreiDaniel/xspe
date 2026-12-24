;;;; form.lisp - DEFCORE: the declarations of one module of Rust's core library, as data.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (defcore "module" (:clause "core::module") item...) says what a module of `core` declares and what each
;;;; function does, after the documentation of the standard library [RUSTSTD] and the Rust Reference [RUSTREF].
;;;; The text is ours. It names no ISA, host, word size or representation. Nothing is evaluated: the forms are
;;;; constants, which the Rust front end reads when it is built (tools/xcc/rust/core.lisp). The grammar of the
;;;; forms: README.md.

(in-package :libcore)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *core-table* '() "((\"module\" attributes item...) ...), in the order they were made"))

(defmacro defcore (module attributes &body items)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *core-table* (append *core-table* (list (list ,module ',attributes ',items))))))
