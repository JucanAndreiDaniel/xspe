;;;; version.lisp - <version>: the library feature-test macros.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950] and not checked against its text (unverified).
;;;;
;;;; The header defines macros only ([version.syn]), which the form cannot declare. A macro says that a feature is
;;;; there, so none is to be defined before the feature is.

(in-package :libcxx)

(defcxx "version" (:clause "[version.syn]"))
