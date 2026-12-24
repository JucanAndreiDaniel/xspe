;;;; version.lisp - <version>: the library feature-test macros.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): the header. Its macros were
;;;; not compared one by one: none is declared.
;;;;
;;;; The header defines macros only ([version.syn]). A macro says that a feature is
;;;; there, so none is to be defined before the feature is.

(in-package :libcxx)

(defcxx "version" (:clause "[version.syn]"))
