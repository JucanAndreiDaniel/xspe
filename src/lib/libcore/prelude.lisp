;;;; prelude.lisp - core::prelude: the names that each module of a crate has.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcore)

(defcore "prelude" (:clause "core::prelude")
  (:use "super::clone::Clone")
  (:use "super::iter::{IntoIterator, Iterator}")
  (:use "super::marker::Copy")
  (:use "super::cmp::{Eq, Ord, PartialEq, PartialOrd}")
  (:use "super::convert::From")
  (:use "super::option::Option::{self, None, Some}")
  (:use "super::result::Result::{self, Err, Ok}"))
