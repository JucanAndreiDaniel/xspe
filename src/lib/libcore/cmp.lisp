;;;; cmp.lisp - core::cmp: equality and order.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcore)

(defcore "cmp" (:clause "core::cmp")
  (:enum "Ordering" () ("Less") ("Equal") ("Greater"))
  (:trait "PartialEq" (("Rhs" :self)) ()
    (:fn "eq" ((:ref :self) ("other" (:ref "Rhs"))) "bool")
    (:fn "ne" ((:ref :self) ("other" (:ref "Rhs"))) "bool" (:not (:mcall "self" "eq" "other"))))
  (:trait "Eq" () ("PartialEq"))
  (:trait "PartialOrd" (("Rhs" :self)) (("PartialEq" "Rhs"))
    ;; None when the two have no order
    (:fn "partial_cmp" ((:ref :self) ("other" (:ref "Rhs"))) ("Option" "Ordering"))
    (:fn "lt" ((:ref :self) ("other" (:ref "Rhs"))) "bool"
      (:match (:mcall "self" "partial_cmp" "other") ((:call "Some" "Ordering::Less") "true") ("_" "false")))
    (:fn "le" ((:ref :self) ("other" (:ref "Rhs"))) "bool"
      (:match (:mcall "self" "partial_cmp" "other")
        ((:call "Some" "Ordering::Less") "true") ((:call "Some" "Ordering::Equal") "true") ("_" "false")))
    (:fn "gt" ((:ref :self) ("other" (:ref "Rhs"))) "bool"
      (:match (:mcall "self" "partial_cmp" "other") ((:call "Some" "Ordering::Greater") "true") ("_" "false")))
    (:fn "ge" ((:ref :self) ("other" (:ref "Rhs"))) "bool"
      (:match (:mcall "self" "partial_cmp" "other")
        ((:call "Some" "Ordering::Greater") "true") ((:call "Some" "Ordering::Equal") "true") ("_" "false"))))
  ;; a total order: `max` and `min` wait for a bound `Self: Sized` on a method
  (:trait "Ord" () ("Eq" ("PartialOrd" "Self"))
    (:fn "cmp" ((:ref :self) ("other" (:ref "Self"))) "Ordering")
    (:missing "max" "min" "clamp"))
  (:each ("bool" "char" "i8" "i16" "i32" "i64" "i128" "isize" "u8" "u16" "u32" "u64" "u128" "usize" "f32" "f64")
    (:impl () "PartialEq" "$"
      (:fn "eq" ((:ref :self) ("other" (:ref "$"))) "bool" (:bin "==" (:deref "self") (:deref "other"))))
    (:impl () "PartialOrd" "$"
      (:fn "partial_cmp" ((:ref :self) ("other" (:ref "$"))) ("Option" "Ordering")
        (:if (:bin "<" (:deref "self") (:deref "other"))
             (:call "Some" "Ordering::Less")
             (:if (:bin "==" (:deref "self") (:deref "other"))
                  (:call "Some" "Ordering::Equal")
                  (:if (:bin ">" (:deref "self") (:deref "other"))
                       (:call "Some" "Ordering::Greater")
                       "None"))))))
  ;; the types with a total order: not the floats, whose NaN equals nothing
  (:each ("bool" "char" "i8" "i16" "i32" "i64" "i128" "isize" "u8" "u16" "u32" "u64" "u128" "usize")
    (:impl () "Eq" "$")
    (:impl () "Ord" "$"
      (:fn "cmp" ((:ref :self) ("other" (:ref "$"))) "Ordering"
        (:if (:bin "<" (:deref "self") (:deref "other"))
             "Ordering::Less"
             (:if (:bin "==" (:deref "self") (:deref "other")) "Ordering::Equal" "Ordering::Greater")))))
  (:impl () "Clone" "Ordering" (:fn "clone" ((:ref :self)) "Ordering" (:deref "self")))
  (:impl () "Copy" "Ordering")
  (:impl () "PartialEq" "Ordering"
    (:fn "eq" ((:ref :self) ("other" (:ref "Ordering"))) "bool"
      (:match (:tuple "self" "other")
        ((:tuple "Ordering::Less" "Ordering::Less") "true")
        ((:tuple "Ordering::Equal" "Ordering::Equal") "true")
        ((:tuple "Ordering::Greater" "Ordering::Greater") "true")
        ("_" "false"))))
  (:impl () "Eq" "Ordering")
  ;; text compares byte by byte: the body waits for str's methods
  (:impl () "PartialEq" "str" (:fn "eq" ((:ref :self) ("other" (:ref "str"))) "bool" (:intrinsic "str_eq")))
  (:impl () "Eq" "str")
  (:impl ("A" "B") "PartialEq" (:ref "A") :args ((:ref "B")) :where (("A" ("PartialEq" "B")))
    (:fn "eq" ((:ref :self) ("other" (:ref (:ref "B")))) "bool"
      (:mcall (:deref (:deref "self")) "eq" (:deref "other")))))
