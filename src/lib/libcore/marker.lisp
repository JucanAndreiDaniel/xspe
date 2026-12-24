;;;; marker.lisp - core::marker and core::clone: Copy and Clone.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A tuple, an array, a function and ! are Copy and Clone when their parts are: the checker says so
;;;; (tools/xcc/rust/solve.lisp), since no declaration can name each tuple.

(in-package :libcore)

(defcore "clone" (:clause "core::clone")
  (:trait "Clone" () ()
    (:fn "clone" ((:ref :self)) "Self")
    (:missing "clone_from")))

(defcore "marker" (:clause "core::marker")
  (:trait "Copy" () ("Clone")))

;; a primitive value is its own duplicate
(defcore "primitive" (:clause "core::primitive")
  (:each ("bool" "char" "i8" "i16" "i32" "i64" "i128" "isize" "u8" "u16" "u32" "u64" "u128" "usize" "f32" "f64")
    (:impl () "Clone" "$" (:fn "clone" ((:ref :self)) "$" (:deref "self")))
    (:impl () "Copy" "$"))
  (:impl ("T") "Clone" (:ref "T") (:fn "clone" ((:ref :self)) (:ref "T") (:deref "self")))
  (:impl ("T") "Copy" (:ref "T"))
  (:impl ("T") "Clone" (:ptr "T") (:fn "clone" ((:ref :self)) (:ptr "T") (:deref "self")))
  (:impl ("T") "Copy" (:ptr "T"))
  (:impl ("T") "Clone" (:mutptr "T") (:fn "clone" ((:ref :self)) (:mutptr "T") (:deref "self")))
  (:impl ("T") "Copy" (:mutptr "T")))
