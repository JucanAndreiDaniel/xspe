;;;; package.lisp - the package of xcc's C++ front end
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The token layer over xcc's preprocessor (tools/xcc/src/pp.lisp), the grammar (on the generator of
;;;; tools/xcc/ebnf), the scoped name table and the tree of C++23 with GNU extensions, in the static subset
;;;; (docs/lisp.md). README.md says what is parsed and what is refused. [N4950] [GCC16]

(defpackage :xcc.cxx
  (:use :cl :core :ebnf))
