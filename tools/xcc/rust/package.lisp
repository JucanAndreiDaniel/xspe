;;;; package.lisp - the package of xcc's Rust front end
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The lexer, the grammar (on the generator of tools/xcc/ebnf) and the tree of Rust, edition 2024, in the
;;;; static subset (docs/lisp.md). README.md says what is parsed and what is refused. [RUSTREF]

(defpackage :xcc.rust
  (:use :cl :core :ebnf))
